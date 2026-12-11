import GrimoireCore
import GrimoireShell
import SwiftUI

struct ItemMenu: View {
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
