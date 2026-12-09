import Foundation

extension OpenDocument {
    func keepConflictVersions(_ incoming: [FileConflictVersion]) {
        guard !incoming.isEmpty, let versions else { return }
        let existing = versions.versions(of: url)
        for version in incoming where !keptConflictVersionIDs.contains(version.id) {
            let byteCount = version.text.utf8.count
            let alreadyStored = existing.contains {
                $0.reason == .conflict && $0.size == byteCount && versions.text(of: $0, for: url) == version.text
            }
            if alreadyStored || versions.keepConfirmed(version.text, of: url, reason: .conflict) {
                keptConflictVersionIDs.insert(version.id)
            }
        }
    }

    func resolveConflictVersions(_ targetIDs: Set<String>) async -> Bool {
        guard !targetIDs.isEmpty else { return true }
        let targetURL = url
        do {
            try await conflictVersionStore.resolve(targetIDs, of: targetURL, filePresenter: presenter)
            guard !isClosed, !isDeletedElsewhere, url == targetURL else { return false }
            await refreshConflictVersions(at: targetURL)
            if isDirty, autosave == nil, !hasConflict { scheduleAutosave() }
            return true
        } catch {
            guard !isClosed, !isDeletedElsewhere, url == targetURL else { return false }
            saveError = error
            await refreshConflictVersions(at: targetURL)
            return false
        }
    }

    func refreshConflictVersions(at targetURL: URL) async {
        let remaining = await conflictVersionStore.unresolvedVersions(of: targetURL)
        guard !isClosed, !isDeletedElsewhere, url == targetURL else { return }
        keepConflictVersions(remaining)
        if conflictVersions != remaining {
            conflictVersions = remaining
        }
    }

    /// Resolves a conflict by writing the editor's text over the disk and marking any
    /// offered file-provider conflict versions resolved once the write succeeds.
    @discardableResult public func keepMine() async -> Bool {
        autosave?.cancel()
        autosave = nil
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard !isClosed, !isDeletedElsewhere else { return false }
        guard hasConflict else { return await save() }
        keepConflictVersions(conflictVersions)
        let targetIDs = Set(conflictVersions.map(\.id))
        let wrote = await write(conflictingText: conflict)
        guard wrote else { return false }
        return await resolveConflictVersions(targetIDs)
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

    /// Resolves an ordinary disk conflict by taking the disk's text, and marks any
    /// offered file-provider conflict versions resolved once done.
    @discardableResult
    public func loadCurrentDisk() async -> Bool {
        autosave?.cancel()
        autosave = nil
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard !isClosed, !isDeletedElsewhere, let disk = conflict else { return false }
        keepConflictVersions(conflictVersions)
        let targetIDs = Set(conflictVersions.map(\.id))
        let currentText = text
        let targetURL = url
        if !targetIDs.isEmpty {
            do {
                try await conflictVersionStore.resolve(targetIDs, of: targetURL, filePresenter: presenter)
            } catch {
                guard !isClosed, !isDeletedElsewhere, url == targetURL else { return false }
                saveError = error
                await refreshConflictVersions(at: targetURL)
                return false
            }
        }
        guard !isClosed, !isDeletedElsewhere, url == targetURL else { return false }
        writeGeneration &+= 1
        versions?.keep(currentText, of: targetURL, reason: .conflict)
        conflict = nil
        saveError = nil
        savedText = disk
        text = disk
        if !targetIDs.isEmpty {
            await refreshConflictVersions(at: targetURL)
        }
        return true
    }

    /// Resolves conflicts by keeping the current editor text and any disk conflict in version
    /// history, writing `version.text` to disk, and marking the offered conflict versions resolved
    /// only after the write succeeds.
    @discardableResult
    public func loadConflictVersion(_ version: FileConflictVersion) async -> Bool {
        autosave?.cancel()
        autosave = nil
        while let existing = activeWrite {
            _ = await existing.value
        }
        guard !isClosed, !isDeletedElsewhere else { return false }
        guard conflictVersions.contains(where: { $0.id == version.id }) else { return false }
        keepConflictVersions(conflictVersions)
        let targetIDs = Set(conflictVersions.map(\.id))
        let previousEditorText = text
        let previousDiskConflict = conflict
        if previousEditorText != version.text {
            versions?.keep(previousEditorText, of: url, reason: .conflict)
        }
        let wrote = await write(
            textOverride: version.text,
            replaceEditorText: true,
            conflictingText: previousDiskConflict
        )
        guard wrote else { return false }
        return await resolveConflictVersions(targetIDs)
    }
}
