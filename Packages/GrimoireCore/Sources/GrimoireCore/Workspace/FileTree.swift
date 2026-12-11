import Foundation

/// One entry in a project's file tree: a folder or a document.
public struct FileNode: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case folder
        case document
    }

    public var url: URL
    public var name: String
    public var kind: Kind
    /// Whether the document's contents are downloaded locally (false for evicted iCloud items).
    public var isDownloaded: Bool
    /// Folder contents, folders first. Always nil for documents, so the node drops
    /// straight into `OutlineGroup(children: \.children)`.
    public var children: [FileNode]?

    public var id: URL { url }
    public var isFolder: Bool { kind == .folder }

    /// The folders directly inside this node.
    public var subfolders: [FileNode] { (children ?? []).filter(\.isFolder) }
    /// The documents directly inside this node, without descending into subfolders.
    public var files: [FileNode] { (children ?? []).filter { !$0.isFolder } }

    public init(
        url: URL,
        name: String? = nil,
        kind: Kind,
        isDownloaded: Bool = true,
        children: [FileNode]? = nil
    ) {
        self.url = url
        self.name = name ?? url.lastPathComponent
        self.kind = kind
        self.isDownloaded = kind == .folder ? true : isDownloaded
        self.children = kind == .folder ? (children ?? []) : nil
    }

    /// Every document at or under this node, depth first.
    public var documents: [FileNode] {
        switch kind {
        case .document: [self]
        case .folder: (children ?? []).flatMap(\.documents)
        }
    }

    /// The node at `url`, searching this node and its descendants.
    public func node(at url: URL) -> FileNode? {
        if Self.canonicalURL(self.url) == Self.canonicalURL(url) { return self }
        for child in children ?? [] {
            if let found = child.node(at: url) { return found }
        }
        return nil
    }

    /// Marks the document matching `url` as downloaded, returning true when its status changed.
    mutating func markDownloaded(at url: URL) -> Bool {
        let target = Self.canonicalURL(url)
        switch kind {
        case .document:
            guard Self.canonicalURL(self.url) == target, !isDownloaded else { return false }
            isDownloaded = true
            return true
        case .folder:
            guard var current = children else { return false }
            for index in current.indices where current[index].markDownloaded(at: target) {
                children = current
                return true
            }
            return false
        }
    }

    private static func canonicalURL(_ url: URL) -> URL {
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        if resolved.path(percentEncoded: false) != url.standardizedFileURL.path(percentEncoded: false) {
            return resolved
        }
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        return parent.appending(path: url.lastPathComponent)
    }
}

/// How the sidebar orders a folder's contents.
public enum FileSort: String, Codable, CaseIterable, Sendable {
    /// A to Z, as Finder sorts names.
    case name
    /// Most recently modified first.
    case modified
    /// Most recently created first.
    case created
}

/// Which files the sidebar lists and in what order.
public struct FileListing: Hashable, Sendable {
    public var sort: FileSort
    public var foldersFirst: Bool
    /// Whether files and folders whose names start with a dot are listed.
    public var showsHiddenFiles: Bool

    public init(sort: FileSort = .name, foldersFirst: Bool = true, showsHiddenFiles: Bool = false) {
        self.sort = sort
        self.foldersFirst = foldersFirst
        self.showsHiddenFiles = showsHiddenFiles
    }
}

/// Lists the documents under a folder.
public struct FileScanner: Sendable {
    public var extensions: Set<String>
    /// Folder names never descended into, hidden files shown or not.
    public var skippedFolderNames: Set<String>
    public var listing: FileListing
    /// Optional override for checking whether a document URL is downloaded locally.
    public var isURLDownloaded: (@Sendable (URL) -> Bool)?

    private static let resourceKeys: [URLResourceKey] = [
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .isRegularFileKey,
        .contentModificationDateKey,
        .creationDateKey,
        .isUbiquitousItemKey,
        .ubiquitousItemDownloadingStatusKey,
    ]

    public init(
        extensions: Set<String> = GrimoireCore.documentExtensions,
        skippedFolderNames: Set<String> = ["node_modules", ".git", "DerivedData", ".build"],
        listing: FileListing = FileListing(),
        isURLDownloaded: (@Sendable (URL) -> Bool)? = nil
    ) {
        self.extensions = extensions
        self.skippedFolderNames = skippedFolderNames
        self.listing = listing
        self.isURLDownloaded = isURLDownloaded
    }

    public func isDocument(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    /// Returns whether `url` is downloaded locally (not `.icloud` or ubiquitous `.notDownloaded`).
    public static func isDownloaded(_ url: URL, values: URLResourceValues? = nil) -> Bool {
        let name = url.lastPathComponent
        if name.hasPrefix("."), name.hasSuffix(".icloud") { return false }
        let placeholder = url.deletingLastPathComponent().appending(path: ".\(name).icloud")
        if FileManager.default.fileExists(atPath: placeholder.path(percentEncoded: false)) { return false }
        let resolvedValues: URLResourceValues?
        if let values {
            resolvedValues = values
        } else {
            var fresh = url
            fresh.removeAllCachedResourceValues()
            resolvedValues = try? fresh.resourceValues(forKeys: [
                .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey,
            ])
        }
        if resolvedValues?.isUbiquitousItem == true,
            resolvedValues?.ubiquitousItemDownloadingStatus == .notDownloaded
        {
            return false
        }
        return true
    }

    /// The tree under `root`: the root's own node, with its documents and the folders that
    /// lead to them.
    ///
    /// A folder with no documents anywhere under it is left out, so code checkouts don't
    /// flood the tree. Empty folders stay, so a folder made from the tree shows up before
    /// it has anything in it.
    public func scan(_ root: URL) -> FileNode {
        scanAccessible(root) ?? FileNode(url: root, kind: .folder, children: [])
    }

    /// Scans `root`, or returns `nil` if `root` itself cannot be enumerated (e.g. lost or
    /// revoked folder access).
    public func scanAccessible(_ root: URL) -> FileNode? {
        let keys = Self.resourceKeys
        guard
            let entries = try? FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: keys, options: [])
        else { return nil }
        return FileNode(url: root, kind: .folder, children: buildChildren(from: entries, keys: keys) ?? [])
    }

    /// Children of `folder`, or nil when the folder should be pruned.
    private func scanChildren(of folder: URL) -> [FileNode]? {
        let keys = Self.resourceKeys
        guard
            let entries = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: keys, options: [])
        else { return nil }
        return buildChildren(from: entries, keys: keys)
    }

    private struct EntryScanState {
        var folders: [FileNode] = []
        var documents: [FileNode] = []
        var seenDocumentURLs: Set<URL> = []
        var dates: [URL: Date] = [:]
    }

    private func buildChildren(from entries: [URL], keys: [URLResourceKey]) -> [FileNode]? {
        if entries.isEmpty { return [] }

        var state = EntryScanState()
        for entry in entries {
            collectEntry(entry, keys: keys, state: &state)
        }
        let order = { (lhs: FileNode, rhs: FileNode) in Self.order(lhs, rhs, dates: state.dates) }
        let children =
            listing.foldersFirst
            ? state.folders.sorted(by: order) + state.documents.sorted(by: order)
            : (state.folders + state.documents).sorted(by: order)
        return children.isEmpty ? nil : children
    }

    private func collectEntry(_ entry: URL, keys: [URLResourceKey], state: inout EntryScanState) {
        let entryName = entry.lastPathComponent
        let placeholderTarget = Self.placeholderTargetURL(for: entry)
        if entryName.hasPrefix("."), placeholderTarget == nil, !listing.showsHiddenFiles { return }

        let values = try? entry.resourceValues(forKeys: Set(keys))
        if let placeholderTarget {
            collectPlaceholder(placeholderTarget, values: values, state: &state)
            return
        }
        recordSortDate(for: entry, values: values, into: &state.dates)
        if values?.isDirectory == true {
            guard values?.isSymbolicLink != true, !skippedFolderNames.contains(entryName),
                let children = scanChildren(of: entry)
            else { return }
            state.folders.append(FileNode(url: entry, kind: .folder, children: children))
        } else if isDocument(entry) {
            let normalized = entry.standardizedFileURL
            let isDownloaded = isURLDownloaded?(entry) ?? Self.isDownloaded(entry, values: values)
            if state.seenDocumentURLs.contains(normalized) {
                state.documents.removeAll { $0.url.standardizedFileURL == normalized }
            }
            state.seenDocumentURLs.insert(normalized)
            state.documents.append(FileNode(url: entry, kind: .document, isDownloaded: isDownloaded))
        }
    }

    private func collectPlaceholder(_ target: URL, values: URLResourceValues?, state: inout EntryScanState) {
        guard values?.isDirectory != true, isDocument(target),
            listing.showsHiddenFiles || !target.lastPathComponent.hasPrefix(".")
        else { return }
        guard state.seenDocumentURLs.insert(target.standardizedFileURL).inserted else { return }
        recordSortDate(for: target, values: values, into: &state.dates)
        state.documents.append(FileNode(url: target, kind: .document, isDownloaded: false))
    }

    private func recordSortDate(for url: URL, values: URLResourceValues?, into dates: inout [URL: Date]) {
        switch listing.sort {
        case .name: break
        case .modified: dates[url] = values?.contentModificationDate
        case .created: dates[url] = values?.creationDate
        }
    }

    private static func placeholderTargetURL(for entry: URL) -> URL? {
        let name = entry.lastPathComponent
        guard name.hasPrefix("."), name.hasSuffix(".icloud") else { return nil }
        let stripped = String(name.dropFirst().dropLast(".icloud".count))
        guard !stripped.isEmpty else { return nil }
        return entry.deletingLastPathComponent().appending(path: stripped)
    }

    /// Newest first when sorting by date, names breaking ties; A to Z otherwise.
    private static func order(_ lhs: FileNode, _ rhs: FileNode, dates: [URL: Date]) -> Bool {
        if let left = dates[lhs.url], let right = dates[rhs.url], left != right { return left > right }
        return finderOrder(lhs, rhs)
    }

    static func finderOrder(_ lhs: FileNode, _ rhs: FileNode) -> Bool {
        lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
