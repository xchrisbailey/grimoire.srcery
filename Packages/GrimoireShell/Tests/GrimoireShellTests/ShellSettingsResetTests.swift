import Foundation
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import Testing

@MainActor @Suite struct ShellSettingsResetTests {
    @Test func restoreAllVisibleDefaultsOnIOSPreservesAllHiddenMacSettingsAcrossSyncedStores() throws {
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

        customizeAllSettings(macPrefs, macThemes)
        phonePrefs.appIcon = .openFolio

        // Resetting only General on iOS leaves New Pages untouched since New Pages is separate on iOS.
        ShellSettings.resetGeneral(phonePrefs, capabilities: .iOS)
        #expect(!macPrefs.opensInRaw)
        #expect(macPrefs.newFileLocation == .subfolder)
        #expect(macPrefs.newFileFolder == "Journal")
        #expect(macPrefs.newFileName == "{date}-note")

        // Resetting all visible iOS sections resets all 6 iOS sections and keeps Mac-only settings intact.
        ShellSettings.resetAll(phonePrefs, themes: phoneThemes, capabilities: .iOS)
        expectVisibleIOSDefaults(macPrefs, macThemes)
        expectMacOnlySettingsPreserved(macPrefs)
        #expect(phonePrefs.appIcon == .inkTome)
        #expect(macPrefs.appIcon == .obsidianSpine)
    }

    @Test func choosingBuiltInThemeOnIOSSyncsWhileKeepingOtherMissingImportedThemeIntact() throws {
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

        macThemes.setLightTheme("imported.mac-light")
        macThemes.setDarkTheme("imported.mac-dark")
        #expect(
            ShellSettings.effectiveThemeIDs(in: phoneThemes)
                == (light: Theme.bedrockLight.id, dark: Theme.bedrockDark.id))

        phoneThemes.setLightTheme(Theme.latte.id)
        #expect(macThemes.lightThemeID == Theme.latte.id)
        #expect(macThemes.darkThemeID == "imported.mac-dark")
        #expect(phoneThemes.darkThemeID == "imported.mac-dark")
        #expect(
            ShellSettings.effectiveThemeIDs(in: phoneThemes)
                == (light: Theme.latte.id, dark: Theme.bedrockDark.id))

        macPrefs.appIcon = .linenTome
        ShellSettings.resetAll(macPrefs, themes: macThemes, capabilities: .macOS)
        #expect(macThemes.lightThemeID == Theme.bedrockLight.id)
        #expect(macThemes.darkThemeID == Theme.bedrockDark.id)
        #expect(macPrefs.imageLocation == .besideFile)
        #expect(macPrefs.proseFont == Preferences.defaultProseFont)
        #expect(macPrefs.textReplacement)
        #expect(macPrefs.altText == .ask)
        #expect(macPrefs.appIcon == .inkTome)
    }

    @Test func resetAppearanceRestoresBedrockFamilyAndKeepsAppearanceInSystemMode() throws {
        let scratch = try Scratch()
        let defaults = TestDefaults()
        let preferences = Preferences(defaults: defaults)
        let themes = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory),
            defaults: defaults)
        let mocha = try #require(themes.families.first { $0.id == "catppuccin-mocha" })
        themes.selectFamily(mocha)
        themes.setAppearance(.dark)

        ShellSettings.resetAppearance(preferences, themes: themes, capabilities: .macOS)

        #expect(themes.appearance == .system)
        #expect(themes.lightThemeID == Theme.bedrockLight.id)
        #expect(themes.darkThemeID == Theme.bedrockDark.id)
        #expect(themes.activeFamily(isDark: true).id == "bedrock")
    }

    @Test func resetAppearanceWithAppIconControllerTriggersApplierAndRestoresInkTome() async throws {
        let scratch = try Scratch()
        let defaults = TestDefaults()
        let preferences = Preferences(defaults: defaults)
        preferences.appIcon = .obsidianSpine
        let themes = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory),
            defaults: defaults)
        let applier = SpyAppIconApplier(currentAlternateIconName: AppIcon.obsidianSpine.alternateIconName)
        let controller = AppIconController(preferences: preferences, applier: applier)

        ShellSettings.resetAppearance(
            preferences,
            themes: themes,
            capabilities: .macOS,
            appIconController: controller)

        try await until {
            applier.appliedIcons == [.inkTome]
                && controller.selectedIcon == .inkTome
                && preferences.appIcon == .inkTome
        }
        #expect(applier.currentAlternateIconName == nil)
    }

    private func customizeAllSettings(_ prefs: Preferences, _ themes: ThemeLibrary) {
        prefs.opensInRaw = true
        prefs.restoresLastSession = false
        prefs.autosaveDelay = 30
        prefs.fileExtensions = ["md", "txt"]
        prefs.fileSort = .modified
        prefs.foldersFirst = false
        prefs.showsHiddenFiles = true
        prefs.strictLineBreaks = false
        prefs.usesMagicWording = true
        prefs.appIcon = .obsidianSpine
        themes.setAppearance(.dark)
        themes.setLightTheme(Theme.latte.id)
        themes.setDarkTheme(Theme.mocha.id)
        prefs.checksSpelling = false
        prefs.checksGrammar = false
        prefs.correctsSpelling = false
        prefs.smartQuotes = false
        prefs.smartDashes = false
        prefs.textReplacement = false
        prefs.intelligenceEnabled = false
        prefs.allowsPrivateCloud = true
        prefs.newFileLocation = .subfolder
        prefs.newFileFolder = "Journal"
        prefs.newFileName = "{date}-note"
        customizeMacOnlyAndEditorSettings(prefs)
    }

    private func customizeMacOnlyAndEditorSettings(_ prefs: Preferences) {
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
        prefs.imageLocation = .projectFolder
        prefs.proseFont = "Palatino"
        prefs.codeFont = "Menlo"
        prefs.proseSize = 20
        prefs.codeSize = 17
        prefs.showsLineNumbers = true
        prefs.focusDimming = false
        prefs.focusUnit = .sentence
        prefs.altText = .always
        prefs.setShortcut(KeyCombo("y", [.control, .command]), for: .save)
    }

    private func expectVisibleIOSDefaults(_ prefs: Preferences, _ themes: ThemeLibrary) {
        #expect(!prefs.opensInRaw)
        #expect(prefs.restoresLastSession)
        #expect(prefs.autosaveDelay == 1)
        #expect(prefs.fileExtensions == Preferences.defaultExtensions)
        #expect(prefs.fileSort == .name)
        #expect(prefs.foldersFirst)
        #expect(!prefs.showsHiddenFiles)
        #expect(prefs.strictLineBreaks)
        #expect(!prefs.usesMagicWording)
        #expect(themes.appearance == .system)
        #expect(themes.lightThemeID == Theme.bedrockLight.id)
        #expect(themes.darkThemeID == Theme.bedrockDark.id)
        #expect(prefs.checksSpelling)
        #expect(prefs.checksGrammar)
        #expect(prefs.correctsSpelling)
        #expect(prefs.smartQuotes)
        #expect(prefs.smartDashes)
        #expect(prefs.intelligenceEnabled)
        #expect(!prefs.allowsPrivateCloud)
        #expect(prefs.newFileLocation == .besideSelection)
        #expect(prefs.newFileFolder == "Inbox")
        #expect(prefs.newFileName == FileNaming.defaultTemplate)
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

    private func expectMacOnlySettingsPreserved(_ prefs: Preferences) {
        #expect(prefs.imageLocation == .projectFolder)
        #expect(prefs.proseFont == "Palatino")
        #expect(prefs.codeFont == "Menlo")
        #expect(prefs.proseSize == 20)
        #expect(prefs.codeSize == 17)
        #expect(prefs.showsLineNumbers)
        #expect(!prefs.focusDimming)
        #expect(prefs.focusUnit == .sentence)
        #expect(prefs.wordCount == .focusMode)
        #expect(!prefs.textReplacement)
        #expect(prefs.altText == .always)
        #expect(prefs.shortcut(for: .save) == KeyCombo("y", [.control, .command]))
    }
}

@MainActor
private final class SpyAppIconApplier: AppIconApplying {
    var currentAlternateIconName: String?
    var appliedIcons: [AppIcon] = []

    init(currentAlternateIconName: String? = nil) {
        self.currentAlternateIconName = currentAlternateIconName
    }

    func apply(_ icon: AppIcon) async throws {
        appliedIcons.append(icon)
        currentAlternateIconName = icon.alternateIconName
    }
}
