import Bedrock
import SwiftUI

/// One of Find in Project's options, labelled by its abbreviation and named for VoiceOver.
struct SearchOptionToggle: View {
    let label: String
    @Binding var isOn: Bool
    let help: String

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(label)
                .bedrockType(.caption)
                #if os(iOS)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
                #endif
        }
        .toggleStyle(.button)
        .help(help)
        .accessibilityLabel(Text(help))
    }
}
