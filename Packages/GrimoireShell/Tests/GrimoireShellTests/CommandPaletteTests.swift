import Foundation
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import GrimoireShell
import Testing

@MainActor @Suite struct CommandPaletteTests {
    @Test func quickOpenListsFiltersAndOpensSelectedPage() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: [
            "potions/felix.md": "# Felix Felicis\n",
            "charms/lumos.md": "# Lumos\n",
        ])
        let window = fixture.window
        defer { window.cleanup() }
        window.workspaceScanned()
        await window.index.waitUntilRead()

        let items = CommandPalette.items(for: .summon, in: window)
        #expect(items.map(\.title) == ["lumos", "felix"])
        #expect(items.map(\.subtitle) == ["notes/charms/lumos.md", "notes/potions/felix.md"])

        let filtered = CommandPalette.filter(items, query: "pot/fel")
        #expect(filtered.count == 1)
        let target = try #require(filtered.first)
        target.perform()
        try await until { window.document != nil }

        #expect(
            window.selectedFile?.standardizedFileURL
                == fixture.root.appending(path: "potions/felix.md").standardizedFileURL)
        #expect(window.document?.text == "# Felix Felicis\n")
    }

    @Test func jumpToHeadingListsExtractsUTF16OffsetsAndRevealsTarget() async throws {
        let scratch = try Scratch()
        let content = """
            ---
            title: Guide
            ---

            # Intro ✨
            Text.

            ## Brewing Steps
            More text.

            ### Final Notes
            """
        let fixture = try await scratch.makeWindow(files: ["guide.md": content])
        let window = fixture.window
        defer { window.cleanup() }

        let guide = fixture.root.appending(path: "guide.md")
        #expect(await window.select(guide))
        await window.waitForOpen()

        var revealed: [NSRange] = []
        window.onRevealRange = { revealed.append($0) }

        let items = CommandPalette.items(for: .headings, in: window)
        #expect(items.map(\.title) == ["Intro ✨", "Brewing Steps", "Final Notes"])
        #expect(items.map(\.shortcut) == ["#", "##", "###"])
        #expect(items.map(\.indent) == [0, 1, 2])

        let filtered = CommandPalette.filter(items, query: "brew")
        #expect(filtered.map(\.title) == ["Brewing Steps"])

        let heading = try #require(filtered.first)
        heading.perform()

        let nsContent = content as NSString
        let expectedLocation = nsContent.range(of: "Brewing Steps").location
        #expect(revealed == [NSRange(location: expectedLocation, length: 0)])
    }

    @Test func fileCommandsGateOnProjectAndDocumentAndMatchBothWordings() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "# Hello\n"])
        let window = fixture.window
        defer { window.cleanup() }

        let noDocItems = CommandPalette.items(for: .incantations, in: window)
        #expect(noDocItems.contains { $0.id == "file.new" })
        #expect(noDocItems.contains { $0.id == "file.summon" })
        #expect(!noDocItems.contains { $0.id == "file.save" })
        #expect(!noDocItems.contains { $0.id == "file.versions" })

        #expect(await window.selectProject(nil))
        let noProjectItems = CommandPalette.items(for: .incantations, in: window)
        #expect(!noProjectItems.contains { $0.id == "file.new" })
        #expect(!noProjectItems.contains { $0.id == "file.bind" })
        #expect(!noProjectItems.contains { $0.id == "file.summon" })

        #expect(await window.selectProject(fixture.project.id, openLastFile: false))
        try await until { window.workspace?.folders.first?.status == .available }
        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()

        var boundFoldersCalled = 0
        let handlers = PaletteHandlers(bindFolders: { boundFoldersCalled += 1 })
        let items = CommandPalette.items(for: .incantations, in: window, handlers: handlers)
        #expect(items.contains { $0.id == "file.save" })
        #expect(items.contains { $0.id == "file.versions" })

        try #require(items.first { $0.id == "file.bind" }).perform()
        #expect(boundFoldersCalled == 1)

        #expect(!CommandPalette.filter(items, query: "conjure").isEmpty)
        #expect(!CommandPalette.filter(items, query: "summon").isEmpty)
        #expect(!CommandPalette.filter(items, query: "bind").isEmpty)
        #expect(CommandPalette.filter(items, query: "version history").contains { $0.id == "file.versions" })

        try #require(items.first { $0.id == "file.versions" }).perform()
        #expect(window.showsVersions)
    }

    @Test func viewCommandsToggleWindowStateAndDocumentMode() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "# Hello\n"])
        let window = fixture.window
        defer { window.cleanup() }

        let noDocItems = CommandPalette.items(for: .incantations, in: window)
        #expect(noDocItems.contains { $0.id == "view.search" })
        #expect(!noDocItems.contains { $0.id == "view.raw" })
        #expect(!noDocItems.contains { $0.id == "view.headings" })

        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()
        let items = CommandPalette.items(for: .incantations, in: window)

        try #require(items.first { $0.id == "view.sidebar" }).perform()
        #expect(window.columnVisibility == .detailOnly)
        try #require(items.first { $0.id == "view.sidebar" }).perform()
        #expect(window.columnVisibility == .all)

        try #require(items.first { $0.id == "view.focus" }).perform()
        #expect(window.focusMode)
        try #require(items.first { $0.id == "view.focus" }).perform()
        #expect(!window.focusMode)

        try #require(items.first { $0.id == "view.search" }).perform()
        #expect(window.search.isActive)
        window.search.end()

        let rawItem = try #require(items.first { $0.id == "view.raw" })
        #expect(rawItem.title == String(localized: "Show Raw Source"))
        rawItem.perform()
        #expect(window.editorMode == .raw)

        let previewItems = CommandPalette.items(for: .incantations, in: window)
        let previewItem = try #require(previewItems.first { $0.id == "view.raw" })
        #expect(previewItem.title == String(localized: "Show Preview"))

        try #require(items.first { $0.id == "view.headings" }).perform()
        #expect(window.palette == .headings)
    }

    @Test func blockCommandsMatchBothWordingsAndCastSelectedSpell() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "Body"])
        let window = fixture.window
        defer { window.cleanup() }

        #expect(CommandPalette.blockCommands(for: window).isEmpty)

        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()
        var castSpells: [String] = []
        let handlers = PaletteHandlers(castSpell: { castSpells.append($0.id) })

        window.preferences.usesMagicWording = false
        let plainBlocks = CommandPalette.items(for: .incantations, in: window, handlers: handlers)
        let plainHeading = try #require(plainBlocks.first { $0.id == "spell.h2" })
        #expect(plainHeading.title == "Insert Heading 2")

        #expect(CommandPalette.filter(plainBlocks, query: "cast heading 2").contains { $0.id == "spell.h2" })
        #expect(CommandPalette.filter(plainBlocks, query: "spells").contains { $0.id == "spell.todo" })
        #expect(CommandPalette.filter(plainBlocks, query: "todo spells").contains { $0.id == "spell.todo" })

        window.preferences.usesMagicWording = true
        let magicBlocks = CommandPalette.items(for: .incantations, in: window, handlers: handlers)
        let magicHeading = try #require(magicBlocks.first { $0.id == "spell.h2" })
        #expect(magicHeading.title == "Cast Heading 2")
        #expect(CommandPalette.filter(magicBlocks, query: "insert heading 2").contains { $0.id == "spell.h2" })
        #expect(CommandPalette.filter(magicBlocks, query: "blocks").contains { $0.id == "spell.todo" })
        #expect(CommandPalette.filter(magicBlocks, query: "todo blocks").contains { $0.id == "spell.todo" })

        magicHeading.perform()
        #expect(castSpells == ["h2"])
    }

    @Test func themeAppShortcutAndPlatformContributionHooksWork() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "Body"])
        let window = fixture.window
        defer { window.cleanup() }

        let themeDefaults = TestDefaults()
        let themeLibrary = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory), defaults: themeDefaults)
        window.preferences.setShortcut(KeyCombo("b", [.option, .command]), for: .newFile)

        var appliedAppearance: [AppearanceMode] = []
        var openedSettings = 0
        var platformRan = 0
        let handlers = PaletteHandlers(
            openSettings: { openedSettings += 1 },
            applyAppearance: { appliedAppearance.append($0) },
            editCommands: [
                CommandPalette.item("edit.custom", "Custom Edit", "⌥⌘E", preferences: window.preferences) {
                    platformRan += 1
                }
            ]
        )

        let items = CommandPalette.items(
            for: .incantations, in: window, themeLibrary: themeLibrary, handlers: handlers)

        #expect(try #require(items.first { $0.id == "file.new" }).shortcut == "⌥⌘B")

        try #require(items.first { $0.id == "appearance.dark" }).perform()
        #expect(themeLibrary.appearance == .dark)
        #expect(appliedAppearance == [.dark])

        let mocha = try #require(themeLibrary.families.first { $0.id == "catppuccin-mocha" })
        try #require(items.first { $0.id == "theme.\(mocha.id)" }).perform()
        #expect(themeLibrary.lightThemeID == Theme.latte.id)
        #expect(themeLibrary.darkThemeID == Theme.mocha.id)

        try #require(items.first { $0.id == "app.settings" }).perform()
        #expect(openedSettings == 1)

        let wording = try #require(items.first { $0.id == "app.wording" })
        #expect(wording.title == String(localized: "Use Magic Wording"))
        wording.perform()
        #expect(window.preferences.usesMagicWording)

        try #require(items.first { $0.id == "edit.custom" }).perform()
        #expect(platformRan == 1)
    }

    @Test func themeCommandsOfferOneFamilyCommandAndSetBothSlots() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "Body"])
        let window = fixture.window
        defer { window.cleanup() }

        let themeLibrary = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory), defaults: TestDefaults())
        let imported = try scratch.file(
            "night-ink.json", ##"{ "name": "Night Ink", "type": "dark", "colors": {} }"##)
        try themeLibrary.importThemes(from: imported)
        themeLibrary.setAppearance(.light)

        let items = CommandPalette.items(for: .incantations, in: window, themeLibrary: themeLibrary)
        let themeItems = items.filter { $0.id.hasPrefix("theme.") }

        #expect(themeItems.map(\.id) == themeLibrary.families.map { "theme." + $0.id })
        #expect(
            themeItems.map(\.title)
                == themeLibrary.families.map { String(localized: "Theme: \($0.name)") })
        #expect(themeLibrary.families.first?.name == "Bedrock")
        #expect(themeItems.last?.title == "Theme: Night Ink")

        let mocha = try #require(themeLibrary.families.first { $0.name == "Catppuccin Mocha" })
        try #require(themeItems.first { $0.id == "theme." + mocha.id }).perform()
        #expect(themeLibrary.lightThemeID == Theme.latte.id)
        #expect(themeLibrary.darkThemeID == Theme.mocha.id)
        #expect(themeLibrary.appearance == .light)

        let nightInk = try #require(themeLibrary.families.first { $0.name == "Night Ink" })
        let nightInkTheme = try #require(nightInk.dark)
        try #require(themeItems.first { $0.id == "theme." + nightInk.id }).perform()
        #expect(themeLibrary.lightThemeID == nightInkTheme.id)
        #expect(themeLibrary.darkThemeID == nightInkTheme.id)
        #expect(themeLibrary.appearance == .light)

        #expect(
            Set(items.map(\.title)).isSuperset(of: [
                String(localized: "Appearance: Match System"),
                String(localized: "Appearance: Light"),
                String(localized: "Appearance: Dark"),
            ]))
    }
}
