import Bedrock
import GrimoireCore
import SwiftUI

/// What changes between a version and now: removed lines red, added lines green.
struct VersionDiffView: View {
    let diff: LineDiff?

    var body: some View {
        if let diff {
            VStack(alignment: .leading, spacing: Space.s0) {
                Text(summary(diff))
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
                    .padding(.horizontal, Space.s4)
                    .padding(.vertical, Space.s3)
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Space.s0) {
                        ForEach(diff.lines) { line in
                            DiffRow(line: line)
                        }
                    }
                    .padding(.vertical, Space.s2)
                }
            }
            .background(Colors.bg)
        } else {
            Text("Choose a version to see what's changed since.")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Colors.bg)
        }
    }

    private func summary(_ diff: LineDiff) -> String {
        diff.isEmpty
            ? String(localized: "Same as now")
            : String(localized: "Restoring removes \(diff.added) lines and brings back \(diff.removed)")
    }
}
