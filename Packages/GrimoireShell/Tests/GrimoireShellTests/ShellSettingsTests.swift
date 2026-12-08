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
        #expect(mac.showsTextReplacement)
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
        #expect(!ios.showsTextReplacement)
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
        #expect(editorTheme.proseFamily == Preferences.defaultProseFont)
        #expect(editorTheme.codeFamily == Preferences.defaultCodeFont)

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

    @Test func syncedMissingThemeAndUninstalledFontsFallBackWithoutOverwritingSync() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let macDefaults = TestDefaults()
        let phoneDefaults = TestDefaults()
        let macPrefs = Preferences(defaults: macDefaults)
        let phonePrefs = Preferences(defaults: phoneDefaults)
        let macThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "mac/themes", directoryHint: .isDirectory),
            defaults: macDefaults)
        let phoneThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "phone/themes", directoryHint: .isDirectory),
            defaults: phoneDefaults)

        let macKVS = InMemoryKeyValueStore(cloud: cloud)
        let phoneKVS = InMemoryKeyValueStore(cloud: cloud)
        let macSync = SettingsSync(preferences: macPrefs, themes: macThemes, keyValueStore: macKVS)
        let phoneSync = SettingsSync(preferences: phonePrefs, themes: phoneThemes, keyValueStore: phoneKVS)
        _ = (macSync, phoneSync)

        macThemes.setLightTheme("imported.mac-only-light")
        macThemes.setDarkTheme("imported.mac-only-dark")
        macPrefs.proseFont = "Not Installed Prose"
        macPrefs.codeFont = "Not Installed Code"

        // Phone keeps synced choices intact for pass-through.
        #expect(phoneThemes.lightThemeID == "imported.mac-only-light")
        #expect(phoneThemes.darkThemeID == "imported.mac-only-dark")
        #expect(phonePrefs.proseFont == "Not Installed Prose")
        #expect(phonePrefs.codeFont == "Not Installed Code")

        // Effective resolution falls back to defaults for each role.
        let effectiveThemes = ShellSettings.effectiveThemeIDs(in: phoneThemes)
        #expect(effectiveThemes.light == Theme.bedrockLight.id)
        #expect(effectiveThemes.dark == Theme.bedrockDark.id)

        let effectiveFonts = ShellSettings.effectiveFontFamilies(in: phonePrefs)
        #expect(effectiveFonts.prose == Preferences.defaultProseFont)
        #expect(effectiveFonts.code == Preferences.defaultCodeFont)

        let editorTheme = phoneThemes.editorTheme(phonePrefs)
        #expect(editorTheme.light.id == Theme.bedrockLight.id)
        #expect(editorTheme.dark.id == Theme.bedrockDark.id)
        #expect(editorTheme.proseFamily == Preferences.defaultProseFont)
        #expect(editorTheme.codeFamily == Preferences.defaultCodeFont)
    }

    @Test func restoreDefaultsOnIOSResetsOnlyVisibleSettingsAcrossSyncedStores() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let macDefaults = TestDefaults()
        let phoneDefaults = TestDefaults()
        let macPrefs = Preferences(defaults: macDefaults)
        let phonePrefs = Preferences(defaults: phoneDefaults)
        let macThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "mac/themes", directoryHint: .isDirectory),
            defaults: macDefaults)
        let phoneThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "phone/themes", directoryHint: .isDirectory),
            defaults: phoneDefaults)
        let macSync = SettingsSync(
            preferences: macPrefs, themes: macThemes, keyValueStore: InMemoryKeyValueStore(cloud: cloud))
        let phoneSync = SettingsSync(
            preferences: phonePrefs, themes: phoneThemes, keyValueStore: InMemoryKeyValueStore(cloud: cloud))
        _ = (macSync, phoneSync)

        customizeEditorAndHiddenSettings(macPrefs, macThemes)
        ShellSettings.resetEditor(phonePrefs, capabilities: .iOS)

        expectVisibleEditorDefaults(macPrefs)
        #expect(macPrefs.wordCount == .focusMode)
        #expect(phonePrefs.wordCount == .focusMode)
        #expect(macPrefs.proseFont == "Palatino")
        #expect(macPrefs.codeFont == "Menlo")
        #expect(macPrefs.showsLineNumbers)
        #expect(!macPrefs.focusDimming)
        #expect(macPrefs.focusUnit == .sentence)
        #expect(macThemes.lightThemeID == "imported.custom-light")
    }

    private func customizeEditorAndHiddenSettings(_ prefs: Preferences, _ themes: ThemeLibrary) {
        prefs.lineHeight = 2.1
        prefs.maxLineWidth = 900
        prefs.limitsLineWidth = false
        prefs.autoPairs = false
        prefs.highlightsSyntax = true
        prefs.partsOfSpeech = [.noun]
        prefs.showsMarkers = true
        prefs.typewriterScrolling = true
        prefs.readingSpeed = 310
        prefs.tabWidth = 2
        prefs.indentsWithTabs = true
        prefs.wordCount = .focusMode
        prefs.proseFont = "Palatino"
        prefs.codeFont = "Menlo"
        prefs.showsLineNumbers = true
        prefs.focusDimming = false
        prefs.focusUnit = .sentence
        themes.setLightTheme("imported.custom-light")
    }

    private func expectVisibleEditorDefaults(_ prefs: Preferences) {
        #expect(prefs.lineHeight == 1.7)
        #expect(prefs.maxLineWidth == 680)
        #expect(prefs.limitsLineWidth)
        #expect(prefs.autoPairs)
        #expect(!prefs.highlightsSyntax)
        #expect(prefs.partsOfSpeech == Set(PartOfSpeech.allCases))
        #expect(!prefs.showsMarkers)
        #expect(!prefs.typewriterScrolling)
        #expect(prefs.readingSpeed == 230)
        #expect(prefs.tabWidth == 4)
        #expect(!prefs.indentsWithTabs)
    }
}
