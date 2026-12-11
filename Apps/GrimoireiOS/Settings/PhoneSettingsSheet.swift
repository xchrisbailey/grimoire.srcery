import Bedrock
import GrimoireCore
import GrimoireIntelligence
import GrimoireShell
import SwiftUI

/// The iPhone Settings sheet, opened from the sidebar's gear button.
struct PhoneSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let sections = SettingsSection.visibleSections(for: .iOS)

    var body: some View {
        NavigationStack {
            List(sections) { section in
                NavigationLink(value: section) {
                    Label(section.title, systemImage: section.systemImage)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Colors.bg)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SettingsSection.self) { section in
                PhoneSettingsSectionView(section: section)
                    .navigationTitle(section.title)
                    .navigationBarTitleDisplayMode(.inline)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: close)
                }
            }
        }
    }

    private func close() {
        dismiss()
    }
}

#Preview("Settings Sheet (Light)") {
    PhoneSettingsSheet()
        .environment(ProjectLibrary())
        .environment(PreviewAppIconApplier.makeController())
        .environment(Preferences.shared)
        .environment(ThemeLibrary.shared)
        .environment(IntelligenceService.shared)
        .environment(\.colorScheme, .light)
}

#Preview("Settings Sheet (Dark)") {
    PhoneSettingsSheet()
        .environment(ProjectLibrary())
        .environment(PreviewAppIconApplier.makeController())
        .environment(Preferences.shared)
        .environment(ThemeLibrary.shared)
        .environment(IntelligenceService.shared)
        .environment(\.colorScheme, .dark)
}
