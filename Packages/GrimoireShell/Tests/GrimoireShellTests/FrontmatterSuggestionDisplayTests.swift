import GrimoireIntelligence
import Testing

@testable import GrimoireShell

struct FrontmatterSuggestionDisplayTests {
    @Test func summaryLineOmitsTheSeparatorWhenThereAreNoTags() {
        let untagged = FrontmatterSuggestion(title: "Brewing", tags: [], summary: "How tea is made.")
        #expect(untagged.summaryLine == "How tea is made.")

        let tagged = FrontmatterSuggestion(title: "Brewing", tags: ["tea"], summary: "How tea is made.")
        #expect(tagged.summaryLine == "tea — How tea is made.")
    }

    @Test func summaryLineListsEveryTag() {
        let suggestion = FrontmatterSuggestion(title: "Brewing", tags: ["tea", "herbs"], summary: "Steeping.")
        #expect(!suggestion.summaryLine.hasPrefix(" — "))
        #expect(suggestion.summaryLine.hasSuffix(" — Steeping."))
        #expect(suggestion.summaryLine.contains("tea"))
        #expect(suggestion.summaryLine.contains("herbs"))
    }
}
