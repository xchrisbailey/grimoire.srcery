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
        defer { window.cleanup() }

        window.newFile()
        await window.waitForOpen()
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
        defer { window.cleanup() }

        let page = fixture.root.appending(path: "page.md")
        let archive = fixture.root.appending(path: "archive", directoryHint: .isDirectory)
        #expect(await window.select(page))
        await window.waitForOpen()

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
        defer { window.cleanup() }

        let doomed = fixture.root.appending(path: "doomed.md")
        #expect(await window.select(doomed))
        await window.waitForOpen()
        window.document?.text = "Edited before trash"

        window.actions.banish(doomed, workspace: workspace)
        #expect(window.actions.destructivePlan?.action == .trash)
        // First confirm saves dirty edits (changing the file's inode), triggering review before trashing.
        await window.actions.confirmDestructiveOperation(workspace: workspace)
        #expect(window.actions.destructiveNotice != nil)
        #expect(window.document?.isDirty == false)

        // Second confirm on the now-clean file trashes it and clears selection.
        await window.actions.confirmDestructiveOperation(workspace: workspace)
        #expect(window.actions.destructivePlan == nil)
        #expect(window.document == nil)
        #expect(window.selectedFile == nil)
        #expect(!FileManager.default.fileExists(atPath: doomed.path(percentEncoded: false)))

        let folder = try #require(workspace.folders.first)
        window.actions.unbind(folder, from: workspace)
        #expect(window.actions.destructivePlan?.action == .unbind)
        await window.actions.confirmDestructiveOperation(workspace: workspace)
        #expect(window.actions.destructivePlan == nil)
        #expect(workspace.folders.isEmpty)
    }

    @Test func editingTheCreationStemMarksTheNameAsTyped() async throws {
        let window = WindowState(
            library: ProjectLibrary(
                store: ProjectStore(fileURL: URL.temporaryDirectory.appending(path: "stem-\(UUID()).json"))),
            preferences: Preferences(defaults: TestDefaults()))
        let actions = window.actions
        actions.creationStem = "Suggested"
        actions.creationNameEdited = false

        #expect(actions.editedCreationStem == "Suggested")

        actions.editedCreationStem = "Typed"
        #expect(actions.creationStem == "Typed")
        #expect(actions.creationNameEdited)

        // A programmatic update still reaches the field without claiming the user typed it.
        actions.creationNameEdited = false
        actions.creationStem = "Reviewed"
        #expect(actions.editedCreationStem == "Reviewed")
        #expect(!actions.creationNameEdited)
    }

    @Test func finishingARenameUsesTheUnwrappedItem() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["page.md": "Body"])
        let window = fixture.window
        let workspace = try #require(window.workspace)
        defer { window.cleanup() }

        let page = fixture.root.appending(path: "page.md")
        window.actions.startRename(page)
        window.actions.newName = "Chapter"
        // SwiftUI clears the item binding as the alert dismisses.
        window.actions.renaming = nil

        window.actions.finishRename(page, workspace: workspace)
        let renamed = fixture.root.appending(path: "Chapter.md")
        #expect(FileManager.default.fileExists(atPath: renamed.path(percentEncoded: false)))
    }

    @Test func bindsFoldersAndQueuesAliases() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow()
        let window = fixture.window
        defer { window.cleanup() }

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

    @Test func regrantsFolderDirectlyOrPausesForTemplateConfirmation() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["template.md": "# Template\n"])
        let window = fixture.window
        let workspace = try #require(window.workspace)
        defer { window.cleanup() }

        let rootFolder = try #require(workspace.folders.first)
        let plainReplacement = try scratch.folder("notes-moved")

        window.actions.startRegrant(rootFolder.id)
        #expect(window.actions.regrantingFolder == rootFolder.id)

        window.actions.finishRegrantPick(for: rootFolder.id, url: plainReplacement, workspace: workspace)
        #expect(window.actions.regrantingFolder == nil)
        #expect(window.actions.pendingRootAccessPlan == nil)
        #expect(window.project?.root(rootFolder.id)?.name == "notes-moved")

        // When a template assignment exists on the root, regranting to a different folder pauses for confirmation.
        try Data("# Template\n".utf8).write(to: plainReplacement.appending(path: "template.md"))
        try workspace.assignTemplate(plainReplacement.appending(path: "template.md"), to: plainReplacement)
        let secondReplacement = try scratch.folder("notes-second")
        try Data("# Template\n".utf8).write(to: secondReplacement.appending(path: "template.md"))

        window.actions.finishRegrantPick(for: rootFolder.id, url: secondReplacement, workspace: workspace)
        #expect(window.actions.pendingRootAccessPlan?.requiresConfirmation == true)
        #expect(window.project?.root(rootFolder.id)?.name == "notes-moved")

        window.actions.cancelPendingRootAccess()
        #expect(window.actions.pendingRootAccessPlan == nil)
        #expect(window.project?.root(rootFolder.id)?.name == "notes-moved")

        window.actions.finishRegrantPick(for: rootFolder.id, url: secondReplacement, workspace: workspace)
        #expect(window.actions.pendingRootAccessPlan != nil)
        window.actions.confirmPendingRootAccess(workspace: workspace)
        #expect(window.actions.pendingRootAccessPlan == nil)
        #expect(window.project?.root(rootFolder.id)?.name == "notes-second")
    }

    @Test func regrantPickSurvivesSwiftUIDismissalBeforeCompletionAndClearsOnCancel() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow()
        let window = fixture.window
        let workspace = try #require(window.workspace)
        defer { window.cleanup() }

        let rootFolder = try #require(workspace.folders.first)
        let replacement = try scratch.folder("notes-regranted")

        window.actions.startRegrant(rootFolder.id)
        #expect(window.actions.isRegrantingFolder)
        #expect(window.actions.regrantingFolder == rootFolder.id)

        // SwiftUI fileImporter sets isPresented = false before calling onCompletion.
        window.actions.isRegrantingFolder = false
        window.actions.completeRegrantPick(.success([replacement]), workspace: workspace)

        #expect(window.actions.regrantingFolder == nil)
        #expect(window.project?.root(rootFolder.id)?.name == "notes-regranted")

        window.actions.startRegrant(rootFolder.id)
        window.actions.isRegrantingFolder = false
        window.actions.cancelRegrant()
        #expect(window.actions.regrantingFolder == nil)
        #expect(window.project?.root(rootFolder.id)?.name == "notes-regranted")
    }
}
