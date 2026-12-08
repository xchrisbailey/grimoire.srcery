import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

struct DestructiveLifecyclePrompt: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?

    @State private var preferences = Preferences.shared

    func body(content: Content) -> some View {
        content.sheet(
            isPresented: Binding(
                get: { actions.destructivePlan != nil },
                set: { if !$0 { actions.destructivePlan = nil } })
        ) {
            if let plan = actions.destructivePlan {
                VStack(alignment: .leading, spacing: Space.s4) {
                    Text(title(plan)).bedrockType(.title3)
                    Text(plan.item.path).textSelection(.enabled)
                    Text(explanation(plan))
                    ScrollView {
                        VStack(alignment: .leading, spacing: Space.s2) {
                            Text("Choices to remove").bedrockType(.title3)
                            ForEach(plan.removedChoices, id: \.owner) { assignment in
                                Text(referencePath(assignment.owner))
                                switch assignment.choice {
                                case .noTemplate: Text("No template")
                                case .useSource(let source): Text(referencePath(source))
                                }
                            }
                            Text("Remaining assignments with broken sources").bedrockType(.title3)
                            ForEach(plan.brokenDependencies, id: \.owner) { assignment in
                                Text(referencePath(assignment.owner))
                                if case .useSource(let source) = assignment.choice { Text(referencePath(source)) }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let notice = actions.destructiveNotice { Text(notice).foregroundStyle(Colors.textMuted) }
                    HStack {
                        Spacer()
                        Button("Cancel", role: .cancel) { actions.destructivePlan = nil }
                        Button(title(plan), role: .destructive) {
                            if let workspace {
                                Task { await actions.confirmDestructiveOperation(workspace: workspace) }
                            }
                        }
                    }
                }
                .padding(Space.s6)
                #if os(macOS)
                .frame(width: 560, height: 440)
                #else
                .frame(maxWidth: 560, maxHeight: 440)
                #endif
            }
        }
    }

    private func referencePath(_ reference: FileReference) -> String {
        workspace?.url(for: reference)?.path ?? "[" + reference.rootID.uuidString + "]/" + reference.relativePath
    }

    private func title(_ plan: DestructiveLifecyclePlan) -> String {
        switch plan.action {
        case .unbind: Phrase.removeFolder.text(in: preferences.wording)
        case .trash: Phrase.moveToTrashConfirmation.text(in: preferences.wording)
        case .finishTrash: String(localized: "Finish configuration removal…")
        }
    }

    private func explanation(_ plan: DestructiveLifecyclePlan) -> String {
        switch plan.action {
        case .unbind:
            String(localized: "This removes the project folder and its owned template assignments and opt-outs.")
                + "\n" + String(localized: "Files on disk stay unchanged. Adding the folder again starts unconfigured.")
        case .trash:
            String(localized: "This item goes to the Trash.")
                + "\n"
                + String(localized: "Its explicit and descendant choices are removed only after successful trash.")
                + "\n" + String(localized: "Restoring it requires reassignment.")
                + "\n" + String(localized: "Remaining assignments keep broken source references without a fallback.")
        case .finishTrash:
            String(
                localized:
                    "This applies only the recorded configuration removals and clears this trash recovery record.")
                + "\n" + String(localized: "It does not move, delete, or restore any file.")
                + "\n" + String(localized: "The item's trash outcome is unknown, even if it has reappeared.")
                + "\n" + String(localized: "Removed choices require reassignment.")
                + "\n" + String(localized: "Remaining assignments retain their source references, which may be broken.")
        }
    }
}
