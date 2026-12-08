import GrimoireShell

extension SettingsSection {
    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .editor: String(localized: "Editor")
        case .appearance: String(localized: "Appearance")
        case .spelling: String(localized: "Spelling")
        case .intelligence: String(localized: "Intelligence")
        case .newPages: String(localized: "New Pages")
        case .shortcuts: String(localized: "Shortcuts")
        }
    }
}
