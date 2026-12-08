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
            if !isClosed { scheduleAutosave() }
        }
    }
    /// The text last read from or written to disk.
    public private(set) var savedText: String
    /// Set when the file changed on disk while there were unsaved edits. Holds the disk text.
    public private(set) var conflict: String?
    /// The last save failure, cleared by the next successful save.
    public private(set) var saveError: Error?

    public var isDirty: Bool { text != savedText }
    public var isWriting: Bool { activeWrite != nil }
    public var autosaveDelay: Duration
    /// Where earlier versions are kept; nil keeps none.
    public var versions: VersionStore?
    /// Called with the file's URL after each write, since a write replaces the file.
    public var didSave: ((URL) -> Void)?

    private var autosave: Task<Void, Never>?
    private var activeWrite: Task<Bool, Never>?
    private var activeWriteID: UInt64 = 0
    private var writeGeneration: UInt64 = 0
    private var isClosed = false
    private var watcher: FolderWatcher?
    private let authorizeWrite: ((URL) throws -> Void)?

    /// Opens and reads `url` through `NSFileCoordinator` off the main actor. Throws if it can't be read.
    public static func open(
        url: URL, autosaveDelay: Duration = .seconds(1),
        authorizeWrite: ((URL) throws -> Void)? = nil
    ) async throws -> OpenDocument {
        let text = try await FileCoordination.readText(from: url)
        return OpenDocument(url: url, text: text, autosaveDelay: autosaveDelay, authorizeWrite: authorizeWrite)
    }

    private init(
        url: URL, text: String, autosaveDelay: Duration,
        authorizeWrite: ((URL) throws -> Void)?
    ) {
        self.url = url
        self.text = text
        self.savedText = text
        self.autosaveDelay = autosaveDelay
        self.authorizeWrite = authorizeWrite
        watch()
    }

    /// Releases the watcher only after all edits are saved. A false result requires retaining this document.
    @discardableResult public func close() async -> Bool {
        while !isClosed, isDirty || conflict != nil || activeWrite != nil {
            guard await save() else { return false }
        }
        if isClosed {
            return !isDirty && conflict == nil
        }
        discard()
        return true
    }

    /// Stops watching without saving, for a file that was moved to the Trash.
    public func discard() {
        isClosed = true
        writeGeneration &+= 1
        autosave?.cancel()
        autosave = nil
        activeWrite?.cancel()
        activeWrite = nil
        watcher?.stop()
        watcher = nil
    }

    /// Why the text can't be saved, when giving up the edits is a way out. Nil when nothing
    /// blocks a release, and also while a pending move or trash holds the file: that
    /// hold is settled by recovery, not by discarding.
    public var releaseRefusal: ReleaseRefusal? {
        if conflict != nil { return .conflict }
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
        saveError = nil
        text = savedText
        return .discarded
    }

    private static func isLifecycleHold(_ error: any Error) -> Bool {
        error is LifecycleError || error is LifecycleRecoveryError || error is TrashRecoveryError
    }

    /// Writes the text to disk if it has unsaved changes. Holds off while there's a
    /// conflict, so the user's choice decides what wins.
    @discardableResult public func save() async -> Bool {
        autosave?.cancel()
        autosave = nil
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard isDirty else { return conflict == nil }
        guard !isClosed, conflict == nil else { return false }
        return await write()
    }

    /// Synchronous coordinated save, kept for app termination (#161).
    @discardableResult public func saveSync() -> Bool {
        autosave?.cancel()
        autosave = nil
        activeWrite?.cancel()
        activeWrite = nil
        guard isDirty else { return conflict == nil }
        guard !isClosed, conflict == nil else { return false }
        return writeSync()
    }

    /// The file was renamed or moved (from the tree); follow it.
    public func moved(to newURL: URL) {
        writeGeneration &+= 1
        versions?.move(from: url, to: newURL)
        url = newURL
        watch()
    }

    /// Checks the disk against the editor and reloads or flags a conflict.
    public func checkDisk() async {
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard !isClosed else { return }
        let generation = writeGeneration
        let targetURL = url
        guard let disk = try? await FileCoordination.readText(from: targetURL) else { return }
        guard !isClosed else { return }
        if writeGeneration != generation || activeWrite != nil || url != targetURL {
            await checkDisk()
            return
        }
        switch ExternalChange.resolve(saved: savedText, local: text, disk: disk) {
        case .none:
            if disk == text { savedText = disk }
        case .reload(let disk):
            autosave?.cancel()
            autosave = nil
            versions?.keep(savedText, of: url, reason: .externalChange)
            savedText = disk
            text = disk
        case .conflict(let disk):
            autosave?.cancel()
            autosave = nil
            conflict = disk
        }
    }

    /// Resolves a conflict by writing the editor's text over the disk.
    @discardableResult public func keepMine() async -> Bool {
        autosave?.cancel()
        autosave = nil
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard !isClosed else { return false }
        guard let disk = conflict else { return await save() }
        return await write(conflictingText: disk)
    }

    /// Resolves a conflict by taking the disk's text.
    public func loadTheirs() {
        guard let disk = conflict else { return }
        writeGeneration &+= 1
        autosave?.cancel()
        autosave = nil
        conflict = nil
        versions?.keep(text, of: url, reason: .conflict)
        savedText = disk
        text = disk
    }

    // MARK: - Private

    /// Keeps the editor's current text as a version, before a large change.
    public func keepVersion(_ reason: Version.Reason) {
        versions?.keep(text, of: url, reason: reason)
    }

    private func write(conflictingText: String? = nil) async -> Bool {
        let targetURL = url
        let textToWrite = text
        let previousSaved = savedText
        writeGeneration &+= 1
        let generation = writeGeneration
        do {
            // Finalize pending filesystem intent before atomic replacement destroys its identity evidence.
            try authorizeWrite?(targetURL)
        } catch {
            saveError = error
            return false
        }
        activeWriteID &+= 1
        let writeID = activeWriteID

        let task = Task<Bool, Never> { @MainActor [weak self] in
            guard let self else { return false }
            defer {
                if activeWriteID == writeID {
                    activeWrite = nil
                }
            }
            guard !isClosed else { return false }
            do {
                try await FileCoordination.write(Data(textToWrite.utf8), to: targetURL)
                guard !isClosed, writeGeneration == generation else { return false }
                applyWriteSuccess(
                    targetURL: targetURL,
                    textToWrite: textToWrite,
                    previousSaved: previousSaved,
                    conflictingText: conflictingText)
                if isDirty, autosave == nil {
                    scheduleAutosave()
                }
                return true
            } catch is CancellationError {
                return false
            } catch {
                guard !isClosed, writeGeneration == generation else { return false }
                saveError = error
                return false
            }
        }
        activeWrite = task
        return await task.value
    }

    private func writeSync(conflictingText: String? = nil) -> Bool {
        let targetURL = url
        let textToWrite = text
        let previousSaved = savedText
        writeGeneration &+= 1
        do {
            // Finalize pending filesystem intent before atomic replacement destroys its identity evidence.
            try authorizeWrite?(targetURL)
            try FileCoordination.writeSync(Data(textToWrite.utf8), to: targetURL)
            applyWriteSuccess(
                targetURL: targetURL,
                textToWrite: textToWrite,
                previousSaved: previousSaved,
                conflictingText: conflictingText)
            return true
        } catch {
            saveError = error
            return false
        }
    }

    private func applyWriteSuccess(
        targetURL: URL,
        textToWrite: String,
        previousSaved: String,
        conflictingText: String?
    ) {
        if let conflictingText { versions?.keep(conflictingText, of: targetURL, reason: .conflict) }
        if previousSaved != textToWrite { versions?.willSave(targetURL, previous: previousSaved) }
        conflict = nil
        savedText = textToWrite
        saveError = nil
        didSave?(targetURL)
    }
}

extension OpenDocument {
    private func scheduleAutosave() {
        autosave?.cancel()
        guard isDirty, !isClosed else { return }
        let delay = autosaveDelay
        autosave = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            autosave = nil
            await save()
        }
    }

    /// Watches the file's folder, since saves from other editors usually replace the file
    /// rather than write into it.
    private func watch() {
        watcher?.stop()
        let target = url.resolvingSymlinksInPath().path(percentEncoded: false)
        watcher = FolderWatcher(url: url.deletingLastPathComponent()) { [weak self] paths in
            let touched = paths.contains {
                URL(filePath: $0).resolvingSymlinksInPath().path(percentEncoded: false) == target
            }
            guard touched else { return }
            Task { @MainActor in await self?.checkDisk() }
        }
    }
}
