import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// The Settings window (⌘,). Every setting applies as soon as it changes.
struct SettingsView: View {
    @Environment(ProjectLibrary.self) private var library

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettings()
            }
            Tab("Editor", systemImage: "character.cursor.ibeam") {
                EditorSettings()
            }
            Tab("Appearance", systemImage: "paintpalette") {
                AppearanceSettings()
            }
            Tab("Spelling", systemImage: "textformat.abc.dottedunderline") {
                SpellingSettings()
            }
            Tab("Intelligence", systemImage: "sparkles") {
                IntelligenceSettings()
            }
            Tab("Shortcuts", systemImage: "command") {
                ShortcutSettings()
            }
        }
        .frame(width: 600)
        .alert(
            String(localized: "Project changes couldn’t be saved"),
            isPresented: Binding(get: { library.lastError != nil }, set: { if !$0 { library.lastError = nil } })
        ) {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([library.storageURL])
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your project changes were not saved. Check access to the projects file, then try the change again.")
            Text(library.lastError?.localizedDescription ?? "")
        }
    }
}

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
