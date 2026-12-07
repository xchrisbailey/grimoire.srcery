import Bedrock
import GrimoireIntelligence
import SwiftUI

/// A passage found by meaning: where it is, and its first lines.
struct PassageRow: View {
    let hit: PassageHit

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(place)
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
            Text(hit.passage.text)
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
                .lineLimit(2)
        }
    }

    private var place: String {
        [hit.passage.path, hit.passage.heading].compactMap { $0 }.joined(separator: " › ")
    }
}
