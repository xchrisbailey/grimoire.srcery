#if os(iOS)
import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The destructive lifecycle sheet on iPhone: the plan, then one destructive button at the foot.
struct DestructiveLifecycleIOSBody: View {
    let plan: DestructiveLifecyclePlan
    let actions: FileActions
    let workspace: Workspace?

    @Environment(Preferences.self) private var preferences

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s4) {
                    Text(plan.item.path(percentEncoded: false))
                        .bedrockType(.callout)
                        .foregroundStyle(Colors.text)
                        .textSelection(.enabled)
                    Text(copy.explanation)
                        .bedrockType(.callout)
                        .foregroundStyle(Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    AffectedTemplateChoices(plan: plan, workspace: workspace)
                    if let notice = actions.destructiveNotice {
                        Text(notice)
                            .bedrockType(.callout)
                            .foregroundStyle(Colors.dangerText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(Space.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Colors.bg)
            .navigationTitle(copy.title(in: preferences.wording))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel, action: cancel)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(role: .destructive, action: confirm) {
                    Text(copy.title(in: preferences.wording))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s3)
            }
        }
    }

    private var copy: DestructiveLifecycleCopy {
        DestructiveLifecycleCopy(plan: plan)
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
