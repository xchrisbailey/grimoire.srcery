import GrimoireCore
import GrimoireIntelligence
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
    .environment(PreviewAppIconApplier.makeController())
    .environment(Preferences.shared)
    .environment(ThemeLibrary.shared)
    .environment(IntelligenceService.shared)
    .environment(\.colorScheme, .light)
}

#Preview("General Section (Dark)") {
    NavigationStack {
        PhoneSettingsSectionView(section: .general)
            .navigationTitle("General")
            .navigationBarTitleDisplayMode(.inline)
    }
    .environment(ProjectLibrary())
    .environment(PreviewAppIconApplier.makeController())
    .environment(Preferences.shared)
    .environment(ThemeLibrary.shared)
    .environment(IntelligenceService.shared)
    .environment(\.colorScheme, .dark)
}

#Preview("Appearance Section (Light)") {
    NavigationStack {
        PhoneSettingsSectionView(section: .appearance)
            .navigationTitle("Appearance")
            .navigationBarTitleDisplayMode(.inline)
    }
    .environment(ProjectLibrary())
    .environment(PreviewAppIconApplier.makeController())
    .environment(Preferences.shared)
    .environment(ThemeLibrary.shared)
    .environment(IntelligenceService.shared)
    .environment(\.colorScheme, .light)
}

#Preview("Appearance Section (Dark)") {
    NavigationStack {
        PhoneSettingsSectionView(section: .appearance)
            .navigationTitle("Appearance")
            .navigationBarTitleDisplayMode(.inline)
    }
    .environment(ProjectLibrary())
    .environment(PreviewAppIconApplier.makeController(selectedIcon: .openFolio))
    .environment(Preferences.shared)
    .environment(ThemeLibrary.shared)
    .environment(IntelligenceService.shared)
    .environment(\.colorScheme, .dark)
}
