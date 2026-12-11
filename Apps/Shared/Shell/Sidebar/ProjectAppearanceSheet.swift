import Bedrock
import GrimoireCore
import SwiftUI

/// Lets the writer change a project's name, icon, and colour from the sidebar menu,
/// syncing changes across Mac and iPhone.
struct ProjectAppearanceSheet: View {
    let project: Project
    let onSave: (String, String, ProjectColor) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var selectedIcon: String
    @State private var selectedColor: ProjectColor

    init(project: Project, onSave: @escaping (String, String, ProjectColor) -> Void) {
        self.project = project
        self.onSave = onSave
        _name = State(initialValue: project.name)
        _selectedIcon = State(initialValue: project.icon)
        _selectedColor = State(initialValue: project.color)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s5) {
                    ProjectPreviewCard(
                        name: trimmedName, icon: selectedIcon, color: selectedColor, fallbackName: project.name)
                    ProjectNameField(name: $name)
                    ProjectIconPicker(selectedIcon: $selectedIcon, selectedColor: selectedColor)
                    ProjectColorPicker(selectedColor: $selectedColor)
                }
                .padding(Space.s4)
            }
            .background(Colors.bg)
            .navigationTitle("Edit Project")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel, action: cancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmedName.isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, idealWidth: 420, minHeight: 420)
        #endif
    }

    private func cancel() {
        dismiss()
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        onSave(trimmedName, selectedIcon, selectedColor)
        dismiss()
    }
}

#Preview("Edit Project (Light)") {
    ProjectAppearanceSheet(
        project: Project(name: "Novel", icon: "sparkles", color: .lavender),
        onSave: { _, _, _ in }
    )
    .preferredColorScheme(.light)
}

#Preview("Edit Project (Dark)") {
    ProjectAppearanceSheet(
        project: Project(name: "Field Notes", icon: "book.closed", color: .callout),
        onSave: { _, _, _ in }
    )
    .preferredColorScheme(.dark)
}
