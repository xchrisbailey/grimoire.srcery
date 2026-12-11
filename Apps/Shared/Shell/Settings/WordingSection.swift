import Bedrock
import GrimoireCore
import SwiftUI

/// Settings › Appearance's wording toggle, which switches the app's vocabulary.
struct WordingSection: View {
    @Environment(Preferences.self) private var preferences

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("Wording")
                .bedrockType(.title3)
            Toggle("Use magic wording", isOn: Bindable(preferences).usesMagicWording)
            Text(
                // swiftlint:disable:next line_length
                "Names features in fantasy terms: Incantations for the command palette, Spells for the block menu, Summon to open a page. Only the names change."
            )
            .bedrockType(.caption)
            .foregroundStyle(Colors.textMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
