#if os(macOS)
import AppKit
import Bedrock
import GrimoireCore
import SwiftUI

/// What the Spells menu shows: spells after `/`, or languages after the Code block spell.
@MainActor @Observable
final class SpellsMenuModel {
    struct Item: Identifiable, Equatable {
        let id: String
        let title: String
        let subtitle: String
        let icon: String?
        let hint: String
    }

    var title = ""
    var items: [Item] = []
    var selected = 0
    /// The wording the menu's own labels use, set with the title on every keystroke.
    var wording: Wording = .plain
    var onChoose: ((Int) -> Void)?

    var selectedItem: Item? { items.indices.contains(selected) ? items[selected] : nil }
    var emptyState: String { Phrase.blockMenuEmptyState.text(in: wording) }
    var returnHint: String { Phrase.blockMenuFooter.text(in: wording) }
}

/// The floating Spells menu, anchored under the caret. It's a child panel that never takes
/// focus, so typing keeps going to the text view while it's open.
@MainActor
final class SpellsMenu {
    let model = SpellsMenuModel()
    private var panel: NSPanel?
    static let width: CGFloat = 300

    var isOpen: Bool { panel?.isVisible == true }

    /// Shows the menu beside `caretRect` (screen coordinates), flipping above the caret when
    /// there's no room below.
    func show(at caretRect: CGRect, in window: NSWindow) {
        let panel = panel ?? makePanel()
        self.panel = panel
        let height = contentHeight
        let screen = window.screen?.visibleFrame ?? window.frame
        var origin = CGPoint(x: caretRect.minX - 8, y: caretRect.minY - height - 6)
        if origin.y < max(screen.minY, window.frame.minY) { origin.y = caretRect.maxY + 6 }
        origin.x = min(max(origin.x, screen.minX + 4), screen.maxX - Self.width - 4)
        panel.setFrame(CGRect(origin: origin, size: CGSize(width: Self.width, height: height)), display: true)
        if panel.parent == nil { window.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)
    }

    func close() {
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    func moveSelection(by step: Int) {
        guard !model.items.isEmpty else { return }
        model.selected = (model.selected + step + model.items.count) % model.items.count
        announceSelection()
    }

    /// Reads the selected item aloud for VoiceOver.
    func announceSelection() {
        guard let item = model.selectedItem else { return }
        NSAccessibility.post(
            element: NSApp.mainWindow as Any, notification: .announcementRequested,
            userInfo: [.announcement: "\(item.title), \(item.subtitle)", .priority: NSAccessibilityPriorityLevel.high])
    }

    private var contentHeight: CGFloat {
        let rows = CGFloat(min(model.items.count, 7))
        return 34 + max(rows, 1) * 44 + 34
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.contentView = NSHostingView(
            rootView: SpellsMenuView(model: model)
                .tint(Colors.primary)
                .bedrockFontSet(.geist)
        )
        return panel
    }
}

/// The menu's content: header, rows and the key hints footer.
struct SpellsMenuView: View {
    @Bindable var model: SpellsMenuModel

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s0) {
            Text(model.title.uppercased())
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .padding(.horizontal, Space.s3)
                .padding(.top, Space.s3)
                .padding(.bottom, Space.s1)
                .accessibilityAddTraits(.isHeader)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: Space.s0) {
                        if model.items.isEmpty {
                            Text(model.emptyState)
                                .bedrockType(.callout)
                                .foregroundStyle(Colors.textMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(Space.s3)
                        }
                        ForEach(model.items.enumerated(), id: \.element.id) { position, item in
                            row(item, selected: position == model.selected)
                                .id(item.id)
                                .contentShape(.rect)
                                .onTapGesture { model.onChoose?(position) }
                        }
                    }
                    .padding(.horizontal, Space.s2)
                }
                .onChange(of: model.selected) {
                    if let item = model.selectedItem { proxy.scrollTo(item.id) }
                }
            }
            Divider()
            HStack(spacing: Space.s3) {
                Text("↑↓ choose")
                Text(model.returnHint)
                Text("esc close")
            }
            .bedrockType(.caption)
            .foregroundStyle(Colors.textSubtle)
            .padding(.horizontal, Space.s3)
            .padding(.vertical, Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        }
        .frame(width: SpellsMenu.width)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.lg))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(model.title))
    }

    private func row(_ item: SpellsMenuModel.Item, selected: Bool) -> some View {
        HStack(spacing: Space.s2) {
            if let icon = item.icon {
                Image(systemName: icon)
                    .bedrockType(.caption)
                    .frame(width: 28, height: 28)
                    .foregroundStyle(selected ? Colors.primaryText : Colors.textMuted)
                    .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.sm))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.sm)
                            .strokeBorder(selected ? Colors.primary : Colors.border)
                    }
            }
            VStack(alignment: .leading, spacing: Space.s0) {
                Text(item.title)
                    .bedrockType(.callout)
                    .foregroundStyle(selected ? Colors.primaryText : Colors.text)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .bedrockType(.caption)
                        .foregroundStyle(Colors.textMuted)
                }
            }
            Spacer(minLength: Space.s1)
            Text(item.hint)
                .bedrockType(.caption.numeric)
                .foregroundStyle(Colors.textSubtle)
        }
        .padding(.horizontal, Space.s2)
        .padding(.vertical, Space.s1)
        .frame(minHeight: 44)
        .background(selected ? Colors.primarySubtle : .clear, in: .rect(cornerRadius: Radius.sm))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}
#endif
