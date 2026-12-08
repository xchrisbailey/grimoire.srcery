#if os(iOS)
import Bedrock
import SwiftUI

/// Block menu presented in the keyboard accessory view so the keyboard stays up while filtering and picking.
struct EditorBlockMenuView: View {
    @Bindable var model: BlockMenuModel
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s0) {
            HStack(spacing: Space.s2) {
                Text(model.title)
                    .textCase(.uppercase)
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
                    .accessibilityAddTraits(.isHeader)
                if !model.query.isEmpty {
                    Text(verbatim: "/\(model.query)")
                        .bedrockType(.code)
                        .foregroundStyle(Colors.primaryText)
                        .padding(.horizontal, Space.s2)
                        .padding(.vertical, Space.s1)
                        .background(Colors.primarySubtle, in: .rect(cornerRadius: Radius.sm))
                }
                Spacer()
                Button("Close", systemImage: "xmark.circle.fill", action: closeMenu)
                    .labelStyle(.iconOnly)
                    .bedrockType(.body)
                    .foregroundStyle(Colors.textMuted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                    .buttonStyle(.plain)
            }
            .padding(.leading, Space.s3)
            .padding(.trailing, Space.s1)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Space.s0) {
                        if model.items.isEmpty && !model.showsIntelligenceUnavailableNote {
                            Text(model.emptyState)
                                .bedrockType(.callout)
                                .foregroundStyle(Colors.textMuted)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .padding(.horizontal, Space.s3)
                                .padding(.vertical, Space.s2)
                        } else {
                            ForEach(model.items.enumerated(), id: \.element.id) { position, item in
                                EditorBlockMenuRow(item: item, isSelected: position == model.selected) {
                                    choose(at: position)
                                }
                                .id(item.id)
                            }
                        }
                        if model.showsIntelligenceUnavailableNote, let message = model.intelligenceUnavailableMessage {
                            if !model.items.isEmpty {
                                Divider()
                                    .padding(.vertical, Space.s1)
                            }
                            EditorBlockMenuUnavailableRow(message: message)
                        }
                    }
                    .padding(.vertical, Space.s1)
                }
                .onChange(of: model.selected) { _, _ in
                    if let item = model.selectedItem {
                        proxy.scrollTo(item.id)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(model.title))
    }

    private func choose(at position: Int) {
        model.onChoose?(position)
    }

    private func closeMenu() {
        onClose()
    }
}

#Preview("Light") {
    let model = BlockMenuModel()
    model.title = "Blocks"
    model.query = "h"
    model.items = Spellbook.matching("h").map {
        BlockMenuModel.Item(id: $0.id, title: $0.title, subtitle: $0.subtitle, icon: $0.icon, hint: $0.hint)
    }
    return EditorBlockMenuView(model: model) {}
        .frame(height: 236)
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .light)
}

#Preview("Dark") {
    let model = BlockMenuModel()
    model.title = "Spells"
    model.items = Spellbook.standard.prefix(5).map {
        BlockMenuModel.Item(id: $0.id, title: $0.title, subtitle: $0.subtitle, icon: $0.icon, hint: $0.hint)
    }
    return EditorBlockMenuView(model: model) {}
        .frame(height: 236)
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .dark)
}
#endif
