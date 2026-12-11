import Foundation
import GrimoireCore
import GrimoireEditor

/// Builds and filters items for Quick Open, Jump to Heading, and the Command Palette.
@MainActor
public enum CommandPalette {
    public static func items(
        for palette: Palette,
        in window: WindowState,
        themeLibrary: ThemeLibrary = .shared,
        handlers: PaletteHandlers = PaletteHandlers()
    ) -> [PaletteItem] {
        switch palette {
        case .summon:
            summonItems(for: window)
        case .headings:
            headingItems(for: window)
        case .incantations:
            fileCommands(for: window, bindFolders: handlers.bindFolders)
                + handlers.extraFileCommands
                + handlers.editCommands
                + viewCommands(for: window, includesFocusMode: handlers.includesFocusMode)
                + blockCommands(
                    for: window,
                    cast: handlers.castSpell,
                    includesImageInsert: handlers.includesImageInsert)
                + (handlers.includesIntelligence
                    ? intelligenceCommands(
                        for: window,
                        cast: handlers.castSpell,
                        runIntelligenceAction: handlers.runIntelligenceAction,
                        runImageAction: handlers.runImageAction,
                        includesAsk: handlers.includesAsk,
                        includesImageActions: handlers.includesImageActions)
                    : [])
                + handlers.extraIntelligenceCommands
                + themeCommands(themeLibrary: themeLibrary, applyAppearance: handlers.applyAppearance)
                + appCommands(preferences: window.preferences, openSettings: handlers.openSettings)
                + handlers.extraAppCommands
        }
    }

    /// Handlers for the iPhone command palette sheet, excluding Mac-only and out-of-scope items.
    public static func phoneHandlers(for window: WindowState) -> PaletteHandlers {
        PaletteHandlers(
            openSettings: { window.showsSettings = true },
            bindFolders: { window.requestBindFolders() },
            castSpell: { window.editor.cast($0) },
            runIntelligenceAction: { window.editor.runIntelligenceAction($0) },
            includesAsk: false,
            includesFocusMode: false,
            includesIntelligence: true,
            includesImageInsert: false,
            includesImageActions: false,
            editCommands: phoneEditCommands(for: window)
        )
    }

    /// Builds palette items for the iPhone command palette sheet.
    public static func phoneItems(
        for palette: Palette,
        in window: WindowState,
        themeLibrary: ThemeLibrary = .shared
    ) -> [PaletteItem] {
        items(
            for: palette,
            in: window,
            themeLibrary: themeLibrary,
            handlers: phoneHandlers(for: window))
    }

    public static func summonItems(for window: WindowState) -> [PaletteItem] {
        window.index.documents.map { document in
            PaletteItem(
                id: document.url.absoluteString,
                title: document.name,
                subtitle: document.path,
                icon: "doc.text",
                keywords: document.path
            ) {
                Task { await window.select(document.url) }
            }
        }
    }

    public static func headingItems(for window: WindowState) -> [PaletteItem] {
        window.headings.map { heading in
            PaletteItem(
                id: String(heading.offset),
                title: heading.title,
                shortcut: String(repeating: "#", count: heading.level),
                indent: heading.level - 1
            ) {
                window.reveal(NSRange(location: heading.offset, length: 0))
            }
        }
    }

    public static func filter(_ items: [PaletteItem], query: String) -> [PaletteItem] {
        FuzzyMatch.rank(items, by: query) { $0.title + " " + $0.keywords }
    }

    /// A spell's keywords in both wordings, so palette search finds it whichever vocabulary
    /// the user remembers.
    public static func spellKeywords(for spell: Spell, naming name: (Wording) -> String) -> String {
        spell.aliases.joined(separator: " ") + " " + Phrase.searchTerms(of: name)
    }

    /// A palette row. `shortcut` is the default; a command whose shortcut Settings can
    /// change shows the current one instead.
    public static func item(
        _ id: String,
        _ title: String,
        _ shortcut: String = "",
        icon: String? = nil,
        keywords: String = "",
        preferences: Preferences = .shared,
        perform: @escaping () -> Void
    ) -> PaletteItem {
        let keys = shortcutActions[id].map { preferences.shortcut(for: $0)?.display ?? "" } ?? shortcut
        return PaletteItem(id: id, title: title, shortcut: keys, icon: icon, keywords: keywords, perform: perform)
    }

    /// Rows whose shortcut comes from Settings › Shortcuts.
    private static let shortcutActions: [String: ShortcutAction] = [
        "file.new": .newFile, "file.window": .newWindow, "file.project": .newProject, "file.bind": .addFolder,
        "file.summon": .openQuickly, "file.save": .save, "file.print": .print, "edit.richText": .copyRichText,
        "file.close": .close, "view.focus": .focusMode, "view.search": .findInProject, "view.raw": .rawSource,
        "view.headings": .jumpToHeading, "ai.ask": .askProject, "ai.rewrite": .writingTools,
        "ai.shorten": .writingTools, "ai.expand": .writingTools,
    ]
}
