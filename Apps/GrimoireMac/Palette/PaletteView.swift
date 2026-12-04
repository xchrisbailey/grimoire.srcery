import Bedrock
import GrimoireCore
import GrimoireEditor
import SwiftUI

/// One row in a palette: a page to open, a command, a heading.
struct PaletteItem: Identifiable {
    var id: String
    var title: String
    var subtitle: String = ""
    /// The keyboard shortcut, shown at the row's end.
    var shortcut: String = ""
    var icon: String?
    /// Extra text the filter matches, such as a file's path.
    var keywords: String = ""
    /// Heading level, for indenting the outline.
    var indent: Int = 0
    var perform: () -> Void
}

/// The palettes that float over the window: Open Quickly (⌘P), the command palette (⌘K) and
/// the heading outline (⇧⌘J).
enum Palette: Equatable {
    case summon
    case incantations
    case headings

    var prompt: String {
        switch self {
        case .summon: String(localized: "Type part of a file name")
        case .incantations: String(localized: "Type a command")
        case .headings: String(localized: "Type part of a heading")
        }
    }

    func title(in wording: Wording) -> String {
        switch self {
        case .summon: Phrase.openQuicklyTitle.text(in: wording)
        case .incantations: Phrase.commandPaletteTitle.text(in: wording)
        case .headings: String(localized: "Jump to a heading")
        }
    }

    /// What ↵ does, for the footer.
    func returnHint(in wording: Wording) -> String {
        switch self {
        case .summon: Phrase.openQuicklyFooter.text(in: wording)
        case .incantations: Phrase.commandPaletteFooter.text(in: wording)
        case .headings: String(localized: "↵ jump")
        }
    }

    func emptyMessage(in wording: Wording) -> String {
        switch self {
        case .summon: String(localized: "No pages match.")
        case .incantations: Phrase.commandPaletteEmptyState.text(in: wording)
        case .headings: String(localized: "No headings match.")
        }
    }
}

/// A search field over a ranked list: type to filter, ↑↓ to choose, ↵ to run, esc to close.
struct PaletteView: View {
    let palette: Palette
    let items: [PaletteItem]
    let close: () -> Void

    @State private var query = ""
    @State private var selected = 0
    @State private var preferences = Preferences.shared
    @FocusState private var focused: Bool

    private var filtered: [PaletteItem] {
        FuzzyMatch.rank(items, by: query) { $0.title + " " + $0.keywords }
    }

    var body: some View {
        let results = Array(filtered.prefix(200))
        let wording = preferences.wording
        VStack(alignment: .leading, spacing: Space.s0) {
            Text(palette.title(in: wording).uppercased())
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .padding(.horizontal, Space.s4)
                .padding(.top, Space.s3)
                .accessibilityAddTraits(.isHeader)
            TextField(palette.prompt, text: $query)
                .textFieldStyle(.plain)
                .bedrockType(.body)
                .focused($focused)
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s2)
                .onSubmit { run(results) }
                .onKeyPress(.upArrow) {
                    move(-1, count: results.count)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    move(1, count: results.count)
                    return .handled
                }
                .onKeyPress(.escape) {
                    close()
                    return .handled
                }
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: Space.s0) {
                        if results.isEmpty {
                            Text(palette.emptyMessage(in: wording))
                                .bedrockType(.callout)
                                .foregroundStyle(Colors.textMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(Space.s4)
                        }
                        ForEach(results.enumerated(), id: \.element.id) { position, item in
                            row(item, isSelected: position == selected)
                                .id(item.id)
                                .contentShape(.rect)
                                .onTapGesture {
                                    selected = position
                                    run(results)
                                }
                        }
                    }
                    .padding(Space.s2)
                }
                .frame(maxHeight: 360)
                .onChange(of: selected) {
                    if results.indices.contains(selected) { proxy.scrollTo(results[selected].id) }
                }
            }
            Divider()
            HStack(spacing: Space.s3) {
                Text("↑↓ choose")
                Text(palette.returnHint(in: wording))
                Text("esc close")
            }
            .bedrockType(.caption)
            .foregroundStyle(Colors.textSubtle)
            .padding(.horizontal, Space.s4)
            .padding(.vertical, Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        }
        .frame(width: 560)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
        .onAppear { focused = true }
        .onChange(of: query) { selected = 0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(palette.title(in: wording)))
    }

    private func move(_ step: Int, count: Int) {
        guard count > 0 else { return }
        selected = (selected + step + count) % count
    }

    private func run(_ results: [PaletteItem]) {
        guard results.indices.contains(selected) else { return }
        let item = results[selected]
        close()
        item.perform()
    }

    private func row(_ item: PaletteItem, isSelected: Bool) -> some View {
        HStack(spacing: Space.s2) {
            if let icon = item.icon {
                Image(systemName: icon)
                    .bedrockType(.caption)
                    .frame(width: 24, height: 24)
                    .foregroundStyle(isSelected ? Colors.primaryText : Colors.textMuted)
            }
            VStack(alignment: .leading, spacing: Space.s0) {
                Text(item.title)
                    .bedrockType(.callout)
                    .foregroundStyle(isSelected ? Colors.primaryText : Colors.text)
                    .lineLimit(1)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .bedrockType(.caption)
                        .foregroundStyle(Colors.textMuted)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            .padding(.leading, CGFloat(item.indent) * Space.s3)
            Spacer(minLength: Space.s2)
            Text(item.shortcut)
                .bedrockType(.caption.numeric)
                .foregroundStyle(Colors.textSubtle)
        }
        .padding(.horizontal, Space.s2)
        .padding(.vertical, Space.s1)
        .frame(minHeight: 36)
        .background(isSelected ? Colors.primarySubtle : .clear, in: .rect(cornerRadius: Radius.sm))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
