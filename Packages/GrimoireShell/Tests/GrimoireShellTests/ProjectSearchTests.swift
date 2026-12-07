import Foundation
import GrimoireCore
import GrimoireShell
import Testing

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
        defer { window.close() }

        #expect(window.selectProject(projectFixture.project.id))
        try await until { window.workspace?.folders.first?.status == .available }
        window.workspaceScanned()

        window.search.begin(with: "Alchemy")
        try await until { !window.search.isSearching && !window.search.results.isEmpty }
        #expect(window.search.results.count == 1)
        let hit = try #require(window.search.results.first)
        #expect(hit.document.url.standardizedFileURL == projectFixture.root.appending(path: "a.md").standardizedFileURL)
        let match = try #require(hit.matches.first)

        window.open(hit.document.url, revealing: match.range)
        #expect(
            window.selectedFile?.standardizedFileURL
                == projectFixture.root.appending(path: "a.md").standardizedFileURL)
        #expect(window.document != nil)

        window.search.end()
        #expect(!window.search.isActive)
    }
}
