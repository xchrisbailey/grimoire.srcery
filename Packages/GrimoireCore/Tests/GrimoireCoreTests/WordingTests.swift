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

    @Test func openingAndCreatingPagesSpeakBothWordings() {
        #expect(Phrase.openQuicklyTitle.text(in: .plain) == "Open Quickly")
        #expect(Phrase.openQuicklyTitle.text(in: .magic) == "Summon a page")
        #expect(Phrase.openQuicklyFooter.text(in: .plain) == "↵ open")
        #expect(Phrase.openQuicklyFooter.text(in: .magic) == "↵ summon")
        #expect(Phrase.openPage.text(in: .plain) == "Open a page")
        #expect(Phrase.openPage.text(in: .magic) == "Summon a page")
        #expect(Phrase.newPage.text(in: .plain) == "New Page")
        #expect(Phrase.newPage.text(in: .magic) == "Conjure a page")
        #expect(Phrase.editorEmptyState.text(in: .plain) == "Choose a page in the sidebar, or create a new one.")
        #expect(Phrase.editorEmptyState.text(in: .magic) == "Choose a page in the sidebar, or conjure a new one.")
        #expect(Phrase.frontmatterSuggestion.text(in: .plain) == "This page has no frontmatter. Add a title and tags?")
        #expect(
            Phrase.frontmatterSuggestion.text(in: .magic) == "This page has no frontmatter. Conjure a title and tags?")
    }

    @Test func folderActionsAndTheAboutLineSpeakBothWordings() {
        #expect(Phrase.addFolder.text(in: .plain) == "Add a folder")
        #expect(Phrase.addFolder.text(in: .magic) == "Bind a folder")
        #expect(Phrase.removeFolder.text(in: .plain) == "Remove Folder from Project")
        #expect(Phrase.removeFolder.text(in: .magic) == "Unbind Folder")
        #expect(Phrase.addFolderConfirmation.text(in: .plain) == "Add")
        #expect(Phrase.addFolderConfirmation.text(in: .magic) == "Bind")
        #expect(Phrase.moveToTrashItem.text(in: .plain) == "Move to Trash…")
        #expect(Phrase.moveToTrashItem.text(in: .magic) == "Banish…")
        #expect(Phrase.moveToTrashConfirmation.text(in: .plain) == "Move to Trash")
        #expect(Phrase.moveToTrashConfirmation.text(in: .magic) == "Banish")
        #expect(Phrase.emptyProject.text(in: .plain) == "This project is empty. Add a folder to begin.")
        #expect(Phrase.emptyProject.text(in: .magic) == "This grimoire is empty. Bind a folder to begin.")
        #expect(Phrase.aboutLine(version: "1.0", in: .plain) == "Grimoire 1.0, made at srcery.computer")
        #expect(Phrase.aboutLine(version: "1.0", in: .magic) == "Grimoire 1.0, bound at srcery.computer")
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
