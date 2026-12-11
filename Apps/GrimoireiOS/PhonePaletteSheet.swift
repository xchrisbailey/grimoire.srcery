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
    /// Built once when the sheet opens, so moving the selection only re-ranks below.
    @State private var items: [PaletteItem] = []
    @State private var results: [PaletteItem] = []
    @FocusState private var focused: Bool

    var body: some View {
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
                if results.isEmpty {
                    // Outside the List: empty-state content in a row loses its centring and
                    // its own spacing.
                    ContentUnavailableView(
                        palette.emptyMessage(in: wording),
                        systemImage: "magnifyingglass"
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(results.enumerated(), id: \.element.id) { position, item in
                            PhonePaletteRow(item: item, isSelected: position == selected) {
                                select(item, at: position)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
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
        .onAppear { rebuildItems() }
        .onChange(of: palette) { _, _ in
            resetForPaletteChange()
        }
        .onChange(of: query, initial: true) {
            selected = 0
            refreshResults()
        }
    }

    private func resetForPaletteChange() {
        query = ""
        selected = 0
        focused = true
        rebuildItems()
    }

    private func rebuildItems() {
        items = CommandPalette.phoneItems(for: palette, in: window)
        refreshResults()
    }

    private func refreshResults() {
        results = Array(CommandPalette.filter(items, query: query).prefix(200))
        if selected >= results.count { selected = 0 }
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
