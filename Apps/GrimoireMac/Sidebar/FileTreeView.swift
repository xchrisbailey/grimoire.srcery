import AppKit
import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// The project's files: one collapsible section per bound folder, with only `.md` and
/// `.mdx` files listed.
struct FileTreeView: View {
    let workspace: Workspace
    @Binding var selectedFile: URL?
    let actions: FileActions

    var body: some View {
        List(selection: $selectedFile) {
            if workspace.project?.templateAssignments.isEmpty == false {
                TemplateRecoverySection(workspace: workspace, actions: actions)
            }
            if workspace.hasPendingLifecycleOperations {
                Section {
                    VStack(alignment: .leading, spacing: Space.s2) {
                        Text(workspace.lifecycleRepairExplanation)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(workspace.lifecycleRepairURLs, id: \.self) { url in
                            Text(url.path).textSelection(.enabled)
                        }
                        Button("Retry Reconciliation") {
                            actions.retryReconciliation?()
                        }
                        ForEach(workspace.pendingTrashConfigurationRemovals, id: \.self) { id in
                            Button("Finish configuration removal…") {
                                actions.finishTrashConfiguration(id, workspace: workspace)
                            }
                        }
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting(
                                workspace.lifecycleRepairURLs.map { $0.deletingLastPathComponent() })
                        }
                    }
                    .bedrockType(.callout)
                    .controlSize(.small)
                }
            }
            if !workspace.looseFiles.isEmpty {
                Section {
                    ForEach(workspace.looseFiles) { LooseFileRow(file: $0, workspace: workspace, actions: actions) }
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
                            FileNodeRows(node: tree, workspace: workspace, actions: actions)
                        }
                    case .needsAccess:
                        needsAccess(folder)
                    }
                } header: {
                    RootHeader(folder: folder, workspace: workspace, actions: actions, regrant: { regrant(folder) })
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    private func expansion(of folder: BoundFolder) -> Binding<Bool> {
        // Roots start expanded, so a stored reference marks a collapsed root.
        let reference = FileReference(rootID: folder.id, relativePath: "")
        return Binding(
            get: { !(workspace.project?.expandedFolders.contains(reference) ?? false) },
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
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.directoryURL = folder.root.lastKnownURL.deletingLastPathComponent()
        panel.message = String(localized: "Choose “\(folder.root.name)” to keep using it in this project.")
        panel.prompt = String(localized: "Grant Access")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let plan = try workspace.prepareRootAccess(to: folder.id, with: url)
            if plan.requiresConfirmation {
                let alert = NSAlert()
                alert.messageText = String(localized: "Carry Content Templates to a Different Folder?")
                let choices = plan.affectedAssignments.map { assignment in
                    var scope = templateRecoveryPath(assignment.owner, workspace: workspace)
                    if case .useSource(let source) = assignment.choice {
                        scope += " → " + templateRecoveryPath(source, workspace: workspace)
                    }
                    return scope
                }.joined(separator: "\n")
                alert.informativeText = String(
                    localized:
                        """
                        Replace project folder \(plan.root.displayName) with \(url.path(percentEncoded: false))? \
                        All owned template choices and all source references into this project folder keep their \
                        relative paths under the new folder. Inactive choices stay inactive. \
                        Other project folders and files are unchanged.
                        \(choices)
                        """)
                alert.addButton(withTitle: String(localized: "Carry Configuration"))
                alert.addButton(withTitle: String(localized: "Cancel"))
                guard alert.runModal() == .alertFirstButtonReturn else { return }
            }
            try workspace.confirmRootAccess(plan)
        } catch {
            actions.error = error
        }
    }
}

/// A bound folder's section header: its alias or name, and where it lives.
private struct RootHeader: View {
    let folder: BoundFolder
    let workspace: Workspace
    let actions: FileActions
    let regrant: () -> Void

    @State private var preferences = Preferences.shared

    var body: some View {
        HStack(spacing: Space.s2) {
            Text(folder.root.displayName)
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            if folder.status == .needsAccess {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Colors.warning)
                    .help(Text("Needs access"))
            }
            Spacer(minLength: Space.s1)
            Text(abbreviatedLocation)
                .bedrockType(.caption)
                .foregroundStyle(Colors.textSubtle)
                .lineLimit(1)
                .truncationMode(.head)
        }
        .contentShape(.rect)
        .contextMenu {
            if let url = folder.url {
                FolderMenu(url: url, workspace: workspace, actions: actions)
                Divider()
            }
            if folder.root.alias == nil {
                Button("Set Alias…") { actions.startAlias(folder.root) }
            } else {
                Button("Rename Alias…") { actions.startAlias(folder.root) }
                Button("Remove Alias") {
                    do {
                        try workspace.setAlias("", of: folder.id)
                    } catch {
                        actions.error = error
                    }
                }
            }
            Divider()
            Button("Grant Access…", action: regrant)
            Button(Phrase.removeFolder.text(in: preferences.wording)) { actions.unbind(folder, from: workspace) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = folder.url else { return false }
            return actions.move(urls, into: url, workspace: workspace)
        }
    }

    /// Where the folder lives. An aliased folder's own name is part of it, since the
    /// alias hides it.
    private var abbreviatedLocation: String {
        let url = folder.url ?? folder.root.lastKnownURL
        let location = (folder.root.alias == nil ? url.deletingLastPathComponent() : url).path(percentEncoded: false)
        let home = Self.userHome
        let trimmed = location.hasSuffix("/") && location.count > 1 ? String(location.dropLast()) : location
        if trimmed == home { return "~" }
        if trimmed.hasPrefix(home + "/") { return "~" + trimmed.dropFirst(home.count) }
        return trimmed
    }

    /// The real home folder; inside the sandbox `NSHomeDirectory()` is the container.
    private static let userHome: String = {
        guard let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir else { return NSHomeDirectory() }
        return String(cString: dir)
    }()
}

/// A loose file: listed flat, and only removable from the list, since the sandbox
/// grants the file and not its folder.
private struct LooseFileRow: View {
    let file: BoundFile
    let workspace: Workspace
    let actions: FileActions

    var body: some View {
        if let url = file.url {
            row(url)
                .tag(url)
        } else {
            row(nil)
                .selectionDisabled()
        }
    }

    private func row(_ url: URL?) -> some View {
        HStack(spacing: Space.s2) {
            Label {
                Text(file.name)
                    .bedrockType(.callout)
                    .lineLimit(1)
            } icon: {
                Image(systemName: url == nil ? "exclamationmark.triangle.fill" : "doc.text")
                    .foregroundStyle(url == nil ? Colors.warning : Colors.textMuted)
            }
            Spacer(minLength: Space.s1)
            Text(url == nil ? String(localized: "Unavailable") : (url?.pathExtension.lowercased() ?? ""))
                .bedrockType(.caption)
                .foregroundStyle(Colors.textSubtle)
        }
        .help(Text(url?.path(percentEncoded: false) ?? file.file.lastKnownPath))
        .contextMenu {
            if let url {
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            Button("Remove from List") { actions.removeLooseFile(file, from: workspace) }
        }
    }
}

/// The rows under a folder: subfolders as disclosure groups, then documents.
private struct FileNodeRows: View {
    let node: FileNode
    let workspace: Workspace
    let actions: FileActions

    var body: some View {
        ForEach(node.children ?? []) { child in
            if child.isFolder {
                DisclosureGroup(isExpanded: expansion(of: child)) {
                    FileNodeRows(node: child, workspace: workspace, actions: actions)
                } label: {
                    FolderRow(node: child, workspace: workspace, actions: actions)
                }
            } else {
                DocumentRow(node: child, workspace: workspace, actions: actions)
                    .tag(child.url)
            }
        }
    }

    private func expansion(of folder: FileNode) -> Binding<Bool> {
        Binding(
            get: { workspace.isExpanded(folder.url) },
            set: { workspace.setExpanded(folder.url, $0) })
    }
}

private struct FolderRow: View {
    let node: FileNode
    let workspace: Workspace
    let actions: FileActions

    var body: some View {
        Label {
            Text(node.name).bedrockType(.callout)
        } icon: {
            Image(systemName: "folder")
        }
        .foregroundStyle(Colors.textMuted)
        .draggable(node.url)
        .dropDestination(for: URL.self) { urls, _ in
            return actions.move(urls, into: node.url, workspace: workspace)
        }
        .contextMenu {
            FolderMenu(url: node.url, workspace: workspace, actions: actions)
            Divider()
            ItemMenu(url: node.url, isFolder: true, workspace: workspace, actions: actions)
        }
    }
}

private struct DocumentRow: View {
    let node: FileNode
    let workspace: Workspace
    let actions: FileActions

    var body: some View {
        HStack(spacing: Space.s2) {
            Label {
                Text(node.url.deletingPathExtension().lastPathComponent)
                    .bedrockType(.callout)
                    .lineLimit(1)
            } icon: {
                Image(systemName: "doc.text")
                    .foregroundStyle(Colors.textMuted)
            }
            Spacer(minLength: Space.s1)
            Text(node.url.pathExtension.lowercased())
                .bedrockType(.caption)
                .foregroundStyle(Colors.textSubtle)
        }
        .draggable(node.url)
        .contextMenu {
            ItemMenu(url: node.url, isFolder: false, workspace: workspace, actions: actions)
        }
    }
}

/// Commands for anything inside a folder: make a page or a folder in it.
private struct FolderMenu: View {
    let url: URL
    let workspace: Workspace
    let actions: FileActions

    @State private var preferences = Preferences.shared

    var body: some View {
        Button(Phrase.newPage.text(in: preferences.wording)) {
            actions.createDocument(in: url, workspace: workspace)
        }
        Button("New Folder") { actions.createFolder(in: url, workspace: workspace) }
        Button("Content Template…") { actions.configuringTemplate = url }
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }
}

/// Commands for a file or subfolder: rename, reveal, banish.
private struct ItemMenu: View {
    let url: URL
    let isFolder: Bool
    let workspace: Workspace
    let actions: FileActions

    @State private var preferences = Preferences.shared

    var body: some View {
        Button("Rename…") { actions.startRename(url) }
        if !isFolder {
            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        Divider()
        Button(Phrase.moveToTrashItem.text(in: preferences.wording), role: .destructive) {
            actions.banish(url, workspace: workspace)
        }
    }
}
