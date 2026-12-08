#if os(iOS)
import Bedrock
import GrimoireCore
import SwiftUI

/// Horizontally scrolling format bar above the iOS keyboard with Done pinned at the trailing end.
struct EditorFormatBarView: View {
    let canUndo: Bool
    let canRedo: Bool
    let wording: Wording
    let perform: (EditorAccessoryAction) -> Void

    var body: some View {
        HStack(spacing: Space.s0) {
            ScrollView(.horizontal) {
                HStack(spacing: Space.s1) {
                    ForEach(Self.scrollableItems(in: wording)) { item in
                        EditorAccessoryButton(title: item.title, symbol: item.symbol) {
                            trigger(item.action)
                        }
                        .disabled(isDisabled(item.action))
                    }
                }
                .padding(.horizontal, Space.s2)
            }
            .scrollIndicators(.hidden)
            Divider()
                .frame(height: 24)
            EditorAccessoryButton(
                title: String(localized: "Done"),
                symbol: "keyboard.chevron.compact.down"
            ) {
                trigger(.dismissKeyboard)
            }
            .padding(.horizontal, Space.s1)
        }
        .frame(minHeight: 52)
    }

    static func scrollableItems(in wording: Wording) -> [EditorFormatBarItem] {
        [
            EditorFormatBarItem(
                id: "blocks",
                title: Phrase.blockMenuTitle.text(in: wording),
                symbol: "slash.circle",
                action: .openBlockMenu),
            EditorFormatBarItem(
                id: "heading", title: String(localized: "Heading"), symbol: "number", action: .format(.heading)),
            EditorFormatBarItem(id: "bold", title: String(localized: "Bold"), symbol: "bold", action: .format(.bold)),
            EditorFormatBarItem(
                id: "italic", title: String(localized: "Italic"), symbol: "italic", action: .format(.italic)),
            EditorFormatBarItem(
                id: "list", title: String(localized: "List"), symbol: "list.bullet", action: .format(.list)),
            EditorFormatBarItem(
                id: "todo", title: String(localized: "To-do"), symbol: "checklist", action: .format(.todo)),
            EditorFormatBarItem(id: "link", title: String(localized: "Link"), symbol: "link", action: .format(.link)),
            EditorFormatBarItem(
                id: "code",
                title: String(localized: "Code"),
                symbol: "chevron.left.forwardslash.chevron.right",
                action: .format(.code)),
            EditorFormatBarItem(
                id: "undo", title: String(localized: "Undo"), symbol: "arrow.uturn.backward", action: .undo),
            EditorFormatBarItem(
                id: "redo", title: String(localized: "Redo"), symbol: "arrow.uturn.forward", action: .redo),
        ]
    }

    static func buttonTitles(in wording: Wording) -> [String] {
        scrollableItems(in: wording).map(\.title) + [String(localized: "Done")]
    }

    private func isDisabled(_ action: EditorAccessoryAction) -> Bool {
        switch action {
        case .undo: !canUndo
        case .redo: !canRedo
        default: false
        }
    }

    private func trigger(_ action: EditorAccessoryAction) {
        perform(action)
    }
}

#Preview("Light") {
    EditorFormatBarView(canUndo: true, canRedo: false, wording: .plain) { _ in }
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .light)
}

#Preview("Dark") {
    EditorFormatBarView(canUndo: true, canRedo: true, wording: .magic) { _ in }
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .dark)
}
#endif
