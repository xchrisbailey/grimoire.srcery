import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Find in Project, in the sidebar: the query and its options, then matches grouped by
/// file. Clicking a match opens the file at it.
struct SearchResultsView: View {
    let window: WindowState
    @FocusState private var focused: Bool

    private var search: ProjectSearch { window.search }

    var body: some View {
        #if os(macOS)
        macBody
        #else
        iosBody
        #endif
    }

    #if os(macOS)
    private var macBody: some View {
        @Bindable var search = search
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Space.s2) {
                HStack(spacing: Space.s2) {
                    TextField("Find in project", text: $search.query)
                        .textFieldStyle(.roundedBorder)
                        .focused($focused)
                        .onKeyPress(.escape) {
                            search.end()
                            return .handled
                        }
                    Button("Close search", systemImage: "xmark.circle.fill") {
                        search.end()
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Colors.textMuted)
                    .help(Text("Back to files (esc)"))
                }
                SearchOptionsRow(search: search, summary: summary)
                    .controlSize(.small)
            }
            .padding(.horizontal, Space.s3)
            .padding(.bottom, Space.s2)

            SearchContentsList(window: window)
        }
        .onChange(of: search.focusRequest, initial: true) { focused = true }
    }
    #endif

    #if os(iOS)
    private var iosBody: some View {
        @Bindable var search = search
        return VStack(spacing: 0) {
            switch search.scope {
            case .pages:
                SearchPagesList(window: window)
            case .contents:
                SearchOptionsRow(search: search, summary: summary)
                    .padding(.horizontal, Space.s3)
                    .padding(.vertical, Space.s2)
                SearchContentsList(window: window)
            }
        }
    }
    #endif

    private var summary: String {
        if search.isPatternInvalid { return String(localized: "Invalid pattern") }
        if search.query.isEmpty { return "" }
        if search.isSearching && search.results.isEmpty { return String(localized: "Searching…") }
        if search.results.isEmpty { return search.related.isEmpty ? String(localized: "No matches") : "" }
        return CountText.matches(search.matchCount, inFiles: search.results.count)
    }
}
