#if os(iOS)
import Bedrock
import SwiftUI

/// One selectable row in the iOS keyboard block menu.
struct EditorBlockMenuRow: View {
    let item: BlockMenuModel.Item
    let isSelected: Bool
    let action: () -> Void

    @ScaledMetric private var iconBadge: CGFloat = 28

    init(item: BlockMenuModel.Item, isSelected: Bool = false, action: @escaping () -> Void) {
        self.item = item
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s2) {
                if let icon = item.icon {
                    Image(systemName: icon)
                        .bedrockType(.callout)
                        .foregroundStyle(isSelected ? Colors.primaryText : Colors.textMuted)
                        .frame(width: iconBadge, height: iconBadge)
                        .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.sm))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.sm)
                                .strokeBorder(isSelected ? Colors.primary : Colors.border)
                        }
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Space.s0) {
                    Text(item.title)
                        .bedrockType(.callout)
                        .foregroundStyle(isSelected ? Colors.primaryText : Colors.text)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                    }
                }
                Spacer(minLength: Space.s1)
                if !item.hint.isEmpty {
                    Text(item.hint)
                        .bedrockType(.caption.numeric)
                        .foregroundStyle(Colors.textMuted)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Space.s3)
            .padding(.vertical, Space.s1)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(isSelected ? Colors.primarySubtle : .clear, in: .rect(cornerRadius: Radius.sm))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("Light") {
    EditorBlockMenuRow(
        item: BlockMenuModel.Item(
            id: "h1",
            title: "Heading 1",
            subtitle: "Large section heading",
            icon: "textformat.size.larger",
            hint: "#"),
        isSelected: true
    ) {}
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Dark") {
    EditorBlockMenuRow(
        item: BlockMenuModel.Item(
            id: "table",
            title: "Table",
            subtitle: "Rows and columns",
            icon: "tablecells",
            hint: "/table"),
        isSelected: false
    ) {}
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
#endif
