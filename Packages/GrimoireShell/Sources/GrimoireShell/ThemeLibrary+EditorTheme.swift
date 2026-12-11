import GrimoireCore
import GrimoireEditor

@MainActor
public extension ThemeLibrary {
    /// The editor's look: the chosen light and dark themes, with the fonts and sizes from
    /// Settings › Appearance and the layout from Settings › Editor.
    func editorTheme(_ preferences: Preferences) -> EditorTheme {
        var theme = EditorTheme(light: lightTheme, dark: darkTheme)
        theme.bodySize = preferences.proseSize
        theme.codeSize = preferences.codeSize
        let fonts = ShellSettings.effectiveFontFamilies(in: preferences)
        theme.proseFamily = fonts.prose
        theme.codeFamily = fonts.code
        theme.setLineHeight(preferences.lineHeight)
        // Without the limit the column fills the window.
        theme.maxLineWidth = preferences.limitsLineWidth ? preferences.maxLineWidth : 100_000
        theme.tabWidth = preferences.tabWidth
        theme.partsOfSpeech = preferences.highlightsSyntax ? preferences.partsOfSpeech : []
        return theme
    }
}
