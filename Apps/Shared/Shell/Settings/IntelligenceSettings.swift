import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import GrimoireShell
import SwiftUI

/// Settings › Intelligence: whether the on-device AI features are on, whether long pages may
/// use Private Cloud Compute, and which projects keep them off.
struct IntelligenceSettings: View {
    @Environment(Preferences.self) private var preferences
    @Environment(IntelligenceService.self) private var service
    @Environment(ProjectLibrary.self) private var library
    @State private var project: Project.ID?
    private let capabilities = PlatformSettingsCapabilities.current

    var body: some View {
        @Bindable var preferences = preferences
        let status = service.status(for: nil)
        Form {
            Section {
                LabeledContent("Status") {
                    HStack(spacing: Space.s2) {
                        Circle()
                            .fill(status == .ready ? Colors.success : Colors.textSubtle)
                            .frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                        Text(status.message ?? readyStatusText)
                            .foregroundStyle(Colors.textMuted)
                    }
                }
                Toggle("Use Apple Intelligence in Grimoire", isOn: $preferences.intelligenceEnabled)
                Toggle("Allow Private Cloud Compute for long pages", isOn: $preferences.allowsPrivateCloud)
                    .disabled(!preferences.intelligenceEnabled)
                if capabilities.showsAltTextSetting {
                    Picker("Alt text for new images", selection: $preferences.altText) {
                        Text("Always add").tag(AltTextMode.always)
                        Text("Ask first").tag(AltTextMode.ask)
                        Text("Never").tag(AltTextMode.never)
                    }
                    .disabled(!preferences.intelligenceEnabled)
                }
            } footer: {
                Text(footerText)
                    .foregroundStyle(.secondary)
            }
            if capabilities.showsProjectOverrides && !library.projects.isEmpty {
                Section("Per project") {
                    Picker("Project", selection: $project) {
                        ForEach(library.projects) { project in
                            Text(project.name).tag(Optional(project.id))
                        }
                    }
                    if let id = project, let current = library.project(id) {
                        Toggle(
                            "Turn off intelligence for this project",
                            isOn: Binding(
                                get: { current.overrides.intelligenceOff == true },
                                set: { off in
                                    library.editProject(id) { $0.overrides.intelligenceOff = off ? true : nil }
                                }))
                    }
                }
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
        .onAppear {
            service.refresh()
            project = project ?? library.projects.first?.id
        }
    }

    private func restoreDefaults() {
        ShellSettings.resetIntelligence(preferences, capabilities: capabilities)
    }

    private var readyStatusText: String {
        #if os(macOS)
        String(localized: "Ready, on this Mac")
        #else
        String(localized: "Ready, on this iPhone")
        #endif
    }

    private var footerText: String {
        #if os(macOS)
        String(
            localized: """
                Everything runs on this Mac by default, and nothing leaves it. With Private Cloud Compute on, \
                pages too long for the on-device model go to Apple's private servers, which keep nothing.
                """)
        #else
        String(
            localized: """
                Everything runs on this iPhone by default, and nothing leaves it. With Private Cloud Compute on, \
                pages too long for the on-device model go to Apple's private servers, which keep nothing.
                """)
        #endif
    }
}
