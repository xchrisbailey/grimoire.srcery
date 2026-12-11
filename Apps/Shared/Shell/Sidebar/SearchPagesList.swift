#if os(iOS)
import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Find in Project's page-name results, for the sidebar's Pages scope.
struct SearchPagesList: View {
    let window: WindowState

    private var search: ProjectSearch { window.search }

    var body: some View {
        let pages = search.pageResults
        return List {
            if pages.isEmpty {
                if search.query.trimmingCharacters(in: .whitespaces).isEmpty {
                    ContentUnavailableView("No Pages", systemImage: "doc.text")
                        .listRowBackground(Colors.bg)
                        .listRowSeparator(.hidden)
                } else {
                    ContentUnavailableView.search
                        .listRowBackground(Colors.bg)
                        .listRowSeparator(.hidden)
                }
            } else {
                ForEach(pages) { document in
                    Button {
                        openPage(document.url)
                    } label: {
                        PageSearchRow(document: document)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    private func openPage(_ url: URL) {
        Task { await window.select(url) }
    }
}
#endif
