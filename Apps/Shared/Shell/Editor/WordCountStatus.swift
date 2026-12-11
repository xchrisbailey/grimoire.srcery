import Bedrock
import GrimoireCore
import SwiftUI

/// The quiet line at the foot of the page: word count and reading time, and in focus
/// mode, how to leave.
struct WordCountStatus: View {
    let text: String
    let wordsPerMinute: Double
    let inFocusMode: Bool

    /// Counted once per page edit rather than on every render.
    @State private var words = 0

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
        .onChange(of: text, initial: true) {
            words = Self.countWords(in: text)
        }
    }

    private static func countWords(in text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count { $0.contains { $0.isLetter || $0.isNumber } }
    }
}

/// What went wrong saving `name`, for the banner above the editor and the alert that offers to discard.
func saveFailureMessage(_ error: Error, name: String) -> String {
    let code = (error as? CocoaError)?.code
    if code == .fileWriteNoPermission || code == .fileWriteVolumeReadOnly {
        return String(localized: "Couldn't save \(name). The folder is read-only.")
    }
    return String(localized: "Couldn't save \(name). \(error.localizedDescription)")
}
