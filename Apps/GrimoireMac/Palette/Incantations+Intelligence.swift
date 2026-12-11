import GrimoireShell

extension Incantations {
    /// Mac-only AI commands (pasteboard OCR and debug streaming).
    static func extraIntelligence(_ window: WindowState) -> [PaletteItem] {
        guard window.intelligenceReady else { return [] }
        var items = [
            CommandPalette.item(
                "ai.pasteImage", String(localized: "Paste Image as Markdown…"), "", icon: "doc.on.clipboard",
                keywords: String(localized: "ocr screenshot table ai"), preferences: window.preferences
            ) { window.pasteImageAsMarkdown() }
        ]
        #if DEBUG
        items.append(
            CommandPalette.item(
                "ai.test", String(localized: "Stream a Test Response"), "", icon: "sparkles",
                keywords: String(localized: "debug ai"), preferences: window.preferences
            ) { window.streamTestResponse() })
        #endif
        return items
    }
}
