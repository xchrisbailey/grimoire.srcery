import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import SwiftUI

extension Incantations {
    /// AI commands, offered only when the model can run for this project.
    static func intelligence(_ window: WindowState) -> [PaletteItem] {
        guard window.intelligenceReady else { return [] }
        let wording = Preferences.shared.wording
        var items = Spellbook.intelligence.map { spell in
            let keywords =
                spell.aliases.joined(separator: " ")
                + " " + Phrase.searchTerms(of: { Phrase.runIntelligence(action: spell.title, in: $0) })
            return PaletteItem(
                id: "spell." + spell.id, title: Phrase.runIntelligence(action: spell.title, in: wording),
                subtitle: spell.subtitle, icon: spell.icon, keywords: keywords
            ) { window.editor.cast(spell) }
        }
        let actions = [
            ("rewrite", String(localized: "Rewrite Selection")), ("shorten", String(localized: "Shorten Selection")),
            ("expand", String(localized: "Expand Selection")), ("explain", String(localized: "Explain Code")),
        ]
        items += actions.map { id, title in
            item("ai." + id, title, id == "explain" ? "" : "⌥⌘J", icon: "sparkles", keywords: "ai intelligence") {
                window.editor.runIntelligenceAction(id)
            }
        }
        items += [
            item(
                "ai.ask", String(localized: "Ask Your Project…"), "⇧⌘A", icon: "sparkles",
                keywords: "question search ai"
            ) {
                window.showAsk()
            },
            item("ai.describe", String(localized: "Describe Image"), "", icon: "photo", keywords: "alt text ai") {
                window.editor.runImageAction("describe")
            },
            item("ai.transcribe", String(localized: "Image to Markdown…"), "", icon: "photo", keywords: "ocr text ai") {
                window.editor.runImageAction("transcribe")
            },
            item(
                "ai.pasteImage", String(localized: "Paste Image as Markdown…"), "", icon: "doc.on.clipboard",
                keywords: "ocr screenshot table ai"
            ) { window.pasteImageAsMarkdown() },
        ]
        #if DEBUG
        items.append(
            item("ai.test", String(localized: "Stream a Test Response"), "", icon: "sparkles", keywords: "debug ai") {
                window.streamTestResponse()
            })
        #endif
        return items
    }
}
