#if os(macOS)
import Bedrock
import SwiftUI

/// One of the find bar's options, labelled by its abbreviation and named for VoiceOver.
struct FindOptionToggle: View {
    let label: String
    @Binding var isOn: Bool
    let help: String

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(label).bedrockType(.caption)
        }
        .toggleStyle(.button)
        .help(help)
        .accessibilityLabel(Text(help))
    }
}
#endif
