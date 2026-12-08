import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor @Suite struct WindowStateCoordinatedSaveTests {
    @Test func pageSwitchSavesOutgoingEditsAndEditsTypedInFlightThroughCoordinator() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "# One\n", "two.md": "# Two\n"])
        let window = fixture.window
        defer { window.cleanup() }

        let one = fixture.root.appending(path: "one.md")
        let two = fixture.root.appending(path: "two.md")

        #expect(await window.select(one))
        await window.waitForOpen()
        window.document?.text = "first"

        let presenter = CoordinatedTestPresenter(url: one)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let switchTask = Task { await window.select(two) }
        try await until { presenter.writeHoldCount == 1 }

        // Typing while the outgoing save is in flight must also be saved before switching.
        window.document?.text = "second"
        presenter.holdWrites = false
        presenter.releaseNextWrite()

        #expect(await switchTask.value)
        await window.waitForOpen()
        #expect(presenter.writeCount >= 1)
        #expect(try String(contentsOf: one, encoding: .utf8) == "second")
        #expect(window.document?.url.standardizedFileURL == two.standardizedFileURL)
        #expect(window.document?.text == "# Two\n")
    }

    @Test func rapidPageSwitchWhileOutgoingSaveInFlightLandsOnLatestSelection() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: [
            "zero.md": "0",
            "one.md": "1",
            "two.md": "2",
        ])
        let window = fixture.window
        defer { window.cleanup() }

        let zero = fixture.root.appending(path: "zero.md")
        let one = fixture.root.appending(path: "one.md")
        let two = fixture.root.appending(path: "two.md")

        #expect(await window.select(zero))
        await window.waitForOpen()
        window.document?.text = "edited zero"

        let presenter = CoordinatedTestPresenter(url: zero)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let firstSwitch = Task { await window.select(one) }
        try await until { presenter.writeHoldCount == 1 }

        let secondSwitch = Task { await window.select(two) }
        presenter.holdWrites = false
        presenter.releaseNextWrite()

        #expect(await !firstSwitch.value)
        #expect(await secondSwitch.value)
        await window.waitForOpen()
        #expect(try String(contentsOf: zero, encoding: .utf8) == "edited zero")
        #expect(window.selectedFile?.standardizedFileURL == two.standardizedFileURL)
        #expect(window.document?.url.standardizedFileURL == two.standardizedFileURL)
        #expect(window.document?.text == "2")
    }

    @Test func projectSwitchSavesOutgoingEditsThroughCoordinator() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "initial"])
        let window = fixture.window
        defer { window.cleanup() }

        let secondFolder = try scratch.folder("second")
        try scratch.file("second/other.md", "other project")
        let secondProject = try fixture.library.createProject(named: "Second")
        try fixture.library.bindFolder(secondFolder, to: secondProject.id)

        let one = fixture.root.appending(path: "one.md")
        #expect(await window.select(one))
        await window.waitForOpen()
        window.document?.text = "saved before project switch"

        let presenter = CoordinatedTestPresenter(url: one)
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        #expect(await window.selectProject(secondProject.id, openLastFile: false))
        #expect(presenter.writeCount == 1)
        #expect(try String(contentsOf: one, encoding: .utf8) == "saved before project switch")
        #expect(window.projectID == secondProject.id)
    }

    @Test func windowCloseSavesThroughCoordinatorOffMainActorAndReportsCleanState() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "initial"])
        let window = fixture.window
        defer { window.cleanup() }

        var closedCount = 0
        window.onClosed = { closedCount += 1 }

        let one = fixture.root.appending(path: "one.md")
        #expect(await window.select(one))
        await window.waitForOpen()
        window.document?.text = "closing draft"

        #expect(!window.canCloseImmediately)
        #expect(!window.closeIfClean())

        let presenter = CoordinatedTestPresenter(url: one)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let prepareTask = Task { await window.prepareWindowClose() }
        try await until { presenter.writeHoldCount == 1 }

        window.document?.text = "final draft"
        presenter.holdWrites = false
        presenter.releaseNextWrite()

        #expect(await prepareTask.value)
        #expect(presenter.writeCount >= 1)
        #expect(window.canCloseImmediately)
        #expect(window.closeIfClean())
        #expect(closedCount == 1)
        #expect(window.workspace?.isActive == false)
        #expect(try String(contentsOf: one, encoding: .utf8) == "final draft")
    }

    @Test func windowCloseRefusesAndPromptsOnSaveFailureUnlessDiscarded() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "initial", "two.md": "two"])
        let window = fixture.window
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fixture.root.path)
            window.cleanup()
        }

        let one = fixture.root.appending(path: "one.md")
        let two = fixture.root.appending(path: "two.md")
        #expect(await window.select(one))
        await window.waitForOpen()
        window.document?.text = "unsaved local"

        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: fixture.root.path)

        var discardAnswer = false
        var promptRefusals = 0
        var blockedCount = 0
        window.confirmDiscard = { refusal, name in
            promptRefusals += 1
            #expect(name == "one.md")
            if case .saveFailed = refusal {} else { Issue.record("Expected saveFailed refusal") }
            return discardAnswer
        }
        window.onCloseBlocked = { blockedCount += 1 }

        #expect(await !window.select(two))
        #expect(window.refusedSelections == 1)
        #expect(promptRefusals == 1)
        #expect(window.document?.text == "unsaved local")

        #expect(await !window.prepareWindowClose())
        #expect(await !window.close())
        #expect(blockedCount == 1)

        discardAnswer = true
        #expect(await window.prepareWindowClose())
        #expect(window.document == nil)
        #expect(fixture.versions.versions(of: one).count == 1)
        #expect(await window.close())
    }

    @Test func terminationSaveWritesUnsavedEditsSynchronouslyThroughCoordinator() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["one.md": "initial"])
        let window = fixture.window
        defer { window.cleanup() }

        let one = fixture.root.appending(path: "one.md")
        #expect(await window.select(one))
        await window.waitForOpen()
        window.document?.text = "typed right before quit"

        let presenter = CoordinatedTestPresenter(url: one)
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        #expect(window.saveSync())
        #expect(presenter.writeCount == 1)
        #expect(window.document?.isDirty == false)
        #expect(try String(contentsOf: one, encoding: .utf8) == "typed right before quit")

        window.document?.text = "conflict on quit"
        try Data("elsewhere".utf8).write(to: one)
        await window.document?.checkDisk()

        var allowDiscard = false
        window.confirmDiscard = { _, _ in allowDiscard }
        #expect(!window.prepareTermination())
        #expect(window.document?.text == "conflict on quit")

        allowDiscard = true
        #expect(window.prepareTermination())
        #expect(window.document == nil)
        #expect(try String(contentsOf: one, encoding: .utf8) == "elsewhere")
    }
}
