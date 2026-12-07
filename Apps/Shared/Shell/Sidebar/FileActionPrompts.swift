import GrimoireCore
import GrimoireShell
import SwiftUI

extension View {
    /// The rename and alias prompts, banish confirmation and error alert for a window's file actions.
    func fileActionPrompts(_ actions: FileActions, workspace: Workspace?, select: @escaping (URL) -> Void) -> some View
    {
        modifier(FileActionPrompts(actions: actions, workspace: workspace, select: select))
    }
}

private struct FileActionPrompts: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?
    let select: (URL) -> Void

    func body(content: Content) -> some View {
        content
            .modifier(DocumentCreationPrompt(actions: actions, workspace: workspace))
            .modifier(TemplateConfigurationPrompt(actions: actions, workspace: workspace, select: select))
            .modifier(DestructiveLifecyclePrompt(actions: actions, workspace: workspace))
            .alert(
                String(localized: "Rename “\(actions.renaming?.lastPathComponent ?? "")”"),
                isPresented: Binding(get: { actions.renaming != nil }, set: { if !$0 { actions.renaming = nil } })
            ) {
                TextField("Name", text: $actions.newName)
                Button("Cancel", role: .cancel) {}
                Button("Rename") {
                    guard let workspace else { return }
                    actions.finishRename(workspace: workspace)
                }
            }
            .alert(
                String(localized: "Alias for “\(actions.aliasing?.name ?? "")”"),
                isPresented: Binding(get: { actions.aliasing != nil }, set: { if !$0 { actions.aliasDismissed() } })
            ) {
                TextField("Alias", text: $actions.newAlias)
                Button("Skip", role: .cancel) {}
                Button("Save") {
                    guard let workspace else { return }
                    actions.finishAlias(workspace: workspace)
                }
            } message: {
                Text("The sidebar shows this name instead of the folder's. Leave it empty to use the folder's name.")
            }
            .alert(
                actions.error?.localizedDescription ?? "",
                isPresented: Binding(get: { actions.error != nil }, set: { if !$0 { actions.error = nil } })
            ) {
                Button("OK", role: .cancel) {}
            }
    }
}

private struct TemplateConfigurationPrompt: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?
    let select: (URL) -> Void

    func body(content: Content) -> some View {
        content.sheet(
            isPresented: Binding(
                get: { actions.configuringTemplate != nil },
                set: { if !$0 { actions.configuringTemplate = nil } }),
            onDismiss: { actions.templateConfigurationDismissed(select: select) },
            content: { templateSheet })
    }

    @ViewBuilder private var templateSheet: some View {
        if let workspace, let folder = actions.configuringTemplate {
            ContentTemplateSheet(folder: folder, workspace: workspace, actions: actions)
        }
    }
}
