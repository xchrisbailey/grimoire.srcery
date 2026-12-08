import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor @Suite struct WindowStatePresenterTests {
    @Test func externalMoveUpdatesWindowSelectedFileAndDocumentURL() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["draft.md": "hello"])
        let window = fixture.window
        defer { window.cleanup() }

        let draft = fixture.root.appending(path: "draft.md")
        #expect(await window.select(draft))
        await window.waitForOpen()

        let renamed = try await Task.detached {
            try FileOperations.rename(draft, to: "renamed")
        }.value

        try await until {
            window.selectedFile?.resolvingSymlinksInPath().standardizedFileURL
                == renamed.resolvingSymlinksInPath().standardizedFileURL
        }
        #expect(
            window.document?.url.resolvingSymlinksInPath().standardizedFileURL
                == renamed.resolvingSymlinksInPath().standardizedFileURL)
        #expect(window.project?.lastOpenedFile?.relativePath == "renamed.md")
    }

    @Test func grimoireRenameAndMovePassPresenterAndFollowOnce() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["alpha.md": "ink", "folder/.keep.md": ""])
        let window = fixture.window
        let workspace = try #require(window.workspace)
        defer { window.cleanup() }

        let alpha = fixture.root.appending(path: "alpha.md")
        let folder = fixture.root.appending(path: "folder")
        #expect(await window.select(alpha))
        await window.waitForOpen()

        var moveCount = 0
        window.document?.didMove = { _, _ in moveCount += 1 }

        window.actions.startRename(alpha)
        window.actions.newName = "beta"
        window.actions.finishRename(workspace: workspace)

        let beta = fixture.root.appending(path: "beta.md")
        #expect(window.selectedFile?.standardizedFileURL == beta.standardizedFileURL)
        #expect(window.document?.url.standardizedFileURL == beta.standardizedFileURL)
        #expect(moveCount == 1)

        window.actions.move([beta], into: folder, workspace: workspace)
        let moved = folder.appending(path: "beta.md")
        #expect(window.selectedFile?.standardizedFileURL == moved.standardizedFileURL)
        #expect(window.document?.url.standardizedFileURL == moved.standardizedFileURL)
        #expect(moveCount == 2)
    }

    @Test func deletedElsewhereBlocksTerminationAndOnlyRestoreOrCloseResolvesIt() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "saved"])
        let window = fixture.window
        defer { window.cleanup() }

        let note = fixture.root.appending(path: "note.md")
        #expect(await window.select(note))
        await window.waitForOpen()
        let document = try #require(window.document)
        document.text = "unsaved edits"

        try await deleteCoordinated(note)
        try await until { document.isDeletedElsewhere }

        // Save, sync save, and termination must never recreate a deleted file.
        #expect(await !window.save())
        #expect(!window.saveSync())
        #expect(window.prepareTermination())
        #expect(!FileManager.default.fileExists(atPath: note.path(percentEncoded: false)))

        // Restore recreates the file and clears the deleted state.
        #expect(await window.restoreDeletedDocument())
        #expect(!document.isDeletedElsewhere)
        #expect(try String(contentsOf: note, encoding: .utf8) == "unsaved edits")

        // Delete again and choose Close: page closes without recreating the file.
        document.text = "more edits"
        try await deleteCoordinated(note)
        try await until { document.isDeletedElsewhere }
        window.closeDeletedDocument()
        #expect(window.document == nil)
        #expect(window.selectedFile == nil)
        #expect(!FileManager.default.fileExists(atPath: note.path(percentEncoded: false)))
    }

    @Test func switchingOrClosingWindowInDeletedStateNeverRecreatesFile() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "one", "two.md": "two"])
        let window = fixture.window
        defer { window.cleanup() }

        let one = fixture.root.appending(path: "one.md")
        let two = fixture.root.appending(path: "two.md")
        #expect(await window.select(one))
        await window.waitForOpen()
        let doc = try #require(window.document)
        doc.text = "dirty one"

        try await deleteCoordinated(one)
        try await until { doc.isDeletedElsewhere }

        #expect(await window.select(two))
        await window.waitForOpen()
        #expect(window.document?.url.standardizedFileURL == two.standardizedFileURL)
        #expect(!FileManager.default.fileExists(atPath: one.path(percentEncoded: false)))

        let docTwo = try #require(window.document)
        docTwo.text = "dirty two"
        try await deleteCoordinated(two)
        try await until { docTwo.isDeletedElsewhere }

        #expect(window.canCloseImmediately)
        #expect(await window.close())
        #expect(!FileManager.default.fileExists(atPath: two.path(percentEncoded: false)))
    }

    private func deleteCoordinated(_ url: URL) async throws {
        try await Task.detached {
            var coordinationError: NSError?
            var removeError: (any Error)?
            NSFileCoordinator(filePresenter: nil).coordinate(
                writingItemAt: url, options: .forDeleting, error: &coordinationError
            ) { actualURL in
                do {
                    try FileManager.default.removeItem(at: actualURL)
                } catch {
                    removeError = error
                }
            }
            if let removeError { throw removeError }
            if let coordinationError { throw coordinationError }
        }.value
    }
}
