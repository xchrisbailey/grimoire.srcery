import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Settings › Spelling: the checks and substitutions (the same switches as Edit › Spelling
/// and Grammar and Edit › Substitutions), and each project's own words.
struct SpellingSettings: View {
    @Environment(Preferences.self) private var preferences
    @Environment(ProjectLibrary.self) private var library
    private let capabilities = PlatformSettingsCapabilities.current

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section {
                Toggle("Check spelling while typing", isOn: $preferences.checksSpelling)
                Toggle("Check grammar with spelling", isOn: $preferences.checksGrammar)
                    .disabled(!preferences.checksSpelling)
                Toggle("Correct spelling automatically", isOn: $preferences.correctsSpelling)
            } footer: {
                Text("Code, links, HTML, MDX and frontmatter are never checked or corrected.")
                    .foregroundStyle(.secondary)
            }
            Section("Substitutions") {
                Toggle("Smart quotes", isOn: $preferences.smartQuotes)
                Toggle("Smart dashes", isOn: $preferences.smartDashes)
                if capabilities.showsTextReplacement {
                    Toggle("Text replacement", isOn: $preferences.textReplacement)
                }
            }
            if capabilities.showsProjectDictionary && !library.projects.isEmpty {
                ProjectDictionarySection()
            }
            Section {
                Button("Restore Defaults", action: restoreDefaults)
            }
        }
        .formStyle(.grouped)
        #if os(iOS)
        .scrollContentBackground(.hidden)
        .background(Colors.bg)
        #endif
    }

    private func restoreDefaults() {
        ShellSettings.resetSpelling(preferences, capabilities: capabilities)
    }
}
