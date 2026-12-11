import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// A search field over a ranked list: type to filter, ↑↓ to choose, ↵ to run, esc to close.
struct PaletteView: View {
    let palette: GrimoireShell.Palette
    let items: [PaletteItem]
    let close: () -> Void

    @State private var query = ""
    @State private var selected = 0
    /// Ranked once per query or item change, so moving the selection doesn't fuzzy-match again.
    @State private var results: [PaletteItem] = []
    @Environment(Preferences.self) private var preferences
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @ScaledMetric private var iconSize: CGFloat = 24
    @FocusState private var focused: Bool

    var body: some View {
        let wording = preferences.wording
        VStack(alignment: .leading, spacing: Space.s0) {
            Text(palette.title(in: wording))
                .textCase(.uppercase)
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
                            ContentUnavailableView(
                                palette.emptyMessage(in: wording), systemImage: "magnifyingglass"
                            )
                            .padding(.vertical, Space.s3)
                        }
                        ForEach(results.enumerated(), id: \.element.id) { position, item in
                            Button {
                                selected = position
                                run(results)
                            } label: {
                                row(item, isSelected: position == selected)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .id(item.id)
                            .accessibilityAddTraits(position == selected ? .isSelected : [])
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
            .foregroundStyle(Colors.textMuted)
            .padding(.horizontal, Space.s4)
            .padding(.vertical, Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        }
        // Flexible on macOS too, so the palette fits a window at its 640x400 minimum.
        .frame(minWidth: 320, maxWidth: 560)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
        .onAppear { focused = true }
        .onChange(of: query, initial: true) {
            selected = 0
            refresh()
        }
        .onChange(of: items.map(\.id), initial: true) {
            refresh()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(palette.title(in: wording)))
    }

    /// A 44pt target on iOS; the pointer reaches a tighter row on the Mac.
    private static let rowMinHeight: CGFloat = {
        #if os(iOS)
        44
        #else
        36
        #endif
    }()

    private func refresh() {
        results = Array(CommandPalette.filter(items, query: query).prefix(200))
        if selected >= results.count { selected = 0 }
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
                    .frame(width: iconSize, height: iconSize)
                    .foregroundStyle(isSelected ? Colors.primaryText : Colors.textMuted)
                    .accessibilityHidden(true)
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
                .foregroundStyle(Colors.textMuted)
            if differentiateWithoutColor, isSelected {
                Image(systemName: "checkmark")
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.primaryText)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Space.s2)
        .padding(.vertical, Space.s1)
        .frame(minHeight: Self.rowMinHeight)
        .background(isSelected ? Colors.primarySubtle : .clear, in: .rect(cornerRadius: Radius.sm))
    }
}

#Preview("Palette View (Light)") {
    PaletteView(
        palette: .incantations,
        items: [
            PaletteItem(
                id: "view.raw",
                title: "Show Raw Source",
                subtitle: "Switch editor mode",
                shortcut: "⇧⌘R",
                icon: "chevron.left.forwardslash.chevron.right",
                perform: {}),
            PaletteItem(
                id: "spell.h2",
                title: "Insert Heading 2",
                shortcut: "##",
                icon: "textformat.size",
                perform: {}),
        ],
        close: {}
    )
    .padding()
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(Preferences.shared)
    .environment(\.colorScheme, .light)
}

#Preview("Palette View (Dark)") {
    PaletteView(
        palette: .incantations,
        items: [
            PaletteItem(
                id: "view.raw",
                title: "Show Raw Source",
                subtitle: "Switch editor mode",
                shortcut: "⇧⌘R",
                icon: "chevron.left.forwardslash.chevron.right",
                perform: {}),
            PaletteItem(
                id: "spell.h2",
                title: "Insert Heading 2",
                shortcut: "##",
                icon: "textformat.size",
                perform: {}),
        ],
        close: {}
    )
    .padding()
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(Preferences.shared)
    .environment(\.colorScheme, .dark)
}
