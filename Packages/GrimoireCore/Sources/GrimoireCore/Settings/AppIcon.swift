import Foundation

/// Selectable app icons in Settings › Appearance.
public enum AppIcon: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case inkTome
    case linenTome
    case obsidianSpine
    case openFolio

    public static let defaultIcon: AppIcon = .inkTome

    public var id: String { rawValue }

    /// Localized name, shared across plain wording and magic wording.
    public var displayName: String {
        switch self {
        case .inkTome: String(localized: "Ink Tome")
        case .linenTome: String(localized: "Linen Tome")
        case .obsidianSpine: String(localized: "Obsidian Spine")
        case .openFolio: String(localized: "Open Folio")
        }
    }

    /// Alternate icon identifier registered with the system, or `nil` for the default icon.
    public var alternateIconName: String? {
        switch self {
        case .inkTome: nil
        case .linenTome: "LinenTome"
        case .obsidianSpine: "ObsidianSpine"
        case .openFolio: "OpenFolio"
        }
    }

    /// Asset catalog image name for the squircle preview shown in Settings.
    public var previewAssetName: String {
        switch self {
        case .inkTome: "AppIconPreview-InkTome"
        case .linenTome: "AppIconPreview-LinenTome"
        case .obsidianSpine: "AppIconPreview-ObsidianSpine"
        case .openFolio: "AppIconPreview-OpenFolio"
        }
    }

    /// Resolves a platform alternate-icon name back to a catalog case, falling back to `.inkTome`.
    public init(alternateIconName: String?) {
        self = Self.allCases.first { $0.alternateIconName == alternateIconName } ?? .defaultIcon
    }
}
