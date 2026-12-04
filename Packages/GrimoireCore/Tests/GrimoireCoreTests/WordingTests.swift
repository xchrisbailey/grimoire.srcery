import Testing

@testable import GrimoireCore

struct WordingTests {
    @Test func everyPhraseHasTwoDistinctWordings() {
        for phrase in Phrase.allCases {
            let plain = phrase.text(in: .plain)
            let magic = phrase.text(in: .magic)
            #expect(!plain.isEmpty, "\(phrase) is empty in plain wording")
            #expect(!magic.isEmpty, "\(phrase) is empty in magic wording")
            #expect(plain != magic, "\(phrase) reads the same in both wordings")
        }
    }

    @Test func labelsBuiltFromPiecesHaveTwoDistinctWordings() {
        let labels: [(name: String, label: (Wording) -> String)] = [
            ("insert", { Phrase.insert(block: "Heading 1", in: $0) }),
            ("intelligence", { Phrase.runIntelligence(action: "Summarize", in: $0) }),
            ("about", { Phrase.aboutLine(version: "1.0", in: $0) }),
        ]
        for (name, label) in labels {
            let plain = label(.plain)
            let magic = label(.magic)
            #expect(!plain.isEmpty, "\(name) is empty in plain wording")
            #expect(!magic.isEmpty, "\(name) is empty in magic wording")
            #expect(plain != magic, "\(name) reads the same in both wordings")
        }
    }

    @Test func searchTermsCoverBothWordings() {
        for phrase in Phrase.allCases {
            let terms = phrase.searchTerms
            #expect(terms.contains(phrase.text(in: .plain)))
            #expect(terms.contains(phrase.text(in: .magic)))
        }
        let insertTerms = Phrase.searchTerms(of: { Phrase.insert(block: "Heading 1", in: $0) })
        #expect(insertTerms.contains("Insert Heading 1"))
        #expect(insertTerms.contains("Cast Heading 1"))
    }

    @Test func commandPaletteSpeaksBothWordings() {
        #expect(Phrase.commandPaletteItem.text(in: .plain) == "Command Palette…")
        #expect(Phrase.commandPaletteItem.text(in: .magic) == "Incantations…")
        #expect(Phrase.commandPaletteTitle.text(in: .plain) == "Commands")
        #expect(Phrase.commandPaletteTitle.text(in: .magic) == "Incantations")
        #expect(Phrase.commandPaletteEmptyState.text(in: .plain) == "No commands match.")
        #expect(Phrase.commandPaletteEmptyState.text(in: .magic) == "No incantations match.")
        #expect(Phrase.commandPaletteFooter.text(in: .plain) == "↵ run")
        #expect(Phrase.commandPaletteFooter.text(in: .magic) == "↵ cast")
    }
}
