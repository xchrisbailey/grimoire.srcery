import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The sidebar's repairs for file operations interrupted between the disk and the project.
struct LifecycleRepairSection: View {
    let workspace: Workspace
    let actions: FileActions

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Space.s2) {
                Text(workspace.lifecycleRepairExplanation)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(workspace.lifecycleRepairURLs, id: \.self) { url in
                    Text(url.path(percentEncoded: false)).textSelection(.enabled)
                }
                Button("Retry Reconciliation", action: retry)
                ForEach(workspace.pendingTrashConfigurationRemovals, id: \.self) { id in
                    Button("Finish configuration removal…") {
                        actions.finishTrashConfiguration(id, workspace: workspace)
                    }
                }
                #if os(macOS)
                Button("Show in Finder", action: revealInFinder)
                #endif
            }
            .bedrockType(.callout)
            #if os(macOS)
            .controlSize(.small)
            #endif
        }
    }

    private func retry() {
        Task { await actions.retryReconciliation?() }
    }

    #if os(macOS)
    private func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting(
            workspace.lifecycleRepairURLs.map { $0.deletingLastPathComponent() })
    }
    #endif
}
