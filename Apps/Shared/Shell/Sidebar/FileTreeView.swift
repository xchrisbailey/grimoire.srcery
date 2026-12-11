import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The project's files: one collapsible section per project folder, with only `.md` and
/// `.mdx` files listed.
struct FileTreeView: View {
    @Bindable var workspace: Workspace
    @Binding var selectedFile: URL?
    @Bindable var actions: FileActions
    var unconnectedFolders: [SyncedFolder] = []
    var onConnectFolder: (SyncedFolder) -> Void = { _ in }
    var onBrowseVersions: ((URL) -> Void)?

    var body: some View {
        List(selection: $selectedFile) {
            #if os(macOS)
            if workspace.project?.templateAssignments.isEmpty == false {
                TemplateRecoverySection(workspace: workspace, actions: actions)
            }
            #endif
            if workspace.hasPendingLifecycleOperations {
                LifecycleRepairSection(workspace: workspace, actions: actions)
            }
            if !workspace.looseFiles.isEmpty {
                Section {
                    ForEach(workspace.looseFiles) {
                        LooseFileRow(
                            file: $0, workspace: workspace, actions: actions, onBrowseVersions: onBrowseVersions)
                    }
                } header: {
                    if !workspace.folders.isEmpty {
                        Text("Loose Files")
                            .bedrockType(.callout)
                            .foregroundStyle(Colors.textMuted)
                    }
                }
            }
            ForEach(workspace.folders) { folder in
                Section(isExpanded: expansion(of: folder)) {
                    switch folder.status {
                    case .available, .loading:
                        if let tree = folder.tree {
                            FileNodeRows(
                                node: tree, workspace: workspace, actions: actions,
                                onBrowseVersions: onBrowseVersions)
                        }
                    case .needsAccess:
                        NeedsAccessSection { regrant(folder) }
                    }
                } header: {
                    RootHeader(folder: folder, workspace: workspace, actions: actions, regrant: { regrant(folder) })
                }
            }
            ForEach(unconnectedFolders) { folder in
                UnconnectedFolderSection(folder: folder) {
                    onConnectFolder(folder)
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .fileImporter(
            isPresented: $actions.isRegrantingFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false,
            onCompletion: { result in
                actions.completeRegrantPick(result, workspace: workspace)
            },
            onCancellation: {
                actions.cancelRegrant()
            }
        )
        .alert(
            "Carry Content Templates to a Different Folder?",
            item: $actions.pendingRootAccessPlan
        ) { plan in
            Button("Carry Configuration") {
                actions.confirmPendingRootAccess(plan, workspace: workspace)
            }
            Button("Cancel", role: .cancel, action: actions.cancelPendingRootAccess)
        } message: { plan in
            Text(rootAccessConfirmationMessage(for: plan))
        }
    }

    private func expansion(of folder: BoundFolder) -> Binding<Bool> {
        // Keep lost-access sections expanded so the Grant Access button stays reachable.
        guard folder.status != .needsAccess else { return .constant(true) }
        return $workspace[rootExpansion: FileReference(rootID: folder.id, relativePath: "")]
    }

    private func regrant(_ folder: BoundFolder) {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.directoryURL = folder.root.lastKnownURL.deletingLastPathComponent()
        panel.message = String(localized: "Choose “\(folder.root.name)” to keep using it in this project.")
        panel.prompt = String(localized: "Grant Access")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        actions.finishRegrantPick(for: folder.id, url: url, workspace: workspace)
        #else
        actions.startRegrant(folder.id)
        #endif
    }

    private func rootAccessConfirmationMessage(for plan: RootAccessPlan) -> String {
        let choices = plan.affectedAssignments.map { assignment in
            var scope = TemplatePathText.of(assignment.owner, in: workspace)
            if case .useSource(let source) = assignment.choice {
                scope += " → " + TemplatePathText.of(source, in: workspace)
            }
            return scope
        }.joined(separator: "\n")
        return String(
            localized:
                """
                Replace project folder \(plan.root.displayName) with \(plan.destination.path(percentEncoded: false))? \
                All owned template choices and all source references into this project folder keep their \
                relative paths under the new folder. Inactive choices stay inactive. \
                Other project folders and files are unchanged.
                \(choices)
                """)
    }
}
