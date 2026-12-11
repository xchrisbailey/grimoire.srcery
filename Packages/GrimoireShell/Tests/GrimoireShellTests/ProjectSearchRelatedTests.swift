import Testing

@testable import GrimoireShell

@MainActor @Suite struct ProjectSearchRelatedTests {
    /// A passage that already says the query is in the literal results, so listing it again as
    /// related repeats it. Matching ignores case and accents, as the search fields do.
    @Test func passagesThatAlreadySayTheQueryAreNotRelated() {
        #expect(ProjectSearch.mentions("potion", in: "Potion brewing"))
        #expect(ProjectSearch.mentions("cafe", in: "A café on the corner"))
        #expect(ProjectSearch.mentions("potion", in: "potions for sale"))
        #expect(!ProjectSearch.mentions("potion", in: "Brewing a draught"))
    }
}
