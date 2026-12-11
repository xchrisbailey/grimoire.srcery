import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor @Suite struct CommandPaletteKeywordTests {
    /// Palette search terms must be package strings, so a translation changes what matches.
    @Test func searchKeywordsAreRegisteredForTranslation() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "# Hello\n"])
        let window = fixture.window
        defer { window.cleanup() }
        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()

        let items = CommandPalette.items(for: .incantations, in: window)
        let expected: [String: String] = [
            "file.versions": "version history restore",
            "view.sidebar": "show hide",
            "view.raw": "raw preview mode",
        ]
        let catalog = try stringCatalog()
        for (id, phrase) in expected {
            let item = try #require(items.first { $0.id == id })
            #expect(item.keywords == phrase)
            #expect(catalog[phrase]?["extractionState"] as? String == "manual")
        }
    }

    private func stringCatalog() throws -> [String: [String: Any]] {
        var directory = URL(filePath: #filePath).deletingLastPathComponent()
        while directory.path != "/" {
            let catalogURL = directory.appending(path: "Resources/Localizable.xcstrings")
            if FileManager.default.fileExists(atPath: catalogURL.path) {
                let data = try Data(contentsOf: catalogURL)
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                return json?["strings"] as? [String: [String: Any]] ?? [:]
            }
            directory.deleteLastPathComponent()
        }
        Issue.record("Resources/Localizable.xcstrings not found above \(#filePath)")
        return [:]
    }
}
