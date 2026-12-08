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
                        ForEach(diff.lines.enumerated(), id: \.offset) { _, line in
                            row(line)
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

    @ViewBuilder private func row(_ line: DiffLine) -> some View {
        switch line.kind {
        case .skipped(let count):
            Text("⋯ \(count) unchanged lines")
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s1)
                .accessibilityLabel("\(count) unchanged lines")
        case .same, .added, .removed:
            HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                Text(marker(for: line.kind))
                    .foregroundStyle(tint(line.kind))
                    .accessibilityHidden(true)
                Text(line.text.isEmpty ? " " : line.text)
                    .foregroundStyle(line.kind == .same ? Colors.textMuted : Colors.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .bedrockType(.code)
            .padding(.horizontal, Space.s4)
            .padding(.vertical, Space.s0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(rowBackground(line.kind))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityLabel(for: line))
        }
    }

    private func marker(for kind: DiffLine.Kind) -> String {
        switch kind {
        case .added: "+"
        case .removed: "−"
        default: " "
        }
    }

    private func accessibilityLabel(for line: DiffLine) -> String {
        switch line.kind {
        case .added: String(localized: "Added: \(line.text)")
        case .removed: String(localized: "Removed: \(line.text)")
        case .same, .skipped: line.text
        }
    }

    private func tint(_ kind: DiffLine.Kind) -> Color {
        switch kind {
        case .added: Colors.successText
        case .removed: Colors.dangerText
        default: Colors.textMuted
        }
    }

    private func rowBackground(_ kind: DiffLine.Kind) -> Color {
        switch kind {
        case .added: Colors.successSubtle
        case .removed: Colors.dangerSubtle
        default: .clear
        }
    }
}
