import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite(.mainActorGate) struct WorkspaceSuspensionTests {
    @Test func changesMadeWhileSuspendedAppearAfterResumeInSidebarAndOpenPage() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["alpha.md": "v1"])
        defer { workspace.deactivate() }

        let alpha = scratch.url.appending(path: "notes/alpha.md")
        let document = try await OpenDocument.open(url: alpha, autosaveDelay: .seconds(60))
        defer { document.discard() }
        workspace.register(document)

        await workspace.suspend()
        #expect(workspace.isSuspended)

        try scratch.file("notes/beta.md", "new page")
        try await Task.detached {
            try FileCoordination.writeSync(Data("v2".utf8), to: alpha)
        }.value

        // Wait past FolderWatcher's 150ms latency to confirm watchers/presenters are detached.
        try await Task.sleep(for: .milliseconds(250))
        #expect(workspace.folders.first?.tree?.documents.map(\.name) == ["alpha.md"])
        #expect(document.text == "v1")

        await workspace.resume()
        #expect(!workspace.isSuspended)
        #expect(workspace.folders.first?.tree?.documents.map(\.name) == ["alpha.md", "beta.md"])
        #expect(document.text == "v2")
        #expect(!document.isDirty)

        // Watchers and presenters are live again after resume().
        try scratch.file("notes/gamma.md", "third")
        try await until {
            workspace.folders.first?.tree?.documents.map(\.name) == ["alpha.md", "beta.md", "gamma.md"]
        }

        try await Task.detached {
            try FileCoordination.writeSync(Data("v3".utf8), to: alpha)
        }.value
        try await until { document.text == "v3" }
    }

    @Test func suspendWaitsForSlowAndInFlightWritesBeforeRemovingPresentersAndReturning() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["alpha.md": "initial"])
        defer { workspace.deactivate() }

        let alpha = scratch.url.appending(path: "notes/alpha.md")
        let document = try await OpenDocument.open(url: alpha, autosaveDelay: .seconds(60))
        defer { document.discard() }
        workspace.register(document)

        let presenter = CoordinatedTestPresenter(url: alpha)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        document.text = "first"
        let inFlightSave = Task { await document.save() }
        try await until { presenter.writeHoldCount == 1 }

        // Additional edits typed while a write is in flight must also be saved before suspend() returns.
        document.text = "second"
        var suspendReturned = false
        let suspendTask = Task {
            await workspace.suspend()
            suspendReturned = true
        }

        try await Task.sleep(for: .milliseconds(50))
        #expect(!suspendReturned)
        #expect(!workspace.isSuspended)
        #expect(OpenDocument.activePresenter(forOrInside: alpha) != nil)

        presenter.holdWrites = false
        presenter.releaseNextWrite()

        await suspendTask.value
        #expect(await inFlightSave.value)
        #expect(suspendReturned)
        #expect(workspace.isSuspended)
        #expect(!document.isDirty)
        #expect(OpenDocument.activePresenter(forOrInside: alpha) == nil)
        #expect(try String(contentsOf: alpha, encoding: .utf8) == "second")

        // Presenter is detached while suspended, so another reader does not pull edits made while paused.
        document.text = "edited while suspended"
        let externalRead = try await Task.detached {
            try FileCoordination.readTextSync(from: alpha)
        }.value
        #expect(externalRead == "second")
    }

    @Test func suspendStartsAndWaitsForSlowCoordinatedWriteBeforeRemovingPresenters() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["alpha.md": "initial"])
        defer { workspace.deactivate() }

        let alpha = scratch.url.appending(path: "notes/alpha.md")
        let document = try await OpenDocument.open(url: alpha, autosaveDelay: .seconds(60))
        defer { document.discard() }
        workspace.register(document)

        let presenter = CoordinatedTestPresenter(url: alpha)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        document.text = "slow save"
        var suspendReturned = false
        let suspendTask = Task {
            await workspace.suspend()
            suspendReturned = true
        }
        try await until { presenter.writeHoldCount == 1 }
        #expect(!suspendReturned)
        #expect(!workspace.isSuspended)
        #expect(OpenDocument.activePresenter(forOrInside: alpha) != nil)

        presenter.holdWrites = false
        presenter.releaseNextWrite()
        await suspendTask.value
        #expect(suspendReturned)
        #expect(workspace.isSuspended)
        #expect(OpenDocument.activePresenter(forOrInside: alpha) == nil)
        #expect(try String(contentsOf: alpha, encoding: .utf8) == "slow save")
    }

    @Test func suspendAndResumeNeverRecreateFileDeletedElsewhere() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["alpha.md": "saved"])
        defer { workspace.deactivate() }

        let alpha = scratch.url.appending(path: "notes/alpha.md")
        let document = try await OpenDocument.open(url: alpha, autosaveDelay: .seconds(60))
        defer { document.discard() }
        workspace.register(document)

        document.text = "unsaved edits"
        try await Task.detached {
            var coordinationError: NSError?
            var removeError: (any Error)?
            NSFileCoordinator(filePresenter: nil).coordinate(
                writingItemAt: alpha, options: .forDeleting, error: &coordinationError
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
        await workspace.suspend()
        #expect(workspace.isSuspended)
        #expect(!FileManager.default.fileExists(atPath: alpha.path(percentEncoded: false)))

        await workspace.resume()
        #expect(!workspace.isSuspended)
        #expect(document.isDeletedElsewhere)
        #expect(!FileManager.default.fileExists(atPath: alpha.path(percentEncoded: false)))
    }

    @Test func resumeRacingWithActiveSuspendSettlesCleanlyWithWriteLandedAndWatchersActive() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["alpha.md": "initial"])
        defer { workspace.deactivate() }

        let alpha = scratch.url.appending(path: "notes/alpha.md")
        let document = try await OpenDocument.open(url: alpha, autosaveDelay: .seconds(60))
        defer { document.discard() }
        workspace.register(document)

        let presenter = CoordinatedTestPresenter(url: alpha)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        document.text = "in flight edit"
        let suspendTask = Task { await workspace.suspend() }
        try await until { presenter.writeHoldCount == 1 }

        // Resume arrives before suspend()'s coordinated write finishes.
        try scratch.file("notes/beta.md", "created during race")
        let resumeTask = Task { await workspace.resume() }

        presenter.holdWrites = false
        presenter.releaseNextWrite()

        await suspendTask.value
        await resumeTask.value

        #expect(!workspace.isSuspended)
        #expect(!document.isDirty)
        #expect(try String(contentsOf: alpha, encoding: .utf8) == "in flight edit")
        #expect(workspace.folders.first?.tree?.documents.map(\.name) == ["alpha.md", "beta.md"])

        try await Task.detached {
            try FileCoordination.writeSync(Data("after race".utf8), to: alpha)
        }.value
        try await until { document.text == "after race" }
    }

    @Test func deletionWhileSuspendedIsDetectedOnResume() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["alpha.md": "saved"])
        defer { workspace.deactivate() }

        let alpha = scratch.url.appending(path: "notes/alpha.md")
        let document = try await OpenDocument.open(url: alpha, autosaveDelay: .seconds(60))
        defer { document.discard() }
        workspace.register(document)

        await workspace.suspend()
        try FileManager.default.removeItem(at: alpha)
        try await Task.sleep(for: .milliseconds(250))
        #expect(!document.isDeletedElsewhere)

        await workspace.resume()
        #expect(document.isDeletedElsewhere)
        #expect(!FileManager.default.fileExists(atPath: alpha.path(percentEncoded: false)))
    }

    @Test func multipleSuspendAndResumeCyclesWorkCleanly() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["alpha.md": "v1"])
        defer { workspace.deactivate() }

        let alpha = scratch.url.appending(path: "notes/alpha.md")
        let document = try await OpenDocument.open(url: alpha, autosaveDelay: .seconds(60))
        defer { document.discard() }
        workspace.register(document)

        await workspace.suspend()
        try scratch.file("notes/beta.md", "b")
        await workspace.resume()
        #expect(workspace.folders.first?.tree?.documents.map(\.name) == ["alpha.md", "beta.md"])

        document.text = "v2"
        await workspace.suspend()
        #expect(try String(contentsOf: alpha, encoding: .utf8) == "v2")
        try scratch.file("notes/gamma.md", "g")
        await workspace.resume()
        #expect(workspace.folders.first?.tree?.documents.map(\.name) == ["alpha.md", "beta.md", "gamma.md"])
    }
}
