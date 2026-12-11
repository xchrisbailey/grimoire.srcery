import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Settings › General: how files open and save, where new files go, how the sidebar lists
/// them, where images go, and how exports treat line breaks.
struct GeneralSettings: View {
    @Environment(Preferences.self) private var preferences
    @State private var extensionsText = ""
    private let capabilities = PlatformSettingsCapabilities.current

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section {
                Picker("Open files in", selection: $preferences.opensInRaw) {
                    Text("Preview").tag(false)
                    Text("Raw").tag(true)
                }
                Toggle("Reopen the last page when Grimoire starts", isOn: $preferences.restoresLastSession)
                Picker("Save edits after", selection: $preferences.autosaveDelay) {
                    Text("1 second").tag(1.0)
                    Text("3 seconds").tag(3.0)
                    Text("10 seconds").tag(10.0)
                    Text("30 seconds").tag(30.0)
                }
            }
            Section {
                #if os(macOS)
                TextField("List files ending in", text: $extensionsText, prompt: Text("md, mdx"))
                    .autocorrectionDisabled()
                    .onSubmit(commitExtensions)
                #else
                LabeledContent("List files ending in") {
                    TextField("List files ending in", text: $extensionsText, prompt: Text("md, mdx"))
                        .multilineTextAlignment(.trailing)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onSubmit(commitExtensions)
                }
                #endif
                if capabilities.showsImagePasteOptions {
                    Picker("Save pasted images in", selection: $preferences.imageLocation) {
                        Text("Next to the page").tag(ImageLocation.besideFile)
                        Text("At the top of its folder").tag(ImageLocation.projectFolder)
                    }
                }
            } footer: {
                if capabilities.showsImagePasteOptions {
                    Text("Separate extensions with commas. Pasted images go in an assets folder.")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Separate extensions with commas.")
                        .foregroundStyle(.secondary)
                }
            }
            #if os(macOS)
            NewFileSettings(preferences: preferences)
            #endif
            SidebarListingSettings(preferences: preferences)
            Section {
                Toggle("Strict line breaks", isOn: $preferences.strictLineBreaks)
            } footer: {
                Text(
                    // swiftlint:disable:next line_length
                    "On, a single line break joins the lines in exports, printing and rich text, as markdown does. Off, it stays a line break. Leave an empty line to start a new paragraph either way."
                )
                .foregroundStyle(.secondary)
            }
            if capabilities.showsProjectOverrides {
                ProjectSettingsSection()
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
        .onAppear(perform: loadExtensions)
        .onChange(of: preferences.fileExtensions) { _, updated in
            extensionsText = updated.joined(separator: ", ")
        }
        .onDisappear(perform: commitExtensions)
    }

    private func loadExtensions() {
        extensionsText = preferences.fileExtensions.joined(separator: ", ")
    }

    private func commitExtensions() {
        let parsed = Preferences.parseExtensions(extensionsText)
        if parsed != preferences.fileExtensions {
            preferences.fileExtensions = parsed
        }
    }

    private func restoreDefaults() {
        ShellSettings.resetGeneral(preferences, capabilities: capabilities)
        extensionsText = preferences.fileExtensions.joined(separator: ", ")
    }
}
