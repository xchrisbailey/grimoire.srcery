import GrimoireCore
import GrimoireShell
import SwiftUI

struct TemplateConfigurationPrompt: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?
    let select: (URL) -> Void

    func body(content: Content) -> some View {
        content
            .sheet(
                item: $actions.configuringTemplate,
                onDismiss: { actions.templateConfigurationDismissed(select: select) },
                content: { target in
                    if let workspace {
                        ContentTemplateSheet(folder: target.folder, workspace: workspace, actions: actions)
                    }
                })
    }
}
