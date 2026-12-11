import AppKit
import GrimoireCore

extension ThemeLibrary {
    /// Puts the app in light or dark mode, or lets it follow the system.
    func applyAppearance() {
        switch appearance {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
