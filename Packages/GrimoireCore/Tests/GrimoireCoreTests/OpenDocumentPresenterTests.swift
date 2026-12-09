import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite(.mainActorGate) struct OpenDocumentPresenterTests {
    @Test func coordinatedReadFromAnotherAppSavesPendingEditsFirst() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "on disk")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }

        document.text = "pending edit"
        #expect(document.isDirty)

        let readText = try await Task.detached {
            try FileCoordination.readTextSync(from: file)
        }.value

        #expect(readText == "pending edit")
        #expect(!document.isDirty)
        #expect(document.savedText == "pending edit")
    }

    @Test func coordinatedReadDoesNotWriteWhenCleanConflictOrDeleted() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let beforeDate = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[
            .modificationDate]
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }

        let cleanRead = try await Task.detached { try FileCoordination.readTextSync(from: file) }.value
        #expect(cleanRead == "initial")
        let afterDate = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[
            .modificationDate]
        #expect(beforeDate as? Date == afterDate as? Date)

        // Conflict state must not flush local text over disk on external read.
        document.text = "local conflict"
        try Data("external disk".utf8).write(to: file)
        await document.checkDisk()
        #expect(document.conflict == "external disk")

        let conflictRead = try await Task.detached { try FileCoordination.readTextSync(from: file) }.value
        #expect(conflictRead == "external disk")
        #expect(document.text == "local conflict")
        #expect(document.conflict == "external disk")
    }

    @Test func pauseAndResumePresenterControlsCoordinatedReadSaving() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }

        document.pausePresenter()
        document.text = "edited while paused"
        let pausedRead = try await Task.detached { try FileCoordination.readTextSync(from: file) }.value
        #expect(pausedRead == "initial")
        #expect(document.isDirty)

        document.resumePresenter()
        let resumedRead = try await Task.detached { try FileCoordination.readTextSync(from: file) }.value
        #expect(resumedRead == "edited while paused")
        #expect(!document.isDirty)
    }

    @Test func externalCoordinatedWriteNotifiesPresenterToReloadOrFlagConflict() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "v1")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }

        try await Task.detached {
            try FileCoordination.writeSync(Data("v2".utf8), to: file)
        }.value
        try await until { document.text == "v2" }
        #expect(!document.isDirty)

        document.text = "mine"
        try await Task.detached {
            try FileCoordination.writeSync(Data("theirs".utf8), to: file)
        }.value
        try await until { document.conflict == "theirs" }
        #expect(document.text == "mine")
    }

    @Test func externalRenameAndMoveUpdateOpenDocumentURLAndVersions() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("draft.md", "v1")
        let archive = try scratch.folder("archive")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions"))
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }
        document.versions = versions
        versions.keep("v1", of: file, reason: .edit)

        var moves: [(URL, URL)] = []
        document.didMove = { from, to in moves.append((from, to)) }

        let renamed = try await Task.detached {
            try FileOperations.rename(file, to: "renamed")
        }.value
        try await until {
            document.url.resolvingSymlinksInPath().standardizedFileURL
                == renamed.resolvingSymlinksInPath().standardizedFileURL
        }
        #expect(moves.count == 1)
        #expect(versions.versions(of: document.url).count == 1)

        let moved = try await Task.detached {
            try FileOperations.move(renamed, into: archive)
        }.value
        try await until {
            document.url.resolvingSymlinksInPath().standardizedFileURL
                == moved.resolvingSymlinksInPath().standardizedFileURL
        }
        #expect(moves.count == 2)
        #expect(versions.versions(of: document.url).count == 1)
    }

    @Test func grimoireMovePassesPresenterSoOpenDocumentFollowsOnce() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("draft.md", "v1")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions"))
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }
        document.versions = versions
        versions.keep("v1", of: file, reason: .edit)

        var moveEvents = 0
        document.didMove = { _, _ in moveEvents += 1 }

        let renamed = try FileOperations.rename(file, to: "renamed", filePresenter: document.filePresenter)
        try await Task.sleep(for: .milliseconds(50))
        // Passing the presenter suppresses duplicate presenter notifications for Grimoire's own move.
        #expect(moveEvents == 0)

        document.moved(to: renamed)
        #expect(moveEvents == 1)
        #expect(document.url == renamed)
        // Calling moved(to:) again with the same URL is a no-op.
        document.moved(to: renamed)
        #expect(moveEvents == 1)
        #expect(versions.versions(of: renamed).count == 1)
    }

    @Test func externalDeletionKeepsVersionPausesAutosaveBlocksSavesAndOnlyRestoreRecreatesFile() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "saved")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions"))
        let document = try await OpenDocument.open(url: file, autosaveDelay: .milliseconds(25))
        defer { document.discard() }
        document.versions = versions

        document.text = "unsaved local work"

        let testPresenter = CoordinatedTestPresenter(url: file)
        NSFileCoordinator.addFilePresenter(testPresenter)
        defer { NSFileCoordinator.removeFilePresenter(testPresenter) }

        try await Task.detached {
            var coordinationError: NSError?
            var removeError: (any Error)?
            NSFileCoordinator(filePresenter: nil).coordinate(
                writingItemAt: file, options: .forDeleting, error: &coordinationError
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
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))

        let kept = versions.versions(of: file)
        #expect(
            kept.contains {
                $0.reason == .externalChange && versions.text(of: $0, for: file) == "unsaved local work"
            })

        // Typing more in the deleted state must not trigger autosave to recreate the file.
        document.text = "typed after deletion"
        try await Task.sleep(for: .milliseconds(80))
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))

        // No save path may recreate the file while deleted elsewhere.
        #expect(await !document.save())
        #expect(!document.saveSync())
        #expect(await !document.keepMine())
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))

        // Only explicit restore writes the file back and clears the deleted state.
        try await until { !testPresenter.isWriteRelinquished }
        let writesBeforeRestore = testPresenter.writeCount
        #expect(await document.restoreDeletedFile())
        #expect(!document.isDeletedElsewhere)
        #expect(!document.isDirty)
        #expect(testPresenter.writeCount == writesBeforeRestore + 1)
        #expect(try String(contentsOf: file, encoding: .utf8) == "typed after deletion")
    }

    @Test func closeInDeletedStateDiscardsWithoutRecreatingFile() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "saved")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions"))
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        document.versions = versions
        document.text = "unsaved edits"

        try FileManager.default.removeItem(at: file)
        await document.checkDisk()

        #expect(document.isDeletedElsewhere)
        #expect(versions.versions(of: file).contains { $0.reason == .externalChange })
        #expect(await document.close())
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
    }

    @Test func evictionNeverMarksOpenDocumentDeletedOrTriggersRedownload() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "saved")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions"))
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }
        document.versions = versions
        document.text = "local buffer"

        document.isURLDownloaded = { _ in false }
        document.evictionGracePeriod = .milliseconds(50)

        let testPresenter = CoordinatedTestPresenter(url: file)
        NSFileCoordinator.addFilePresenter(testPresenter)
        defer { NSFileCoordinator.removeFilePresenter(testPresenter) }

        // Even if the file provider calls accommodatePresentedItemDeletion during Remove Download,
        // an undownloaded/evicted item is never treated as deleted.
        try await Task.detached {
            var coordinationError: NSError?
            NSFileCoordinator(filePresenter: nil).coordinate(
                writingItemAt: file, options: .forDeleting, error: &coordinationError
            ) { _ in }
            if let coordinationError { throw coordinationError }
        }.value

        try await Task.sleep(for: .milliseconds(80))
        #expect(!document.isDeletedElsewhere)
        #expect(document.text == "local buffer")
        #expect(versions.versions(of: file).isEmpty)

        // Rechecking disk while evicted must not trigger a coordinated read (re-download) or mark deleted.
        let readsBefore = testPresenter.readCount
        await document.checkDisk()
        #expect(testPresenter.readCount == readsBefore)
        #expect(!document.isDeletedElsewhere)
        #expect(document.text == "local buffer")
        #expect(versions.versions(of: file).isEmpty)
    }

    @Test func transientDisappearanceDuringEvictionNeverMarksOpenDocumentDeleted() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "saved")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions"))
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }
        document.versions = versions
        document.text = "edited locally"

        let lock = NSLock()
        nonisolated(unsafe) var downloaded = true
        document.isURLDownloaded = { _ in lock.withLock { downloaded } }
        document.evictionGracePeriod = .seconds(2)

        // Simulate Remove Download briefly dropping the file from disk before it reappears as undownloaded.
        try await Task.detached {
            var coordinationError: NSError?
            NSFileCoordinator(filePresenter: nil).coordinate(
                writingItemAt: file, options: .forDeleting, error: &coordinationError
            ) { actualURL in
                try? FileManager.default.removeItem(at: actualURL)
            }
            if let coordinationError { throw coordinationError }
        }.value

        try await until { document.isConfirmingDeletion }
        #expect(!document.isDeletedElsewhere)

        lock.withLock { downloaded = false }
        try Data().write(to: file)

        try await until { !document.isConfirmingDeletion }
        #expect(!document.isDeletedElsewhere)
        #expect(document.text == "edited locally")
        #expect(versions.versions(of: file).isEmpty)
    }
}
