import Bedrock
import GrimoireIntelligence
import SwiftUI

/// An answer with its `[n]` citations linked, its cited sources, and the question it answers.
/// Its own view so typing the next question doesn't re-parse the answer on every keystroke.
struct AskAnswerView: View {
    let answer: ProjectAnswer
    let asked: String
    let isAnswering: Bool
    let open: (PassageHit) -> Void

    /// Parsed once per answer rather than once per render.
    @State private var linked = AttributedString()

    var body: some View {
        Text(asked)
            .bedrockType(.callout)
            .foregroundStyle(Colors.textMuted)
            .onChange(of: answer, initial: true) {
                linked = Self.linked(answer)
            }
        Text(linked)
            .bedrockType(.callout)
            .foregroundStyle(Colors.text)
            .textSelection(.enabled)
        let cited = answer.citedNumbers
        if !cited.isEmpty && !isAnswering {
            VStack(alignment: .leading, spacing: Space.s2) {
                Text("Sources")
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
                ForEach(cited, id: \.self) { number in
                    let hit = answer.sources[number - 1]
                    Button {
                        open(hit)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                            Text(verbatim: "\(number)")
                                .bedrockType(.caption.numeric)
                                .foregroundStyle(Colors.primaryText)
                            PassageRow(hit: hit)
                        }
                        .frame(maxWidth: .infinity, minHeight: citationMinHeight, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// A 44pt tap target on iOS.
    private var citationMinHeight: CGFloat? {
        #if os(iOS)
        44
        #else
        nil
        #endif
    }

    /// The answer with each `[n]` a link to its source.
    static func linked(_ answer: ProjectAnswer) -> AttributedString {
        var result = AttributedString()
        var rest = Substring(answer.text)
        while let match = rest.firstMatch(of: /\[(\d+)\]/) {
            result += AttributedString(String(rest[..<match.range.lowerBound]))
            var citation = AttributedString(String(rest[match.range]))
            if let number = Int(match.1), (1...answer.sources.count).contains(number) {
                citation.link = URL(string: "grimoire-source:\(number)")
                citation.foregroundColor = Colors.primaryText
            }
            result += citation
            rest = rest[match.range.upperBound...]
        }
        return result + AttributedString(String(rest))
    }
}
