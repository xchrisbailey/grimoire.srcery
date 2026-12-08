import GrimoireCore
import GrimoireShell
import SwiftUI

struct DocumentCreationPrompt: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?
    var onPresentedChange: (Bool) -> Void = { _ in }

    func body(content: Content) -> some View {
        content
            .onChange(of: actions.creationPlan != nil, initial: true) { _, presented in
                if presented { onPresentedChange(true) }
            }
            .sheet(
                isPresented: Binding(
                    get: { actions.creationPlan != nil },
                    set: {
                        if !$0, let workspace { actions.cancelCreation(workspace: workspace) }
                    }),
                onDismiss: {
                    actions.creationDismissed()
                    onPresentedChange(false)
                },
                content: {
                    if let workspace { DocumentCreationSheet(actions: actions, workspace: workspace) }
                })
    }
}
