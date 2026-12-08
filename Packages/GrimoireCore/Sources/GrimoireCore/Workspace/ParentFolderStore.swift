import Foundation

/// A device-only security-scoped bookmark for a parent folder in iCloud Drive (such as the
/// iCloud Drive root or a shared ancestor folder), used to open descendant synced folders
/// automatically without prompting for each one. Never synced to iCloud key-value storage.
public struct ParentFolder: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    /// Path relative to the iCloud Drive root (`""` for the root itself, or `"Writing"`).
    public var iCloudRelativePath: String
    public var bookmark: Data
    public var lastKnownPath: String

    public init(id: UUID = UUID(), iCloudRelativePath: String, bookmark: Data, lastKnownPath: String) {
        self.id = id
        self.iCloudRelativePath = iCloudRelativePath
        self.bookmark = bookmark
        self.lastKnownPath = lastKnownPath
    }
}

/// Contents of the device-only `parent-folders.json` store.
public struct ParentFolderState: Codable, Equatable, Sendable {
    public var version: Int = 1
    public var parents: [ParentFolder] = []

    public init(version: Int = 1, parents: [ParentFolder] = []) {
        self.version = version
        self.parents = parents
    }
}

/// Reads and writes `parent-folders.json` separately from `projects.json` and
/// `synced-projects.json` so parent-folder access stays local to the device.
public struct ParentFolderStore: Sendable {
    public var fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static func alongside(_ projectStore: ProjectStore) -> ParentFolderStore {
        ParentFolderStore(
            fileURL: projectStore.fileURL.deletingLastPathComponent().appending(path: "parent-folders.json"))
    }

    public func load() throws -> ParentFolderState {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch CocoaError.fileReadNoSuchFile {
            return ParentFolderState()
        }
        let state = try JSONDecoder().decode(ParentFolderState.self, from: data)
        guard state.version == 1 else { throw ProjectStoreError.unsupportedVersion(state.version) }
        return state
    }

    public func save(_ state: ParentFolderState) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(state).write(to: fileURL, options: .atomic)
    }
}
