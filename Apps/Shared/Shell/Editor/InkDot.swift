import Bedrock
import SwiftUI

/// The dot in the toolbar: accent while there are unsaved edits, subtle once they're saved.
struct InkDot: View {
    let isWet: Bool

    var body: some View {
        Circle()
            .fill(isWet ? Colors.accent : Colors.textSubtle.opacity(0.5))
            .frame(width: 7, height: 7)
            .help(isWet ? Text("Ink still wet") : Text("Ink dry"))
            .accessibilityLabel(isWet ? Text("Ink still wet") : Text("Ink dry"))
            .padding(.horizontal, Space.s1)
    }
}
