import GrimoireCore
import GrimoireShell
import SwiftUI

struct FileActionPrompts: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?
    let select: (URL) -> Void

    func body(content: Content) -> some View {
        content
            .modifier(
                DocumentCreationPrompt(actions: actions, workspace: workspace)
            )
            .modifier(
                TemplateConfigurationPrompt(actions: actions, workspace: workspace, select: select)
            )
            .modifier(
                DestructiveLifecyclePrompt(actions: actions, workspace: workspace)
            )
            .alert(
                String(localized: "Rename “\(actions.renaming?.lastPathComponent ?? "")”"),
                item: $actions.renaming
            ) { url in
                TextField("Name", text: $actions.newName)
                Button("Cancel", role: .cancel) {}
                Button("Rename") {
                    guard let workspace else { return }
                    actions.finishRename(url, workspace: workspace)
                }
            }
            .alert(
                String(localized: "Alias for “\(actions.aliasing?.name ?? "")”"),
                item: $actions.aliasing
            ) { alias in
                TextField("Alias", text: $actions.newAlias)
                Button("Skip", role: .cancel) {}
                Button("Save") {
                    guard let workspace else { return }
                    actions.finishAlias(alias, workspace: workspace)
                }
            } message: { _ in
                Text("The sidebar shows this name instead of the folder's. Leave it empty to use the folder's name.")
            }
            .onChange(of: actions.aliasing) { _, alias in
                if alias == nil { actions.aliasDismissed() }
            }
            .alert(actions.alertError?.localizedDescription ?? "", item: $actions.alertError) { _ in }
    }
}
