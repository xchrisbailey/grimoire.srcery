import AppKit
import GrimoireCore
import GrimoireShell

/// Mac-only palette commands and handlers layered onto `CommandPalette`.
@MainActor
enum Incantations {
    static func items(
        for window: WindowState, openWindow: @escaping () -> Void, openSettings: @escaping () -> Void
    ) -> [PaletteItem] {
        let handlers = PaletteHandlers(
            openSettings: openSettings,
            bindFolders: { window.bindFolders() },
            castSpell: { window.editor.cast($0) },
            runIntelligenceAction: { window.editor.runIntelligenceAction($0) },
            runImageAction: { window.editor.runImageAction($0) },
            applyAppearance: { _ in ThemeLibrary.shared.applyAppearance() },
            extraFileCommands: macFileCommands(window, openWindow: openWindow),
            editCommands: edit(window),
            extraIntelligenceCommands: extraIntelligence(window),
            extraAppCommands: macAppCommands(preferences: window.preferences)
        )
        return CommandPalette.items(for: .incantations, in: window, handlers: handlers)
    }

    // MARK: - Mac File & App Commands

    private static func macFileCommands(_ window: WindowState, openWindow: @escaping () -> Void) -> [PaletteItem] {
        let preferences = window.preferences
        var items = [
            CommandPalette.item(
                "file.window", String(localized: "New Window"), "⌥⌘N", icon: "macwindow", preferences: preferences
            ) {
                openWindow()
            }
        ]
        if window.document != nil {
            items += [
                CommandPalette.item(
                    "file.html", String(localized: "Export as HTML…"), "", icon: "doc.text", preferences: preferences
                ) {
                    window.exportHTML()
                },
                CommandPalette.item(
                    "file.pdf", String(localized: "Export as PDF…"), "", icon: "doc.richtext", preferences: preferences
                ) {
                    window.exportPDF()
                },
                CommandPalette.item(
                    "file.print", String(localized: "Print…"), "⌥⌘P", icon: "printer", preferences: preferences
                ) {
                    window.printDocument()
                },
                CommandPalette.item(
                    "edit.richText", String(localized: "Copy as Rich Text"), "⌥⇧⌘C", icon: "doc.on.clipboard",
                    preferences: preferences
                ) {
                    window.copyAsRichText()
                },
            ]
        }
        items.append(
            CommandPalette.item(
                "file.close", String(localized: "Close"), "⌘W", icon: "xmark", preferences: preferences
            ) {
                NSApp.keyWindow?.performClose(nil)
            })
        return items
    }

    private static func macAppCommands(preferences: Preferences) -> [PaletteItem] {
        [
            CommandPalette.item(
                "app.about", String(localized: "About Grimoire"), "", icon: "info.circle", preferences: preferences
            ) {
                AboutPanel.show()
            },
            CommandPalette.item(
                "window.minimize", String(localized: "Minimize"), "⌘M", icon: nil, preferences: preferences
            ) {
                NSApp.keyWindow?.performMiniaturize(nil)
            },
            CommandPalette.item(
                "window.zoom", String(localized: "Zoom"), "", icon: nil, preferences: preferences
            ) {
                NSApp.keyWindow?.performZoom(nil)
            },
            CommandPalette.item(
                "window.front", String(localized: "Bring All to Front"), "", icon: nil, preferences: preferences
            ) {
                NSApp.arrangeInFront(nil)
            },
            CommandPalette.item(
                "app.hide", String(localized: "Hide Grimoire"), "⌘H", icon: nil, preferences: preferences
            ) {
                NSApp.hide(nil)
            },
            CommandPalette.item(
                "app.hideOthers", String(localized: "Hide Others"), "⌥⌘H", icon: nil, preferences: preferences
            ) {
                NSApp.hideOtherApplications(nil)
            },
            CommandPalette.item(
                "app.showAll", String(localized: "Show All"), "", icon: nil, preferences: preferences
            ) {
                NSApp.unhideAllApplications(nil)
            },
            CommandPalette.item(
                "app.help", String(localized: "Grimoire Help"), "⌘?", icon: "questionmark.circle",
                preferences: preferences
            ) {
                NSApp.showHelp(nil)
            },
            CommandPalette.item(
                "app.quit", String(localized: "Quit Grimoire"), "⌘Q", icon: "power", preferences: preferences
            ) {
                NSApp.terminate(nil)
            },
        ]
    }

    // MARK: - Edit (Responder Chain)

    private static func edit(_ window: WindowState) -> [PaletteItem] {
        guard window.document != nil else { return [] }
        return editCommands.map { command in
            CommandPalette.item(
                command.id, String(localized: command.title), command.shortcut, icon: nil,
                preferences: window.preferences
            ) {
                window.sendToEditor(command.action)
            }
        } + find(window)
    }

    /// The Edit menu's commands that go to the text view, built per palette so their
    /// resources pick up the current locale rather than the launch locale.
    private static var editCommands: [Command<Selector>] {
        [
            Command("edit.undo", "Undo", "⌘Z", Selector(("undo:"))),
            Command("edit.redo", "Redo", "⇧⌘Z", Selector(("redo:"))),
            Command("edit.cut", "Cut", "⌘X", #selector(NSText.cut(_:))),
            Command("edit.copy", "Copy", "⌘C", #selector(NSText.copy(_:))),
            Command("edit.paste", "Paste", "⌘V", #selector(NSText.paste(_:))),
            Command("edit.delete", "Delete", "", #selector(NSText.delete(_:))),
            Command("edit.selectAll", "Select All", "⌘A", #selector(NSText.selectAll(_:))),
            Command(
                "edit.spelling", "Check Spelling While Typing", "",
                #selector(NSTextView.toggleContinuousSpellChecking(_:))
            ),
            Command(
                "edit.grammar", "Check Grammar With Spelling", "",
                #selector(NSTextView.toggleGrammarChecking(_:))
            ),
            Command(
                "edit.correct", "Correct Spelling Automatically", "",
                #selector(NSTextView.toggleAutomaticSpellingCorrection(_:))
            ),
            Command(
                "edit.spellingPanel", "Show Spelling and Grammar", "⌘:",
                #selector(NSText.showGuessPanel(_:))
            ),
            Command("edit.checkNow", "Check Document Now", "⌘;", #selector(NSText.checkSpelling(_:))),
            Command(
                "edit.quotes", "Smart Quotes", "",
                #selector(NSTextView.toggleAutomaticQuoteSubstitution(_:))
            ),
            Command(
                "edit.dashes", "Smart Dashes", "",
                #selector(NSTextView.toggleAutomaticDashSubstitution(_:))
            ),
            Command(
                "edit.replacement", "Text Replacement", "",
                #selector(NSTextView.toggleAutomaticTextReplacement(_:))
            ),
            Command(
                "edit.substitutions", "Show Substitutions", "",
                #selector(NSTextView.orderFrontSubstitutionsPanel(_:))
            ),
            Command(
                "edit.smartPaste", "Smart Copy/Paste", "",
                #selector(NSTextView.toggleSmartInsertDelete(_:))
            ),
            Command(
                "edit.links", "Smart Links", "",
                #selector(NSTextView.toggleAutomaticLinkDetection(_:))
            ),
            Command(
                "edit.detectors", "Data Detectors", "",
                #selector(NSTextView.toggleAutomaticDataDetection(_:))
            ),
            Command("edit.upper", "Make Upper Case", "", #selector(NSResponder.uppercaseWord(_:))),
            Command("edit.lower", "Make Lower Case", "", #selector(NSResponder.lowercaseWord(_:))),
            Command("edit.capitalize", "Capitalize", "", #selector(NSResponder.capitalizeWord(_:))),
            Command("edit.speak", "Start Speaking", "", #selector(NSTextView.startSpeaking(_:))),
            Command("edit.stopSpeaking", "Stop Speaking", "", #selector(NSTextView.stopSpeaking(_:))),
            Command("edit.dictation", "Start Dictation…", "", Selector(("startDictation:"))),
            Command(
                "edit.emoji", "Emoji & Symbols", "⌃⌘Space",
                #selector(NSApplication.orderFrontCharacterPalette(_:))
            ),
        ]
    }

    private static func find(_ window: WindowState) -> [PaletteItem] {
        let finds: [Command<NSTextFinder.Action>] = [
            Command("find.show", "Find…", "⌘F", .showFindInterface),
            Command("find.replace", "Find and Replace…", "⌥⌘F", .showReplaceInterface),
            Command("find.next", "Find Next", "⌘G", .nextMatch),
            Command("find.previous", "Find Previous", "⇧⌘G", .previousMatch),
            Command("find.selection", "Use Selection for Find", "⌘E", .setSearchString),
        ]
        var items = finds.map { command in
            CommandPalette.item(
                command.id, String(localized: command.title), command.shortcut, icon: "magnifyingglass",
                preferences: window.preferences
            ) {
                window.sendFindAction(command.action)
            }
        }
        items.append(
            CommandPalette.item(
                "find.jump", String(localized: "Jump to Selection"), "⌘J", icon: nil, preferences: window.preferences
            ) {
                window.sendToEditor(#selector(NSTextView.centerSelectionInVisibleArea(_:)))
            })
        return items
    }

    /// A menu command: its id, menu title, shortcut, and what it sends.
    private struct Command<Action> {
        var id: String
        var title: LocalizedStringResource
        var shortcut: String
        var action: Action

        init(_ id: String, _ title: LocalizedStringResource, _ shortcut: String, _ action: Action) {
            (self.id, self.title, self.shortcut, self.action) = (id, title, shortcut, action)
        }
    }
}
