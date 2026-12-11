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
                title: "Done",
                symbol: "keyboard.chevron.compact.down"
            ) {
                trigger(.dismissKeyboard)
            }
            .padding(.horizontal, Space.s1)
        }
        .frame(minHeight: 52)
    }

    static func scrollableItems(in wording: Wording) -> [EditorFormatBarItem] {
        wording == .magic ? magicItems : plainItems
    }

    /// Built once per wording, so a body pass from `canUndo`/`canRedo` doesn't localize
    /// every label again.
    private static let plainItems: [EditorFormatBarItem] = items(blockTitle: "Blocks")
    private static let magicItems: [EditorFormatBarItem] = items(blockTitle: "Spells")

    private static func items(blockTitle: LocalizedStringResource) -> [EditorFormatBarItem] {
        [
            EditorFormatBarItem(
                id: "blocks",
                title: blockTitle,
                symbol: "slash.circle",
                action: .openBlockMenu),
            EditorFormatBarItem(id: "heading", title: "Heading", symbol: "number", action: .format(.heading)),
            EditorFormatBarItem(id: "bold", title: "Bold", symbol: "bold", action: .format(.bold)),
            EditorFormatBarItem(id: "italic", title: "Italic", symbol: "italic", action: .format(.italic)),
            EditorFormatBarItem(id: "list", title: "List", symbol: "list.bullet", action: .format(.list)),
            EditorFormatBarItem(id: "todo", title: "To-do", symbol: "checklist", action: .format(.todo)),
            EditorFormatBarItem(id: "link", title: "Link", symbol: "link", action: .format(.link)),
            EditorFormatBarItem(
                id: "code",
                title: "Code",
                symbol: "chevron.left.forwardslash.chevron.right",
                action: .format(.code)),
            EditorFormatBarItem(id: "undo", title: "Undo", symbol: "arrow.uturn.backward", action: .undo),
            EditorFormatBarItem(id: "redo", title: "Redo", symbol: "arrow.uturn.forward", action: .redo),
        ]
    }

    static func buttonTitles(in wording: Wording) -> [String] {
        scrollableItems(in: wording).map { String(localized: $0.title) } + [String(localized: "Done")]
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
