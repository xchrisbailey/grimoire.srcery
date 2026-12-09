import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Settings › New Pages on iPhone: where new pages go and how they're named.
struct NewPagesSettings: View {
    @State private var preferences = Preferences.shared

    var body: some View {
        Form {
            NewFileSettings(preferences: preferences)
            Section {
                Button("Restore Defaults", action: restoreDefaults)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Colors.bg)
    }

    private func restoreDefaults() {
        ShellSettings.resetNewPages(preferences)
    }
}

#Preview("New Pages (Light)") {
    NavigationStack {
        NewPagesSettings()
            .navigationTitle("New Pages")
            .navigationBarTitleDisplayMode(.inline)
    }
    .environment(\.colorScheme, .light)
}

#Preview("New Pages (Dark)") {
    NavigationStack {
        NewPagesSettings()
            .navigationTitle("New Pages")
            .navigationBarTitleDisplayMode(.inline)
    }
    .environment(\.colorScheme, .dark)
}
