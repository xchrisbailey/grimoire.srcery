import Bedrock
import GrimoireShell
import SwiftUI

/// A window's palette over its content, with a layer behind it that dismisses on a click.
struct PaletteOverlay: View {
    let window: WindowState
    let palette: GrimoireShell.Palette
    let dismiss: () -> Void

    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ZStack(alignment: .top) {
            Button(action: dismiss) {
                Color.clear.contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Dismiss Palette"))
            PaletteView(palette: palette, items: items) {
                dismiss()
                Task { @MainActor in window.editor.focusEditor() }
            }
            // Smaller margins on a short window: the palette's list shrinks rather than
            // running off the bottom at the window's 640x400 minimum.
            .padding(.top, Space.s8)
            .padding(.horizontal, Space.s4)
            .id(palette)
        }
    }

    private var items: [PaletteItem] {
        switch palette {
        case .summon, .headings:
            CommandPalette.items(for: palette, in: window)
        case .incantations:
            Incantations.items(
                for: window, openWindow: { openWindow(id: "project") }, openSettings: { openSettings() })
        }
    }
}
