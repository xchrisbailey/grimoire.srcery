import Bedrock
import GrimoireCore
import SwiftUI

/// One line of a version diff. A constant row type keeps the lazy stack's rows stable while
/// the diff underneath changes.
struct DiffRow: View {
    let line: DiffLine

    var body: some View {
        // A constant container keeps each lazy row's type stable as the diff changes.
        VStack(alignment: .leading, spacing: Space.s0) {
            switch line.kind {
            case .skipped(let count):
                HStack(spacing: Space.s1) {
                    Text(verbatim: "⋯")
                        .accessibilityHidden(true)
                    Text(CountText.unchangedLines(count))
                }
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s1)
                .accessibilityElement(children: .combine)
            case .same, .added, .removed:
                HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                    Text(marker)
                        .foregroundStyle(tint)
                        .accessibilityHidden(true)
                    Text(line.text.isEmpty ? " " : line.text)
                        .foregroundStyle(line.kind == .same ? Colors.textMuted : Colors.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .bedrockType(.code)
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s0)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(rowBackground)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessibilityLabel)
            }
        }
    }

    private var marker: String {
        switch line.kind {
        case .added: "+"
        case .removed: "−"
        default: " "
        }
    }

    private var accessibilityLabel: String {
        switch line.kind {
        case .added: String(localized: "Added: \(line.text)")
        case .removed: String(localized: "Removed: \(line.text)")
        case .same, .skipped: line.text
        }
    }

    private var tint: Color {
        switch line.kind {
        case .added: Colors.successText
        case .removed: Colors.dangerText
        default: Colors.textMuted
        }
    }

    private var rowBackground: Color {
        switch line.kind {
        case .added: Colors.successSubtle
        case .removed: Colors.dangerSubtle
        default: .clear
        }
    }
}
