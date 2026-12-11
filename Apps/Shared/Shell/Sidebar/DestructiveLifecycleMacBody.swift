#if os(macOS)
import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The destructive lifecycle sheet on the Mac: the plan, and Cancel beside the destructive button.
struct DestructiveLifecycleMacBody: View {
    let plan: DestructiveLifecyclePlan
    let actions: FileActions
    let workspace: Workspace?

    @Environment(Preferences.self) private var preferences

    var body: some View {
        let copy = DestructiveLifecycleCopy(plan: plan)
        VStack(alignment: .leading, spacing: Space.s4) {
            Text(copy.title(in: preferences.wording)).bedrockType(.title3)
            Text(plan.item.path(percentEncoded: false)).textSelection(.enabled)
            Text(copy.explanation)
            ScrollView {
                AffectedTemplateChoices(plan: plan, workspace: workspace)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let notice = actions.destructiveNotice {
                Text(notice).foregroundStyle(Colors.textMuted)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                Button(copy.title(in: preferences.wording), role: .destructive, action: confirm)
            }
        }
        .padding(Space.s6)
        .frame(
            minWidth: 440, idealWidth: 560, maxWidth: 680,
            minHeight: 300, idealHeight: 440, maxHeight: 640)
    }

    private func cancel() {
        actions.destructivePlan = nil
    }

    private func confirm() {
        guard let workspace else { return }
        Task { await actions.confirmDestructiveOperation(workspace: workspace) }
    }
}
#endif
