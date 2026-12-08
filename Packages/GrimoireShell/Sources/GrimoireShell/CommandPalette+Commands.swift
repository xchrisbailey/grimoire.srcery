import Foundation
import GrimoireCore
import GrimoireEditor

extension CommandPalette {
    // MARK: - File

    public static func fileCommands(
        for window: WindowState, bindFolders: (() -> Void)? = nil
    ) -> [PaletteItem] {
        let preferences = window.preferences
        var items: [PaletteItem] = []
        if window.folderForNewFiles != nil {
            items.append(
                item(
                    "file.new", String(localized: "New File"), "⌘N", icon: "doc.badge.plus",
                    keywords: newPageTerms, preferences: preferences
                ) {
                    window.newFile()
                })
        }
        items.append(
            item(
                "file.project", String(localized: "New Project…"), "⌃⌘N", icon: "book.closed",
                preferences: preferences
            ) {
                window.projectPrompt = .new
            })
        if window.project != nil {
            if let bindFolders {
                items.append(
                    item(
                        "file.bind", String(localized: "Add Folder…"), "⇧⌘O", icon: "folder.badge.plus",
                        keywords: addFolderTerms, preferences: preferences, perform: bindFolders))
            }
            items.append(
                item(
                    "file.summon", String(localized: "Open Quickly…"), "⌘P", icon: "magnifyingglass",
                    keywords: openQuicklyTerms, preferences: preferences
                ) {
                    window.showPalette(.summon)
                })
        }
        if window.document != nil {
            items.append(
                item(
                    "file.save", String(localized: "Save"), "⌘S", icon: "square.and.arrow.down",
                    preferences: preferences
                ) {
                    Task { await window.save() }
                })
            items.append(
                item(
                    "file.versions", String(localized: "Browse Versions…"), "", icon: "clock.arrow.circlepath",
                    keywords: "version history restore", preferences: preferences
                ) {
                    window.showVersions()
                })
        }
        return items
    }

    // MARK: - Edit (iPhone)

    public static func phoneEditCommands(for window: WindowState) -> [PaletteItem] {
        guard window.document != nil else { return [] }
        let preferences = window.preferences
        return [
            item(
                "find.show", String(localized: "Find…"), "⌘F", icon: "magnifyingglass",
                preferences: preferences
            ) {
                window.editor.showFind()
            },
            item(
                "find.replace", String(localized: "Find and Replace…"), "⌥⌘F", icon: "magnifyingglass",
                preferences: preferences
            ) {
                window.editor.showFind(replace: true)
            },
            item(
                "find.next", String(localized: "Find Next"), "⌘G", icon: "magnifyingglass",
                preferences: preferences
            ) {
                window.editor.findNext()
            },
            item(
                "find.previous", String(localized: "Find Previous"), "⇧⌘G", icon: "magnifyingglass",
                preferences: preferences
            ) {
                window.editor.findPrevious()
            },
        ]
    }

    // MARK: - View

    public static func viewCommands(
        for window: WindowState, includesFocusMode: Bool = true
    ) -> [PaletteItem] {
        let preferences = window.preferences
        var items: [PaletteItem] = [
            item(
                "view.sidebar", String(localized: "Toggle Sidebar"), "⌃⌘S", icon: "sidebar.left",
                keywords: "show hide", preferences: preferences
            ) {
                window.toggleSidebar()
            }
        ]
        if includesFocusMode {
            items.append(
                item("view.focus", String(localized: "Focus Mode"), "⇧⌘F", icon: "eye", preferences: preferences) {
                    window.setFocusMode(!window.focusMode)
                })
        }
        if window.project != nil {
            items.append(
                item(
                    "view.search", String(localized: "Find in Project…"), "⇧⌘E", icon: "doc.text.magnifyingglass",
                    preferences: preferences
                ) {
                    window.beginSearch()
                })
        }
        if window.document != nil {
            let toRaw = window.editorMode == .preview
            items.append(
                item(
                    "view.raw",
                    toRaw ? String(localized: "Show Raw Source") : String(localized: "Show Preview"),
                    "⇧⌘R", icon: "chevron.left.forwardslash.chevron.right",
                    keywords: "raw preview mode", preferences: preferences
                ) {
                    window.toggleEditorMode()
                })
            items.append(
                item(
                    "view.headings", String(localized: "Jump to Heading…"), "⇧⌘J", icon: "list.bullet.indent",
                    preferences: preferences
                ) {
                    window.showPalette(.headings)
                })
        }
        return items
    }

    // MARK: - Blocks

    public static func blockCommands(
        for window: WindowState,
        cast: ((Spell) -> Void)? = nil,
        includesImageInsert: Bool = true
    ) -> [PaletteItem] {
        guard window.document != nil else { return [] }
        let wording = window.preferences.wording
        return Spellbook.standard
            .filter { includesImageInsert || $0.id != "image" }
            .map { spell in
                let keywords =
                    spellKeywords(for: spell, naming: { Phrase.insert(block: spell.title, in: $0) })
                    + " " + Phrase.blockMenuTitle.searchTerms
                return PaletteItem(
                    id: "spell." + spell.id,
                    title: Phrase.insert(block: spell.title, in: wording),
                    subtitle: spell.subtitle,
                    shortcut: spell.hint,
                    icon: spell.icon,
                    keywords: keywords
                ) {
                    cast?(spell)
                }
            }
    }

    // MARK: - Intelligence

    /// AI commands, offered only when the model can run for this project.
    public static func intelligenceCommands(
        for window: WindowState,
        cast: ((Spell) -> Void)? = nil,
        runIntelligenceAction: ((String) -> Void)? = nil,
        runImageAction: ((String) -> Void)? = nil,
        includesAsk: Bool = true,
        includesImageActions: Bool = true
    ) -> [PaletteItem] {
        guard window.intelligenceReady else { return [] }
        let preferences = window.preferences
        var items = intelligenceSpellCommands(wording: preferences.wording, cast: cast)
        let actions = [
            ("rewrite", String(localized: "Rewrite Selection")),
            ("shorten", String(localized: "Shorten Selection")),
            ("expand", String(localized: "Expand Selection")),
            ("explain", String(localized: "Explain Code")),
        ]
        items += actions.map { id, title in
            item(
                "ai." + id, title, id == "explain" ? "" : "⌥⌘J", icon: "sparkles", keywords: "ai intelligence",
                preferences: preferences
            ) {
                runIntelligenceAction?(id)
            }
        }
        if includesAsk {
            items.append(
                item(
                    "ai.ask", String(localized: "Ask Your Project…"), "⇧⌘A", icon: "sparkles",
                    keywords: "question search ai", preferences: preferences
                ) {
                    window.showAsk()
                })
        }
        if includesImageActions {
            items += [
                item(
                    "ai.describe", String(localized: "Describe Image"), "", icon: "photo",
                    keywords: "alt text ai", preferences: preferences
                ) {
                    runImageAction?("describe")
                },
                item(
                    "ai.transcribe", String(localized: "Image to Markdown…"), "", icon: "photo",
                    keywords: "ocr text ai", preferences: preferences
                ) {
                    runImageAction?("transcribe")
                },
            ]
        }
        return items
    }

    private static func intelligenceSpellCommands(
        wording: Wording, cast: ((Spell) -> Void)?
    ) -> [PaletteItem] {
        Spellbook.intelligence.map { spell in
            let keywords = spellKeywords(
                for: spell, naming: { Phrase.runIntelligence(action: spell.title, in: $0) })
            return PaletteItem(
                id: "spell." + spell.id,
                title: Phrase.runIntelligence(action: spell.title, in: wording),
                subtitle: spell.subtitle,
                icon: spell.icon,
                keywords: keywords
            ) {
                cast?(spell)
            }
        }
    }

    // MARK: - Themes and app

    public static func themeCommands(
        themeLibrary: ThemeLibrary = .shared,
        applyAppearance: ((AppearanceMode) -> Void)? = nil
    ) -> [PaletteItem] {
        var items = themeLibrary.themes.map { theme in
            PaletteItem(
                id: "theme." + theme.id,
                title: theme.isDark
                    ? String(localized: "Use \(theme.name) in Dark Mode")
                    : String(localized: "Use \(theme.name) in Light Mode"),
                icon: "paintpalette",
                keywords: "theme"
            ) {
                if theme.isDark { themeLibrary.setDarkTheme(theme.id) } else { themeLibrary.setLightTheme(theme.id) }
            }
        }
        let modes: [(AppearanceMode, String)] = [
            (.system, String(localized: "Appearance: Match System")),
            (.light, String(localized: "Appearance: Light")),
            (.dark, String(localized: "Appearance: Dark")),
        ]
        items += modes.map { mode, title in
            PaletteItem(
                id: "appearance." + mode.rawValue,
                title: title,
                icon: "circle.lefthalf.filled",
                keywords: "theme"
            ) {
                themeLibrary.setAppearance(mode)
                applyAppearance?(mode)
            }
        }
        return items
    }

    public static func appCommands(
        preferences: Preferences, openSettings: (() -> Void)? = nil
    ) -> [PaletteItem] {
        let wordingTitle =
            preferences.usesMagicWording
            ? String(localized: "Use Plain Wording") : String(localized: "Use Magic Wording")
        var items: [PaletteItem] = []
        if let openSettings {
            items.append(
                item(
                    "app.settings", String(localized: "Settings…"), "⌘,", icon: "gearshape",
                    preferences: preferences, perform: openSettings))
        }
        items.append(
            item(
                "app.wording", wordingTitle, "", icon: "wand.and.stars",
                keywords: Phrase.commandPaletteItem.searchTerms, preferences: preferences
            ) {
                preferences.usesMagicWording.toggle()
            })
        return items
    }

    private static let newPageTerms = Phrase.newPage.searchTerms
    private static let openQuicklyTerms = Phrase.openQuicklyTitle.searchTerms
    private static let addFolderTerms = Phrase.addFolder.searchTerms
}
