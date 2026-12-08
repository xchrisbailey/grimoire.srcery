import GrimoireCore
import GrimoireShell
import SwiftUI

struct DestructiveLifecyclePrompt: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?
    var onPresentedChange: (Bool) -> Void = { _ in }

    func body(content: Content) -> some View {
        content
            .onChange(of: actions.destructivePlan != nil, initial: true) { _, presented in
                if presented { onPresentedChange(true) }
            }
            .sheet(
                isPresented: Binding(
                    get: { actions.destructivePlan != nil },
                    set: { if !$0 { actions.destructivePlan = nil } }),
                onDismiss: { onPresentedChange(false) },
                content: {
                    if let plan = actions.destructivePlan {
                        DestructiveLifecycleSheet(plan: plan, actions: actions, workspace: workspace)
                    }
                }
            )
    }
}
