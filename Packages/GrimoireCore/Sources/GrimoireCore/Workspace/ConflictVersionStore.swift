import Foundation

/// One unresolved conflict version of a file (for example from iCloud Drive).
public struct FileConflictVersion: Identifiable, Hashable, Sendable {
    public let id: String
    public let text: String
    public let modificationDate: Date?
    public let savingComputerName: String?

    public init(
        id: String,
        text: String,
        modificationDate: Date? = nil,
        savingComputerName: String? = nil
    ) {
        self.id = id
        self.text = text
        self.modificationDate = modificationDate
        self.savingComputerName = savingComputerName
    }
}

/// Reads and resolves unresolved file-provider conflict versions for a document URL.
public protocol ConflictVersionStore: Sendable {
    func unresolvedVersions(of url: URL) async -> [FileConflictVersion]
    func resolve(_ versionIDs: Set<String>, of url: URL, filePresenter: (any NSFilePresenter & Sendable)?) async throws
}

/// Production `ConflictVersionStore` backed by `NSFileVersion` and `FileCoordination`.
public struct FileVersionConflictStore: ConflictVersionStore {
    public init() {}

    public func unresolvedVersions(of url: URL) async -> [FileConflictVersion] {
        let descriptors: [VersionDescriptor] = await Task.detached(priority: .userInitiated) {
            let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []
            return versions.map { version in
                VersionDescriptor(
                    id: version.url.absoluteString,
                    versionURL: version.url,
                    modificationDate: version.modificationDate,
                    savingComputerName: version.localizedNameOfSavingComputer
                )
            }
        }.value

        var loaded: [FileConflictVersion] = []
        loaded.reserveCapacity(descriptors.count)
        for item in descriptors {
            guard let text = try? await FileCoordination.readText(from: item.versionURL) else {
                continue
            }
            loaded.append(
                FileConflictVersion(
                    id: item.id,
                    text: text,
                    modificationDate: item.modificationDate,
                    savingComputerName: item.savingComputerName
                )
            )
        }
        return loaded
    }

    public func resolve(
        _ versionIDs: Set<String>, of url: URL, filePresenter: (any NSFilePresenter & Sendable)?
    ) async throws {
        guard !versionIDs.isEmpty else { return }
        try await FileCoordination.coordinateWrite(
            at: url,
            options: .forMerging,
            filePresenter: filePresenter
        ) { actualURL in
            let versions =
                NSFileVersion.unresolvedConflictVersionsOfItem(at: actualURL)
                ?? NSFileVersion.unresolvedConflictVersionsOfItem(at: url)
                ?? []
            for version in versions where versionIDs.contains(version.url.absoluteString) {
                version.isResolved = true
                try version.remove()
            }
        }
    }
}

private struct VersionDescriptor: Sendable {
    let id: String
    let versionURL: URL
    let modificationDate: Date?
    let savingComputerName: String?
}
