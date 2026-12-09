import Foundation
import Observation

/// Every project the user has made, saved to a `ProjectStore` after each change.
@MainActor @Observable
public final class ProjectLibrary {
    public internal(set) var projects: [Project]
    /// The last save or load failure, for the UI to surface.
    public var lastError: Error?
    /// A failed load blocks persistence until a successful retry, even if an alert is dismissed.
    public private(set) var loadError: Error?
    public var storageURL: URL { store.fileURL }

    let store: ProjectStore
    let syncedStore: SyncedProjectStore
    let parentStore: ParentFolderStore
    let keyValueStore: (any KeyValueStore)?
    let iCloudDriveRoot: URL?
    let now: @MainActor () -> Date
    var syncState: SyncedProjectState
    var parentState: ParentFolderState
    @ObservationIgnored private var syncObserverToken: AnyObject?

    public init(
        store: ProjectStore = .standard(),
        syncedStore: SyncedProjectStore? = nil,
        parentStore: ParentFolderStore? = nil,
        keyValueStore: (any KeyValueStore)? = nil,
        iCloudDriveRoot: URL? = nil,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.store = store
        self.syncedStore = syncedStore ?? .alongside(store)
        self.parentStore = parentStore ?? .alongside(store)
        self.keyValueStore = keyValueStore
        self.iCloudDriveRoot = iCloudDriveRoot
        self.now = now
        self.syncState = SyncedProjectState()
        self.parentState = ParentFolderState()
        do {
            let connected = try store.load()
            let loadedSyncState = try self.syncedStore.load()
            let loadedParentState = try self.parentStore.load()
            self.syncState = loadedSyncState
            self.parentState = loadedParentState
            self.projects = Self.combine(connected: connected, unconnected: loadedSyncState.unconnectedProjects)
            performInitialSync()
            _ = connectUnconnectedFoldersFromParents()
            startObservingExternalSync()
        } catch {
            projects = []
            loadError = error
            lastError = error
        }
    }

    /// Reload after the user repairs the stored file or restores a compatible backup.
    public func retryLoad() {
        do {
            let connected = try store.load()
            let loadedSyncState = try syncedStore.load()
            let loadedParentState = try parentStore.load()
            syncState = loadedSyncState
            parentState = loadedParentState
            projects = Self.combine(connected: connected, unconnected: loadedSyncState.unconnectedProjects)
            loadError = nil
            lastError = nil
            performInitialSync()
            _ = connectUnconnectedFoldersFromParents()
            startObservingExternalSync()
        } catch {
            loadError = error
            lastError = error
        }
    }

    public func project(_ id: Project.ID) -> Project? {
        projects.first { $0.id == id }
    }

    @discardableResult
    public func createProject(named name: String, icon: String = "book.closed", kind: ProjectKind = .standard)
        throws -> Project
    {
        let project = Project(name: name, icon: icon, kind: kind)
        try commit(projects + [project])
        return project
    }

    public func deleteProject(_ id: Project.ID) throws {
        guard let existing = project(id) else { throw LibraryError.unknownProject }
        guard existing.pendingLifecycleOperations.isEmpty else { throw LifecycleError.pendingRepair }
        try commit(projects.filter { $0.id != id }, deletedStandardProjectID: existing.kind == .standard ? id : nil)
    }

    /// Publishes the changed snapshot only after its atomic save succeeds. Synchronous
    /// MainActor isolation keeps edits from separate windows from interleaving across I/O.
    public func update(_ id: Project.ID, _ change: (inout Project) -> Void) throws {
        try update(id, caseSensitiveNames: LifecyclePath.volumeCaseSensitiveNames, change)
    }

    func update(_ id: Project.ID, caseSensitiveNames: (URL) -> Bool?, _ change: (inout Project) -> Void) throws {
        guard let index = projects.firstIndex(where: { $0.id == id }) else { throw LibraryError.unknownProject }
        var candidate = projects
        change(&candidate[index])
        try validatePendingLifecycleEdits(
            from: projects[index], to: candidate[index], caseSensitiveNames: caseSensitiveNames)
        try commit(candidate)
    }

    /// Binds a folder the user picked to the project. Binding a folder that's already
    /// there returns the existing root.
    @discardableResult
    public func bindFolder(_ url: URL, to projectID: Project.ID) throws -> FolderRoot {
        guard let project = project(projectID) else { throw LibraryError.unknownProject }
        let path = url.standardizedFileURL.path(percentEncoded: false)
        if let existing = project.roots.first(where: { $0.lastKnownPath == path }) {
            return existing
        }
        let relativePath = ICloudDrivePath.relativePath(for: url, iCloudDriveRoot: iCloudDriveRoot)
        let matchingSynced =
            relativePath.flatMap { path in
                unconnectedFolders(for: projectID).first { $0.iCloudRelativePath == path }
            }
        let root = FolderRoot(
            id: matchingSynced?.id ?? UUID(),
            name: url.lastPathComponent,
            alias: matchingSynced?.alias,
            bookmark: try FolderBookmark.make(for: url),
            lastKnownPath: path)
        try commitRootAddition(root, iCloudRelativePath: relativePath, in: projectID)
        if let relativePath {
            try? recordParentFolder(url: url, iCloudRelativePath: relativePath)
            _ = connectUnconnectedFoldersFromParents()
        }
        return root
    }

    public func unbindFolder(_ rootID: FolderRoot.ID, from projectID: Project.ID) throws {
        try requireRoot(rootID, in: projectID)
        try requireUnconfiguredRoot(rootID, in: projectID)
        try commitRootRemoval(rootID, from: projectID)
    }

    /// Gives a root a name of the user's own. An empty alias clears it, so the folder's
    /// name shows again.
    public func setAlias(_ alias: String, of rootID: FolderRoot.ID, in projectID: Project.ID) throws {
        try requireRoot(rootID, in: projectID)
        let trimmed = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        try update(projectID) { project in
            guard let index = project.roots.firstIndex(where: { $0.id == rootID }) else { return }
            project.roots[index].alias = trimmed.isEmpty ? nil : trimmed
        }
    }

    /// Stores a fresh bookmark for a root: after the user re-grants access, or when a
    /// stale bookmark was recreated.
    public func replaceBookmark(of rootID: FolderRoot.ID, in projectID: Project.ID, with url: URL) throws {
        try requireRoot(rootID, in: projectID)
        let bookmark = try FolderBookmark.make(for: url)
        let relativePath = ICloudDrivePath.relativePath(for: url, iCloudDriveRoot: iCloudDriveRoot)
        try commitBookmarkReplacement(
            of: rootID, in: projectID, bookmark: bookmark, url: url, iCloudRelativePath: relativePath)
        if let relativePath {
            try? recordParentFolder(url: url, iCloudRelativePath: relativePath)
            _ = connectUnconnectedFoldersFromParents()
        }
    }

    private func requireRoot(_ rootID: FolderRoot.ID, in projectID: Project.ID) throws {
        guard let project = project(projectID) else { throw LibraryError.unknownProject }
        guard project.root(rootID) != nil else { throw LibraryError.unknownRoot }
    }

    /// Keeps the load guard and the single atomic-write/publication boundary shared by
    /// project edits and the first loose-file placement into a new Unsorted project.
    func commit(
        _ candidate: [Project],
        deletedStandardProjectID: Project.ID? = nil,
        preparedSyncState: SyncedProjectState? = nil
    ) throws {
        if let loadError {
            lastError = loadError
            throw loadError
        }
        let plan = prepareCommit(
            candidate: candidate,
            deletedStandardProjectID: deletedStandardProjectID,
            preparedSyncState: preparedSyncState)
        do {
            if plan.saveProjectsStore {
                try store.save(plan.connectedProjects)
            }
            if plan.saveSyncedStore {
                try syncedStore.save(plan.syncState)
            }
            projects = candidate
            syncState = plan.syncState
            lastError = nil
            publishSyncChanges(plan.publishedRecords)
        } catch {
            let failure = LibraryError.saveFailed(error)
            lastError = failure
            throw failure
        }
    }

    private func startObservingExternalSync() {
        syncObserverToken = keyValueStore?.observeExternalChanges { [weak self] keys in
            self?.applyExternalSyncChanges(keys: keys)
        }
    }
}

public enum LibraryError: LocalizedError {
    case unknownProject
    case unknownRoot
    case unknownLooseFile
    case parentFolderNotMatched
    case saveFailed(any Error)

    public var errorDescription: String? {
        switch self {
        case .unknownProject: String(localized: "That project no longer exists.")
        case .unknownRoot: String(localized: "That project folder no longer exists in the project.")
        case .unknownLooseFile: String(localized: "That loose file no longer exists in the project.")
        case .parentFolderNotMatched:
            String(
                localized:
                    """
                    That folder doesn’t contain any of the project’s iCloud Drive folders. Choose iCloud Drive or a \
                    parent folder that holds them.
                    """
            )
        case .saveFailed(let error):
            String(localized: "Project changes weren’t saved. Check access to the projects file and try again.")
                + "\n" + error.localizedDescription
        }
    }
}
