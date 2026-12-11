import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// The card at the top of the sidebar: the current project, with a menu to switch,
/// create, rename, customize icon and colour, or delete projects.
struct ProjectSwitcher: View {
    @Bindable var window: WindowState

    @State private var name = ""
    @State private var confirmingDelete = false
    @State private var editingProject: Project?

    private var library: ProjectLibrary { window.library }
    private var current: Project? { window.project }

    var body: some View {
        Menu {
            ForEach(library.projects) { project in
                Toggle(
                    isOn: Binding(
                        get: { project.id == window.projectID },
                        set: { if $0 { Task { await window.selectProject(project.id) } } })
                ) {
                    if library.needsFolders(project.id) {
                        Label {
                            Text(project.name)
                            Text("Needs its folders")
                        } icon: {
                            Image(systemName: project.icon)
                        }
                    } else {
                        Label(project.name, systemImage: project.icon)
                    }
                }
            }
            if !library.projects.isEmpty { Divider() }
            Button("New Project…") { window.projectPrompt = .new }
            if let current {
                Button("Rename Project…") { window.projectPrompt = .rename(current.id) }
                Button("Edit Icon & Colour…") { editingProject = current }
                Button("Delete Project…", role: .destructive) { confirmingDelete = true }
            }
        } label: {
            HStack(spacing: Space.s2) {
                Image(systemName: current?.icon ?? "book.closed")
                    .foregroundStyle(current.map { Color.brand($0.color.brandRole) } ?? Colors.primary)
                    .accessibilityHidden(true)
                Text(current?.name ?? String(localized: "No Project"))
                    .bedrockType(.callout)
                    .bold()
                    .foregroundStyle(Colors.text)
                    .lineLimit(1)
                Spacer(minLength: Space.s0)
                if let current, library.needsFolders(current.id) {
                    Image(systemName: "folder.badge.questionmark")
                        .bedrockType(.caption)
                        .foregroundStyle(Colors.textMuted)
                        .accessibilityLabel(Text("Needs its folders"))
                        .help(Text("Needs its folders"))
                }
                Image(systemName: "chevron.up.chevron.down")
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.s3)
            .padding(.vertical, Space.s2)
            #if os(iOS)
            .frame(minHeight: 44)
            #endif
            .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.md))
            .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Colors.border) }
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .onChange(of: window.projectPrompt, initial: true) {
            if case .rename(let id) = window.projectPrompt { name = library.project(id)?.name ?? "" } else { name = "" }
        }
        .alert(namingTitle, isPresented: $window.isNamingProject) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button(namingConfirm) { finishNaming() }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .sheet(item: $editingProject) { project in
            ProjectAppearanceSheet(project: project) { updatedName, icon, color in
                saveAppearance(for: project.id, name: updatedName, icon: icon, color: color)
            }
        }
        .confirmationDialog(
            String(localized: "Delete “\(current?.name ?? "")”?"), isPresented: $confirmingDelete
        ) {
            Button("Delete Project", role: .destructive) { Task { await deleteCurrent() } }
        } message: {
            Text("The project is removed from Grimoire. Its folders and files stay on disk.")
        }
    }

    private var namingTitle: String {
        if case .rename = window.projectPrompt {
            String(localized: "Rename Project")
        } else {
            String(localized: "New Project")
        }
    }

    private var namingConfirm: String {
        if case .rename = window.projectPrompt { String(localized: "Rename") } else { String(localized: "Create") }
    }

    private func finishNaming() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let prompt = window.projectPrompt else { return }
        do {
            switch prompt {
            case .new:
                let project = try library.createProject(named: trimmed)
                Task { await window.selectProject(project.id) }
            case .rename(let id):
                try library.update(id) { $0.name = trimmed }
            }
            window.projectPrompt = nil
        } catch {
            window.actions.error = error
        }
    }

    private func saveAppearance(for id: Project.ID, name: String, icon: String, color: ProjectColor) {
        do {
            try library.update(id) {
                $0.name = name
                $0.icon = icon
                $0.color = color
            }
        } catch {
            window.actions.error = error
        }
    }

    private func deleteCurrent() async {
        guard let current else { return }
        do {
            try await window.deleteProject(current.id)
        } catch {
            window.actions.error = error
        }
    }
}
