import Foundation
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence

/// A heading in the open document, for Jump to Heading.
public struct DocumentHeading: Identifiable, Hashable, Sendable {
    public var title: String
    public var level: Int
    /// UTF-16 offset where the heading's text starts.
    public var offset: Int
    public var id: Int { offset }

    public init(title: String, level: Int, offset: Int) {
        self.title = title
        self.level = level
        self.offset = offset
    }

    /// What VoiceOver reads in the heading menu: the title and the level in words, so it
    /// doesn't announce the `#` markers as repeated "number sign".
    public var spokenTitle: String {
        title.isEmpty
            ? String(localized: "Heading \(level)")
            : String(localized: "\(title), Heading \(level)")
    }

    public static func extract(from text: String, flavor: DocumentFlavor = .markdown) -> [DocumentHeading] {
        let index = BlockIndex(text: text, flavor: flavor)
        return index.blocks.indices.compactMap { position in
            guard case .heading(let level) = index.blocks[position].kind else { return nil }
            let source = index.blocks[position].source
            let prefix = MarkdownSyntax.headingMarkers(in: source).prefix
            return DocumentHeading(
                title: index.blocks[position].text,
                level: level,
                offset: index.sourceRange(of: position).lowerBound + min(prefix, source.utf16.count)
            )
        }
    }
}

/// Platform-specific callbacks and commands contributed by the host app (Mac or iOS) to
/// the shared command palette.
@MainActor
public struct PaletteHandlers {
    public var openSettings: (() -> Void)?
    public var bindFolders: (() -> Void)?
    public var castSpell: ((Spell) -> Void)?
    public var runIntelligenceAction: ((String) -> Void)?
    public var runImageAction: ((String) -> Void)?
    public var applyAppearance: ((AppearanceMode) -> Void)?
    public var includesAsk: Bool
    public var includesFocusMode: Bool
    public var includesIntelligence: Bool
    public var includesImageInsert: Bool
    public var includesImageActions: Bool
    public var extraFileCommands: [PaletteItem]
    public var editCommands: [PaletteItem]
    public var extraIntelligenceCommands: [PaletteItem]
    public var extraAppCommands: [PaletteItem]

    public init(
        openSettings: (() -> Void)? = nil,
        bindFolders: (() -> Void)? = nil,
        castSpell: ((Spell) -> Void)? = nil,
        runIntelligenceAction: ((String) -> Void)? = nil,
        runImageAction: ((String) -> Void)? = nil,
        applyAppearance: ((AppearanceMode) -> Void)? = nil,
        includesAsk: Bool = true,
        includesFocusMode: Bool = true,
        includesIntelligence: Bool = true,
        includesImageInsert: Bool = true,
        includesImageActions: Bool = true,
        extraFileCommands: [PaletteItem] = [],
        editCommands: [PaletteItem] = [],
        extraIntelligenceCommands: [PaletteItem] = [],
        extraAppCommands: [PaletteItem] = []
    ) {
        self.openSettings = openSettings
        self.bindFolders = bindFolders
        self.castSpell = castSpell
        self.runIntelligenceAction = runIntelligenceAction
        self.runImageAction = runImageAction
        self.applyAppearance = applyAppearance
        self.includesAsk = includesAsk
        self.includesFocusMode = includesFocusMode
        self.includesIntelligence = includesIntelligence
        self.includesImageInsert = includesImageInsert
        self.includesImageActions = includesImageActions
        self.extraFileCommands = extraFileCommands
        self.editCommands = editCommands
        self.extraIntelligenceCommands = extraIntelligenceCommands
        self.extraAppCommands = extraAppCommands
    }
}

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
