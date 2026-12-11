#if os(macOS)
import Bedrock
import SwiftUI

/// The menu's content: header, rows and the key hints footer.
struct SpellsMenuView: View {
    @Bindable var model: SpellsMenuModel

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s0) {
            Text(model.title)
                .textCase(.uppercase)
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
                            Button {
                                model.onChoose?(position)
                            } label: {
                                SpellsMenuRow(item: item, selected: position == model.selected)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .id(item.id)
                            .accessibilityAddTraits(position == model.selected ? .isSelected : [])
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
}
#endif
