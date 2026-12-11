import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

#if os(macOS)
#endif

struct DocumentRow: View {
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
