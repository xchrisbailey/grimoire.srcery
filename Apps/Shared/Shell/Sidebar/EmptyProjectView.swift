import GrimoireCore
import GrimoireShell
import SwiftUI

/// The sidebar's empty state, which says how loose files got there when they have no project.
struct EmptyProjectView: View {
    let project: Project
    let window: WindowState

    var body: some View {
        if project.kind == .unsorted {
            ContentUnavailableView {
                Label(Phrase.emptyProject.text(in: window.wording), systemImage: "tray")
            } description: {
                Text("Markdown files opened from Finder that belong to no project are kept here.")
            }
        } else {
            ContentUnavailableView {
                Label(Phrase.emptyProject.text(in: window.wording), systemImage: "folder")
            }
        }
    }
}
