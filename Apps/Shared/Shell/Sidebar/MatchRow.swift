import Bedrock
import GrimoireCore
import SwiftUI

/// One match: its line number and the line, with the match picked out.
struct MatchRow: View {
    let match: LineMatch

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            Text(String(match.line))
                .bedrockType(.caption.numeric)
                .foregroundStyle(Colors.textMuted)
                .frame(minWidth: 24, alignment: .trailing)
            Text(highlighted)
                .bedrockType(.callout)
                .lineLimit(2)
        }
    }

    private var highlighted: AttributedString {
        var text = AttributedString(match.preview)
        text.foregroundColor = Colors.textMuted
        let preview = match.preview as NSString
        guard NSMaxRange(match.previewRange) <= preview.length,
            let range = Range(match.previewRange, in: match.preview),
            let lower = AttributedString.Index(range.lowerBound, within: text),
            let upper = AttributedString.Index(range.upperBound, within: text)
        else { return text }
        text[lower..<upper].foregroundColor = Colors.primaryText
        text[lower..<upper].backgroundColor = Colors.primarySubtle
        return text
    }
}
