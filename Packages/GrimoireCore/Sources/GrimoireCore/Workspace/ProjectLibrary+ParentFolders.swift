import Foundation

extension ProjectLibrary {
    private struct ResolvedParent {
        let relativePath: String
        let url: URL
        let accessing: Bool
    }

    private struct ParentMatch {
        let parent: ParentFolder
        let suffix: String
        let depth: Int
    }

    /// Device-only parent folder bookmarks currently saved on this device.
    public var parentFolders: [ParentFolder] { parentState.parents }

    /// Records a parent folder bookmark on this device and connects any matching unconnected
    /// synced folders across all projects. Returns the number of folders connected.
    @discardableResult
    public func grantParentFolderAccess(_ url: URL, iCloudRelativePath: String? = nil) throws -> Int {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard isAccessibleDirectory(url) else {
            throw CocoaError(.fileReadNoPermission, userInfo: [NSFilePathErrorKey: url.path(percentEncoded: false)])
        }

        let resolvedPath =
            iCloudRelativePath
            ?? ICloudDrivePath.relativePath(for: url, iCloudDriveRoot: iCloudDriveRoot)
            ?? inferParentRelativePath(for: url, matching: allUnconnectedICloudFolders())
        guard let resolvedPath else {
            throw LibraryError.parentFolderNotMatched
        }

        try recordParentFolder(url: url, iCloudRelativePath: resolvedPath)
        return connectUnconnectedFoldersFromParents()
    }

    /// Automatically connects any unconnected synced folders whose `iCloudRelativePath` exists
    /// under a saved device-only parent folder bookmark. Returns the number of folders connected.
    @discardableResult
    public func connectUnconnectedFoldersFromParents() -> Int {
        guard loadError == nil, !parentState.parents.isEmpty else { return 0 }
        let resolvedParents = resolveStoredParents()
        defer {
            for entry in resolvedParents where entry.accessing {
                entry.url.stopAccessingSecurityScopedResource()
            }
        }
        guard !resolvedParents.isEmpty else { return 0 }

        var connectedCount = 0
        for project in projects {
            connectedCount += connectMatchingFolders(in: project.id, using: resolvedParents)
        }
        return connectedCount
    }

    private func resolveStoredParents() -> [ResolvedParent] {
        let sortedParents = parentState.parents.sorted {
            ICloudDrivePath.components(of: $0.iCloudRelativePath).count
                > ICloudDrivePath.components(of: $1.iCloudRelativePath).count
        }
        var resolvedParents: [ResolvedParent] = []
        for parent in sortedParents {
            guard let resolved = try? FolderBookmark.resolve(parent.bookmark) else { continue }
            let accessing = resolved.url.startAccessingSecurityScopedResource()
            if resolved.isStale {
                try? refreshParentBookmark(id: parent.id, url: resolved.url)
            }
            if isAccessibleDirectory(resolved.url) {
                resolvedParents.append(
                    ResolvedParent(
                        relativePath: parent.iCloudRelativePath, url: resolved.url, accessing: accessing))
            } else if accessing {
                resolved.url.stopAccessingSecurityScopedResource()
            }
        }
        return resolvedParents
    }

    private func connectMatchingFolders(in projectID: Project.ID, using resolvedParents: [ResolvedParent]) -> Int {
        var count = 0
        for syncedFolder in unconnectedFolders(for: projectID) {
            guard let targetRelativePath = syncedFolder.iCloudRelativePath else { continue }
            for parent in resolvedParents {
                guard
                    let suffix = ICloudDrivePath.descendantRelativePath(
                        from: parent.relativePath, to: targetRelativePath)
                else { continue }
                let descendantURL =
                    suffix.isEmpty
                    ? parent.url
                    : parent.url.appending(path: suffix, directoryHint: .isDirectory)
                guard isAccessibleDirectory(descendantURL) else { continue }
                let bookmark = (try? FolderBookmark.make(for: descendantURL)) ?? Data()
                let root = FolderRoot(
                    id: syncedFolder.id,
                    name: descendantURL.lastPathComponent,
                    alias: syncedFolder.alias,
                    bookmark: bookmark,
                    lastKnownPath: descendantURL.standardizedFileURL.path(percentEncoded: false))
                if (try? commitRootAddition(root, iCloudRelativePath: targetRelativePath, in: projectID)) != nil {
                    count += 1
                    break
                }
            }
        }
        return count
    }

    /// Resolves `rootID` through a saved parent folder bookmark when its own bookmark cannot
    /// be resolved or lacks direct sandbox permission after relaunch. The caller owns stopping
    /// security-scoped access on `parentAccessURL`.
    func resolveParentAccess(
        for rootID: FolderRoot.ID,
        in projectID: Project.ID
    ) -> (url: URL, parentAccessURL: URL?)? {
        guard let targetRelativePath = iCloudRelativePath(for: rootID, in: projectID) else { return nil }
        let matchingParents = parentState.parents
            .compactMap { parent -> ParentMatch? in
                guard
                    let suffix = ICloudDrivePath.descendantRelativePath(
                        from: parent.iCloudRelativePath, to: targetRelativePath)
                else { return nil }
                return ParentMatch(
                    parent: parent, suffix: suffix,
                    depth: ICloudDrivePath.components(of: parent.iCloudRelativePath).count)
            }
            .sorted { $0.depth > $1.depth }

        for entry in matchingParents {
            guard let resolved = try? FolderBookmark.resolve(entry.parent.bookmark) else { continue }
            let accessing = resolved.url.startAccessingSecurityScopedResource()
            if resolved.isStale {
                try? refreshParentBookmark(id: entry.parent.id, url: resolved.url)
            }
            let descendantURL =
                entry.suffix.isEmpty
                ? resolved.url
                : resolved.url.appending(path: entry.suffix, directoryHint: .isDirectory)
            if isAccessibleDirectory(descendantURL) {
                return (descendantURL, accessing ? resolved.url : nil)
            }
            if accessing { resolved.url.stopAccessingSecurityScopedResource() }
        }
        return nil
    }

    func recordParentFolder(url: URL, iCloudRelativePath: String) throws {
        let bookmark = try FolderBookmark.make(for: url)
        let path = url.standardizedFileURL.path(percentEncoded: false)
        var nextState = parentState
        if let index = nextState.parents.firstIndex(where: {
            $0.iCloudRelativePath == iCloudRelativePath || $0.lastKnownPath == path
        }) {
            nextState.parents[index].iCloudRelativePath = iCloudRelativePath
            nextState.parents[index].bookmark = bookmark
            nextState.parents[index].lastKnownPath = path
        } else {
            nextState.parents.append(
                ParentFolder(iCloudRelativePath: iCloudRelativePath, bookmark: bookmark, lastKnownPath: path))
        }
        try parentStore.save(nextState)
        parentState = nextState
    }

    private func refreshParentBookmark(id: UUID, url: URL) throws {
        guard let index = parentState.parents.firstIndex(where: { $0.id == id }) else { return }
        let bookmark = try FolderBookmark.make(for: url)
        var nextState = parentState
        nextState.parents[index].bookmark = bookmark
        nextState.parents[index].lastKnownPath = url.standardizedFileURL.path(percentEncoded: false)
        try parentStore.save(nextState)
        parentState = nextState
    }

    func inferParentRelativePath(for url: URL, matching folders: [SyncedFolder]) -> String? {
        let urlComponents = url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let candidates = Set(folders.compactMap(\.iCloudRelativePath)).sorted()
        var bestMatch: (path: String, prefixLength: Int)?

        for targetRelativePath in candidates {
            let parts = ICloudDrivePath.components(of: targetRelativePath)
            for prefixLength in stride(from: parts.count, through: 0, by: -1) {
                let prefix = Array(parts.prefix(prefixLength))
                if prefixLength > 0 {
                    guard urlComponents.count >= prefixLength,
                        Array(urlComponents.suffix(prefixLength)) == prefix
                    else { continue }
                }
                let suffix = Array(parts.dropFirst(prefixLength))
                let descendantURL =
                    suffix.isEmpty
                    ? url
                    : url.appending(path: suffix.joined(separator: "/"), directoryHint: .isDirectory)
                guard isAccessibleDirectory(descendantURL) else { continue }
                let relative = prefix.joined(separator: "/")
                if bestMatch == nil || prefixLength > bestMatch!.prefixLength {
                    bestMatch = (relative, prefixLength)
                }
                break
            }
        }
        return bestMatch?.path
    }

    private func allUnconnectedICloudFolders() -> [SyncedFolder] {
        projects.flatMap { unconnectedFolders(for: $0.id) }.filter { $0.iCloudRelativePath != nil }
    }

    func isAccessibleDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory),
            isDirectory.boolValue
        else { return false }
        return (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: []))
            != nil
    }
}
