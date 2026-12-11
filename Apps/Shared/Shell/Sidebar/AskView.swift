import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import GrimoireShell
import SwiftUI

/// Ask your project, in the sidebar: a question, the answer as it's written, and the
/// passages it cites. Each citation opens its page at the passage.
struct AskView: View {
    let window: WindowState
    @FocusState private var focused: Bool

    private var ask: ProjectAsk { window.ask }

    var body: some View {
        @Bindable var ask = ask
        VStack(spacing: 0) {
            HStack(spacing: Space.s2) {
                TextField("Ask about your pages", text: $ask.question)
                    .textFieldStyle(.roundedBorder)
                    .focused($focused)
                    .onSubmit { window.askProject() }
                    .onKeyPress(.escape) {
                        ask.end()
                        return .handled
                    }
                Button("Close", systemImage: "xmark.circle.fill") {
                    ask.end()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(Colors.textMuted)
                #if os(iOS)
                .frame(minWidth: 44, minHeight: 44)
                #endif
                .help(Text("Back to files (esc)"))
            }
            .padding(.horizontal, Space.s3)
            .padding(.bottom, Space.s2)
            Text(status)
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.s3)
                .padding(.bottom, Space.s2)
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s4) {
                    if let error = ask.error {
                        Text(error).bedrockType(.callout).foregroundStyle(Colors.dangerText)
                    } else if let answer = ask.answer {
                        answerView(answer)
                    } else if ask.isAnswering {
                        HStack(spacing: Space.s2) {
                            ProgressView().controlSize(.small)
                            Text("Searching your pages…").bedrockType(.callout).foregroundStyle(Colors.textMuted)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.s3)
                .padding(.bottom, Space.s3)
            }
        }
        .onChange(of: ask.focusRequest, initial: true) { focused = true }
        .environment(\.openURL, OpenURLAction { url in openCitation(url) })
    }

    private var status: String {
        if let message = IntelligenceService.shared.status(for: window.project).message { return message }
        guard let semantic = window.semantic else { return "" }
        if semantic.isIndexing { return String(localized: "Reading pages…") }
        #if os(macOS)
        return String(localized: "Answers come from your pages, on this Mac.")
        #else
        return String(localized: "Answers come from your pages, on this device.")
        #endif
    }

    @ViewBuilder
    private func answerView(_ answer: ProjectAnswer) -> some View {
        Text(ask.asked)
            .bedrockType(.callout)
            .foregroundStyle(Colors.textMuted)
        Text(Self.linked(answer))
            .bedrockType(.callout)
            .foregroundStyle(Colors.text)
            .textSelection(.enabled)
        let cited = answer.citedNumbers
        if !cited.isEmpty && !ask.isAnswering {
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
                        .frame(
                            maxWidth: .infinity,
                            minHeight: citationMinHeight,
                            alignment: .leading
                        )
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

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

    private func openCitation(_ url: URL) -> OpenURLAction.Result {
        guard url.scheme == "grimoire-source", let number = Int(url.absoluteString.dropFirst("grimoire-source:".count)),
            let answer = ask.answer, (1...answer.sources.count).contains(number)
        else { return .systemAction }
        open(answer.sources[number - 1])
        return .handled
    }

    private func open(_ hit: PassageHit) {
        Task { await window.open(hit.passage.url, revealing: NSRange(location: hit.passage.location, length: 0)) }
    }
}
