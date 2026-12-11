import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

struct DestructiveLifecycleSheet: View {
    let plan: DestructiveLifecyclePlan
    @Bindable var actions: FileActions
    let workspace: Workspace?

    @Environment(Preferences.self) private var preferences

    var body: some View {
        #if os(iOS)
        iOSBody
        #else
        macOSBody
        #endif
    }

    #if os(iOS)
    private var iOSBody: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s4) {
                    Text(plan.item.path(percentEncoded: false))
                        .bedrockType(.callout)
                        .foregroundStyle(Colors.text)
                        .textSelection(.enabled)
                    Text(explanation)
                        .bedrockType(.callout)
                        .foregroundStyle(Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    affectedAssignments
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
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel, action: cancel)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(role: .destructive, action: confirm) {
                    Text(title)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s3)
            }
        }
    }
    #endif

    #if os(macOS)
    private var macOSBody: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            Text(title).bedrockType(.title3)
            Text(plan.item.path(percentEncoded: false)).textSelection(.enabled)
            Text(explanation)
            ScrollView {
                affectedAssignments
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let notice = actions.destructiveNotice {
                Text(notice).foregroundStyle(Colors.textMuted)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                Button(title, role: .destructive, action: confirm)
            }
        }
        .padding(Space.s6)
        .frame(
            minWidth: 440, idealWidth: 560, maxWidth: 680,
            minHeight: 300, idealHeight: 440, maxHeight: 640)
    }
    #endif

    @ViewBuilder private var affectedAssignments: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            if !plan.removedChoices.isEmpty {
                Text("Choices to remove").bedrockType(.title3)
                ForEach(plan.removedChoices) { assignment in
                    Text(referencePath(assignment.owner))
                        .bedrockType(.callout)
                    switch assignment.choice {
                    case .noTemplate:
                        Text("No template")
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                    case .useSource(let source):
                        Text(referencePath(source))
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                    }
                }
            }
            if !plan.brokenDependencies.isEmpty {
                Text("Remaining assignments with broken sources").bedrockType(.title3)
                ForEach(plan.brokenDependencies) { assignment in
                    Text(referencePath(assignment.owner))
                        .bedrockType(.callout)
                    if case .useSource(let source) = assignment.choice {
                        Text(referencePath(source))
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                    }
                }
            }
        }
    }

    private func cancel() {
        actions.destructivePlan = nil
    }

    private func confirm() {
        guard let workspace else { return }
        Task { await actions.confirmDestructiveOperation(workspace: workspace) }
    }

    private func referencePath(_ reference: FileReference) -> String {
        let fallback = "[" + reference.rootID.uuidString + "]/" + reference.relativePath
        return workspace?.url(for: reference)?.path(percentEncoded: false) ?? fallback
    }

    private var title: String {
        switch plan.action {
        case .unbind: Phrase.removeFolder.text(in: preferences.wording)
        case .trash: Phrase.moveToTrashConfirmation.text(in: preferences.wording)
        case .finishTrash: String(localized: "Finish configuration removal…")
        }
    }

    private var explanation: String {
        switch plan.action {
        case .unbind:
            String(
                localized:
                    """
                    This removes the project folder and its owned template assignments and opt-outs.
                    Files on disk stay unchanged. Adding the folder again starts unconfigured.
                    """
            )
        case .trash:
            String(
                localized:
                    """
                    This item goes to the Trash.
                    Its explicit and descendant choices are removed only after successful trash.
                    Restoring it requires reassignment.
                    Remaining assignments keep broken source references without a fallback.
                    """
            )
        case .finishTrash:
            String(
                localized:
                    """
                    This applies only the recorded configuration removals and clears this trash recovery record.
                    It does not move, delete, or restore any file.
                    The item's trash outcome is unknown, even if it has reappeared.
                    Removed choices require reassignment.
                    Remaining assignments retain their source references, which may be broken.
                    """
            )
        }
    }
}
