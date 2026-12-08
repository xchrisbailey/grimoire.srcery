import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#endif

/// The project's files: one collapsible section per bound folder, with only `.md` and
/// `.mdx` files listed.
struct FileTreeView: View {
    let workspace: Workspace
    @Binding var selectedFile: URL?
    let actions: FileActions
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
                Section {
                    VStack(alignment: .leading, spacing: Space.s2) {
                        Text(workspace.lifecycleRepairExplanation)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(workspace.lifecycleRepairURLs, id: \.self) { url in
                            Text(url.path).textSelection(.enabled)
                        }
                        Button("Retry Reconciliation") {
                            Task { await actions.retryReconciliation?() }
                        }
                        ForEach(workspace.pendingTrashConfigurationRemovals, id: \.self) { id in
                            Button("Finish configuration removal…") {
                                actions.finishTrashConfiguration(id, workspace: workspace)
                            }
                        }
                        #if os(macOS)
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting(
                                workspace.lifecycleRepairURLs.map { $0.deletingLastPathComponent() })
                        }
                        #endif
                    }
                    .bedrockType(.callout)
                    .controlSize(.small)
                }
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
                        needsAccess(folder)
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
            isPresented: Binding(
                get: { actions.regrantingFolder != nil },
                set: { if !$0 { actions.regrantingFolder = nil } }),
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            guard let folderID = actions.regrantingFolder else { return }
            actions.regrantingFolder = nil
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                actions.finishRegrantPick(for: folderID, url: url, workspace: workspace)
            case .failure(let error):
                actions.error = error
            }
        }
        .alert(
            "Carry Content Templates to a Different Folder?",
            isPresented: Binding(
                get: { actions.pendingRootAccessPlan != nil },
                set: { if !$0 { actions.cancelPendingRootAccess() } }),
            presenting: actions.pendingRootAccessPlan
        ) { _ in
            Button("Carry Configuration") {
                actions.confirmPendingRootAccess(workspace: workspace)
            }
            Button("Cancel", role: .cancel) {
                actions.cancelPendingRootAccess()
            }
        } message: { plan in
            Text(rootAccessConfirmationMessage(for: plan))
        }
    }

    private func expansion(of folder: BoundFolder) -> Binding<Bool> {
        // Roots start expanded, so a stored reference marks a collapsed root.
        // Keep lost-access sections expanded so the Grant Access button stays reachable.
        let reference = FileReference(rootID: folder.id, relativePath: "")
        return Binding(
            get: {
                folder.status == .needsAccess
                    || !(workspace.project?.expandedFolders.contains(reference) ?? false)
            },
            set: { expanded in
                guard let url = folder.url else { return }
                workspace.setExpanded(url, !expanded)
            })
    }

    private func needsAccess(_ folder: BoundFolder) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("Grimoire can't open this folder anymore. It may have moved, or access needs to be granted again.")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            Button("Grant Access…") { regrant(folder) }
                .controlSize(.small)
        }
        .padding(.vertical, Space.s1)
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
            var scope = templateRecoveryPath(assignment.owner, workspace: workspace)
            if case .useSource(let source) = assignment.choice {
                scope += " → " + templateRecoveryPath(source, workspace: workspace)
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
