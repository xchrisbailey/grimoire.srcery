import GrimoireCore
import GrimoireShell
import SwiftUI

/// Settings › General's per-project overrides: one project's own file extensions and image
/// folder, saved with the project.
struct ProjectSettingsSection: View {
    @Environment(Preferences.self) private var preferences
    @Environment(ProjectLibrary.self) private var library
    @State private var project: Project.ID?
    @State private var extensionsText = ""

    var body: some View {
        @Bindable var library = library
        if !library.projects.isEmpty {
            Section {
                Picker("Project", selection: $project) {
                    ForEach(library.projects) { project in
                        Text(project.name).tag(Optional(project.id))
                    }
                }
                if let id = project, let selected = library.project(id) {
                    Toggle(
                        "Use its own file extensions",
                        isOn: $library.projectUsesOwnExtensions(
                            id, defaultExtensions: preferences.fileExtensions)
                    )
                    .onChange(of: selected.overrides.fileExtensions) { loadExtensions() }
                    if selected.overrides.fileExtensions != nil {
                        TextField("List files ending in", text: $extensionsText, prompt: Text("md, mdx"))
                            .autocorrectionDisabled()
                            #if os(iOS)
                        .textInputAutocapitalization(.never)
                            #endif
                            .onSubmit { saveExtensions() }
                    }
                    Picker("Save pasted images in", selection: $library[projectImageLocation: id]) {
                        Text("Same as above").tag(ImageLocation?.none)
                        Text("Next to the page").tag(Optional(ImageLocation.besideFile))
                        Text("At the top of its folder").tag(Optional(ImageLocation.projectFolder))
                    }
                }
            } header: {
                Text("Per project")
            } footer: {
                Text("A project's own settings are saved with the project.")
                    .foregroundStyle(.secondary)
            }
            .onAppear(perform: loadProject)
            .onChange(of: project) { loadExtensions() }
            .onDisappear(perform: saveExtensions)
        }
    }

    private func loadProject() {
        project = project ?? library.projects.first?.id
        loadExtensions()
    }

    private func loadExtensions() {
        let project = project.flatMap(library.project)
        extensionsText = preferences.fileExtensions(for: project).joined(separator: ", ")
    }

    private func saveExtensions() {
        guard let id = project, library.project(id)?.overrides.fileExtensions != nil else { return }
        let parsed = Preferences.parseExtensions(extensionsText)
        library.editProject(id) { $0.overrides.fileExtensions = parsed }
        loadExtensions()
    }
}
