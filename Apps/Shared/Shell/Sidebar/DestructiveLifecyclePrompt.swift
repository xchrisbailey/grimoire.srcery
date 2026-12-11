import GrimoireCore
import GrimoireShell
import SwiftUI

struct DestructiveLifecyclePrompt: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?

    func body(content: Content) -> some View {
        content
            .sheet(
                item: $actions.destructivePlan,
                content: { plan in
                    DestructiveLifecycleSheet(plan: plan, actions: actions, workspace: workspace)
                }
            )
    }
}
