import Foundation

/// Computes and resolves folder paths relative to the iCloud Drive root (`com~apple~CloudDocs`).
public enum ICloudDrivePath {
    /// Returns the slash-separated path of `url` relative to `iCloudDriveRoot` (or
    /// `Mobile Documents/com~apple~CloudDocs` when nil), `""` for the iCloud Drive root
    /// itself, or `nil` when `url` is outside iCloud Drive.
    public static func relativePath(for url: URL, iCloudDriveRoot: URL? = nil) -> String? {
        let target = canonicalComponents(of: url)
        if let iCloudDriveRoot {
            let root = canonicalComponents(of: iCloudDriveRoot)
            guard !root.isEmpty, target.starts(with: root) else { return nil }
            return target.dropFirst(root.count).joined(separator: "/")
        }
        if let index = target.firstIndex(of: "Mobile Documents"),
            index + 1 < target.count,
            target[index + 1] == "com~apple~CloudDocs"
        {
            return target.dropFirst(index + 2).joined(separator: "/")
        }
        if let fpIndex = target.firstIndex(of: "com.apple.CloudDocs.iCloudDriveFileProvider"),
            fpIndex + 1 < target.count
        {
            return target.dropFirst(fpIndex + 2).joined(separator: "/")
        }
        return nil
    }

    /// Returns the slash-separated suffix from `parentRelativePath` to `targetRelativePath`,
    /// `""` when they are identical, or `nil` when `parentRelativePath` is not an ancestor.
    public static func descendantRelativePath(
        from parentRelativePath: String,
        to targetRelativePath: String
    ) -> String? {
        let parentComponents = components(of: parentRelativePath)
        let targetComponents = components(of: targetRelativePath)
        guard targetComponents.starts(with: parentComponents) else { return nil }
        return targetComponents.dropFirst(parentComponents.count).joined(separator: "/")
    }

    static func components(of relativePath: String) -> [String] {
        relativePath.split(separator: "/").map(String.init)
    }

    /// Best-effort URL for `relativePath` inside `iCloudDriveRoot` (or the local Mac's
    /// `~/Library/Mobile Documents/com~apple~CloudDocs`), for hinting folder pickers.
    public static func suggestedURL(forRelativePath relativePath: String, iCloudDriveRoot: URL? = nil) -> URL? {
        let root: URL
        if let iCloudDriveRoot {
            root = iCloudDriveRoot
        } else {
            let home: URL
            if let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir {
                home = URL(
                    filePath: String(decoding: Data(bytes: dir, count: strlen(dir)), as: UTF8.self),
                    directoryHint: .isDirectory)
            } else {
                home = URL.homeDirectory
            }
            root = home.appending(path: "Library/Mobile Documents/com~apple~CloudDocs", directoryHint: .isDirectory)
        }
        return relativePath.isEmpty ? root : root.appending(path: relativePath, directoryHint: .isDirectory)
    }

    private static func canonicalComponents(of url: URL) -> [String] {
        url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
    }
}

/// Shareable descriptor for one project folder, free of device-local bookmarks and paths.
public struct SyncedFolder: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var alias: String?
    public var iCloudRelativePath: String?

    public init(id: UUID, name: String, alias: String? = nil, iCloudRelativePath: String? = nil) {
        self.id = id
        self.name = name
        self.alias = alias
        self.iCloudRelativePath = iCloudRelativePath
    }

    public var displayName: String { alias ?? name }
}

/// Shareable template assignment without its device-local `state` (`active`/`unresolved`).
public struct SyncedTemplateAssignment: Codable, Hashable, Sendable {
    public var owner: FileReference
    public var choice: FolderTemplateAssignment.Choice

    public init(owner: FileReference, choice: FolderTemplateAssignment.Choice) {
        self.owner = owner
        self.choice = choice
    }

    init(_ assignment: FolderTemplateAssignment) {
        self.owner = assignment.owner
        self.choice = assignment.choice
    }

    private enum CodingKeys: String, CodingKey { case owner, mode, source }
    private enum Mode: String, Codable { case useSource, noTemplate }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        owner = try container.decode(FileReference.self, forKey: .owner)
        switch try container.decode(Mode.self, forKey: .mode) {
        case .useSource:
            choice = .useSource(try container.decode(FileReference.self, forKey: .source))
        case .noTemplate:
            choice = .noTemplate
        }
        try FolderTemplateAssignment(owner: owner, choice: choice, state: .active).validate()
    }

    public func encode(to encoder: Encoder) throws {
        try FolderTemplateAssignment(owner: owner, choice: choice, state: .active).validate()
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(owner, forKey: .owner)
        switch choice {
        case .useSource(let source):
            try container.encode(Mode.useSource, forKey: .mode)
            try container.encode(source, forKey: .source)
        case .noTemplate:
            try container.encode(Mode.noTemplate, forKey: .mode)
        }
    }
}

/// Canonical snapshot of all shared fields of a project (used to detect whether an edit
/// touched shared fields vs device-only fields).
public struct SharedProjectSnapshot: Codable, Equatable, Sendable {
    public var name: String
    public var icon: String
    public var color: ProjectColor
    public var overrides: ProjectOverrides
    public var dictionary: [String]
    public var folders: [SyncedFolder]
    public var templateAssignments: [SyncedTemplateAssignment]

    public init(
        name: String,
        icon: String,
        color: ProjectColor,
        overrides: ProjectOverrides,
        dictionary: [String],
        folders: [SyncedFolder],
        templateAssignments: [SyncedTemplateAssignment]
    ) {
        self.name = name
        self.icon = icon
        self.color = color
        self.overrides = overrides
        self.dictionary = dictionary
        self.folders = folders
        self.templateAssignments = templateAssignments
    }
}

/// Wire payload for one synced project in iCloud key-value storage.
public struct SyncedProject: Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var icon: String
    public var color: ProjectColor
    public var overrides: ProjectOverrides
    public var dictionary: [String]
    public var folders: [SyncedFolder]
    public var templateAssignments: [SyncedTemplateAssignment]
    public var updatedAt: Date

    public init(
        id: UUID,
        name: String,
        icon: String,
        color: ProjectColor,
        overrides: ProjectOverrides,
        dictionary: [String],
        folders: [SyncedFolder],
        templateAssignments: [SyncedTemplateAssignment],
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.color = color
        self.overrides = overrides
        self.dictionary = dictionary
        self.folders = folders
        self.templateAssignments = templateAssignments
        self.updatedAt = updatedAt
    }

    public var snapshot: SharedProjectSnapshot {
        SharedProjectSnapshot(
            name: name, icon: icon, color: color, overrides: overrides, dictionary: dictionary,
            folders: folders, templateAssignments: templateAssignments)
    }

    func asLocalProject(existing: Project? = nil) -> Project {
        let mergedAssignments: [FolderTemplateAssignment] = templateAssignments.map { synced in
            let priorState =
                existing?.templateAssignments.first(where: {
                    $0.owner == synced.owner && $0.choice == synced.choice
                })?.state ?? .active
            return FolderTemplateAssignment(owner: synced.owner, choice: synced.choice, state: priorState)
        }
        return Project(
            id: id,
            name: name,
            icon: icon,
            color: color,
            roots: existing?.roots ?? [],
            looseFiles: existing?.looseFiles ?? [],
            kind: .standard,
            lastOpenedFile: existing?.lastOpenedFile,
            expandedFolders: existing?.expandedFolders ?? [],
            overrides: overrides,
            dictionary: dictionary,
            templateAssignments: mergedAssignments)
    }
}

/// Wire payload stored under `"project.<UUID>"` in iCloud key-value storage.
public enum SyncedProjectRecord: Codable, Equatable, Sendable {
    case project(SyncedProject)
    case deleted(id: UUID, deletedAt: Date)

    private enum CodingKeys: String, CodingKey { case kind, project, id, deletedAt }
    private enum Kind: String, Codable { case project, deleted }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .project:
            self = .project(try container.decode(SyncedProject.self, forKey: .project))
        case .deleted:
            self = .deleted(
                id: try container.decode(UUID.self, forKey: .id),
                deletedAt: try container.decode(Date.self, forKey: .deletedAt))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .project(let synced):
            try container.encode(Kind.project, forKey: .kind)
            try container.encode(synced, forKey: .project)
        case .deleted(let id, let deletedAt):
            try container.encode(Kind.deleted, forKey: .kind)
            try container.encode(id, forKey: .id)
            try container.encode(deletedAt, forKey: .deletedAt)
        }
    }
}

/// Per-project local sync state stored alongside `synced-projects.json` (never in `projects.json`).
public struct ProjectSyncMetadata: Codable, Equatable, Sendable {
    public var updatedAt: Date
    public var lastSyncedDictionary: [String]?
    public var folders: [SyncedFolder]

    public init(updatedAt: Date, lastSyncedDictionary: [String]? = nil, folders: [SyncedFolder] = []) {
        self.updatedAt = updatedAt
        self.lastSyncedDictionary = lastSyncedDictionary
        self.folders = folders
    }
}

/// Contents of the separate `synced-projects.json` store.
public struct SyncedProjectState: Codable, Equatable, Sendable {
    public var version: Int = 1
    /// Projects synced from another device that do not yet have any folders connected locally.
    public var unconnectedProjects: [SyncedProject] = []
    /// Sync metadata for every synced project (both connected and unconnected).
    public var metadata: [UUID: ProjectSyncMetadata] = [:]
    /// Deletion markers known locally, keyed by project ID.
    public var deletions: [UUID: Date] = [:]

    public init(
        version: Int = 1,
        unconnectedProjects: [SyncedProject] = [],
        metadata: [UUID: ProjectSyncMetadata] = [:],
        deletions: [UUID: Date] = [:]
    ) {
        self.version = version
        self.unconnectedProjects = unconnectedProjects
        self.metadata = metadata
        self.deletions = deletions
    }
}

/// Reads and writes `synced-projects.json` separately from `projects.json` so rolling back
/// to an older release never encounters bookmark-less folders or new keys in `projects.json`.
public struct SyncedProjectStore: Sendable {
    public var fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static func alongside(_ projectStore: ProjectStore) -> SyncedProjectStore {
        SyncedProjectStore(
            fileURL: projectStore.fileURL.deletingLastPathComponent().appending(path: "synced-projects.json"))
    }

    public static func standard(bundleIdentifier: String = Bundle.main.bundleIdentifier ?? "computer.srcery.grimoire")
        -> SyncedProjectStore
    {
        alongside(.standard(bundleIdentifier: bundleIdentifier))
    }

    public func load() throws -> SyncedProjectState {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch CocoaError.fileReadNoSuchFile {
            return SyncedProjectState()
        }
        let state = try JSONDecoder().decode(SyncedProjectState.self, from: data)
        guard state.version == 1 else { throw ProjectStoreError.unsupportedVersion(state.version) }
        return state
    }

    public func save(_ state: SyncedProjectState) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(state).write(to: fileURL, options: .atomic)
    }
}
