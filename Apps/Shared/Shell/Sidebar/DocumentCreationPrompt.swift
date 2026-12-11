import GrimoireCore
import GrimoireShell
import SwiftUI

struct DocumentCreationPrompt: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?

    func body(content: Content) -> some View {
        content
            .sheet(
                item: $actions.creationPlan,
                onDismiss: { actions.creationDismissed() },
                content: { plan in
                    if let workspace {
                        DocumentCreationSheet(actions: actions, workspace: workspace)
                            .onDisappear { actions.cancelCreation(workspace: workspace, plan: plan) }
                    }
                })
    }
}
