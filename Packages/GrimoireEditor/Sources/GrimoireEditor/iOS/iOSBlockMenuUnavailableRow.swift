#if os(iOS)
import Bedrock
import SwiftUI

/// Quiet note inside the block menu explaining why Apple Intelligence actions are hidden.
struct EditorBlockMenuUnavailableRow: View {
    let message: String

    @ScaledMetric private var iconBadge: CGFloat = 28

    var body: some View {
        HStack(spacing: Space.s2) {
            Image(systemName: "sparkles")
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .frame(width: iconBadge, height: iconBadge)
                .accessibilityHidden(true)
            Text(message)
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s2)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Light") {
    EditorBlockMenuUnavailableRow(message: "This iPhone can't run Apple Intelligence.")
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .light)
}

#Preview("Dark") {
    EditorBlockMenuUnavailableRow(message: "Turn on Apple Intelligence in Settings to use these features.")
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .dark)
}
#endif
