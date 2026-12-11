import GrimoireShell
import Testing

/// What VoiceOver reads for a heading in the iPhone title menu: its title and its level in
/// words, never the `#` markers.
@Suite struct DocumentHeadingTests {
    @Test func aTitledHeadingReadsItsTitleThenItsLevel() {
        let heading = DocumentHeading(title: "Brewing Steps", level: 2, offset: 0)
        #expect(heading.spokenTitle == "Brewing Steps, Heading 2")
    }

    @Test func anUntitledHeadingReadsOnlyItsLevel() {
        let heading = DocumentHeading(title: "", level: 3, offset: 0)
        #expect(heading.spokenTitle == "Heading 3")
    }
}
