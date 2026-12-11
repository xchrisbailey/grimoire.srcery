import Bedrock
import GrimoireCore
import SwiftUI

/// The quiet line at the foot of the page: word count and reading time, and in focus
/// mode, how to leave.
struct WordCountStatus: View {
    let text: String
    let wordsPerMinute: Double
    let inFocusMode: Bool

    /// Counted off the typing path, a moment after the last edit.
    @State private var words = 0
    @State private var hasCounted = false

    var body: some View {
        HStack(spacing: Space.s4) {
            Text(CountText.words(words))
            Text("\(max(1, Int((Double(words) / max(wordsPerMinute, 1)).rounded()))) min read")
            if inFocusMode { Text("esc to wake") }
        }
        .bedrockType(.caption.numeric)
        .foregroundStyle(Colors.textMuted)
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s1)
        .glassEffect(inFocusMode ? .identity : .regular, in: .capsule)
        .padding(.bottom, inFocusMode ? Space.s5 : Space.s3)
        .allowsHitTesting(false)
        .task(id: text) {
            // The page's first count shows straight away; later ones wait for a pause in
            // typing and count off the main actor, so a long page never stalls a keystroke.
            if hasCounted {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
            }
            let counted = await Task.detached(priority: .utility) {
                Self.countWords(in: text)
            }.value
            guard !Task.isCancelled else { return }
            words = counted
            hasCounted = true
        }
    }

    private nonisolated static func countWords(in text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count { $0.contains { $0.isLetter || $0.isNumber } }
    }
}
