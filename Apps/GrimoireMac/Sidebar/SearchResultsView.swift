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
        @Bindable var search = search
        VStack(spacing: 0) {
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
                HStack(spacing: Space.s2) {
                    option("Aa", isOn: $search.caseSensitive, help: String(localized: "Match case"))
                    option(".*", isOn: $search.regex, help: String(localized: "Regular expression"))
                    option("W", isOn: $search.wholeWord, help: String(localized: "Whole words"))
                    Spacer()
                    Text(summary)
                        .bedrockType(.caption)
                        .foregroundStyle(search.search.isInvalid ? Colors.dangerText : Colors.textMuted)
                }
                .controlSize(.small)
            }
            .padding(.horizontal, Space.s3)
            .padding(.bottom, Space.s2)

            List {
                ForEach(search.results) { file in
                    Section {
                        ForEach(file.matches, id: \.range) { match in
                            MatchRow(match: match)
                                .contentShape(.rect)
                                .onTapGesture { window.open(file.document.url, revealing: match.range) }
                        }
                    } header: {
                        HStack(spacing: Space.s2) {
                            Text(file.document.name)
                                .bedrockType(.callout)
                                .foregroundStyle(Colors.textMuted)
                            Text(String(file.matches.count))
                                .bedrockType(.caption.numeric)
                                .foregroundStyle(Colors.textSubtle)
                            Spacer(minLength: Space.s1)
                            Text(file.document.path)
                                .bedrockType(.caption)
                                .foregroundStyle(Colors.textSubtle)
                                .lineLimit(1)
                                .truncationMode(.head)
                        }
                    }
                }
                if !search.related.isEmpty {
                    Section {
                        ForEach(search.related) { hit in
                            PassageRow(hit: hit)
                                .contentShape(.rect)
                                .onTapGesture {
                                    window.open(
                                        hit.passage.url, revealing: NSRange(location: hit.passage.location, length: 0))
                                }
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
        .onChange(of: search.focusRequest, initial: true) { focused = true }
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
            Text(label).bedrockType(.caption)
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
                .foregroundStyle(Colors.textSubtle)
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

/// A passage found by meaning: where it is, and its first lines.
struct PassageRow: View {
    let hit: PassageHit

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(place)
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
            Text(hit.passage.text)
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
                .lineLimit(2)
        }
    }

    private var place: String {
        [hit.passage.path, hit.passage.heading].compactMap { $0 }.joined(separator: " › ")
    }
}
