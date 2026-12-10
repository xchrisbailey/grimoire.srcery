import Foundation
import Testing

@testable import GrimoireCore

@MainActor
private struct SettingsSyncEnvironment {
    let macPrefs: Preferences
    let phonePrefs: Preferences
    let macThemes: ThemeLibrary
    let phoneThemes: ThemeLibrary
    let cloud: InMemoryKeyValueCloud
    let macKVS: InMemoryKeyValueStore
    let phoneKVS: InMemoryKeyValueStore
    let macSync: SettingsSync
    let phoneSync: SettingsSync
}

@MainActor
private func makeSyncedSettings(
    scratch: Scratch,
    cloud: InMemoryKeyValueCloud = InMemoryKeyValueCloud(),
    configureMac: ((Preferences, ThemeLibrary) -> Void)? = nil,
    configurePhone: ((Preferences, ThemeLibrary) -> Void)? = nil
) -> SettingsSyncEnvironment {
    let macDefaults = TestPreferences()
    let phoneDefaults = TestPreferences()
    let macPrefs = Preferences(defaults: macDefaults)
    let phonePrefs = Preferences(defaults: phoneDefaults)
    let macThemes = ThemeLibrary(
        folder: scratch.url.appending(path: "mac/themes", directoryHint: .isDirectory),
        defaults: macDefaults)
    let phoneThemes = ThemeLibrary(
        folder: scratch.url.appending(path: "phone/themes", directoryHint: .isDirectory),
        defaults: phoneDefaults)
    configureMac?(macPrefs, macThemes)
    configurePhone?(phonePrefs, phoneThemes)

    let macKVS = InMemoryKeyValueStore(cloud: cloud)
    let phoneKVS = InMemoryKeyValueStore(cloud: cloud)
    let macSync = SettingsSync(preferences: macPrefs, themes: macThemes, keyValueStore: macKVS)
    let phoneSync = SettingsSync(preferences: phonePrefs, themes: phoneThemes, keyValueStore: phoneKVS)

    return SettingsSyncEnvironment(
        macPrefs: macPrefs,
        phonePrefs: phonePrefs,
        macThemes: macThemes,
        phoneThemes: phoneThemes,
        cloud: cloud,
        macKVS: macKVS,
        phoneKVS: phoneKVS,
        macSync: macSync,
        phoneSync: phoneSync)
}

@MainActor
private func configureAllSharedSettings(_ prefs: Preferences, _ themes: ThemeLibrary) {
    prefs.opensInRaw = true
    prefs.restoresLastSession = false
    prefs.autosaveDelay = 10
    prefs.fileExtensions = ["md", "txt"]
    prefs.newFileLocation = .subfolder
    prefs.newFileFolder = "Journal"
    prefs.newFileName = "Note-{date}"
    prefs.fileSort = .modified
    prefs.foldersFirst = false
    prefs.showsHiddenFiles = true
    prefs.strictLineBreaks = false
    prefs.usesMagicWording = true
    prefs.proseFont = "Palatino"
    prefs.codeFont = "Menlo"
    prefs.lineHeight = 2.0
    prefs.maxLineWidth = 820
    prefs.limitsLineWidth = false
    prefs.autoPairs = false
    prefs.highlightsSyntax = true
    prefs.partsOfSpeech = [.noun, .verb]
    prefs.showsMarkers = true
    prefs.typewriterScrolling = true
    prefs.wordCount = .always
    prefs.readingSpeed = 280
    prefs.tabWidth = 2
    prefs.indentsWithTabs = true
    prefs.checksSpelling = false
    prefs.checksGrammar = false
    prefs.correctsSpelling = false
    prefs.smartQuotes = false
    prefs.smartDashes = false
    prefs.textReplacement = false
    prefs.intelligenceEnabled = false
    prefs.allowsPrivateCloud = true
    themes.setLightTheme(Theme.latte.id)
    themes.setDarkTheme(Theme.mocha.id)
    themes.setAppearance(.dark)
}

@MainActor
private func expectConfiguredSharedSettings(_ prefs: Preferences, _ themes: ThemeLibrary) {
    #expect(prefs.opensInRaw)
    #expect(!prefs.restoresLastSession)
    #expect(prefs.autosaveDelay == 10)
    #expect(prefs.fileExtensions == ["md", "txt"])
    #expect(prefs.newFileLocation == .subfolder)
    #expect(prefs.newFileFolder == "Journal")
    #expect(prefs.newFileName == "Note-{date}")
    #expect(prefs.fileSort == .modified)
    #expect(!prefs.foldersFirst)
    #expect(prefs.showsHiddenFiles)
    #expect(!prefs.strictLineBreaks)
    #expect(prefs.usesMagicWording)
    #expect(prefs.proseFont == "Palatino")
    #expect(prefs.codeFont == "Menlo")
    #expect(prefs.lineHeight == 2.0)
    #expect(prefs.maxLineWidth == 820)
    #expect(!prefs.limitsLineWidth)
    #expect(!prefs.autoPairs)
    #expect(prefs.highlightsSyntax)
    #expect(prefs.partsOfSpeech == [.noun, .verb])
    #expect(prefs.showsMarkers)
    #expect(prefs.typewriterScrolling)
    #expect(prefs.wordCount == .always)
    #expect(prefs.readingSpeed == 280)
    #expect(prefs.tabWidth == 2)
    #expect(prefs.indentsWithTabs)
    #expect(!prefs.checksSpelling)
    #expect(!prefs.checksGrammar)
    #expect(!prefs.correctsSpelling)
    #expect(!prefs.smartQuotes)
    #expect(!prefs.smartDashes)
    #expect(!prefs.textReplacement)
    #expect(!prefs.intelligenceEnabled)
    #expect(prefs.allowsPrivateCloud)
    #expect(themes.lightThemeID == Theme.latte.id)
    #expect(themes.darkThemeID == Theme.mocha.id)
    #expect(themes.appearance == .dark)
}

@MainActor @Suite struct SettingsSyncTests {
    @Test func sharedSettingsSyncBothWays() throws {
        let scratch = try Scratch()
        let env = makeSyncedSettings(scratch: scratch)

        configureAllSharedSettings(env.macPrefs, env.macThemes)
        expectConfiguredSharedSettings(env.phonePrefs, env.phoneThemes)

        // One key per setting in the KVS store.
        let storedKeys = Set(env.macKVS.dictionaryRepresentation().keys)
        #expect(storedKeys.contains("settings.opensInRaw"))
        #expect(storedKeys.contains("settings.theme.light"))
        #expect(storedKeys.contains("settings.theme.dark"))
        #expect(storedKeys.contains("settings.theme.appearance"))
        #expect(storedKeys.count == 37)

        // Phone -> Mac: edits on Phone propagate back to Mac.
        env.phonePrefs.opensInRaw = false
        env.phonePrefs.autosaveDelay = 30
        env.phonePrefs.typewriterScrolling = false
        env.phoneThemes.setAppearance(.light)

        #expect(!env.macPrefs.opensInRaw)
        #expect(env.macPrefs.autosaveDelay == 30)
        #expect(!env.macPrefs.typewriterScrolling)
        #expect(env.macThemes.appearance == .light)
    }

    @Test func textSizeAndMacOnlySettingsStayLocal() throws {
        let scratch = try Scratch()
        let env = makeSyncedSettings(scratch: scratch)

        env.macPrefs.proseSize = 21
        env.macPrefs.codeSize = 18
        env.macPrefs.showsLineNumbers = true
        env.macPrefs.imageLocation = .projectFolder
        env.macPrefs.focusDimming = false
        env.macPrefs.focusUnit = .sentence
        env.macPrefs.altText = .always
        env.macPrefs.appIcon = .openFolio
        env.macPrefs.setShortcut(KeyCombo("y", [.control, .command]), for: .save)

        #expect(env.phonePrefs.proseSize == 15.5)
        #expect(env.phonePrefs.codeSize == 14)
        #expect(!env.phonePrefs.showsLineNumbers)
        #expect(env.phonePrefs.imageLocation == .besideFile)
        #expect(env.phonePrefs.focusDimming)
        #expect(env.phonePrefs.focusUnit == .paragraph)
        #expect(env.phonePrefs.altText == .ask)
        #expect(env.phonePrefs.appIcon == .inkTome)
        #expect(env.phonePrefs.shortcutOverrides.isEmpty)

        let keys = Set(env.macKVS.dictionaryRepresentation().keys)
        #expect(!keys.contains("settings.proseSize"))
        #expect(!keys.contains("settings.codeSize"))
        #expect(!keys.contains("settings.showsLineNumbers"))
        #expect(!keys.contains("settings.imageLocation"))
        #expect(!keys.contains("settings.focusDimming"))
        #expect(!keys.contains("settings.focusUnit"))
        #expect(!keys.contains("settings.altText"))
        #expect(!keys.contains("settings.appIcon"))
        #expect(!keys.contains("settings.shortcuts"))
    }

    @Test func firstSyncUsesStoredValuesAndUploadsMissingOnes() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()

        // Seed the cloud with two settings already present, leaving the rest absent.
        let seedKVS = InMemoryKeyValueStore(cloud: cloud)
        seedKVS.set(Data(#"{"value":true}"#.utf8), forKey: "settings.opensInRaw")
        seedKVS.set(Data(#"{"value":2}"#.utf8), forKey: "settings.tabWidth")
        seedKVS.synchronize()

        // First device joins with different local values.
        let macDefaults = TestPreferences()
        let macPrefs = Preferences(defaults: macDefaults)
        macPrefs.opensInRaw = false
        macPrefs.tabWidth = 6
        macPrefs.lineHeight = 2.1
        macPrefs.usesMagicWording = true
        let macThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "mac/themes", directoryHint: .isDirectory),
            defaults: macDefaults)
        macThemes.setAppearance(.dark)
        let macKVS = InMemoryKeyValueStore(cloud: cloud)
        let macSync = SettingsSync(preferences: macPrefs, themes: macThemes, keyValueStore: macKVS)
        _ = macSync

        // Stored values win over local values; missing values upload from this device.
        #expect(macPrefs.opensInRaw)
        #expect(macPrefs.tabWidth == 2)
        #expect(macPrefs.lineHeight == 2.1)
        #expect(macPrefs.usesMagicWording)
        #expect(macThemes.appearance == .dark)

        // Second device joins with its own differing local values; cloud values win for all keys.
        let phoneDefaults = TestPreferences()
        let phonePrefs = Preferences(defaults: phoneDefaults)
        phonePrefs.lineHeight = 1.4
        phonePrefs.usesMagicWording = false
        let phoneThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "phone/themes", directoryHint: .isDirectory),
            defaults: phoneDefaults)
        phoneThemes.setAppearance(.light)
        let phoneKVS = InMemoryKeyValueStore(cloud: cloud)
        let phoneSync = SettingsSync(preferences: phonePrefs, themes: phoneThemes, keyValueStore: phoneKVS)
        _ = phoneSync

        #expect(phonePrefs.opensInRaw)
        #expect(phonePrefs.tabWidth == 2)
        #expect(phonePrefs.lineHeight == 2.1)
        #expect(phonePrefs.usesMagicWording)
        #expect(phoneThemes.appearance == .dark)
    }

    @Test func hiddenAndUnrecognizedSettingsPassThroughUnchanged() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let hiddenPayload = Data(#"{"value":"preserved-hidden-value"}"#.utf8)
        let lineNumbersPayload = Data(#"{"value":true}"#.utf8)

        let seedKVS = InMemoryKeyValueStore(cloud: cloud)
        seedKVS.set(hiddenPayload, forKey: "settings.futureHiddenSetting")
        seedKVS.set(lineNumbersPayload, forKey: "settings.showsLineNumbers")
        seedKVS.synchronize()

        let env = makeSyncedSettings(
            scratch: scratch,
            cloud: cloud,
            configureMac: { prefs, themes in
                prefs.proseFont = "Mac Custom Serif"
                prefs.codeFont = "Mac Custom Mono"
                prefs.wordCount = .focusMode
                themes.setLightTheme("imported.mac-light")
                themes.setDarkTheme("imported.mac-dark")
            })

        // Phone receives hidden/non-local-theme/non-installed-font values intact.
        #expect(env.phonePrefs.proseFont == "Mac Custom Serif")
        #expect(env.phonePrefs.codeFont == "Mac Custom Mono")
        #expect(env.phonePrefs.wordCount == .focusMode)
        #expect(env.phoneThemes.lightThemeID == "imported.mac-light")
        #expect(env.phoneThemes.darkThemeID == "imported.mac-dark")

        // Phone edits an unrelated setting and cycles offline/online.
        env.phoneKVS.setOnline(false)
        env.phonePrefs.autosaveDelay = 30
        env.phoneKVS.setOnline(true)

        #expect(env.macPrefs.autosaveDelay == 30)
        // Hidden synced values and unrecognized KVS keys remain untouched on both sides.
        #expect(env.macPrefs.proseFont == "Mac Custom Serif")
        #expect(env.macPrefs.codeFont == "Mac Custom Mono")
        #expect(env.macPrefs.wordCount == .focusMode)
        #expect(env.macThemes.lightThemeID == "imported.mac-light")
        #expect(env.macThemes.darkThemeID == "imported.mac-dark")
        #expect(env.macKVS.data(forKey: "settings.futureHiddenSetting") == hiddenPayload)
        #expect(env.phoneKVS.data(forKey: "settings.futureHiddenSetting") == hiddenPayload)
        #expect(env.macKVS.data(forKey: "settings.showsLineNumbers") == lineNumbersPayload)
        #expect(env.phoneKVS.data(forKey: "settings.showsLineNumbers") == lineNumbersPayload)
    }

    @Test func offlineChangesAndEmptyKeyNotificationsReconcileCleanly() throws {
        let scratch = try Scratch()
        let env = makeSyncedSettings(scratch: scratch)

        env.phoneKVS.setOnline(false)
        env.macPrefs.tabWidth = 8
        env.macPrefs.checksGrammar = false
        env.phonePrefs.strictLineBreaks = false

        env.phoneKVS.setOnline(true)
        #expect(env.phonePrefs.tabWidth == 8)
        #expect(!env.phonePrefs.checksGrammar)
        #expect(!env.macPrefs.strictLineBreaks)

        // Direct external update with an empty key notification (as KVS may emit on initial cloud catch-up).
        let standaloneKVS = InMemoryKeyValueStore()
        let prefs = Preferences(defaults: TestPreferences())
        let themes = ThemeLibrary(
            folder: scratch.url.appending(path: "standalone/themes", directoryHint: .isDirectory),
            defaults: TestPreferences())
        let sync = SettingsSync(preferences: prefs, themes: themes, keyValueStore: standaloneKVS)
        _ = sync
        standaloneKVS.set(Data(#"{"value":true}"#.utf8), forKey: "settings.typewriterScrolling")
        standaloneKVS.applyExternalChanges([:])
        // Now simulate external change via explicit key update:
        standaloneKVS.applyExternalChanges(["settings.typewriterScrolling": Data(#"{"value":true}"#.utf8)])
        #expect(prefs.typewriterScrolling)
    }

    @Test func appIconStaysPerDeviceAndIgnoresExternalSyncUpdates() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let remoteIconPayload = Data(#"{"value":"openFolio"}"#.utf8)

        let seedKVS = InMemoryKeyValueStore(cloud: cloud)
        seedKVS.set(remoteIconPayload, forKey: "settings.appIcon")
        seedKVS.synchronize()

        let env = makeSyncedSettings(
            scratch: scratch,
            cloud: cloud,
            configureMac: { prefs, _ in prefs.appIcon = .obsidianSpine },
            configurePhone: { prefs, _ in prefs.appIcon = .linenTome })

        // Initial sync never overwrites either device's local appIcon.
        #expect(env.macPrefs.appIcon == .obsidianSpine)
        #expect(env.phonePrefs.appIcon == .linenTome)

        // Changing appIcon on Mac does not write to KVS or affect iPhone.
        env.macPrefs.appIcon = .inkTome
        #expect(env.phonePrefs.appIcon == .linenTome)
        #expect(env.macKVS.data(forKey: "settings.appIcon") == remoteIconPayload)

        // External KVS change for settings.appIcon never overwrites local choices.
        env.phoneKVS.applyExternalChanges(["settings.appIcon": remoteIconPayload])
        #expect(env.macPrefs.appIcon == .inkTome)
        #expect(env.phonePrefs.appIcon == .linenTome)
    }
}
