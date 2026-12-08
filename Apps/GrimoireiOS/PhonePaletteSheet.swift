import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The iPhone command palette sheet (Commands / Quick Open / Jump to Heading):
/// opens with the search field focused and filters commands live below.
struct PhonePaletteSheet: View {
    let window: WindowState
    let palette: GrimoireShell.Palette
    let onSelect: (PaletteItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selected = 0
    @FocusState private var focused: Bool

    private var items: [PaletteItem] {
        CommandPalette.phoneItems(for: palette, in: window)
    }

    private var filtered: [PaletteItem] {
        Array(CommandPalette.filter(items, query: query).prefix(200))
    }

    var body: some View {
        let results = filtered
        let wording = window.wording
        NavigationStack {
            VStack(spacing: Space.s0) {
                PhonePaletteSearchField(
                    prompt: palette.prompt,
                    query: $query,
                    focused: $focused,
                    onSubmit: { runSelected(results) },
                    onMoveUp: { move(-1, count: results.count) },
                    onMoveDown: { move(1, count: results.count) },
                    onClose: close)
                Divider()
                List {
                    if results.isEmpty {
                        ContentUnavailableView(
                            palette.emptyMessage(in: wording),
                            systemImage: "magnifyingglass"
                        )
                        .listRowBackground(Colors.bg)
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(results.enumerated(), id: \.element.id) { position, item in
                            PhonePaletteRow(item: item, isSelected: position == selected) {
                                select(item, at: position)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .background(Colors.bg)
            .navigationTitle(palette.title(in: wording))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: close)
                }
            }
        }
        .focusedSceneValue(\.windowState, window)
        .task { focused = true }
        .onChange(of: palette) { _, _ in
            resetForPaletteChange()
        }
        .onChange(of: query) { _, _ in
            selected = 0
        }
    }

    private func resetForPaletteChange() {
        query = ""
        selected = 0
        focused = true
    }

    private func move(_ step: Int, count: Int) {
        guard count > 0 else { return }
        selected = (selected + step + count) % count
    }

    private func runSelected(_ results: [PaletteItem]) {
        guard results.indices.contains(selected) else { return }
        select(results[selected], at: selected)
    }

    private func select(_ item: PaletteItem, at position: Int) {
        selected = position
        onSelect(item)
    }

    private func close() {
        dismiss()
    }
}

#Preview("Command Palette Sheet (Light)") {
    let controller = PhoneLibraryController()
    PhonePaletteSheet(
        window: controller.makeWindow(),
        palette: .incantations,
        onSelect: { _ in }
    )
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Command Palette Sheet (Dark)") {
    let controller = PhoneLibraryController()
    PhonePaletteSheet(
        window: controller.makeWindow(),
        palette: .incantations,
        onSelect: { _ in }
    )
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
