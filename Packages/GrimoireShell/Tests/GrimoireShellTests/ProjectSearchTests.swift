import Foundation
import GrimoireCore
import GrimoireIntelligence
import GrimoireShell
import Testing

/// Holds a related-passages lookup open until the test lets it return.
@MainActor
private final class RelatedGate {
    private(set) var started = false
    private var continuation: CheckedContinuation<Void, Never>?

    func wait() async {
        started = true
        await withCheckedContinuation { continuation = $0 }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

@MainActor @Suite struct ProjectSearchTests {
    @Test func searchesProjectPagesAndOpensMatch() async throws {
        let scratch = try Scratch()
        let projectFixture = try scratch.makeProject(files: [
            "a.md": "First line\nAlchemy note here\n",
            "b.md": "Alchemist handbook\n",
        ])
        let defaults = TestDefaults()
        let window = WindowState(
            library: projectFixture.library, preferences: Preferences(defaults: defaults), fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        defer { window.cleanup() }

        #expect(await window.selectProject(projectFixture.project.id))
        try await until { window.workspace?.folders.first?.status == .available }
        window.workspaceScanned()

        var revealed: [NSRange] = []
        window.onRevealRange = { revealed.append($0) }

        window.search.begin(with: "Alchemy")
        #expect(window.search.isActive)
        #expect(window.search.focusRequest == 1)
        try await until { !window.search.isSearching && !window.search.results.isEmpty }
        #expect(window.search.results.count == 1)
        #expect(window.search.matchCount == 1)
        let hit = try #require(window.search.results.first)
        #expect(hit.document.url.standardizedFileURL == projectFixture.root.appending(path: "a.md").standardizedFileURL)
        let match = try #require(hit.matches.first)

        await window.open(hit.document.url, revealing: match.range)
        await window.waitForOpen()
        #expect(
            window.selectedFile?.standardizedFileURL
                == projectFixture.root.appending(path: "a.md").standardizedFileURL)
        #expect(window.document != nil)
        #expect(revealed == [match.range])

        window.search.end()
        #expect(!window.search.isActive)
    }

    @Test func respectsCaseWholeWordRegexAndInvalidPattern() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: [
            "a.md": "potion Potion potions\nitem-42\n",
            "b.md": "POTION brewing\n",
        ])
        let window = fixture.window
        defer { window.cleanup() }
        window.workspaceScanned()
        await window.index.waitUntilRead()

        window.search.begin(with: "potion")
        try await until { !window.search.isSearching && window.search.results.count == 2 }
        #expect(window.search.matchCount == 4)

        window.search.caseSensitive = true
        try await until { !window.search.isSearching && window.search.matchCount == 2 }
        #expect(window.search.results.count == 1)

        window.search.wholeWord = true
        try await until { !window.search.isSearching && window.search.matchCount == 1 }

        window.search.caseSensitive = false
        window.search.wholeWord = false
        window.search.regex = true
        window.search.query = #"item-\d+"#
        try await until { !window.search.isSearching && window.search.matchCount == 1 }
        #expect(window.search.results.first?.matches.first?.line == 2)

        window.search.query = "[unclosed"
        #expect(window.search.search.isInvalid)
        #expect(window.search.results.isEmpty)
        #expect(!window.search.isSearching)

        window.search.regex = false
        window.search.query = ""
        #expect(window.search.results.isEmpty)
        #expect(window.search.related.isEmpty)
    }

    @Test func populatesRelatedPassagesOnlyWhenNonRegexAndQueryLongEnough() async throws {
        guard SemanticIndex.isAvailable else { return }

        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: [
            "garden.md": "# Greenhouse\n\nGrowing herbs, lavender, and medicinal plants in warm soil.\n",
            "smith.md": "# Forge\n\nHammering molten iron on the anvil.\n",
        ])
        let window = fixture.window
        defer { window.cleanup() }

        let semantic = SemanticIndex(file: nil)
        window.search.semantic = { semantic }
        window.workspaceScanned()
        await window.index.waitUntilRead()
        semantic.update(
            from: window.index.readDocuments.map {
                IndexSource(url: $0.document.url, path: $0.document.path, modified: $0.modified, text: $0.text)
            })
        await semantic.waitUntilIndexed()

        // Short query (< 4 chars) does not run semantic related search.
        window.search.begin(with: "tea")
        try await until { !window.search.isSearching }
        #expect(window.search.related.isEmpty)

        // Query >= 4 chars without literal match finds semantically related passage.
        window.search.query = "botanical flowers"
        try await until { !window.search.isSearching && !window.search.related.isEmpty }
        #expect(window.search.related.contains { $0.passage.path == "notes/garden.md" })

        // Enabling regex disables semantic related passages.
        window.search.regex = true
        try await until { !window.search.isSearching && window.search.related.isEmpty }
        #expect(window.search.related.isEmpty)
    }

    @Test func aCancelledSearchCannotFinishANewerSearchesResults() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: [
            "a.md": "first aim\nalpha topic here\n",
            "b.md": "second aim\nbravo topic here\n",
        ])
        let window = fixture.window
        defer { window.cleanup() }
        window.workspaceScanned()
        await window.index.waitUntilRead()

        let first = RelatedGate()
        let second = RelatedGate()
        window.search.relatedProvider = { query, _ in
            if query == "alpha topic" { await first.wait() }
            if query == "bravo topic" { await second.wait() }
            return []
        }

        window.search.begin(with: "alpha topic")
        try await until { first.started }
        window.search.query = "bravo topic"
        try await until { second.started }
        #expect(window.search.isSearching)
        #expect(window.search.results.map(\.document.name) == ["b"])

        // Finish the cancelled first search: it must leave the newer search's state alone.
        first.release()
        try await Task.sleep(for: .milliseconds(50))
        #expect(window.search.isSearching)
        #expect(window.search.results.map(\.document.name) == ["b"])

        second.release()
        try await until { !window.search.isSearching }
        #expect(window.search.results.map(\.document.name) == ["b"])
    }

    @Test func pageResultsAndPatternValidityFollowTheirInputsWithoutRecomputingPerRead() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: [
            "a.md": "alpha\n",
            "b.md": "beta\n",
        ])
        let window = fixture.window
        defer { window.cleanup() }
        window.workspaceScanned()
        await window.index.waitUntilRead()

        window.search.scope = .pages
        window.search.isActive = true
        window.search.query = "a"
        #expect(window.search.pageResults.map(\.name) == ["a"])
        #expect(!window.search.isPatternInvalid)

        window.search.regex = true
        window.search.query = "[unclosed"
        #expect(window.search.isPatternInvalid)

        window.search.regex = false
        window.search.query = "b"
        #expect(!window.search.isPatternInvalid)
        #expect(window.search.pageResults.map(\.name) == ["b"])

        // A rescan refreshes the cached page results even though the query didn't change.
        try Data("gamma\n".utf8).write(to: fixture.root.appending(path: "b2.md"))
        window.workspace?.refreshAll()
        try await until {
            window.workspace?.folders.first?.tree?.documents.contains { $0.url.lastPathComponent == "b2.md" } == true
        }
        window.workspaceScanned()
        #expect(window.search.pageResults.map(\.name) == ["b", "b2"])
    }

    @Test func pagesScopeMatchesByNameAndContentsScopeSkipsUndownloadedPages() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: [
            "potions/felix.md": "# Felix Felicis\n\nLiquid luck.\n",
            "charms/lumos.md": "# Lumos\n\nLight spell.\n",
            "cloud/hidden.md": "# Hidden\n\nLiquid luck.\n",
        ])
        let window = fixture.window
        defer { window.cleanup() }

        window.index.isURLDownloaded = { $0.lastPathComponent != "hidden.md" }
        window.workspaceScanned()
        await window.index.waitUntilRead()

        var revealed: [NSRange] = []
        window.onRevealRange = { revealed.append($0) }

        // Pages scope filters by name/path without triggering content search, and includes undownloaded names.
        window.search.scope = .pages
        window.search.isActive = true
        window.search.query = "pot/fel"
        #expect(window.search.pageResults.map(\.name) == ["felix"])
        #expect(window.search.results.isEmpty)
        #expect(!window.search.isSearching)

        window.search.query = "hidden"
        #expect(window.search.pageResults.map(\.name) == ["hidden"])

        let felix = try #require(window.index.documents.first { $0.name == "felix" })
        #expect(await window.select(felix.url))
        await window.waitForOpen()
        #expect(window.preferredCompactColumn == .detail)

        // Contents scope searches downloaded pages only and opens the page at the match.
        window.search.query = "Liquid luck"
        window.search.scope = .contents
        try await until { !window.search.isSearching && !window.search.results.isEmpty }
        #expect(window.search.results.map(\.document.name) == ["felix"])

        let hit = try #require(window.search.results.first)
        let match = try #require(hit.matches.first)
        window.preferredCompactColumn = .sidebar
        await window.open(hit.document.url, revealing: match.range)
        #expect(window.preferredCompactColumn == .detail)
        #expect(revealed == [match.range])

        window.beginSearch()
        #expect(window.search.isActive)
        #expect(window.search.scope == .contents)
        #expect(window.preferredCompactColumn == .sidebar)
        #expect(window.columnVisibility == .all)
    }
}
