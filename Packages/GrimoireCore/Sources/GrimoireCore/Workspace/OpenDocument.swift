import Foundation
import Observation

/// Why an open document can't be released with its edits intact.
public enum ReleaseRefusal {
    /// The file changed on disk while there were unsaved edits.
    case conflict
    /// Writing the file failed.
    case saveFailed(any Error)
}

public enum DiscardOutcome: Equatable {
    case discarded
    /// The edits couldn't be recorded as a kept version, so they were not discarded.
    case versionNotKept
}

/// The file a window is editing: its text, whether that text is saved, and what to do
/// when the file changes on disk.
///
/// Edits save themselves after a short pause (`autosaveDelay`), and `save()` writes
/// at once for ⌘S and for moments like the window losing focus. Nothing is written
/// when the text matches what's on disk, so opening a file never touches it.
@MainActor @Observable
public final class OpenDocument {
    public private(set) var url: URL
    /// The text in the editor.
    public var text: String {
        didSet {
            guard text != oldValue else { return }
            if !isClosed, !isDeletedElsewhere, !hasConflict { scheduleAutosave() }
        }
    }
    /// The text last read from or written to disk.
    public internal(set) var savedText: String
    /// Set when the file changed on disk while there were unsaved edits. Holds the disk text.
    public internal(set) var conflict: String?
    /// Unresolved conflict versions reported by the file provider (such as iCloud Drive).
    public internal(set) var conflictVersions: [FileConflictVersion] = []
    /// Whether any local-vs-disk or file-provider conflict is currently unresolved.
    public var hasConflict: Bool { conflict != nil || !conflictVersions.isEmpty }
    /// Set when the file disappeared outside Grimoire while open.
    public internal(set) var isDeletedElsewhere = false
    /// The last save failure, cleared by the next successful save.
    public internal(set) var saveError: Error?

    public var isDirty: Bool { text != savedText }
    public var isWriting: Bool { activeWrite != nil }
    public var autosaveDelay: Duration
    /// How long to wait before treating a missing file as deleted elsewhere, so transient
    /// disappearance during an iCloud download removal is not mistaken for deletion.
    @ObservationIgnored public var evictionGracePeriod: Duration = .milliseconds(150)
    /// Returns whether `url` is currently downloaded locally (false for evicted iCloud items).
    @ObservationIgnored public var isURLDownloaded: @Sendable (URL) -> Bool
    /// Where earlier versions are kept; nil keeps none.
    public var versions: VersionStore? {
        didSet {
            keepConflictVersions(conflictVersions)
        }
    }
    /// Called with the file's URL after each write, since a write replaces the file.
    public var didSave: ((URL) -> Void)?
    /// Called with old and new URLs when the document follows a move or rename.
    public var didMove: ((URL, URL) -> Void)?
    /// This page's `NSFilePresenter`, passed to `FileCoordination` moves so Grimoire moves follow once.
    public var filePresenter: any NSFilePresenter { presenter }

    var autosave: Task<Void, Never>?
    var activeWrite: Task<Bool, Never>?
    var activeWriteID: UInt64 = 0
    var writeGeneration: UInt64 = 0
    var isClosed = false
    var isConfirmingDeletion = false
    var watcher: FolderWatcher?
    var keptConflictVersionIDs: Set<String> = []
    let presenter: PagePresenter
    let conflictVersionStore: any ConflictVersionStore
    let authorizeWrite: ((URL) throws -> Void)?

    /// Opens and reads `url` through `NSFileCoordinator` off the main actor. Throws if it can't be read.
    public static func open(
        url: URL,
        autosaveDelay: Duration = .seconds(1),
        versions: VersionStore? = nil,
        conflictVersionStore: any ConflictVersionStore = FileVersionConflictStore(),
        isURLDownloaded: @escaping @Sendable (URL) -> Bool = { FileScanner.isDownloaded($0) },
        authorizeWrite: ((URL) throws -> Void)? = nil
    ) async throws -> OpenDocument {
        let text = try await FileCoordination.readText(from: url)
        let unresolvedConflicts = await conflictVersionStore.unresolvedVersions(of: url)
        return OpenDocument(
            url: url,
            text: text,
            autosaveDelay: autosaveDelay,
            versions: versions,
            conflictVersions: unresolvedConflicts,
            conflictVersionStore: conflictVersionStore,
            isURLDownloaded: isURLDownloaded,
            authorizeWrite: authorizeWrite
        )
    }

    private init(
        url: URL,
        text: String,
        autosaveDelay: Duration,
        versions: VersionStore?,
        conflictVersions: [FileConflictVersion],
        conflictVersionStore: any ConflictVersionStore,
        isURLDownloaded: @escaping @Sendable (URL) -> Bool,
        authorizeWrite: ((URL) throws -> Void)?
    ) {
        self.url = url
        self.text = text
        self.savedText = text
        self.autosaveDelay = autosaveDelay
        self.versions = versions
        self.conflictVersions = conflictVersions
        self.conflictVersionStore = conflictVersionStore
        self.isURLDownloaded = isURLDownloaded
        self.presenter = PagePresenter(url: url)
        self.authorizeWrite = authorizeWrite
        self.presenter.setDocument(self)
        keepConflictVersions(conflictVersions)
        resumePresenter()
    }

    deinit {
        presenter.detach()
    }

    static func activePresenter(forOrInside url: URL) -> (any NSFilePresenter)? {
        PagePresenter.activePresenter(forOrInside: url)
    }

    /// Detaches this page's `NSFilePresenter` and folder watcher, e.g. while suspended in the background.
    public func pausePresenter() {
        presenter.detach()
        watcher?.stop()
        watcher = nil
    }

    /// Saves pending edits and waits for in-flight writes before suspension, never writing
    /// when `isDeletedElsewhere` or in conflict.
    public func flushForSuspension() async {
        while !isClosed, !isDeletedElsewhere, !hasConflict, isDirty || isWriting {
            guard await save() else { break }
        }
        if isWriting {
            _ = await save()
        }
    }

    /// Re-attaches this page's `NSFilePresenter` and folder watcher when active again.
    public func resumePresenter() {
        guard !isClosed else { return }
        presenter.updateURL(url)
        presenter.attach()
        watch()
    }

    /// Releases the watcher only after all edits are saved. A false result requires retaining this document.
    @discardableResult public func close() async -> Bool {
        if isDeletedElsewhere {
            discard()
            return true
        }
        while !isClosed, !isDeletedElsewhere, isDirty || hasConflict || activeWrite != nil {
            guard await save() else {
                if isDeletedElsewhere {
                    discard()
                    return true
                }
                return false
            }
        }
        if isClosed {
            return isDeletedElsewhere || (!isDirty && !hasConflict)
        }
        discard()
        return true
    }

    /// Stops watching without saving, for a file that was moved to the Trash or closed after external deletion.
    public func discard() {
        isClosed = true
        writeGeneration &+= 1
        autosave?.cancel()
        autosave = nil
        activeWrite?.cancel()
        activeWrite = nil
        pausePresenter()
    }

    /// Why the text can't be saved, when giving up the edits is a way out. Nil when nothing
    /// blocks a release, and also while a pending move or trash holds the file: that
    /// hold is settled by recovery, not by discarding.
    public var releaseRefusal: ReleaseRefusal? {
        if hasConflict { return .conflict }
        guard isDirty, let saveError, !Self.isLifecycleHold(saveError) else { return nil }
        return .saveFailed(saveError)
    }

    /// Gives up the unsaved edits and stops watching, never writing to the file. The text goes
    /// to the version store first so it can be recovered; if that can't be confirmed and
    /// `requiringKeptVersion` is true, nothing changes and the edits stay in the editor.
    @discardableResult
    public func discardEdits(requiringKeptVersion: Bool = true) -> DiscardOutcome {
        if isDirty, requiringKeptVersion {
            // `.conflict` rather than a new reason: older builds can't decode reasons they don't know,
            // and then rewrite the whole index, losing the file's history on a rollback.
            guard versions?.keepConfirmed(text, of: url, reason: .conflict) == true else { return .versionNotKept }
        }
        discard()
        conflict = nil
        conflictVersions = []
        saveError = nil
        text = savedText
        return .discarded
    }

    private static func isLifecycleHold(_ error: any Error) -> Bool {
        error is LifecycleError || error is LifecycleRecoveryError || error is TrashRecoveryError
    }

    /// Writes the text to disk if it has unsaved changes. Holds off while there's a
    /// conflict or the file was deleted elsewhere, so the user's choice decides what wins.
    @discardableResult public func save() async -> Bool {
        autosave?.cancel()
        autosave = nil
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard !isClosed, !isDeletedElsewhere, !hasConflict else { return false }
        guard isDirty else { return true }
        return await write()
    }

    /// Synchronous coordinated save, kept for app termination (#161).
    @discardableResult public func saveSync() -> Bool {
        autosave?.cancel()
        autosave = nil
        activeWrite?.cancel()
        activeWrite = nil
        guard !isClosed, !isDeletedElsewhere, !hasConflict else { return false }
        guard isDirty else { return true }
        return writeSync()
    }

    /// Writes the file back after it was deleted elsewhere and clears the deleted state.
    @discardableResult public func restoreDeletedFile() async -> Bool {
        autosave?.cancel()
        autosave = nil
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard !isClosed, isDeletedElsewhere else { return false }
        return await write(restoringDeleted: true)
    }

    /// The file was renamed or moved (from the tree or externally); follow it.
    public func moved(to newURL: URL) {
        let oldPath = url.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        let newPath = newURL.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        guard oldPath != newPath else {
            presenter.updateURL(newURL)
            return
        }
        let previousURL = url
        writeGeneration &+= 1
        versions?.move(from: previousURL, to: newURL)
        url = newURL
        presenter.updateURL(newURL)
        watch()
        didMove?(previousURL, newURL)
    }

    /// Keeps the editor's current text as a version, before a large change.
    public func keepVersion(_ reason: Version.Reason) {
        versions?.keep(text, of: url, reason: reason)
    }
}
