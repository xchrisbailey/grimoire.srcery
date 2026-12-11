import Bedrock
import SwiftUI

/// The dot in the toolbar: accent while there are unsaved edits, muted once they're saved.
struct InkDot: View {
    let isWet: Bool
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        Circle()
            .fill(fillColor)
            .strokeBorder(outline, lineWidth: 1.5)
            .frame(width: 7, height: 7)
            .help(isWet ? Text("Ink still wet") : Text("Ink dry"))
            .accessibilityLabel(isWet ? Text("Ink still wet") : Text("Ink dry"))
            .padding(.horizontal, Space.s1)
    }

    private var fillColor: Color {
        isWet ? Colors.accent : (differentiateWithoutColor ? .clear : Colors.borderStrong)
    }

    /// Dry ink gets an outline, and no fill, when colour alone can't tell the two states apart.
    private var outline: Color {
        differentiateWithoutColor && !isWet ? Colors.textMuted : .clear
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
