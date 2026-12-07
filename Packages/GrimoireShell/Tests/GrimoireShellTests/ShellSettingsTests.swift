import Foundation
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import Testing

@MainActor @Suite struct ShellSettingsTests {
    @Test func capabilitiesAndVisibleSectionsDistinguishMacAndIOS() {
        let mac = PlatformSettingsCapabilities.macOS
        #expect(mac.showsImagePasteOptions)
        #expect(mac.showsProjectOverrides)
        #expect(mac.showsFocusMode)
        #expect(mac.showsLineNumbers)
        #expect(mac.showsFontAndTextSize)
        #expect(mac.showsThemeImport)
        #expect(mac.showsProjectDictionary)
        #expect(mac.showsAltTextSetting)
        #expect(mac.showsShortcutsSection)
        #expect(
            SettingsSection.visibleSections(for: mac) == [
                .general, .editor, .appearance, .spelling, .intelligence, .shortcuts,
            ])

        let ios = PlatformSettingsCapabilities.iOS
        #expect(!ios.showsImagePasteOptions)
        #expect(!ios.showsProjectOverrides)
        #expect(!ios.showsFocusMode)
        #expect(!ios.showsLineNumbers)
        #expect(!ios.showsFontAndTextSize)
        #expect(!ios.showsThemeImport)
        #expect(!ios.showsProjectDictionary)
        #expect(!ios.showsAltTextSetting)
        #expect(!ios.showsShortcutsSection)
        #expect(
            SettingsSection.visibleSections(for: ios) == [
                .general, .editor, .appearance, .spelling, .intelligence, .newPages,
            ])
    }

    @Test func wordCountFocusModeShowsAlwaysWhenFocusModeIsUnsupported() {
        #expect(ShellSettings.showsWordCount(display: .always, inFocusMode: false, capabilities: .macOS))
        #expect(!ShellSettings.showsWordCount(display: .focusMode, inFocusMode: false, capabilities: .macOS))
        #expect(ShellSettings.showsWordCount(display: .focusMode, inFocusMode: true, capabilities: .macOS))
        #expect(!ShellSettings.showsWordCount(display: .never, inFocusMode: true, capabilities: .macOS))

        #expect(ShellSettings.showsWordCount(display: .always, inFocusMode: false, capabilities: .iOS))
        #expect(ShellSettings.showsWordCount(display: .focusMode, inFocusMode: false, capabilities: .iOS))
        #expect(!ShellSettings.showsWordCount(display: .never, inFocusMode: false, capabilities: .iOS))

        #expect(ShellSettings.effectiveWordCountPickerValue(for: .focusMode, capabilities: .macOS) == .focusMode)
        #expect(ShellSettings.effectiveWordCountPickerValue(for: .focusMode, capabilities: .iOS) == .always)
        #expect(ShellSettings.effectiveWordCountPickerValue(for: .never, capabilities: .iOS) == .never)
    }

    @Test func restoreEditorDefaultsOnIOSPreservesMacOnlySettings() {
        let preferences = Preferences(defaults: TestDefaults())
        preferences.lineHeight = 2.1
        preferences.maxLineWidth = 900
        preferences.limitsLineWidth = false
        preferences.autoPairs = false
        preferences.highlightsSyntax = true
        preferences.partsOfSpeech = [.noun]
        preferences.showsMarkers = true
        preferences.typewriterScrolling = true
        preferences.readingSpeed = 300
        preferences.tabWidth = 2
        preferences.indentsWithTabs = true
        // Mac-only settings that must be preserved on iOS:
        preferences.showsLineNumbers = true
        preferences.focusDimming = false
        preferences.focusUnit = .sentence
        preferences.wordCount = .focusMode

        ShellSettings.resetEditor(preferences, capabilities: .iOS)

        #expect(preferences.lineHeight == 1.7)
        #expect(preferences.maxLineWidth == 680)
        #expect(preferences.limitsLineWidth)
        #expect(preferences.autoPairs)
        #expect(!preferences.highlightsSyntax)
        #expect(preferences.partsOfSpeech == Set(PartOfSpeech.allCases))
        #expect(!preferences.showsMarkers)
        #expect(!preferences.typewriterScrolling)
        #expect(preferences.readingSpeed == 230)
        #expect(preferences.tabWidth == 4)
        #expect(!preferences.indentsWithTabs)
        // Mac-only settings kept untouched:
        #expect(preferences.showsLineNumbers)
        #expect(!preferences.focusDimming)
        #expect(preferences.focusUnit == .sentence)
        #expect(preferences.wordCount == .focusMode)

        // When iOS user explicitly chose `.never`, restoring puts it back to `.always`.
        preferences.wordCount = .never
        ShellSettings.resetEditor(preferences, capabilities: .iOS)
        #expect(preferences.wordCount == .always)

        // Mac resets all editor settings including Mac-only ones.
        ShellSettings.resetEditor(preferences, capabilities: .macOS)
        #expect(!preferences.showsLineNumbers)
        #expect(preferences.focusDimming)
        #expect(preferences.focusUnit == .paragraph)
        #expect(preferences.wordCount == .focusMode)
    }

    @Test func themeFallbackUsesDefaultWithoutOverwritingMissingImportedThemeID() throws {
        let scratch = try Scratch()
        let library = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory), defaults: TestDefaults())
        library.setLightTheme("imported.missing-light")
        library.setDarkTheme("imported.missing-dark")

        let effective = ShellSettings.effectiveThemeIDs(in: library)
        #expect(effective.light == Theme.bedrockLight.id)
        #expect(effective.dark == Theme.bedrockDark.id)
        // Stored IDs remain untouched so sync never clobbers the Mac's imported theme choice.
        #expect(library.lightThemeID == "imported.missing-light")
        #expect(library.darkThemeID == "imported.missing-dark")
    }

    @Test func projectSettingsHelpersLearnWordAndEditProjectSafely() throws {
        let scratch = try Scratch()
        let fixture = try scratch.makeProject()
        let library = fixture.library
        let id = fixture.project.id

        try library.learnWord("Grimoire", in: id)
        try library.learnWord("grimoire", in: id)
        try library.learnWord("Alohomora", in: id)
        #expect(library.project(id)?.dictionary == ["Alohomora", "Grimoire"])

        #expect(library.editProject(id) { $0.overrides.intelligenceOff = true })
        #expect(library.project(id)?.overrides.intelligenceOff == true)
        #expect(!library.editProject(UUID()) { $0.name = "Missing" })
        #expect(library.lastError != nil)
    }

    @Test func editorThemeAndTextCheckingMapFromPreferences() throws {
        let scratch = try Scratch()
        let themes = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory), defaults: TestDefaults())
        let preferences = Preferences(defaults: TestDefaults())
        preferences.proseSize = 17
        preferences.codeSize = 13
        preferences.limitsLineWidth = false
        preferences.tabWidth = 2
        preferences.highlightsSyntax = true
        preferences.partsOfSpeech = [.verb, .noun]

        let editorTheme = themes.editorTheme(preferences)
        #expect(editorTheme.bodySize == 17)
        #expect(editorTheme.codeSize == 13)
        #expect(editorTheme.maxLineWidth == 100_000)
        #expect(editorTheme.tabWidth == 2)
        #expect(editorTheme.partsOfSpeech == [.verb, .noun])

        preferences.checksSpelling = true
        preferences.checksGrammar = true
        preferences.correctsSpelling = false
        #expect(preferences.textChecking.spelling)
        #expect(preferences.textChecking.grammar)
        #expect(!preferences.textChecking.correction)

        var updated = preferences.textChecking
        updated.spelling = false
        updated.grammar = true
        preferences.update(from: updated)
        #expect(!preferences.checksSpelling)
        // Grammar preference stays as it was when spelling is off.
        #expect(preferences.checksGrammar)
    }
}
