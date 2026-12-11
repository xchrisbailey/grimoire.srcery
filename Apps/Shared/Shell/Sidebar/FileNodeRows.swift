import GrimoireCore
import GrimoireShell
import SwiftUI

#if os(macOS)
#endif

struct FileNodeRows: View {
    let node: FileNode
    @Bindable var workspace: Workspace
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
        $workspace[folderExpansion: folder.url]
    }
}
