/// Top-level sections in Settings.
public enum SettingsSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case general
    case editor
    case appearance
    case spelling
    case intelligence
    case newPages
    case shortcuts

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .editor: "character.cursor.ibeam"
        case .appearance: "paintpalette"
        case .spelling: "textformat.abc.dottedunderline"
        case .intelligence: "sparkles"
        case .newPages: "doc.badge.plus"
        case .shortcuts: "command"
        }
    }

    /// Sections exposed on the given platform. On Mac, New Pages lives inside General.
    public static func visibleSections(
        for capabilities: PlatformSettingsCapabilities = .current
    ) -> [SettingsSection] {
        if capabilities.showsShortcutsSection {
            [.general, .editor, .appearance, .spelling, .intelligence, .shortcuts]
        } else {
            [.general, .editor, .appearance, .spelling, .intelligence, .newPages]
        }
    }
}
