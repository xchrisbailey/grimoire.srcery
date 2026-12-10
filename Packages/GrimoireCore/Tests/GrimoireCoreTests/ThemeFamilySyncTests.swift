import Foundation
import Testing

@testable import GrimoireCore

@MainActor
private struct SyncedThemeEnvironment {
    let cloud: InMemoryKeyValueCloud
    let macPrefs: Preferences
    let phonePrefs: Preferences
    let macThemes: ThemeLibrary
    let phoneThemes: ThemeLibrary
    let macKVS: InMemoryKeyValueStore
    let phoneKVS: InMemoryKeyValueStore
    let macSync: SettingsSync
    let phoneSync: SettingsSync
}

@MainActor
private func makeSyncedThemes(
    scratch: Scratch,
    configureMac: ((ThemeLibrary) -> Void)? = nil
) -> SyncedThemeEnvironment {
    let cloud = InMemoryKeyValueCloud()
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
    configureMac?(macThemes)

    let macKVS = InMemoryKeyValueStore(cloud: cloud)
    let phoneKVS = InMemoryKeyValueStore(cloud: cloud)
    let macSync = SettingsSync(preferences: macPrefs, themes: macThemes, keyValueStore: macKVS)
    let phoneSync = SettingsSync(preferences: phonePrefs, themes: phoneThemes, keyValueStore: phoneKVS)

    return SyncedThemeEnvironment(
        cloud: cloud,
        macPrefs: macPrefs,
        phonePrefs: phonePrefs,
        macThemes: macThemes,
        phoneThemes: phoneThemes,
        macKVS: macKVS,
        phoneKVS: phoneKVS,
        macSync: macSync,
        phoneSync: phoneSync)
}

@MainActor @Suite(.mainActorGate) struct ThemeFamilySyncTests {
    @Test func selectingAFamilySyncsBothSlotsThroughTheExistingKeys() throws {
        let scratch = try Scratch()
        let env = makeSyncedThemes(scratch: scratch)
        let keysBefore = Set(env.macKVS.dictionaryRepresentation().keys)
        #expect(keysBefore.contains("settings.theme.light"))
        #expect(keysBefore.contains("settings.theme.dark"))
        #expect(keysBefore.contains("settings.theme.appearance"))

        let github = try #require(env.macThemes.families.first { $0.name == "GitHub" })
        env.macThemes.selectFamily(github)

        #expect(env.phoneThemes.lightThemeID == Theme.githubLight.id)
        #expect(env.phoneThemes.darkThemeID == Theme.githubDark.id)
        #expect(env.phoneThemes.appearance == .system)
        #expect(Set(env.macKVS.dictionaryRepresentation().keys) == keysBefore)

        let dracula = try #require(env.phoneThemes.families.first { $0.name == "Dracula" })
        env.phoneThemes.selectFamily(dracula)

        #expect(env.macThemes.lightThemeID == Theme.dracula.id)
        #expect(env.macThemes.darkThemeID == Theme.dracula.id)
        #expect(Set(env.macKVS.dictionaryRepresentation().keys) == keysBefore)
    }

    @Test func missingImportedSelectionFallsBackToBedrockUntilAFamilyIsChosen() throws {
        let scratch = try Scratch()
        let env = makeSyncedThemes(scratch: scratch) { themes in
            themes.setLightTheme("imported.mac-light")
            themes.setDarkTheme("imported.mac-dark")
        }

        // The phone keeps the synced IDs but shows Bedrock, without rewriting them.
        #expect(env.phoneThemes.lightThemeID == "imported.mac-light")
        #expect(env.phoneThemes.darkThemeID == "imported.mac-dark")
        #expect(env.phoneThemes.activeFamily(isDark: false).name == "Bedrock")
        #expect(env.phoneThemes.activeFamily(isDark: true).name == "Bedrock")

        // An unrelated sync round trip leaves the remote IDs alone.
        env.phoneKVS.setOnline(false)
        env.phonePrefs.autosaveDelay = 30
        env.phoneKVS.setOnline(true)
        #expect(env.phoneThemes.lightThemeID == "imported.mac-light")
        #expect(env.phoneThemes.darkThemeID == "imported.mac-dark")
        #expect(env.macThemes.lightThemeID == "imported.mac-light")

        // Choosing a family on the phone replaces both slots everywhere.
        let github = try #require(env.phoneThemes.families.first { $0.name == "GitHub" })
        env.phoneThemes.selectFamily(github)
        #expect(env.phoneThemes.lightThemeID == Theme.githubLight.id)
        #expect(env.macThemes.lightThemeID == Theme.githubLight.id)
        #expect(env.macThemes.darkThemeID == Theme.githubDark.id)
    }
}
