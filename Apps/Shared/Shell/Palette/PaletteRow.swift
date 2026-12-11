import Bedrock
import GrimoireShell
import SwiftUI

/// One palette row: its icon, title and subtitle, the shortcut, and a check mark for the
/// selection when colour alone can't show it.
struct PaletteRow: View {
    let item: PaletteItem
    let isSelected: Bool

    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @ScaledMetric private var iconSize: CGFloat = 24

    /// A 44pt target on iOS; the pointer reaches a tighter row on the Mac.
    private static let rowMinHeight: CGFloat = {
        #if os(iOS)
        44
        #else
        36
        #endif
    }()

    var body: some View {
        HStack(spacing: Space.s2) {
            if let icon = item.icon {
                Image(systemName: icon)
                    .bedrockType(.caption)
                    .frame(width: iconSize, height: iconSize)
                    .foregroundStyle(isSelected ? Colors.primaryText : Colors.textMuted)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Space.s0) {
                Text(item.title)
                    .bedrockType(.callout)
                    .foregroundStyle(isSelected ? Colors.primaryText : Colors.text)
                    .lineLimit(1)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .bedrockType(.caption)
                        .foregroundStyle(Colors.textMuted)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            .padding(.leading, CGFloat(item.indent) * Space.s3)
            Spacer(minLength: Space.s2)
            Text(item.shortcut)
                .bedrockType(.caption.numeric)
                .foregroundStyle(Colors.textMuted)
            if differentiateWithoutColor, isSelected {
                Image(systemName: "checkmark")
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.primaryText)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Space.s2)
        .padding(.vertical, Space.s1)
        .frame(minHeight: Self.rowMinHeight)
        .background(isSelected ? Colors.primarySubtle : .clear, in: .rect(cornerRadius: Radius.sm))
    }
}
