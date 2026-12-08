import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite(.mainActorGate) struct OpenDocumentCoordinatedCloseTests {
    @Test func closeSavesEditsTypedWhileWriteIsInFlight() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }

        let presenter = CoordinatedTestPresenter(url: file)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        document.text = "first"
        let closeTask = Task { await document.close() }
        try await until { presenter.writeHoldCount == 1 }

        // Type while close()'s coordinated write is in flight.
        document.text = "second"
        presenter.holdWrites = false
        presenter.releaseNextWrite()

        #expect(await closeTask.value)
        #expect(try String(contentsOf: file, encoding: .utf8) == "second")
    }

    @Test func saveSyncWritesLatestEditsThroughCoordinatorEvenDuringAsyncSave() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }

        let presenter = CoordinatedTestPresenter(url: file)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        document.text = "first"
        let asyncSave = Task { await document.save() }
        try await until { presenter.writeHoldCount == 1 }

        document.text = "second"
        // Release the held presenter write asynchronously right after saveSync starts waiting on the coordinator.
        DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(20)) {
            presenter.holdWrites = false
            presenter.releaseNextWrite()
        }

        #expect(document.saveSync())
        _ = await asyncSave.value
        #expect(!document.isDirty)
        #expect(presenter.writeCount >= 1)
        #expect(try String(contentsOf: file, encoding: .utf8) == "second")
    }
}
