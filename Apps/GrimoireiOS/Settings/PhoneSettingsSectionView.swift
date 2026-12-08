import GrimoireCore
import GrimoireShell
import SwiftUI

/// Routes a `SettingsSection` selection to its shared or iPhone-specific form.
struct PhoneSettingsSectionView: View {
    let section: SettingsSection

    var body: some View {
        switch section {
        case .general:
            GeneralSettings()
        case .editor:
            EditorSettings()
        case .appearance:
            AppearanceSettings()
        case .spelling:
            SpellingSettings()
        case .intelligence:
            IntelligenceSettings()
        case .newPages:
            NewPagesSettings()
        case .shortcuts:
            EmptyView()
        }
    }
}

#Preview("General Section (Light)") {
    NavigationStack {
        PhoneSettingsSectionView(section: .general)
            .navigationTitle("General")
            .navigationBarTitleDisplayMode(.inline)
    }
    .environment(ProjectLibrary())
    .environment(\.colorScheme, .light)
}

#Preview("General Section (Dark)") {
    NavigationStack {
        PhoneSettingsSectionView(section: .general)
            .navigationTitle("General")
            .navigationBarTitleDisplayMode(.inline)
    }
    .environment(ProjectLibrary())
    .environment(\.colorScheme, .dark)
}
