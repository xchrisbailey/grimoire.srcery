import Foundation
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import Testing

@MainActor @Suite struct WindowStateTests {
    @Test func selectsProjectOpensPagesSavesOnSwitchAndClose() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "# One\n", "two.md": "# Two\n"])
        let window = fixture.window

        var closed = false
        window.onClosed = { closed = true }

        let one = fixture.root.appending(path: "one.md")
        let two = fixture.root.appending(path: "two.md")

        #expect(await window.select(one))
        await window.waitForOpen()
        #expect(window.document?.text == "# One\n")
        window.document?.text = "# One\n\nEdited.\n"

        #expect(await window.select(two))
        await window.waitForOpen()
        #expect(try String(contentsOf: one, encoding: .utf8) == "# One\n\nEdited.\n")
        #expect(window.document?.text == "# Two\n")

        window.document?.text = "# Two\n\nClosing.\n"
        #expect(await window.prepareWindowClose())
        #expect(await window.close())
        #expect(closed)
        #expect(try String(contentsOf: two, encoding: .utf8) == "# Two\n\nClosing.\n")
    }

    @Test func reopensLastOpenedFileOnProjectSelection() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["page.md": "Hello\n"])
        defer { fixture.window.cleanup() }

        let page = fixture.root.appending(path: "page.md")
        #expect(await fixture.window.select(page))
        await fixture.window.waitForOpen()
        #expect(await fixture.window.close())

        let secondWindow = WindowState(
            library: fixture.library, preferences: Preferences(defaults: fixture.defaults),
            fileModesDefaults: fixture.defaults, versions: fixture.versions)
        defer { secondWindow.cleanup() }
        #expect(await secondWindow.selectProject(fixture.project.id, openLastFile: true))
        try await until { secondWindow.workspace?.folders.first?.status == .available }
        await secondWindow.waitForOpen()
        #expect(secondWindow.selectedFile?.standardizedFileURL == page.standardizedFileURL)
        #expect(secondWindow.document?.text == "Hello\n")

        let thirdWindow = WindowState(
            library: fixture.library, preferences: Preferences(defaults: fixture.defaults),
            fileModesDefaults: fixture.defaults, versions: fixture.versions)
        defer { thirdWindow.cleanup() }
        #expect(await thirdWindow.selectProject(fixture.project.id, openLastFile: false))
        #expect(thirdWindow.selectedFile == nil)
        #expect(thirdWindow.document == nil)
    }

    @Test func remembersEditorModePerFile() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["alpha.md": "Alpha", "beta.md": "Beta"])
        let window = fixture.window
        defer { window.cleanup() }

        let alpha = fixture.root.appending(path: "alpha.md")
        let beta = fixture.root.appending(path: "beta.md")

        #expect(await window.select(alpha))
        await window.waitForOpen()
        #expect(window.editorMode == .preview)
        window.toggleEditorMode()
        #expect(window.editorMode == .raw)

        #expect(await window.select(beta))
        await window.waitForOpen()
        #expect(window.editorMode == .preview)

        #expect(await window.select(alpha))
        await window.waitForOpen()
        #expect(window.editorMode == .raw)
        window.toggleEditorMode()
        #expect(window.editorMode == .preview)
        window.toggleEditorMode()
        #expect(window.editorMode == .raw)

        // Fresh window inherits remembered mode from FileModes.
        let reopened = WindowState(
            library: fixture.library, preferences: Preferences(defaults: fixture.defaults),
            fileModesDefaults: fixture.defaults, versions: fixture.versions)
        defer { reopened.cleanup() }
        #expect(await reopened.selectProject(fixture.project.id, openLastFile: false))
        try await until { reopened.workspace?.folders.first?.status == .available }
        #expect(await reopened.select(alpha))
        await reopened.waitForOpen()
        #expect(reopened.editorMode == .raw)
        #expect(await reopened.select(beta, initialEditorMode: .raw))
        await reopened.waitForOpen()
        #expect(reopened.editorMode == .raw)
    }

    @Test func refusesSwitchAndCloseOnConflictUnlessUserDiscards() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "original", "two.md": "second"])
        let window = fixture.window
        let one = fixture.root.appending(path: "one.md")
        let two = fixture.root.appending(path: "two.md")

        #expect(await window.select(one))
        await window.waitForOpen()
        window.document?.text = "local edits"
        try Data("disk edits".utf8).write(to: one)
        await window.document?.checkDisk()
        #expect(window.document?.conflict == "disk edits")

        var discardAnswer = false
        var promptCount = 0
        var broughtToFront = 0
        var blockedCount = 0
        var closedCount = 0
        window.confirmDiscard = { refusal, name in
            promptCount += 1
            #expect(name == "one.md")
            if case .conflict = refusal {} else { Issue.record("Expected conflict refusal") }
            return discardAnswer
        }
        window.onBringToFront = { broughtToFront += 1 }
        window.onCloseBlocked = { blockedCount += 1 }
        window.onClosed = { closedCount += 1 }

        // Keep Editing refuses switch and close.
        #expect(await !window.select(two))
        #expect(window.refusedSelections == 1)
        #expect(window.document?.text == "local edits")
        #expect(promptCount == 1)
        #expect(broughtToFront >= 1)

        #expect(await !window.prepareWindowClose())
        #expect(await !window.close())
        #expect(blockedCount == 1)
        #expect(closedCount == 0)
        #expect(window.workspace?.isActive == true)

        // Discarding keeps a version, preserves disk text, and allows close.
        discardAnswer = true
        #expect(await window.prepareWindowClose())
        #expect(window.document == nil)
        #expect(window.selectedFile == nil)
        #expect(try String(contentsOf: one, encoding: .utf8) == "disk edits")
        #expect(fixture.versions.versions(of: one).count == 1)

        #expect(await window.close())
        #expect(closedCount == 1)
        #expect(window.workspace?.isActive == false)
    }

    @Test func confirmsLossWhenVersionCannotBeKept() async throws {
        let scratch = try Scratch()
        let unwritableVersionsRoot = try scratch.file("not-a-directory", "blocker")
        let projectFixture = try scratch.makeProject(files: ["note.md": "initial"])
        let defaults = TestDefaults()
        let window = WindowState(
            library: projectFixture.library, preferences: Preferences(defaults: defaults), fileModesDefaults: defaults,
            versions: VersionStore(folder: unwritableVersionsRoot))
        #expect(await window.selectProject(projectFixture.project.id))
        try await until { window.workspace?.folders.first?.status == .available }

        let note = projectFixture.root.appending(path: "note.md")
        #expect(await window.select(note))
        await window.waitForOpen()
        window.document?.text = "unsaved"
        try Data("elsewhere".utf8).write(to: note)
        await window.document?.checkDisk()

        var lossPrompted = 0
        var allowLoss = false
        window.confirmDiscard = { _, _ in true }
        window.confirmDiscardLoss = { name in
            lossPrompted += 1
            #expect(name == "note.md")
            return allowLoss
        }

        #expect(await !window.prepareWindowClose())
        #expect(lossPrompted == 1)
        #expect(window.document?.text == "unsaved")

        allowLoss = true
        #expect(await window.prepareWindowClose())
        #expect(lossPrompted == 2)
        #expect(window.document == nil)
        #expect(try String(contentsOf: note, encoding: .utf8) == "elsewhere")
        #expect(await window.close())
    }

    @Test func computesNewFileAndImageFoldersAndRestoration() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["sub/page.md": "Hi"])
        let window = fixture.window
        defer { window.cleanup() }

        let page = fixture.root.appending(path: "sub/page.md")
        #expect(await window.select(page))
        await window.waitForOpen()

        window.preferences.newFileLocation = .besideSelection
        #expect(
            window.folderForNewFiles?.standardizedFileURL == fixture.root.appending(path: "sub").standardizedFileURL)

        let workspaceRoot = try #require(window.workspace?.folders.first?.url)
        window.preferences.newFileLocation = .firstFolder
        #expect(window.folderForNewFiles?.standardizedFileURL == workspaceRoot.standardizedFileURL)

        window.preferences.newFileLocation = .subfolder
        window.preferences.newFileFolder = "Inbox/Daily"
        #expect(
            window.folderForNewFiles?.standardizedFileURL.path(percentEncoded: false)
                == workspaceRoot.appending(path: "Inbox/Daily", directoryHint: .isDirectory).standardizedFileURL.path(
                    percentEncoded: false))

        window.preferences.imageLocation = .besideFile
        #expect(window.imageFolder(for: page) == nil)
        window.preferences.imageLocation = .projectFolder
        #expect(
            window.imageFolder(for: page)?.standardizedFileURL.path(percentEncoded: false)
                == workspaceRoot.appending(path: "assets", directoryHint: .isDirectory).standardizedFileURL.path(
                    percentEncoded: false))

        let stored = window.restorationFile
        #expect(!stored.isEmpty)
        #expect(window.restorationURL(for: stored)?.standardizedFileURL == page.standardizedFileURL)
    }

    @Test func focusModeTogglesColumnVisibilityAndRestoresPriorVisibility() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow()
        let window = fixture.window
        defer { window.cleanup() }

        window.columnVisibility = .doubleColumn
        window.setFocusMode(true)
        #expect(window.focusMode)
        #expect(window.columnVisibility == .detailOnly)

        window.setFocusMode(false)
        #expect(!window.focusMode)
        #expect(window.columnVisibility == .doubleColumn)
    }

    @Test func requestBindFoldersTogglesImporterOrDelegatesToPlatformHook() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow()
        let window = fixture.window
        defer { window.cleanup() }

        #expect(!window.isAddingFolders)
        window.requestBindFolders()
        #expect(window.isAddingFolders)

        window.isAddingFolders = false
        var platformRequests = 0
        window.onBindFolders = { platformRequests += 1 }
        window.requestBindFolders()
        #expect(!window.isAddingFolders)
        #expect(platformRequests == 1)

        #expect(await window.selectProject(nil))
        window.requestBindFolders()
        #expect(!window.isAddingFolders)
        #expect(platformRequests == 1)
    }

    @Test func deletesProjectSelectsFallbackAndDelegatesWhenHooked() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "Body"])
        let window = fixture.window
        defer { window.cleanup() }

        let second = try fixture.library.createProject(named: "Second")
        let deleted = try await window.deleteProject(fixture.project.id)
        #expect(deleted)
        #expect(fixture.library.project(fixture.project.id) == nil)
        #expect(window.projectID == second.id)

        var hookedID: Project.ID?
        window.onDeleteProject = { id in
            hookedID = id
            return true
        }
        #expect(try await window.deleteProject(second.id))
        #expect(hookedID == second.id)
    }
}
