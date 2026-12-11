import Bedrock
import SwiftUI

/// A project folder the app can no longer open, with the button that grants access again.
struct NeedsAccessSection: View {
    let regrant: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("Grimoire can't open this folder anymore. It may have moved, or access needs to be granted again.")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            Button("Grant Access…", action: regrant)
                #if os(macOS)
            .controlSize(.small)
                #endif
        }
        .padding(.vertical, Space.s1)
    }
}
