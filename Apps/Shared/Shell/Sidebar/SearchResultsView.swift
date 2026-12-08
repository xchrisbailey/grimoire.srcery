import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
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
                    Button {
                        search.end()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .accessibilityLabel(Text("Close search"))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Colors.textMuted)
                    .help(Text("Back to files (esc)"))
                }
                optionsRow(search: $search)
                    .controlSize(.small)
            }
            .padding(.horizontal, Space.s3)
            .padding(.bottom, Space.s2)

            contentsList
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
                pagesList
            case .contents:
                optionsRow(search: $search)
                    .padding(.horizontal, Space.s3)
                    .padding(.vertical, Space.s2)
                contentsList
            }
        }
    }

    private var pagesList: some View {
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
    #endif

    private func optionsRow(search: Bindable<ProjectSearch>) -> some View {
        HStack(spacing: Space.s2) {
            option("Aa", isOn: search.caseSensitive, help: String(localized: "Match case"))
            option(".*", isOn: search.regex, help: String(localized: "Regular expression"))
            option("W", isOn: search.wholeWord, help: String(localized: "Whole words"))
            Spacer()
            Text(summary)
                .bedrockType(.caption)
                .foregroundStyle(self.search.search.isInvalid ? Colors.dangerText : Colors.textMuted)
        }
    }

    private var contentsList: some View {
        List {
            #if os(iOS)
            if search.search.isInvalid {
                ContentUnavailableView("Invalid Pattern", systemImage: "exclamationmark.triangle")
                    .listRowBackground(Colors.bg)
                    .listRowSeparator(.hidden)
            } else if search.query.isEmpty {
                ContentUnavailableView(
                    "Search Contents",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("Type a word or phrase to search inside pages.")
                )
                .listRowBackground(Colors.bg)
                .listRowSeparator(.hidden)
            } else if !search.isSearching && search.results.isEmpty && search.related.isEmpty {
                ContentUnavailableView.search
                    .listRowBackground(Colors.bg)
                    .listRowSeparator(.hidden)
            }
            #endif
            ForEach(search.results) { file in
                Section {
                    ForEach(file.matches, id: \.range) { match in
                        Button {
                            openMatch(file.document.url, range: match.range)
                        } label: {
                            MatchRow(match: match)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    HStack(spacing: Space.s2) {
                        Text(file.document.name)
                            .bedrockType(.callout)
                            .foregroundStyle(Colors.textMuted)
                        Text(String(file.matches.count))
                            .bedrockType(.caption.numeric)
                            .foregroundStyle(Colors.textMuted)
                        Spacer(minLength: Space.s1)
                        Text(file.document.path)
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                }
            }
            if !search.related.isEmpty {
                Section {
                    ForEach(search.related) { hit in
                        Button {
                            openPassage(hit)
                        } label: {
                            PassageRow(hit: hit)
                                .frame(
                                    maxWidth: .infinity,
                                    minHeight: passageRowMinHeight,
                                    alignment: .leading
                                )
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Label("Related passages", systemImage: "sparkles")
                        .bedrockType(.callout)
                        .foregroundStyle(Colors.textMuted)
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    private var passageRowMinHeight: CGFloat? {
        #if os(iOS)
        44
        #else
        nil
        #endif
    }

    private func openPage(_ url: URL) {
        Task { await window.select(url) }
    }

    private func openMatch(_ url: URL, range: NSRange) {
        Task { await window.open(url, revealing: range) }
    }

    private func openPassage(_ hit: PassageHit) {
        Task {
            await window.open(
                hit.passage.url, revealing: NSRange(location: hit.passage.location, length: 0))
        }
    }

    private var summary: String {
        if search.search.isInvalid { return String(localized: "Invalid pattern") }
        if search.query.isEmpty { return "" }
        if search.isSearching && search.results.isEmpty { return String(localized: "Searching…") }
        if search.results.isEmpty { return search.related.isEmpty ? String(localized: "No matches") : "" }
        return String(localized: "\(search.matchCount) in \(search.results.count) files")
    }

    private func option(_ label: String, isOn: Binding<Bool>, help: String) -> some View {
        Toggle(isOn: isOn) {
            Text(label)
                .bedrockType(.caption)
                #if os(iOS)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
                #endif
        }
        .toggleStyle(.button)
        .help(help)
        .accessibilityLabel(Text(help))
    }
}

/// One match: its line number and the line, with the match picked out.
private struct MatchRow: View {
    let match: LineMatch

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            Text(String(match.line))
                .bedrockType(.caption.numeric)
                .foregroundStyle(Colors.textMuted)
                .frame(minWidth: 24, alignment: .trailing)
            Text(highlighted)
                .bedrockType(.callout)
                .lineLimit(2)
        }
    }

    private var highlighted: AttributedString {
        var text = AttributedString(match.preview)
        text.foregroundColor = Colors.textMuted
        let preview = match.preview as NSString
        guard NSMaxRange(match.previewRange) <= preview.length,
            let range = Range(match.previewRange, in: match.preview),
            let lower = AttributedString.Index(range.lowerBound, within: text),
            let upper = AttributedString.Index(range.upperBound, within: text)
        else { return text }
        text[lower..<upper].foregroundColor = Colors.primaryText
        text[lower..<upper].backgroundColor = Colors.primarySubtle
        return text
    }
}
