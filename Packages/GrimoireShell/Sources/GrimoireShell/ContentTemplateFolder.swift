import Foundation

/// The folder whose content template the configuration sheet edits.
public struct ContentTemplateFolder: Identifiable, Equatable, Sendable {
    public var folder: URL
    public var id: URL { folder }

    public init(folder: URL) {
        self.folder = folder
    }
}
