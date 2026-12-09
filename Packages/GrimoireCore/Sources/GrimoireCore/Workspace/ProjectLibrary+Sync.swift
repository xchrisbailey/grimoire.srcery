import Foundation

extension ProjectLibrary {
    /// Synced folders for `projectID` that do not yet have a local bookmark on this device.
    public func unconnectedFolders(for projectID: Project.ID) -> [SyncedFolder] {
        guard let project = project(projectID) else { return [] }
        let connectedIDs = Set(project.roots.map(\.id))
        return (syncState.metadata[projectID]?.folders ?? []).filter { !connectedIDs.contains($0.id) }
    }

    /// Whether `projectID` arrived from another device and still needs folders connected here.
    public func needsFolders(_ projectID: Project.ID) -> Bool {
        !unconnectedFolders(for: projectID).isEmpty
            || syncState.unconnectedProjects.contains { $0.id == projectID }
    }

    /// The synced iCloud Drive-relative path recorded for `rootID` in `projectID`, if any.
    public func iCloudRelativePath(for rootID: FolderRoot.ID, in projectID: Project.ID) -> String? {
        syncState.metadata[projectID]?.folders.first { $0.id == rootID }?.iCloudRelativePath
    }

    /// Connects a folder picked by the user on this device to an unconnected synced folder
    /// slot, keeping its synced folder ID and alias so template assignments stay linked.
    ///
    /// If the user picks an ancestor folder (such as iCloud Drive or a shared parent folder)
    /// containing the synced folder at its iCloud-relative path, that parent bookmark is
    /// saved locally and any other matching iCloud Drive folders connect automatically.
    @discardableResult
    public func connectSyncedFolder(_ folderID: FolderRoot.ID, url: URL, in projectID: Project.ID) throws
        -> FolderRoot
    {
        guard let project = project(projectID) else { throw LibraryError.unknownProject }
        if let existing = project.root(folderID) { return existing }
        guard let syncedFolder = unconnectedFolders(for: projectID).first(where: { $0.id == folderID }) else {
            throw LibraryError.unknownRoot
        }

        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        if let targetRelativePath = syncedFolder.iCloudRelativePath {
            let parentRelativePath =
                ICloudDrivePath.relativePath(for: url, iCloudDriveRoot: iCloudDriveRoot)
                ?? inferParentRelativePath(for: url, matching: [syncedFolder])
            if let parentRelativePath,
                let suffix = ICloudDrivePath.descendantRelativePath(from: parentRelativePath, to: targetRelativePath),
                !suffix.isEmpty
            {
                let descendantURL = url.appending(path: suffix, directoryHint: .isDirectory)
                if isAccessibleDirectory(descendantURL) {
                    try? recordParentFolder(url: url, iCloudRelativePath: parentRelativePath)
                    let bookmark = (try? FolderBookmark.make(for: descendantURL)) ?? Data()
                    let root = FolderRoot(
                        id: folderID,
                        name: descendantURL.lastPathComponent,
                        alias: syncedFolder.alias,
                        bookmark: bookmark,
                        lastKnownPath: descendantURL.standardizedFileURL.path(percentEncoded: false))
                    try commitRootAddition(root, iCloudRelativePath: targetRelativePath, in: projectID)
                    _ = connectUnconnectedFoldersFromParents()
                    return root
                }
            }
        }

        let bookmark = try FolderBookmark.make(for: url)
        let path = url.standardizedFileURL.path(percentEncoded: false)
        let relativePath = ICloudDrivePath.relativePath(for: url, iCloudDriveRoot: iCloudDriveRoot)
        let root = FolderRoot(
            id: folderID,
            name: url.lastPathComponent,
            alias: syncedFolder.alias,
            bookmark: bookmark,
            lastKnownPath: path)
        try commitRootAddition(root, iCloudRelativePath: relativePath, in: projectID)
        if let relativePath {
            try? recordParentFolder(url: url, iCloudRelativePath: relativePath)
            _ = connectUnconnectedFoldersFromParents()
        }
        return root
    }

    /// Updates any project folders across the library whose folder (or ancestor) was renamed or
    /// moved on disk by Grimoire, keeping their names, paths, and iCloud-relative paths current.
    func relocateFoldersIfNeeded(from source: URL, to destination: URL) {
        let sourceComponents = source.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let destURL = destination.standardizedFileURL.resolvingSymlinksInPath()
        for project in projects where !project.roots.isEmpty {
            for root in project.roots {
                let rootComponents = root.lastKnownURL.standardizedFileURL.resolvingSymlinksInPath().pathComponents
                guard rootComponents.starts(with: sourceComponents) else { continue }
                let suffix = rootComponents.dropFirst(sourceComponents.count)
                var updatedURL = destURL
                for component in suffix {
                    updatedURL.append(path: component, directoryHint: .isDirectory)
                }
                let updatedPath = updatedURL.standardizedFileURL.path(percentEncoded: false)
                guard updatedPath != root.lastKnownPath else { continue }
                let newBookmark = (try? FolderBookmark.make(for: updatedURL)) ?? root.bookmark
                let relativePath = ICloudDrivePath.relativePath(for: updatedURL, iCloudDriveRoot: iCloudDriveRoot)
                try? commitBookmarkReplacement(
                    of: root.id, in: project.id, bookmark: newBookmark, url: updatedURL,
                    iCloudRelativePath: relativePath)
            }
        }
    }

    // MARK: - Internal commit helpers

    func commitRootAddition(_ root: FolderRoot, iCloudRelativePath: String?, in projectID: Project.ID) throws {
        guard let index = projects.firstIndex(where: { $0.id == projectID }) else {
            throw LibraryError.unknownProject
        }
        var candidate = projects
        candidate[index].roots.append(root)
        try validatePendingLifecycleEdits(
            from: projects[index], to: candidate[index], caseSensitiveNames: LifecyclePath.volumeCaseSensitiveNames)

        var nextSyncState = syncState
        var metadata =
            nextSyncState.metadata[projectID]
            ?? ProjectSyncMetadata(
                updatedAt: now(),
                lastSyncedDictionary: projects[index].dictionary,
                folders: ProjectSync.syncedFolders(
                    for: projects[index], existingMetadata: nil, iCloudDriveRoot: iCloudDriveRoot))
        let newSynced = SyncedFolder(
            id: root.id, name: root.name, alias: root.alias, iCloudRelativePath: iCloudRelativePath)
        if let existingIndex = metadata.folders.firstIndex(where: { $0.id == root.id }) {
            metadata.folders[existingIndex] = newSynced
        } else {
            metadata.folders.append(newSynced)
        }
        nextSyncState.metadata[projectID] = metadata
        nextSyncState.unconnectedProjects.removeAll { $0.id == projectID }
        try commit(candidate, preparedSyncState: nextSyncState)
    }

    func commitRootRemoval(_ rootID: FolderRoot.ID, from projectID: Project.ID) throws {
        guard let index = projects.firstIndex(where: { $0.id == projectID }) else {
            throw LibraryError.unknownProject
        }
        var candidate = projects
        candidate[index].roots.removeAll { $0.id == rootID }
        candidate[index].expandedFolders = candidate[index].expandedFolders.filter { $0.rootID != rootID }
        if candidate[index].lastOpenedFile?.rootID == rootID { candidate[index].lastOpenedFile = nil }
        try validatePendingLifecycleEdits(
            from: projects[index], to: candidate[index], caseSensitiveNames: LifecyclePath.volumeCaseSensitiveNames)

        var nextSyncState = syncState
        if var metadata = nextSyncState.metadata[projectID] {
            metadata.folders.removeAll { $0.id == rootID }
            nextSyncState.metadata[projectID] = metadata
        }
        try commit(candidate, preparedSyncState: nextSyncState)
    }

    func commitBookmarkReplacement(
        of rootID: FolderRoot.ID,
        in projectID: Project.ID,
        bookmark: Data,
        url: URL,
        iCloudRelativePath: String?
    ) throws {
        guard let index = projects.firstIndex(where: { $0.id == projectID }) else {
            throw LibraryError.unknownProject
        }
        var candidate = projects
        guard let rootIndex = candidate[index].roots.firstIndex(where: { $0.id == rootID }) else {
            throw LibraryError.unknownRoot
        }
        candidate[index].roots[rootIndex].bookmark = bookmark
        candidate[index].roots[rootIndex].name = url.lastPathComponent
        candidate[index].roots[rootIndex].lastKnownPath = url.standardizedFileURL.path(percentEncoded: false)
        try validatePendingLifecycleEdits(
            from: projects[index], to: candidate[index], caseSensitiveNames: LifecyclePath.volumeCaseSensitiveNames)

        var nextSyncState = syncState
        if var metadata = nextSyncState.metadata[projectID],
            let folderIndex = metadata.folders.firstIndex(where: { $0.id == rootID })
        {
            metadata.folders[folderIndex].name = url.lastPathComponent
            metadata.folders[folderIndex].iCloudRelativePath = iCloudRelativePath
            nextSyncState.metadata[projectID] = metadata
        }
        try commit(candidate, preparedSyncState: nextSyncState)
    }

    struct CommitPlan {
        var connectedProjects: [Project]
        var syncState: SyncedProjectState
        var saveProjectsStore: Bool
        var saveSyncedStore: Bool
        var publishedRecords: [String: SyncedProjectRecord]
    }

    func prepareCommit(
        candidate: [Project],
        deletedStandardProjectID: Project.ID?,
        preparedSyncState: SyncedProjectState?
    ) -> CommitPlan {
        var nextSyncState = preparedSyncState ?? syncState
        let oldUnconnectedIDs = Set(syncState.unconnectedProjects.map(\.id))
        let previousConnected = projects.filter { !oldUnconnectedIDs.contains($0.id) }
        let nextUnconnectedIDs = unconnectedIDs(in: candidate, syncState: nextSyncState)
        var publishedRecords: [String: SyncedProjectRecord] = [:]

        nextSyncState.unconnectedProjects = updateCommitSyncMetadata(
            for: candidate,
            unconnectedIDs: nextUnconnectedIDs,
            syncState: &nextSyncState,
            publishedRecords: &publishedRecords)

        if let deletedStandardProjectID {
            recordDeletedProject(
                deletedStandardProjectID,
                syncState: &nextSyncState,
                publishedRecords: &publishedRecords)
        }

        let connectedProjects = candidate.filter { !nextUnconnectedIDs.contains($0.id) }
        let saveProjectsStore = connectedProjects != previousConnected
        let syncStateHasData =
            !nextSyncState.unconnectedProjects.isEmpty || !nextSyncState.metadata.isEmpty
            || !nextSyncState.deletions.isEmpty
        let saveSyncedStore =
            nextSyncState != syncState
            && (keyValueStore != nil || syncStateHasData
                || FileManager.default.fileExists(atPath: syncedStore.fileURL.path(percentEncoded: false)))

        return CommitPlan(
            connectedProjects: connectedProjects,
            syncState: nextSyncState,
            saveProjectsStore: saveProjectsStore,
            saveSyncedStore: saveSyncedStore,
            publishedRecords: publishedRecords)
    }

    private func unconnectedIDs(in candidate: [Project], syncState state: SyncedProjectState) -> Set<UUID> {
        let existingIDs = Set(state.unconnectedProjects.map(\.id))
        return Set(
            candidate.compactMap { project in
                existingIDs.contains(project.id) && project.roots.isEmpty && project.looseFiles.isEmpty
                    ? project.id : nil
            })
    }

    private func updateCommitSyncMetadata(
        for candidate: [Project],
        unconnectedIDs: Set<UUID>,
        syncState nextSyncState: inout SyncedProjectState,
        publishedRecords: inout [String: SyncedProjectRecord]
    ) -> [SyncedProject] {
        var nextUnconnected: [SyncedProject] = []
        let timestamp = now()
        for project in candidate where project.kind == .standard {
            let oldProject = self.project(project.id)
            let oldFolders = oldProject.map {
                ProjectSync.syncedFolders(
                    for: $0, existingMetadata: syncState.metadata[project.id], iCloudDriveRoot: iCloudDriveRoot)
            }
            let oldSnapshot = oldProject.flatMap { old in
                oldFolders.map { ProjectSync.snapshot(for: old, folders: $0) }
            }
            let newFolders = ProjectSync.syncedFolders(
                for: project, existingMetadata: nextSyncState.metadata[project.id], iCloudDriveRoot: iCloudDriveRoot)
            let newSnapshot = ProjectSync.snapshot(for: project, folders: newFolders)

            let updatedAt: Date
            if oldSnapshot != newSnapshot || nextSyncState.metadata[project.id] == nil {
                let previous = nextSyncState.metadata[project.id]?.updatedAt ?? .distantPast
                updatedAt = max(timestamp, previous.addingTimeInterval(0.001))
                nextSyncState.metadata[project.id] = ProjectSyncMetadata(
                    updatedAt: updatedAt,
                    lastSyncedDictionary: nextSyncState.metadata[project.id]?.lastSyncedDictionary,
                    folders: newFolders)
                nextSyncState.deletions.removeValue(forKey: project.id)
                if keyValueStore != nil {
                    let synced = ProjectSync.syncedProject(from: project, folders: newFolders, updatedAt: updatedAt)
                    publishedRecords[ProjectSync.key(for: project.id)] = .project(synced)
                }
            } else {
                updatedAt = nextSyncState.metadata[project.id]?.updatedAt ?? timestamp
            }

            if unconnectedIDs.contains(project.id) {
                nextUnconnected.append(
                    ProjectSync.syncedProject(from: project, folders: newFolders, updatedAt: updatedAt))
            }
        }
        return nextUnconnected
    }

    private func recordDeletedProject(
        _ id: Project.ID,
        syncState nextSyncState: inout SyncedProjectState,
        publishedRecords: inout [String: SyncedProjectRecord]
    ) {
        let timestamp = now()
        nextSyncState.unconnectedProjects.removeAll { $0.id == id }
        nextSyncState.metadata.removeValue(forKey: id)
        nextSyncState.deletions[id] = timestamp
        if keyValueStore != nil {
            publishedRecords[ProjectSync.key(for: id)] = .deleted(id: id, deletedAt: timestamp)
        }
    }

    func publishSyncChanges(_ records: [String: SyncedProjectRecord]) {
        guard let keyValueStore, !records.isEmpty else { return }
        let encoder = JSONEncoder()
        for key in records.keys.sorted() {
            if let data = try? encoder.encode(records[key]) {
                keyValueStore.set(data, forKey: key)
            }
        }
        keyValueStore.synchronize()
    }
}
