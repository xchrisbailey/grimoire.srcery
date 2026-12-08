import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite(.mainActorGate) struct OpenDocumentTests {
    @Test func autosavesAfterAPause() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "# Page\n")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .milliseconds(50))
        defer { document.discard() }
        #expect(!document.isDirty)

        document.text = "# Page\n\nInk.\n"
        #expect(document.isDirty)
        #expect(try String(contentsOf: file, encoding: .utf8) == "# Page\n")
        try await until { !document.isDirty }
        #expect(try String(contentsOf: file, encoding: .utf8) == "# Page\n\nInk.\n")
        #expect(await document.close())
    }

    @Test func tellsTheOwnerAfterEachWrite() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "a")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }
        var saved: [URL] = []
        document.didSave = { saved.append($0) }

        await document.save()
        #expect(saved.isEmpty)  // nothing changed, nothing written

        document.text = "b"
        await document.save()
        #expect(saved == [file])

        // Keeping mine writes over a change made on disk.
        document.text = "c"
        try Data("elsewhere".utf8).write(to: file)
        await document.checkDisk()
        #expect(document.conflict != nil)
        await document.keepMine()
        #expect(saved == [file, file])
        #expect(await document.close())
    }

    @Test func saveWritesAtOnceAndOpeningNeverWrites() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "a")
        let before = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[
            .modificationDate]
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }
        await document.save()
        let after = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[
            .modificationDate]
        #expect(before as? Date == after as? Date)

        document.text = "b"
        await document.save()
        #expect(try String(contentsOf: file, encoding: .utf8) == "b")
        #expect(await document.close())
    }

    @Test func reloadsOutsideEditsWhenClean() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "mine")
        let document = try await OpenDocument.open(url: file)
        defer { document.discard() }
        try await Task.sleep(for: .milliseconds(300))
        try scratch.file("page.md", "theirs")
        try await until { document.text == "theirs" }
        #expect(!document.isDirty)
        #expect(document.conflict == nil)
        #expect(await document.close())
    }

    @Test func flagsAConflictWhenBothSidesChanged() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "original")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }
        document.text = "mine"
        try scratch.file("page.md", "theirs")
        await document.checkDisk()
        #expect(document.conflict == "theirs")

        await document.save()
        #expect(try String(contentsOf: file, encoding: .utf8) == "theirs")

        await document.keepMine()
        #expect(document.conflict == nil)
        #expect(try String(contentsOf: file, encoding: .utf8) == "mine")
        #expect(await document.close())
    }

    @Test func loadTheirsTakesTheDiskText() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "original")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }
        document.text = "mine"
        try scratch.file("page.md", "theirs")
        await document.checkDisk()
        document.loadTheirs()
        #expect(document.text == "theirs")
        #expect(!document.isDirty)
        #expect(await document.close())
    }

    @Test func closeSavesPendingEdits() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "a")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        document.text = "b"
        #expect(await document.close())
        #expect(try String(contentsOf: file, encoding: .utf8) == "b")
    }

    @Test func failedUnmanagedCloseKeepsWatchingAndCanRetry() async throws {
        let scratch = try Scratch()
        let folder = try scratch.folder("notes")
        let file = try scratch.file("notes/page.md", "original")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(3600))
        defer { document.discard() }
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        document.text = "mine"
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        #expect(await !document.close())
        #expect(document.isDirty)
        #expect(document.saveError != nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try Data("theirs".utf8).write(to: file, options: .atomic)
        try await until { document.conflict == "theirs" }
        #expect(await !document.close())
        #expect(await document.keepMine())
        #expect(await document.close())
        #expect(try String(contentsOf: file, encoding: .utf8) == "mine")
    }

    @Test func opensAndSavesThroughFileCoordinatorOffMainActor() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "coordinated")
        let presenter = CoordinatedTestPresenter(url: file)
        presenter.holdReads = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let openTask = Task { try await OpenDocument.open(url: file, autosaveDelay: .seconds(60)) }
        try await until { presenter.readHoldCount == 1 }
        // Main actor stays unblocked while NSFileCoordinator waits for the presenter.
        presenter.holdReads = false
        presenter.releaseNextRead()

        let document = try await openTask.value
        defer { document.discard() }
        #expect(document.text == "coordinated")
        #expect(presenter.readCount == 1)

        presenter.holdWrites = true
        document.text = "saved async"
        let saveTask = Task { await document.save() }
        try await until { presenter.writeHoldCount == 1 }
        presenter.releaseNextWrite()
        #expect(await saveTask.value)
        #expect(presenter.writeCount == 1)
        #expect(try String(contentsOf: file, encoding: .utf8) == "saved async")

        presenter.holdWrites = false
        try await until { !presenter.isWriteRelinquished }
        document.text = "saved sync"
        #expect(document.saveSync())
        #expect(presenter.writeCount == 2)
        #expect(try String(contentsOf: file, encoding: .utf8) == "saved sync")
    }

    @Test func asyncSaveRecordsOnlyTextItWroteAndKeepsNewerEditsDirty() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .milliseconds(40))
        defer { document.discard() }

        let presenter = CoordinatedTestPresenter(url: file)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        document.text = "first"
        let firstSave = Task { await document.save() }
        try await until { presenter.writeHoldCount == 1 }

        // Type while the coordinated write of "first" is waiting off the main actor.
        document.text = "second"
        presenter.holdWrites = false
        presenter.releaseNextWrite()

        #expect(await firstSave.value)
        #expect(document.savedText == "first")
        #expect(document.text == "second")
        #expect(document.isDirty)
        #expect(try String(contentsOf: file, encoding: .utf8) == "first")

        // Autosave triggers the next coordinated write for "second".
        try await until { !document.isDirty }
        #expect(document.savedText == "second")
        #expect(try String(contentsOf: file, encoding: .utf8) == "second")
    }

    @Test func concurrentSavesSerializeSoOlderWriteNeverOverwritesNewer() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }

        let presenter = CoordinatedTestPresenter(url: file)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        document.text = "first"
        let firstSave = Task { await document.save() }
        try await until { presenter.writeHoldCount == 1 }

        document.text = "second"
        let secondSave = Task { await document.save() }
        // Second save waits behind the first rather than racing on NSFileCoordinator.
        try await Task.sleep(for: .milliseconds(30))
        #expect(presenter.writeHoldCount == 1)

        presenter.holdWrites = false
        presenter.releaseNextWrite()
        #expect(await firstSave.value)
        #expect(await secondSave.value)

        #expect(!document.isDirty)
        #expect(document.savedText == "second")
        #expect(try String(contentsOf: file, encoding: .utf8) == "second")
    }

    @Test func checkDiskWhileWriteInFlightDoesNotFlagOwnWriteAsConflict() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let document = try await OpenDocument.open(url: file, autosaveDelay: .seconds(60))
        defer { document.discard() }

        let presenter = CoordinatedTestPresenter(url: file)
        presenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        document.text = "first"
        let saveTask = Task { await document.save() }
        try await until { presenter.writeHoldCount == 1 }

        document.text = "second"
        let checkTask = Task { await document.checkDisk() }
        presenter.releaseNextWrite()

        #expect(await saveTask.value)
        await checkTask.value
        #expect(document.conflict == nil)
        #expect(document.savedText == "first")
        #expect(document.text == "second")
        #expect(document.isDirty)
    }
}

/// An `NSFilePresenter` test seam that records coordinated reads/writes and can pause
/// coordination off the main actor until the test releases it.
final class CoordinatedTestPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue
    private let lock = NSLock()
    private var _holdReads = false
    private var _holdWrites = false
    private var _isWriteRelinquished = false
    private var _readCount = 0
    private var _writeCount = 0
    private var pendingReads: [() -> Void] = []
    private var pendingWrites: [() -> Void] = []

    var holdReads: Bool {
        get { lock.withLock { _holdReads } }
        set { lock.withLock { _holdReads = newValue } }
    }

    var holdWrites: Bool {
        get { lock.withLock { _holdWrites } }
        set { lock.withLock { _holdWrites = newValue } }
    }

    var readCount: Int { lock.withLock { _readCount } }
    var writeCount: Int { lock.withLock { _writeCount } }
    var readHoldCount: Int { lock.withLock { pendingReads.count } }
    var writeHoldCount: Int { lock.withLock { pendingWrites.count } }
    var isWriteRelinquished: Bool { lock.withLock { _isWriteRelinquished } }

    init(url: URL) {
        self.presentedItemURL = url
        self.presentedItemOperationQueue = OperationQueue()
        self.presentedItemOperationQueue.maxConcurrentOperationCount = 4
    }

    func relinquishPresentedItem(toReader reader: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        let shouldHold: Bool = lock.withLock {
            _readCount += 1
            if _holdReads {
                pendingReads.append { reader(nil) }
                return true
            }
            return false
        }
        if !shouldHold { reader(nil) }
    }

    func relinquishPresentedItem(toWriter writer: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        let reacquire: @Sendable () -> Void = { [weak self] in
            self?.lock.withLock { self?._isWriteRelinquished = false }
        }
        let shouldHold: Bool = lock.withLock {
            _writeCount += 1
            _isWriteRelinquished = true
            if _holdWrites {
                pendingWrites.append { writer(reacquire) }
                return true
            }
            return false
        }
        if !shouldHold { writer(reacquire) }
    }

    func releaseNextRead() {
        let release: (() -> Void)? = lock.withLock {
            pendingReads.isEmpty ? nil : pendingReads.removeFirst()
        }
        release?()
    }

    func releaseNextWrite() {
        let release: (() -> Void)? = lock.withLock {
            pendingWrites.isEmpty ? nil : pendingWrites.removeFirst()
        }
        release?()
    }
}

@MainActor
func until(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("Timed out waiting for condition")
            return
        }
        try await Task.sleep(for: .milliseconds(2))
    }
}
