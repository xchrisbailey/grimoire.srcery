#if os(iOS)
import Bedrock
import SwiftUI

/// Streaming status and Keep / Discard controls shown above the iOS keyboard (or as a
/// floating glass bar when the keyboard is dismissed) while an AI action streams in or
/// awaits confirmation.
public struct EditorStreamingBarView: View {
    public let isFinished: Bool
    public let expands: Bool
    public let onKeep: () -> Void
    public let onDiscard: () -> Void

    public init(
        isFinished: Bool,
        expands: Bool = true,
        onKeep: @escaping () -> Void,
        onDiscard: @escaping () -> Void
    ) {
        self.isFinished = isFinished
        self.expands = expands
        self.onKeep = onKeep
        self.onDiscard = onDiscard
    }

    public var body: some View {
        HStack(spacing: Space.s2) {
            Image(systemName: "sparkles")
                .bedrockType(.callout)
                .foregroundStyle(Colors.primary)
                .accessibilityHidden(true)
            Text(statusTitle)
                .bedrockType(.callout)
                .foregroundStyle(isFinished ? Colors.text : Colors.textMuted)
                .minimumScaleFactor(0.85)
                .lineLimit(1)
            if expands {
                Spacer(minLength: Space.s2)
            }
            if isFinished {
                Button("Discard", role: .destructive, action: onDiscard)
                    .buttonStyle(.bordered)
                Button("Keep", action: onKeep)
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Stop", role: .destructive, action: onDiscard)
                    .buttonStyle(.bordered)
            }
        }
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s1)
        .frame(minHeight: expands ? 52 : 44)
    }

    private var statusTitle: String {
        isFinished ? String(localized: "Draft ready") : String(localized: "Writing…")
    }
}

#Preview("Light - Writing") {
    EditorStreamingBarView(isFinished: false, onKeep: {}, onDiscard: {})
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .light)
}

#Preview("Dark - Ready") {
    EditorStreamingBarView(isFinished: true, onKeep: {}, onDiscard: {})
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .dark)
}
#endif
