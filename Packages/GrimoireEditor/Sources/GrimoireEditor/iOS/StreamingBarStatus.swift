#if os(iOS)
import Bedrock
import SwiftUI

/// The sparkle and "Writing…" / "Draft ready" line in the streaming bar.
struct StreamingBarStatus: View {
    let isFinished: Bool
    let lineLimit: Int?

    var body: some View {
        HStack(spacing: Space.s2) {
            Image(systemName: "sparkles")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
                .accessibilityHidden(true)
            Text(title)
                .bedrockType(.callout)
                .foregroundStyle(isFinished ? Colors.text : Colors.textMuted)
                .minimumScaleFactor(0.85)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var title: String {
        isFinished ? String(localized: "Draft ready") : String(localized: "Writing…")
    }
}
#endif
