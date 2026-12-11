import GrimoireCore
import GrimoireEditor

@MainActor
public extension Preferences {
    /// The checks as the editor takes them.
    var textChecking: TextChecking {
        TextChecking(
            spelling: checksSpelling, grammar: checksSpelling && checksGrammar, correction: correctsSpelling,
            smartQuotes: smartQuotes, smartDashes: smartDashes, textReplacement: textReplacement)
    }

    /// Takes a change made from the Edit menu.
    func update(from checking: TextChecking) {
        checksSpelling = checking.spelling
        if checking.spelling { checksGrammar = checking.grammar }
        correctsSpelling = checking.correction
        smartQuotes = checking.smartQuotes
        smartDashes = checking.smartDashes
        textReplacement = checking.textReplacement
    }
}
