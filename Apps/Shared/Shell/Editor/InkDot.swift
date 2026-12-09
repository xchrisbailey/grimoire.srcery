import Bedrock
import SwiftUI

/// The dot in the toolbar: accent while there are unsaved edits, muted once they're saved.
struct InkDot: View {
    let isWet: Bool
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        dot
            .frame(width: 7, height: 7)
            .help(isWet ? Text("Ink still wet") : Text("Ink dry"))
            .accessibilityLabel(isWet ? Text("Ink still wet") : Text("Ink dry"))
            .padding(.horizontal, Space.s1)
    }

    @ContentBuilder
    private var dot: some View {
        if differentiateWithoutColor && !isWet {
            Circle()
                .strokeBorder(Colors.textMuted, lineWidth: 1.5)
        } else {
            Circle()
                .fill(isWet ? Colors.accent : Colors.textMuted.opacity(0.5))
        }
    }
}

#Preview("Ink Dot (Light)") {
    HStack(spacing: Space.s4) {
        InkDot(isWet: true)
        InkDot(isWet: false)
    }
    .padding()
    .background(Colors.bg)
    .environment(\.colorScheme, .light)
}

#Preview("Ink Dot (Dark)") {
    HStack(spacing: Space.s4) {
        InkDot(isWet: true)
        InkDot(isWet: false)
    }
    .padding()
    .background(Colors.bg)
    .environment(\.colorScheme, .dark)
}
