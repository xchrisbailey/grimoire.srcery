import Foundation

extension ProjectLibrary {
    private struct ReconciliationContext {
        var connected: [Project]
        var unconnected: [SyncedProject]
        var syncState: SyncedProjectState
        var publishedRecords: [String: SyncedProjectRecord] = [:]
        var processedIDs: Set<UUID> = []
    }

    private struct ReconciliationResult {
        var connectedProjects: [Project]
        var syncState: SyncedProjectState
        var connectedChanged: Bool
        var syncStateChanged: Bool
        var publishedRecords: [String: SyncedProjectRecord]
    }

    func performInitialSync() {
        guard let keyValueStore else { return }
        keyValueStore.synchronize()
        let representation = keyValueStore.dictionaryRepresentation()
        let remoteKeys = representation.keys.filter { ProjectSync.projectID(fromKey: $0) != nil }.sorted()
        let result = reconcile(remoteKeys: remoteKeys, uploadMissingLocal: true)
        applyReconciliation(result)
    }

    func applyExternalSyncChanges(keys: [String]) {
        guard loadError == nil, let keyValueStore else { return }
        let relevantKeys: [String]
        if keys.isEmpty {
            relevantKeys = keyValueStore.dictionaryRepresentation().keys
                .filter { ProjectSync.projectID(fromKey: $0) != nil }
                .sorted()
        } else {
            relevantKeys = keys.filter { ProjectSync.projectID(fromKey: $0) != nil }.sorted()
        }
        guard !relevantKeys.isEmpty else { return }
        let result = reconcile(remoteKeys: relevantKeys, uploadMissingLocal: false)
        applyReconciliation(result)
        _ = connectUnconnectedFoldersFromParents()
    }

    /// Requests iCloud key-value synchronization (for example on foreground resume).
    public func synchronizeSync() {
        keyValueStore?.synchronize()
    }

    private func reconcile(remoteKeys: [String], uploadMissingLocal: Bool) -> ReconciliationResult {
        guard let keyValueStore else {
            return ReconciliationResult(
                connectedProjects: connectedProjectsOnly(),
                syncState: syncState,
                connectedChanged: false,
                syncStateChanged: false,
                publishedRecords: [:])
        }

        let decoder = JSONDecoder()
        let oldUnconnectedIDs = Set(syncState.unconnectedProjects.map(\.id))
        let previousConnected = projects.filter { !oldUnconnectedIDs.contains($0.id) }
        var context = ReconciliationContext(
            connected: previousConnected,
            unconnected: syncState.unconnectedProjects,
            syncState: syncState)

        for key in remoteKeys {
            guard let id = ProjectSync.projectID(fromKey: key), context.processedIDs.insert(id).inserted else {
                continue
            }
            guard let data = keyValueStore.data(forKey: key),
                let record = try? decoder.decode(SyncedProjectRecord.self, from: data)
            else { continue }

            switch record {
            case .deleted(let deletedID, let deletedAt) where deletedID == id:
                reconcileDeletedRecord(id: id, key: key, deletedAt: deletedAt, context: &context)
            case .project(let remote) where remote.id == id:
                reconcileProjectRecord(id: id, key: key, remote: remote, context: &context)
            default:
                break
            }
        }

        if uploadMissingLocal {
            publishMissingLocalRecords(context: &context)
        }

        context.syncState.unconnectedProjects = context.unconnected
        return ReconciliationResult(
            connectedProjects: context.connected,
            syncState: context.syncState,
            connectedChanged: context.connected != previousConnected,
            syncStateChanged: context.syncState != syncState,
            publishedRecords: context.publishedRecords)
    }

    private func reconcileDeletedRecord(
        id: Project.ID,
        key: String,
        deletedAt: Date,
        context: inout ReconciliationContext
    ) {
        let existingConnected = context.connected.first { $0.id == id }
        let existingUnconnected = context.unconnected.first { $0.id == id }
        if existingConnected?.kind == .unsorted { return }

        let localUpdatedAt = context.syncState.metadata[id]?.updatedAt ?? .distantPast
        if deletedAt >= localUpdatedAt {
            context.connected.removeAll { $0.id == id }
            context.unconnected.removeAll { $0.id == id }
            context.syncState.metadata.removeValue(forKey: id)
            let recordedDeletion = context.syncState.deletions[id] ?? .distantPast
            if deletedAt > recordedDeletion {
                context.syncState.deletions[id] = deletedAt
            }
        } else if let local = existingConnected ?? existingUnconnected?.asLocalProject() {
            let folders = ProjectSync.syncedFolders(
                for: local, existingMetadata: context.syncState.metadata[id], iCloudDriveRoot: iCloudDriveRoot)
            let synced = ProjectSync.syncedProject(from: local, folders: folders, updatedAt: localUpdatedAt)
            context.publishedRecords[key] = .project(synced)
        }
    }

    private func reconcileProjectRecord(
        id: Project.ID,
        key: String,
        remote: SyncedProject,
        context: inout ReconciliationContext
    ) {
        if let localDeletedAt = context.syncState.deletions[id], localDeletedAt >= remote.updatedAt {
            if localDeletedAt > remote.updatedAt {
                context.publishedRecords[key] = .deleted(id: id, deletedAt: localDeletedAt)
            }
            return
        }

        let existingConnected = context.connected.first { $0.id == id }
        if existingConnected?.kind == .unsorted { return }
        let existingUnconnected = context.unconnected.first { $0.id == id }
        let local = existingConnected ?? existingUnconnected?.asLocalProject()
        let wasUnconnected = existingConnected == nil && existingUnconnected != nil

        let outcome = ProjectSync.merge(
            local: local,
            localMetadata: context.syncState.metadata[id],
            wasUnconnected: wasUnconnected,
            remote: remote,
            iCloudDriveRoot: iCloudDriveRoot)

        context.syncState.metadata[id] = outcome.metadata
        context.syncState.deletions.removeValue(forKey: id)
        applyMergeOutcome(outcome, to: &context)

        if outcome.shouldPublish {
            let synced = ProjectSync.syncedProject(
                from: outcome.project,
                folders: outcome.metadata.folders,
                updatedAt: outcome.metadata.updatedAt)
            context.publishedRecords[key] = .project(synced)
        }
    }

    private func applyMergeOutcome(_ outcome: ProjectSync.MergeOutcome, to context: inout ReconciliationContext) {
        let id = outcome.project.id
        if outcome.isUnconnected {
            context.connected.removeAll { $0.id == id }
            let synced = ProjectSync.syncedProject(
                from: outcome.project,
                folders: outcome.metadata.folders,
                updatedAt: outcome.metadata.updatedAt)
            if let idx = context.unconnected.firstIndex(where: { $0.id == id }) {
                context.unconnected[idx] = synced
            } else {
                context.unconnected.append(synced)
            }
        } else {
            context.unconnected.removeAll { $0.id == id }
            if let idx = context.connected.firstIndex(where: { $0.id == id }) {
                context.connected[idx] = outcome.project
            } else {
                context.connected.append(outcome.project)
            }
        }
    }

    private func publishMissingLocalRecords(context: inout ReconciliationContext) {
        let timestamp = now()
        for project in context.connected where project.kind == .standard && !context.processedIDs.contains(project.id) {
            if let deletedAt = context.syncState.deletions[project.id],
                deletedAt >= (context.syncState.metadata[project.id]?.updatedAt ?? .distantPast)
            {
                continue
            }
            let folders = ProjectSync.syncedFolders(
                for: project, existingMetadata: context.syncState.metadata[project.id],
                iCloudDriveRoot: iCloudDriveRoot)
            let updatedAt = context.syncState.metadata[project.id]?.updatedAt ?? timestamp
            if context.syncState.metadata[project.id] == nil {
                context.syncState.metadata[project.id] = ProjectSyncMetadata(
                    updatedAt: updatedAt,
                    lastSyncedDictionary: project.dictionary,
                    folders: folders)
            }
            let synced = ProjectSync.syncedProject(from: project, folders: folders, updatedAt: updatedAt)
            context.publishedRecords[ProjectSync.key(for: project.id)] = .project(synced)
        }
        for project in context.unconnected where !context.processedIDs.contains(project.id) {
            context.publishedRecords[ProjectSync.key(for: project.id)] = .project(project)
        }
        for (deletedID, deletedAt) in context.syncState.deletions where !context.processedIDs.contains(deletedID) {
            context.publishedRecords[ProjectSync.key(for: deletedID)] = .deleted(id: deletedID, deletedAt: deletedAt)
        }
    }

    private func applyReconciliation(_ result: ReconciliationResult) {
        do {
            if result.connectedChanged {
                try store.save(result.connectedProjects)
            }
            if result.syncStateChanged {
                try syncedStore.save(result.syncState)
            }
            syncState = result.syncState
            projects = Self.combine(
                connected: result.connectedProjects,
                unconnected: result.syncState.unconnectedProjects)
            lastError = nil
            publishSyncChanges(result.publishedRecords)
        } catch {
            let failure = LibraryError.saveFailed(error)
            lastError = failure
        }
    }

    private func connectedProjectsOnly() -> [Project] {
        let unconnectedIDs = Set(syncState.unconnectedProjects.map(\.id))
        return projects.filter { !unconnectedIDs.contains($0.id) }
    }

    static func combine(connected: [Project], unconnected: [SyncedProject]) -> [Project] {
        let connectedIDs = Set(connected.map(\.id))
        return connected + unconnected.filter { !connectedIDs.contains($0.id) }.map { $0.asLocalProject() }
    }
}
