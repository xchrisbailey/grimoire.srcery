import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

#if os(macOS)
#endif

struct FolderRow: View {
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
