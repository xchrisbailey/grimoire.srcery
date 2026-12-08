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

    @State private var isCreationPresented = false
    @State private var isTemplatePresented = false
    @State private var isDestructivePresented = false

    private var isSheetPresented: Bool {
        isCreationPresented || isTemplatePresented || isDestructivePresented
    }

    func body(content: Content) -> some View {
        content
            .modifier(
                DocumentCreationPrompt(
                    actions: actions,
                    workspace: workspace,
                    onPresentedChange: { isCreationPresented = $0 })
            )
            .modifier(
                TemplateConfigurationPrompt(
                    actions: actions,
                    workspace: workspace,
                    select: select,
                    onPresentedChange: { isTemplatePresented = $0 })
            )
            .modifier(
                DestructiveLifecyclePrompt(
                    actions: actions,
                    workspace: workspace,
                    onPresentedChange: { isDestructivePresented = $0 })
            )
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
                isPresented: Binding(
                    get: { actions.error != nil && !isSheetPresented },
                    set: { if !$0 { actions.error = nil } })
            ) {}
    }
}

private struct TemplateConfigurationPrompt: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?
    let select: (URL) -> Void
    var onPresentedChange: (Bool) -> Void = { _ in }

    func body(content: Content) -> some View {
        content
            .onChange(of: actions.configuringTemplate != nil, initial: true) { _, presented in
                if presented { onPresentedChange(true) }
            }
            .sheet(
                isPresented: Binding(
                    get: { actions.configuringTemplate != nil },
                    set: { if !$0 { actions.configuringTemplate = nil } }),
                onDismiss: {
                    actions.templateConfigurationDismissed(select: select)
                    onPresentedChange(false)
                },
                content: { templateSheet })
    }

    @ViewBuilder private var templateSheet: some View {
        if let workspace, let folder = actions.configuringTemplate {
            ContentTemplateSheet(folder: folder, workspace: workspace, actions: actions)
        }
    }
}
