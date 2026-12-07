import Foundation

/// Coordinates project sync between `ProjectLibrary` (connected + unconnected stores) and a
/// `KeyValueStore` (ADR 0002).
enum ProjectSync {
    static let keyPrefix = "project."

    static func key(for id: Project.ID) -> String {
        keyPrefix + id.uuidString
    }

    static func projectID(fromKey key: String) -> Project.ID? {
        guard key.hasPrefix(keyPrefix) else { return nil }
        return UUID(uuidString: String(key.dropFirst(keyPrefix.count)))
    }

    // MARK: - Snapshots and conversion

    static func syncedFolders(
        for project: Project,
        existingMetadata: ProjectSyncMetadata?,
        iCloudDriveRoot: URL?
    ) -> [SyncedFolder] {
        var result: [SyncedFolder] = []
        var seen: Set<UUID> = []

        if let existingFolders = existingMetadata?.folders {
            for existing in existingFolders {
                if let root = project.root(existing.id) {
                    let path =
                        existing.iCloudRelativePath
                        ?? ICloudDrivePath.relativePath(for: root.lastKnownURL, iCloudDriveRoot: iCloudDriveRoot)
                    result.append(
                        SyncedFolder(id: root.id, name: root.name, alias: root.alias, iCloudRelativePath: path))
                    seen.insert(root.id)
                } else {
                    // Preserve unconnected synced folders belonging to this project.
                    result.append(existing)
                    seen.insert(existing.id)
                }
            }
        }

        for root in project.roots where !seen.contains(root.id) {
            let path = ICloudDrivePath.relativePath(for: root.lastKnownURL, iCloudDriveRoot: iCloudDriveRoot)
            result.append(SyncedFolder(id: root.id, name: root.name, alias: root.alias, iCloudRelativePath: path))
            seen.insert(root.id)
        }
        return result
    }

    static func snapshot(
        for project: Project,
        folders: [SyncedFolder]
    ) -> SharedProjectSnapshot {
        SharedProjectSnapshot(
            name: project.name,
            icon: project.icon,
            color: project.color,
            overrides: project.overrides,
            dictionary: project.dictionary,
            folders: folders,
            templateAssignments: project.templateAssignments.map(SyncedTemplateAssignment.init))
    }

    static func syncedProject(
        from project: Project,
        folders: [SyncedFolder],
        updatedAt: Date
    ) -> SyncedProject {
        SyncedProject(
            id: project.id,
            name: project.name,
            icon: project.icon,
            color: project.color,
            overrides: project.overrides,
            dictionary: project.dictionary,
            folders: folders,
            templateAssignments: project.templateAssignments.map(SyncedTemplateAssignment.init),
            updatedAt: updatedAt)
    }

    // MARK: - Merging

    struct MergeOutcome {
        var project: Project
        var metadata: ProjectSyncMetadata
        var isUnconnected: Bool
        var shouldPublish: Bool
    }

    static func merge(
        local: Project?,
        localMetadata: ProjectSyncMetadata?,
        wasUnconnected: Bool,
        remote: SyncedProject,
        iCloudDriveRoot: URL?
    ) -> MergeOutcome {
        let localFolders =
            local.map {
                syncedFolders(for: $0, existingMetadata: localMetadata, iCloudDriveRoot: iCloudDriveRoot)
            } ?? []
        let remoteWins = shouldRemoteWin(
            local: local, localFolders: localFolders, localMetadata: localMetadata, remote: remote)

        let mergedDictionary = mergeDictionary(
            local: local?.dictionary ?? [],
            remote: remote.dictionary,
            base: localMetadata?.lastSyncedDictionary,
            preferRemoteOrder: remoteWins)
        let winningFolders = remoteWins ? remote.folders : localFolders
        let winningAssignments =
            remoteWins
            ? remote.templateAssignments
            : (local?.templateAssignments.map(SyncedTemplateAssignment.init) ?? remote.templateAssignments)
        let mergedAssignments = mergeAssignments(winningAssignments, preserving: local?.templateAssignments ?? [])
        let mergedRoots = mergeRoots(local: local, winningFolders: winningFolders)

        var mergedProject = Project(
            id: remote.id,
            name: remoteWins ? remote.name : (local?.name ?? remote.name),
            icon: remoteWins ? remote.icon : (local?.icon ?? remote.icon),
            color: remoteWins ? remote.color : (local?.color ?? remote.color),
            roots: mergedRoots.roots,
            looseFiles: local?.looseFiles ?? [],
            kind: .standard,
            lastOpenedFile: mergedRoots.lastOpenedFile,
            expandedFolders: mergedRoots.expandedFolders,
            overrides: remoteWins ? remote.overrides : (local?.overrides ?? remote.overrides),
            dictionary: mergedDictionary,
            templateAssignments: mergedAssignments)
        mergedProject.pendingLifecycleOperations = local?.pendingLifecycleOperations ?? []

        let mergedUpdatedAt = max(localMetadata?.updatedAt ?? .distantPast, remote.updatedAt)
        let mergedMetadata = ProjectSyncMetadata(
            updatedAt: mergedUpdatedAt, lastSyncedDictionary: mergedDictionary, folders: winningFolders)
        let hasLocalConnections = !mergedRoots.roots.isEmpty || !mergedProject.looseFiles.isEmpty
        let isUnconnected = !hasLocalConnections && (local == nil || wasUnconnected || !winningFolders.isEmpty)
        let mergedSnapshot = snapshot(for: mergedProject, folders: winningFolders)
        let shouldPublish = mergedSnapshot != remote.snapshot || mergedUpdatedAt != remote.updatedAt

        return MergeOutcome(
            project: mergedProject,
            metadata: mergedMetadata,
            isUnconnected: isUnconnected,
            shouldPublish: shouldPublish)
    }

    private static func shouldRemoteWin(
        local: Project?,
        localFolders: [SyncedFolder],
        localMetadata: ProjectSyncMetadata?,
        remote: SyncedProject
    ) -> Bool {
        guard let localMetadata else { return true }
        if remote.updatedAt != localMetadata.updatedAt {
            return remote.updatedAt > localMetadata.updatedAt
        }
        guard let local else { return true }
        return tieBreakRemoteWins(local: snapshot(for: local, folders: localFolders), remote: remote.snapshot)
    }

    private static func mergeAssignments(
        _ winning: [SyncedTemplateAssignment],
        preserving local: [FolderTemplateAssignment]
    ) -> [FolderTemplateAssignment] {
        winning.map { synced in
            let priorState =
                local.first(where: { $0.owner == synced.owner && $0.choice == synced.choice })?.state ?? .active
            return FolderTemplateAssignment(owner: synced.owner, choice: synced.choice, state: priorState)
        }
    }

    private struct MergedRoots {
        var roots: [FolderRoot]
        var expandedFolders: Set<FileReference>
        var lastOpenedFile: FileReference?
    }

    private static func mergeRoots(
        local: Project?,
        winningFolders: [SyncedFolder]
    ) -> MergedRoots {
        guard let local else { return MergedRoots(roots: [], expandedFolders: [], lastOpenedFile: nil) }
        let winningByID = Dictionary(uniqueKeysWithValues: winningFolders.map { ($0.id, $0) })
        let roots: [FolderRoot] = local.roots.compactMap { root in
            guard let winningFolder = winningByID[root.id] else { return nil }
            var updated = root
            updated.alias = winningFolder.alias
            return updated
        }
        let validIDs = Set(roots.map(\.id))
        let expanded = local.expandedFolders.filter { validIDs.contains($0.rootID) }
        let lastOpened = local.lastOpenedFile.flatMap { validIDs.contains($0.rootID) ? $0 : nil }
        return MergedRoots(roots: roots, expandedFolders: expanded, lastOpenedFile: lastOpened)
    }

    private static func tieBreakRemoteWins(
        local: SharedProjectSnapshot,
        remote: SharedProjectSnapshot
    ) -> Bool {
        guard local != remote else { return true }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let localData = (try? encoder.encode(local)) ?? Data()
        let remoteData = (try? encoder.encode(remote)) ?? Data()
        return remoteData.lexicographicallyPrecedes(localData) == false
    }

    static func mergeDictionary(
        local: [String],
        remote: [String],
        base: [String]?,
        preferRemoteOrder: Bool
    ) -> [String] {
        let mergedSet: Set<String>
        if let base {
            let baseSet = Set(base)
            let localSet = Set(local)
            let remoteSet = Set(remote)
            let localAdded = localSet.subtracting(baseSet)
            let localRemoved = baseSet.subtracting(localSet)
            mergedSet = remoteSet.union(localAdded).subtracting(localRemoved)
        } else {
            mergedSet = Set(remote).union(local)
        }

        let primary = preferRemoteOrder ? remote : local
        let secondary = preferRemoteOrder ? local : remote
        var ordered: [String] = []
        var seen: Set<String> = []
        for word in primary + secondary where mergedSet.contains(word) && seen.insert(word).inserted {
            ordered.append(word)
        }
        return ordered
    }
}
