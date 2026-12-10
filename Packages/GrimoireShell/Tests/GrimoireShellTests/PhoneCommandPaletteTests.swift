import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@testable import GrimoireEditor

@MainActor @Suite struct PhoneCommandPaletteTests {
    @Test func phoneCommandsExcludeMacOnlyItemsAndFollowWording() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "# Heading\n\nBody"])
        let window = fixture.window
        defer { window.cleanup() }

        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()

        let themeDefaults = TestDefaults()
        let themeLibrary = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory), defaults: themeDefaults)

        window.showPalette(.incantations)
        let presented: Palette = try #require(window.palette)
        #expect(presented.id == .incantations)

        window.preferences.usesMagicWording = false
        #expect(window.wording == .plain)
        #expect(presented.title(in: window.wording) == "Commands")
        #expect(presented.emptyMessage(in: window.wording) == "No commands match.")

        let plainItems = CommandPalette.phoneItems(for: .incantations, in: window, themeLibrary: themeLibrary)
        let plainIDs = Set(plainItems.map(\.id))

        for requiredID in [
            "file.new", "file.bind", "file.summon", "file.save", "file.versions",
            "find.show", "find.replace", "find.next", "find.previous",
            "view.sidebar", "view.search", "view.raw", "view.headings",
            "spell.h2", "app.settings", "app.wording",
        ] {
            #expect(plainIDs.contains(requiredID), "Missing iPhone command \(requiredID)")
        }

        for excludedID in [
            "file.window", "file.print", "file.html", "file.pdf", "file.close",
            "view.focus", "spell.image", "ai.ask", "ai.describe", "ai.transcribe", "ai.pasteImage", "app.quit",
        ] {
            #expect(!plainIDs.contains(excludedID), "Unexpected Mac-only command \(excludedID)")
        }

        for family in themeLibrary.families {
            #expect(plainIDs.contains("theme." + family.id), "Missing iPhone theme command \(family.name)")
        }

        #expect(try #require(plainItems.first { $0.id == "spell.h2" }).title == "Insert Heading 2")
        let wordingToggle = try #require(plainItems.first { $0.id == "app.wording" })
        #expect(wordingToggle.title == "Use Magic Wording")
        wordingToggle.perform()

        #expect(window.wording == .magic)
        #expect(presented.title(in: window.wording) == "Incantations")
        #expect(presented.emptyMessage(in: window.wording) == "No incantations match.")

        let magicItems = CommandPalette.phoneItems(for: .incantations, in: window, themeLibrary: themeLibrary)
        #expect(try #require(magicItems.first { $0.id == "spell.h2" }).title == "Cast Heading 2")
        #expect(try #require(magicItems.first { $0.id == "app.wording" }).title == "Use Plain Wording")
        #expect(CommandPalette.filter(magicItems, query: "insert heading 2").contains { $0.id == "spell.h2" })
    }

    @Test func phoneCommandsExecuteShellActions() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "# Heading\n\nBody"])
        let window = fixture.window
        defer { window.cleanup() }

        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()

        let themeDefaults = TestDefaults()
        let themeLibrary = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory), defaults: themeDefaults)
        let items = CommandPalette.phoneItems(for: .incantations, in: window, themeLibrary: themeLibrary)

        try #require(items.first { $0.id == "view.raw" }).perform()
        #expect(window.editorMode == .raw)

        try #require(items.first { $0.id == "file.versions" }).perform()
        #expect(window.showsVersions)

        try #require(items.first { $0.id == "app.settings" }).perform()
        #expect(window.showsSettings)

        try #require(items.first { $0.id == "find.show" }).perform()
        #expect(window.editor.isFindVisible)

        try #require(items.first { $0.id == "file.bind" }).perform()
        #expect(window.isAddingFolders)

        try #require(items.first { $0.id == "view.search" }).perform()
        #expect(window.search.isActive)
        #expect(window.search.scope == .contents)
        #expect(window.preferredCompactColumn == .sidebar)

        let mocha = try #require(themeLibrary.families.first { $0.id == "catppuccin-mocha" })
        try #require(items.first { $0.id == "theme." + mocha.id }).perform()
        #expect(themeLibrary.lightThemeID == Theme.latte.id)
        #expect(themeLibrary.darkThemeID == Theme.mocha.id)
    }

    @Test func phoneCommandsIncludeTextAIActionsWhenReadyAndExcludeImageAICommands() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "Body text to rewrite"])
        let window = fixture.window
        defer { window.cleanup() }

        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()
        window.onCheckIntelligenceAvailable = { _ in true }

        let themeLibrary = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory), defaults: TestDefaults())
        let items = CommandPalette.phoneItems(for: .incantations, in: window, themeLibrary: themeLibrary)
        let ids = Set(items.map(\.id))

        for aiID in ["ai.rewrite", "ai.shorten", "ai.expand", "ai.explain", "spell.summarize", "spell.continue"] {
            #expect(ids.contains(aiID), "Missing iPhone text AI command \(aiID)")
        }
        for excludedID in ["ai.ask", "ai.describe", "ai.transcribe", "ai.pasteImage", "spell.image"] {
            #expect(!ids.contains(excludedID), "Unexpected excluded command \(excludedID)")
        }

        var streamedActions: [String] = []
        window.streamWriting = { _, _ in
            AsyncThrowingStream { continuation in
                continuation.yield("Improved body")
                continuation.finish()
            }
        }
        window.onStreamReplacing = { _, _, actionName, _ in
            streamedActions.append(actionName)
        }
        let controller = EditorController()
        controller.load("Body text to rewrite", flavor: .markdown)
        controller.textView.setSelectedRange(NSRange(location: 0, length: 4))
        controller.intelligenceEnabled = true
        controller.onIntelligence = { window.runIntelligence($0) }
        controller.proxy = window.editor
        window.editor.core = controller.core

        try #require(items.first { $0.id == "ai.rewrite" }).perform()
        #expect(streamedActions == ["Rewrite"])
    }
}
