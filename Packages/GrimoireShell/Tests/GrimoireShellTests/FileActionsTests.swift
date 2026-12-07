import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor @Suite struct FileActionsTests {
    @Test func createsAndRenamesOpenPageUpdatingSelection() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow()
        let window = fixture.window
        let workspace = try #require(window.workspace)
        defer { window.close() }

        window.newFile()
        let created = try #require(window.selectedFile)
        #expect(window.document?.url.standardizedFileURL == created.standardizedFileURL)
        #expect(window.actions.renaming?.standardizedFileURL == created.standardizedFileURL)

        window.actions.newName = "Spellbook"
        window.actions.finishRename(workspace: workspace)
        let renamed = try #require(window.selectedFile)
        #expect(renamed.lastPathComponent == "Spellbook.md")
        #expect(window.document?.url.standardizedFileURL == renamed.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: renamed.path(percentEncoded: false)))
    }

    @Test func movesOpenPageIntoSubfolder() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["page.md": "Body", "archive/.keep.md": ""])
        let window = fixture.window
        let workspace = try #require(window.workspace)
        defer { window.close() }

        let page = fixture.root.appending(path: "page.md")
        let archive = fixture.root.appending(path: "archive", directoryHint: .isDirectory)
        #expect(window.select(page))

        #expect(window.actions.move([page], into: archive, workspace: workspace))
        let expected = archive.appending(path: "page.md")
        #expect(window.selectedFile?.standardizedFileURL == expected.standardizedFileURL)
        #expect(window.document?.url.standardizedFileURL == expected.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: expected.path(percentEncoded: false)))
    }

    @Test func banishesOpenPageAndUnbindsFolder() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["doomed.md": "Save me first"])
        let window = fixture.window
        let workspace = try #require(window.workspace)
        defer { window.close() }

        let doomed = fixture.root.appending(path: "doomed.md")
        #expect(window.select(doomed))
        window.document?.text = "Edited before trash"

        window.actions.banish(doomed, workspace: workspace)
        #expect(window.actions.destructivePlan?.action == .trash)
        // First confirm saves dirty edits (changing the file's inode), triggering review before trashing.
        window.actions.confirmDestructiveOperation(workspace: workspace)
        #expect(window.actions.destructiveNotice != nil)
        #expect(window.document?.isDirty == false)

        // Second confirm on the now-clean file trashes it and clears selection.
        window.actions.confirmDestructiveOperation(workspace: workspace)
        #expect(window.actions.destructivePlan == nil)
        #expect(window.document == nil)
        #expect(window.selectedFile == nil)
        #expect(!FileManager.default.fileExists(atPath: doomed.path(percentEncoded: false)))

        let folder = try #require(workspace.folders.first)
        window.actions.unbind(folder, from: workspace)
        #expect(window.actions.destructivePlan?.action == .unbind)
        window.actions.confirmDestructiveOperation(workspace: workspace)
        #expect(window.actions.destructivePlan == nil)
        #expect(workspace.folders.isEmpty)
    }

    @Test func bindsFoldersAndQueuesAliases() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow()
        let window = fixture.window
        defer { window.close() }

        let extraOne = try scratch.folder("extra-one")
        let extraTwo = try scratch.folder("extra-two")
        window.bindFolders([extraOne, extraTwo])

        #expect(window.project?.roots.count == 3)
        #expect(window.actions.aliasing?.name == "extra-one")
        window.actions.newAlias = "Grimoire Notes"
        let workspace = try #require(window.workspace)
        window.actions.finishAlias(workspace: workspace)
        #expect(window.project?.roots.first { $0.name == "extra-one" }?.displayName == "Grimoire Notes")
    }
}
