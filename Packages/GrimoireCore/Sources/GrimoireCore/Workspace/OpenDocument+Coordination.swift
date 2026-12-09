import Foundation

extension OpenDocument {
    /// Checks the disk against the editor and reloads, flags a conflict, or detects deletion.
    public func checkDisk() async {
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard !isClosed, !isDeletedElsewhere else { return }
        let generation = writeGeneration
        let targetURL = url
        guard isURLDownloaded(targetURL), !Self.placeholderExists(at: targetURL) else { return }
        let result = await readDiskText(from: targetURL)
        let unresolved = await conflictVersionStore.unresolvedVersions(of: targetURL)
        guard !isClosed, !isDeletedElsewhere else { return }
        if writeGeneration != generation || activeWrite != nil || url != targetURL {
            await checkDisk()
            return
        }
        await applyCheckDiskResult(result, unresolved: unresolved, at: targetURL, generation: generation)
    }

    private func applyCheckDiskResult(
        _ result: Result<String, any Error>,
        unresolved: [FileConflictVersion],
        at targetURL: URL,
        generation: UInt64
    ) async {
        switch result {
        case .success(let disk):
            applyConflictVersions(unresolved)
            reconcileDiskText(disk)
        case .failure(let error):
            if Self.isMissingFileError(error) {
                guard isURLDownloaded(targetURL), !Self.fileOrPlaceholderExists(at: targetURL) else { return }
                await confirmMissingOrEvicted(at: targetURL, generation: generation, waitForRemovalToBegin: false)
            } else if !unresolved.isEmpty {
                applyConflictVersions(unresolved)
            }
        }
    }

    private func applyConflictVersions(_ unresolved: [FileConflictVersion]) {
        keepConflictVersions(unresolved)
        if conflictVersions != unresolved {
            conflictVersions = unresolved
        }
        if !unresolved.isEmpty {
            autosave?.cancel()
            autosave = nil
        }
    }

    private func readDiskText(from targetURL: URL) async -> Result<String, any Error> {
        do {
            return .success(try await FileCoordination.readText(from: targetURL, filePresenter: presenter))
        } catch {
            return .failure(error)
        }
    }

    private func reconcileDiskText(_ disk: String) {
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

    func saveForPresenterRead() async {
        autosave?.cancel()
        autosave = nil
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard !isClosed, !isDeletedElsewhere, !hasConflict, isDirty else { return }
        _ = await write(coordinated: false)
    }

    func handlePresentedDeletion() async {
        guard !isClosed, !isDeletedElsewhere else { return }
        let generation = writeGeneration
        let targetURL = url
        guard isURLDownloaded(targetURL), !Self.placeholderExists(at: targetURL) else { return }
        autosave?.cancel()
        autosave = nil
        await confirmMissingOrEvicted(at: targetURL, generation: generation, waitForRemovalToBegin: true)
    }

    private func confirmMissingOrEvicted(at targetURL: URL, generation: UInt64, waitForRemovalToBegin: Bool) async {
        isConfirmingDeletion = true
        defer { isConfirmingDeletion = false }
        let deadline = ContinuousClock.now + evictionGracePeriod
        while ContinuousClock.now < deadline {
            guard !isClosed, !isDeletedElsewhere, writeGeneration == generation, url == targetURL else { return }
            if !isURLDownloaded(targetURL) || Self.placeholderExists(at: targetURL) { return }
            if !waitForRemovalToBegin, FileManager.default.fileExists(atPath: targetURL.path(percentEncoded: false)) {
                return
            }
            let remaining = deadline - ContinuousClock.now
            let step = min(remaining, .milliseconds(20))
            if step > .zero {
                try? await Task.sleep(for: step)
            }
        }
        guard !isClosed, !isDeletedElsewhere, writeGeneration == generation, url == targetURL else { return }
        if !isURLDownloaded(targetURL) || Self.fileOrPlaceholderExists(at: targetURL) {
            if isDirty, !hasConflict, isURLDownloaded(targetURL), !Self.placeholderExists(at: targetURL) {
                scheduleAutosave()
            }
            return
        }
        handleDeletedElsewhere()
    }

    func handleDeletedElsewhere() {
        guard !isClosed, !isDeletedElsewhere else { return }
        writeGeneration &+= 1
        autosave?.cancel()
        autosave = nil
        activeWrite?.cancel()
        activeWrite = nil
        conflict = nil
        conflictVersions = []
        saveError = nil
        versions?.keep(text, of: url, reason: .externalChange)
        isDeletedElsewhere = true
    }

    func write(
        textOverride: String? = nil,
        replaceEditorText: Bool = false,
        conflictingText: String? = nil,
        restoringDeleted: Bool = false,
        coordinated: Bool = true
    ) async -> Bool {
        let targetURL = url
        let textToWrite = textOverride ?? text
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
        let attempt = WriteAttempt(
            data: Data(textToWrite.utf8),
            targetURL: targetURL,
            textToWrite: textToWrite,
            replaceEditorText: replaceEditorText,
            previousSaved: previousSaved,
            conflictingText: conflictingText,
            restoringDeleted: restoringDeleted,
            coordinated: coordinated,
            generation: generation,
            presenter: presenter)

        let task = Task<Bool, Never> { @MainActor [weak self] in
            guard let self else { return false }
            defer {
                if activeWriteID == writeID { activeWrite = nil }
            }
            return await executeWrite(attempt)
        }
        activeWrite = task
        return await task.value
    }

    private struct WriteAttempt: Sendable {
        let data: Data
        let targetURL: URL
        let textToWrite: String
        let replaceEditorText: Bool
        let previousSaved: String
        let conflictingText: String?
        let restoringDeleted: Bool
        let coordinated: Bool
        let generation: UInt64
        let presenter: PagePresenter
    }

    private func executeWrite(_ attempt: WriteAttempt) async -> Bool {
        guard !isClosed, attempt.restoringDeleted || !isDeletedElsewhere else { return false }
        do {
            if attempt.coordinated {
                try await FileCoordination.write(attempt.data, to: attempt.targetURL, filePresenter: attempt.presenter)
            } else {
                // Direct atomic write inside a presenter callback where nesting NSFileCoordinator deadlocks.
                let data = attempt.data
                let targetURL = attempt.targetURL
                try await Task.detached(priority: .userInitiated) {
                    try data.write(to: targetURL, options: .atomic)
                }.value
            }
            guard !isClosed, writeGeneration == attempt.generation,
                attempt.restoringDeleted || !isDeletedElsewhere
            else { return false }
            if attempt.restoringDeleted { isDeletedElsewhere = false }
            applyWriteSuccess(
                targetURL: attempt.targetURL,
                textToWrite: attempt.textToWrite,
                replaceEditorText: attempt.replaceEditorText,
                previousSaved: attempt.previousSaved,
                conflictingText: attempt.conflictingText)
            if isDirty, autosave == nil, !hasConflict { scheduleAutosave() }
            return true
        } catch is CancellationError {
            return false
        } catch {
            guard !isClosed, writeGeneration == attempt.generation else { return false }
            saveError = error
            return false
        }
    }

    func writeSync(conflictingText: String? = nil) -> Bool {
        let targetURL = url
        let textToWrite = text
        let previousSaved = savedText
        writeGeneration &+= 1
        do {
            // Finalize pending filesystem intent before atomic replacement destroys its identity evidence.
            try authorizeWrite?(targetURL)
            try FileCoordination.writeSync(Data(textToWrite.utf8), to: targetURL, filePresenter: presenter)
            applyWriteSuccess(
                targetURL: targetURL,
                textToWrite: textToWrite,
                replaceEditorText: false,
                previousSaved: previousSaved,
                conflictingText: conflictingText)
            return true
        } catch {
            saveError = error
            return false
        }
    }

    func applyWriteSuccess(
        targetURL: URL,
        textToWrite: String,
        replaceEditorText: Bool,
        previousSaved: String,
        conflictingText: String?
    ) {
        if let conflictingText { versions?.keep(conflictingText, of: targetURL, reason: .conflict) }
        if previousSaved != textToWrite { versions?.willSave(targetURL, previous: previousSaved) }
        conflict = nil
        savedText = textToWrite
        if replaceEditorText { text = textToWrite }
        saveError = nil
        didSave?(targetURL)
    }

    func scheduleAutosave() {
        autosave?.cancel()
        guard isDirty, !isClosed, !isDeletedElsewhere, !hasConflict, !isConfirmingDeletion else { return }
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
    func watch() {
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

    private static func isMissingFileError(_ error: any Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
            nsError.code == NSFileReadNoSuchFileError || nsError.code == NSFileNoSuchFileError
        {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain, nsError.code == Int(POSIXErrorCode.ENOENT.rawValue) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isMissingFileError(underlying)
        }
        return false
    }

    private static func fileOrPlaceholderExists(at url: URL) -> Bool {
        if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) { return true }
        return placeholderExists(at: url)
    }

    private static func placeholderExists(at url: URL) -> Bool {
        let placeholder = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).icloud")
        return FileManager.default.fileExists(atPath: placeholder.path(percentEncoded: false))
    }
}
