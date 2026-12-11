import GrimoireCore
import GrimoireShell
import SwiftUI

struct FolderMenu: View {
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
        Button("Content Template…") { actions.configuringTemplate = ContentTemplateFolder(folder: url) }
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        #endif
    }
}
