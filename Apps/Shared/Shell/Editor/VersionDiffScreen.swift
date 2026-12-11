#if os(iOS)
import GrimoireCore
import SwiftUI

/// One kept version's diff from the page as it is now, compared off the main actor.
struct VersionDiffScreen: View {
    let entry: VersionBrowser.Entry
    let currentText: String
    @State private var diff: LineDiff?

    var body: some View {
        VersionDiffView(diff: diff)
            .navigationTitle(entry.title)
            .navigationBarTitleDisplayMode(.inline)
            .task(id: entry.id) {
                let from = entry.text
                let to = currentText
                let compared = await Task.detached(priority: .userInitiated) {
                    LineDiff(from: from, to: to)
                }.value
                guard !Task.isCancelled else { return }
                diff = compared
            }
    }
}
#endif
