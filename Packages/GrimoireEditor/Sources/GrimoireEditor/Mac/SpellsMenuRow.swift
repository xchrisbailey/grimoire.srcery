#if os(macOS)
import Bedrock
import SwiftUI

/// One row of the Spells menu: its icon, title and subtitle, and the key hint.
struct SpellsMenuRow: View {
    let item: SpellsMenuModel.Item
    let selected: Bool

    @ScaledMetric private var iconBadge: CGFloat = 28

    var body: some View {
        HStack(spacing: Space.s2) {
            if let icon = item.icon {
                Image(systemName: icon)
                    .bedrockType(.caption)
                    .frame(width: iconBadge, height: iconBadge)
                    .foregroundStyle(selected ? Colors.primaryText : Colors.textMuted)
                    .background {
                        RoundedRectangle(cornerRadius: Radius.sm)
                            .fill(Colors.bgSurface)
                            .strokeBorder(selected ? Colors.primary : Colors.border)
                    }
                    .accessibilityHidden(true)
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
    }
}
#endif
