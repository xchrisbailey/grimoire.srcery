import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

#if os(macOS)
import AppKit
#endif

/// A project folder's section header: its alias or name, and where it lives.
struct RootHeader: View {
    let folder: BoundFolder
    let workspace: Workspace
    let actions: FileActions
    let regrant: () -> Void

    @Environment(Preferences.self) private var preferences

    var body: some View {
        HStack(spacing: Space.s2) {
            Text(folder.root.displayName)
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            if folder.status == .needsAccess {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Colors.warning)
                    .accessibilityLabel(Text("Needs access"))
                    .help(Text("Needs access"))
            }
            Spacer(minLength: Space.s1)
            Text(abbreviatedLocation)
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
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
struct LooseFileRow: View {
    let file: BoundFile
    let workspace: Workspace
    let actions: FileActions
    var onBrowseVersions: ((URL) -> Void)?

    var body: some View {
        let url = file.url
        row(url)
            .tag(url ?? Self.unavailableTag(for: file))
            .selectionDisabled(url == nil)
    }

    /// A non-nil tag for an unavailable file, so an empty selection can't match it.
    private static func unavailableTag(for file: BoundFile) -> URL {
        URL(filePath: "/.grimoire-unavailable/\(file.id.uuidString)")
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
                .foregroundStyle(Colors.textMuted)
        }
        .help(Text(url?.path(percentEncoded: false) ?? file.file.lastKnownPath))
        .contextMenu {
            if let url, let onBrowseVersions {
                Button("Browse Versions…", systemImage: "clock.arrow.circlepath") { onBrowseVersions(url) }
            }
            #if os(macOS)
            if let url {
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            #endif
            Button("Remove from List") { Task { await actions.removeLooseFile(file, from: workspace) } }
        }
    }
}

/// The rows under a folder: subfolders as disclosure groups, then documents.
struct FileNodeRows: View {
    let node: FileNode
    let workspace: Workspace
    let actions: FileActions
    var onBrowseVersions: ((URL) -> Void)?

    var body: some View {
        ForEach(node.subfolders) { child in
            DisclosureGroup(isExpanded: expansion(of: child)) {
                FileNodeRows(
                    node: child, workspace: workspace, actions: actions, onBrowseVersions: onBrowseVersions)
            } label: {
                FolderRow(node: child, workspace: workspace, actions: actions)
            }
        }
        ForEach(node.files) { child in
            DocumentRow(
                node: child, workspace: workspace, actions: actions, onBrowseVersions: onBrowseVersions
            )
            .tag(child.url)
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

    @Environment(Preferences.self) private var preferences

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
        #if os(iOS)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(
                Phrase.moveToTrashConfirmation.text(in: preferences.wording),
                systemImage: "trash",
                role: .destructive,
                action: banish
            )
        }
        #endif
    }

    #if os(iOS)
    private func banish() {
        actions.banish(node.url, workspace: workspace)
    }
    #endif
}

private struct DocumentRow: View {
    let node: FileNode
    let workspace: Workspace
    let actions: FileActions
    var onBrowseVersions: ((URL) -> Void)?

    @Environment(Preferences.self) private var preferences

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
            if !node.isDownloaded {
                Image(systemName: "icloud.and.arrow.down")
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
                    .accessibilityLabel(Text("Not downloaded"))
                    .help(Text("Not downloaded"))
            }
            Text(node.url.pathExtension.lowercased())
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
        }
        .draggable(node.url)
        .contextMenu {
            ItemMenu(
                url: node.url, isFolder: false, workspace: workspace, actions: actions,
                onBrowseVersions: onBrowseVersions)
        }
        #if os(iOS)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(
                Phrase.moveToTrashConfirmation.text(in: preferences.wording),
                systemImage: "trash",
                role: .destructive,
                action: banish
            )
        }
        #endif
    }

    #if os(iOS)
    private func banish() {
        actions.banish(node.url, workspace: workspace)
    }
    #endif
}

/// Commands for anything inside a folder: make a page or a folder in it.
private struct FolderMenu: View {
    let url: URL
    let workspace: Workspace
    let actions: FileActions

    @Environment(Preferences.self) private var preferences

    var body: some View {
        Button(Phrase.newPage.text(in: preferences.wording)) {
            actions.createDocument(in: url, workspace: workspace)
        }
        Button("New Folder") { actions.createFolder(in: url, workspace: workspace) }
        #if os(macOS)
        Button("Content Template…") { actions.configuringTemplate = url }
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        #endif
    }
}

/// Commands for a file or subfolder: rename, reveal, banish.
private struct ItemMenu: View {
    let url: URL
    let isFolder: Bool
    let workspace: Workspace
    let actions: FileActions
    var onBrowseVersions: ((URL) -> Void)?

    @Environment(Preferences.self) private var preferences

    var body: some View {
        Button("Rename…") { actions.startRename(url) }
        if !isFolder, let onBrowseVersions {
            Button("Browse Versions…", systemImage: "clock.arrow.circlepath") { onBrowseVersions(url) }
        }
        #if os(macOS)
        if !isFolder {
            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        #endif
        Divider()
        Button(Phrase.moveToTrashItem.text(in: preferences.wording), role: .destructive) {
            actions.banish(url, workspace: workspace)
        }
    }
}
