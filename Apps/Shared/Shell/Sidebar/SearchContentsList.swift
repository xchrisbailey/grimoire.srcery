import Bedrock
import GrimoireCore
import GrimoireIntelligence
import GrimoireShell
import SwiftUI

/// Find in Project's matches, grouped by page, with the related passages beside them.
struct SearchContentsList: View {
    let window: WindowState

    private var search: ProjectSearch { window.search }

    var body: some View {
        List {
            #if os(iOS)
            if search.isPatternInvalid {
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
                    ForEach(file.matches) { match in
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

    private func openMatch(_ url: URL, range: NSRange) {
        Task { await window.open(url, revealing: range) }
    }

    private func openPassage(_ hit: PassageHit) {
        Task {
            await window.open(
                hit.passage.url, revealing: NSRange(location: hit.passage.location, length: 0))
        }
    }
}
