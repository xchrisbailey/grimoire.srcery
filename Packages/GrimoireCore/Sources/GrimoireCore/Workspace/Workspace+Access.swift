import Foundation

extension Workspace {
    func openRoot(_ root: FolderRoot) -> BoundFolder {
        var folder = BoundFolder(root: root, status: .needsAccess)
        guard let resolvedURL = resolveRootURL(for: &folder, root: root) else {
            return folder
        }
        folder.url = resolvedURL
        templateRootIdentities[root.id] = try? LifecycleIdentity(resolvedURL.resolvingSymlinksInPath())
        folder.status = .loading
        let id = root.id
        if !isSuspended {
            startWatching(id, url: resolvedURL)
            // `folders` may not hold this folder yet; scan once it's in place.
            Task { [weak self] in self?.refresh(id) }
        }
        return folder
    }

    func startWatching(_ rootID: FolderRoot.ID, url: URL) {
        watchers[rootID]?.stop()
        watchers[rootID] = FolderWatcher(url: url) { [weak self] _ in
            Task { @MainActor in self?.refresh(rootID) }
        }
    }

    private func resolveRootURL(for folder: inout BoundFolder, root: FolderRoot) -> URL? {
        if !root.bookmark.isEmpty, let resolved = try? FolderBookmark.resolve(root.bookmark) {
            let url = resolved.url
            let accessing = url.startAccessingSecurityScopedResource()
            if library.isAccessibleDirectory(url) {
                if accessing { accessed[root.id] = url }
                refreshRootBookmarkIfNeeded(for: &folder, resolved: resolved)
                return url
            }
            if accessing { url.stopAccessingSecurityScopedResource() }
        }
        guard let parentResolved = library.resolveParentAccess(for: root.id, in: projectID) else {
            return nil
        }
        if let parentAccessURL = parentResolved.parentAccessURL {
            accessedParents[root.id] = parentAccessURL
        }
        return parentResolved.url
    }

    /// Resolves a loose file's bookmark and holds access to where it points. Access already
    /// held to the same place is kept, since a window may be saving to it; access to a file
    /// that can't be found is kept too, so its window can still try.
    func resolveLooseFile(_ file: LooseFile) -> BoundFile {
        var bound = BoundFile(file: file, status: .unavailable)
        guard let resolved = try? FolderBookmark.resolve(file.bookmark) else { return bound }
        let url = resolved.url
        let held = accessedFiles[file.id]
        let holdsIt = held.map { FileIdentity.same($0, url) } ?? false
        let accessing = holdsIt ? false : url.startAccessingSecurityScopedResource()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory),
            !isDirectory.boolValue
        else {
            if accessing { url.stopAccessingSecurityScopedResource() }
            return bound
        }
        if !holdsIt {
            held?.stopAccessingSecurityScopedResource()
            accessedFiles[file.id] = accessing ? url : nil
        }
        if resolved.isStale {
            do {
                try library.replaceBookmark(ofLooseFile: file.id, in: projectID, with: url)
            } catch {
                lastError = error
            }
            bound.file = project?.looseFiles.first { $0.id == file.id } ?? file
        }
        bound.url = url
        bound.status = .available
        return bound
    }

    private func refreshRootBookmarkIfNeeded(for folder: inout BoundFolder, resolved: FolderBookmark.Resolved) {
        let resolvedPath = resolved.url.standardizedFileURL.path(percentEncoded: false)
        let needsUpdate =
            resolved.isStale
            || (resolvedPath != folder.root.lastKnownPath && project?.pendingLifecycleOperations.isEmpty == true)
        guard needsUpdate else { return }
        do {
            try library.replaceBookmark(of: folder.id, in: projectID, with: resolved.url)
            lastError = nil
        } catch {
            lastError = error
        }
        folder.root = project?.root(folder.id) ?? folder.root
    }

    /// Rescans one folder now, for example after a file operation.
    public func refresh(_ rootID: FolderRoot.ID) {
        guard !isSuspended else { return }
        guard let url = folders.first(where: { $0.id == rootID })?.url else { return }
        scans[rootID]?.cancel()
        let scanner = scanner
        let previousTree = folders.first(where: { $0.id == rootID })?.tree
        let grace = evictionRescanGracePeriod
        scans[rootID] = Task { [weak self] in
            var tree = await Task.detached(priority: .userInitiated) { scanner.scanAccessible(url) }.value
            guard !Task.isCancelled, let self, let index = self.folders.firstIndex(where: { $0.id == rootID })
            else { return }
            if let currentTree = tree, let previousTree, grace > .zero {
                let missing = previousTree.documents.filter { currentTree.node(at: $0.url) == nil }
                if !missing.isEmpty {
                    tree = await Self.rescanAfterTransientEviction(
                        rootURL: url,
                        scanner: scanner,
                        missingDocuments: missing,
                        initialTree: currentTree,
                        gracePeriod: grace)
                    guard !Task.isCancelled, let refreshedIndex = self.folders.firstIndex(where: { $0.id == rootID })
                    else { return }
                    self.applyScanResult(tree, at: refreshedIndex, rootID: rootID)
                    return
                }
            }
            self.applyScanResult(tree, at: index, rootID: rootID)
        }
    }

    public func refreshAll() {
        for folder in folders { refresh(folder.id) }
    }

    func applyScanResult(_ tree: FileNode?, at index: Int, rootID: FolderRoot.ID) {
        guard let tree else {
            release(rootID)
            folders[index].status = .needsAccess
            folders[index].url = nil
            folders[index].tree = nil
            scanCount += 1
            return
        }
        folders[index].tree = tree
        folders[index].status = .available
        refreshTemplateAssignments()
        scanCount += 1
    }

    static func rescanAfterTransientEviction(
        rootURL: URL,
        scanner: FileScanner,
        missingDocuments: [FileNode],
        initialTree: FileNode,
        gracePeriod: Duration
    ) async -> FileNode? {
        var latestTree: FileNode? = initialTree
        let deadline = ContinuousClock.now + gracePeriod
        while ContinuousClock.now < deadline {
            let remaining = deadline - ContinuousClock.now
            let step = min(remaining, .milliseconds(25))
            if step > .zero {
                try? await Task.sleep(for: step)
            }
            guard !Task.isCancelled else { return latestTree }
            let rescanned = await Task.detached(priority: .userInitiated) { scanner.scanAccessible(rootURL) }.value
            guard let rescanned else { return nil }
            latestTree = rescanned
            if missingDocuments.allSatisfy({ rescanned.node(at: $0.url) != nil }) {
                return rescanned
            }
        }
        return latestTree
    }

    /// Optional override for checking whether a document URL is downloaded locally.
    public var isURLDownloaded: (@Sendable (URL) -> Bool)? {
        get { scanner.isURLDownloaded }
        set { scanner.isURLDownloaded = newValue }
    }

    /// Looks up the `FileNode` for `url` in the workspace's scanned folder trees.
    public func node(at url: URL) -> FileNode? {
        for folder in folders {
            if let found = folder.tree?.node(at: url) { return found }
        }
        return nil
    }

    /// Marks the node at `url` as downloaded in the scanned trees, returning true if it changed.
    @discardableResult
    public func markDownloaded(_ url: URL) -> Bool {
        for index in folders.indices where folders[index].tree?.markDownloaded(at: url) == true {
            return true
        }
        return false
    }
}

/// A bound folder as this workspace sees it.
public struct BoundFolder: Identifiable, Sendable {
    public enum Status: Equatable, Sendable {
        case loading
        case available
        /// The bookmark no longer resolves, or the folder is gone. The user needs to
        /// pick it again (`regrantAccess`).
        case needsAccess
    }

    public var root: FolderRoot
    public var status: Status
    /// Where the bookmark resolved to.
    public var url: URL?
    public var tree: FileNode?

    public var id: FolderRoot.ID { root.id }
}

/// A loose file as this workspace sees it.
public struct BoundFile: Identifiable, Sendable {
    public enum Status: Equatable, Sendable {
        case available
        /// The bookmark no longer resolves, or the file is gone. It can only be removed
        /// from the list.
        case unavailable
    }

    public var file: LooseFile
    public var status: Status
    /// Where the bookmark resolved to.
    public var url: URL?

    public var id: LooseFile.ID { file.id }
    /// The file's name, from where it resolved or where it was last seen.
    public var name: String { url?.lastPathComponent ?? file.name }
}
