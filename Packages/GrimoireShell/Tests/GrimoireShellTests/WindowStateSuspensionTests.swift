import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor @Suite struct WindowStateSuspensionTests {
    @Test func suspendHoldsBackgroundTimeUntilSlowWriteLands() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "initial"])
        let window = fixture.window
        defer { window.cleanup() }

        let one = fixture.root.appending(path: "one.md")
        #expect(await window.select(one))
        await window.waitForOpen()
        let document = try #require(window.document)

        var bgStarted = 0
        var bgEnded = 0
        var isHoldingBackgroundTime = false
        window.withBackgroundTime = { work in
            bgStarted += 1
            isHoldingBackgroundTime = true
            defer {
                isHoldingBackgroundTime = false
                bgEnded += 1
            }
            await work()
        }

        let presenter = CoordinatedTestPresenter(url: one)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        document.text = "unsaved edit"
        let suspendTask = Task { await window.suspend() }
        try await until { presenter.writeHoldCount == 1 }

        #expect(bgStarted == 1)
        #expect(bgEnded == 0)
        #expect(isHoldingBackgroundTime)
        #expect(window.workspace?.isSuspended == false)

        presenter.holdWrites = false
        presenter.releaseNextWrite()
        await suspendTask.value

        #expect(bgEnded == 1)
        #expect(!isHoldingBackgroundTime)
        #expect(window.workspace?.isSuspended == true)
        #expect(!document.isDirty)
        #expect(try String(contentsOf: one, encoding: .utf8) == "unsaved edit")
    }

    @Test func resumeRefreshesSidebarIndexAndOpenPageAfterBackgroundChanges() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "initial"])
        let window = fixture.window
        defer { window.cleanup() }

        let one = fixture.root.appending(path: "one.md")
        #expect(await window.select(one))
        await window.waitForOpen()
        let document = try #require(window.document)

        await window.suspend()
        #expect(window.workspace?.isSuspended == true)

        let two = try scratch.file("notes/two.md", "# Two\n\nsearchable token")
        try await Task.detached {
            try FileCoordination.writeSync(Data("updated from elsewhere".utf8), to: one)
        }.value

        try await Task.sleep(for: .milliseconds(250))
        #expect(window.workspace?.folders.first?.tree?.documents.map(\.name) == ["one.md"])
        #expect(document.text == "initial")

        await window.resume()
        #expect(window.workspace?.isSuspended == false)
        #expect(window.workspace?.folders.first?.tree?.documents.map(\.name) == ["one.md", "two.md"])
        #expect(document.text == "updated from elsewhere")

        await window.index.waitUntilRead()
        let indexedTwo = try #require(window.index.documents.first { $0.name == "two" })
        #expect(indexedTwo.url.standardizedFileURL == two.standardizedFileURL)
        #expect(window.index.text(of: indexedTwo.url) == "# Two\n\nsearchable token")
    }

    @Test func suspendAndResumeInDeletedElsewhereStateNeverRecreatesFile() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "saved"])
        let window = fixture.window
        defer { window.cleanup() }

        let one = fixture.root.appending(path: "one.md")
        #expect(await window.select(one))
        await window.waitForOpen()
        let document = try #require(window.document)
        document.text = "unsaved edits"

        try await Task.detached {
            var coordinationError: NSError?
            var removeError: (any Error)?
            NSFileCoordinator(filePresenter: nil).coordinate(
                writingItemAt: one, options: .forDeleting, error: &coordinationError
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
        try await until { document.isDeletedElsewhere }

        document.text = "typed after deletion"
        await window.suspend()
        #expect(window.workspace?.isSuspended == true)
        #expect(!FileManager.default.fileExists(atPath: one.path(percentEncoded: false)))

        await window.resume()
        #expect(window.workspace?.isSuspended == false)
        #expect(document.isDeletedElsewhere)
        #expect(!FileManager.default.fileExists(atPath: one.path(percentEncoded: false)))
    }
}
