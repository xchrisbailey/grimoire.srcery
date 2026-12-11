import Testing

@testable import GrimoireCore

/// Count labels inflect for singular and plural through automatic grammar agreement.
struct CountTextTests {
    @Test func sizesAndCountsAgreeWithOneAndMany() {
        #expect(CountText.spaces(1) == "1 space")
        #expect(CountText.spaces(4) == "4 spaces")
        #expect(CountText.words(1) == "1 word")
        #expect(CountText.words(2_000) == "2,000 words")
        #expect(CountText.matches(1) == "1 match")
        #expect(CountText.matches(12) == "12 matches")
        #expect(CountText.matches(1, inFiles: 1) == "1 in 1 file")
        #expect(CountText.matches(3, inFiles: 2) == "3 in 2 files")
        #expect(CountText.unchangedLines(1) == "1 unchanged line")
        #expect(CountText.unchangedLines(9) == "9 unchanged lines")
    }

    @Test func restoringVersionsCountsBothLines() {
        #expect(CountText.restoringLines(added: 1, removed: 1) == "Restoring removes 1 line and brings back 1 line")
        #expect(CountText.restoringLines(added: 2, removed: 3) == "Restoring removes 2 lines and brings back 3 lines")
    }
}
