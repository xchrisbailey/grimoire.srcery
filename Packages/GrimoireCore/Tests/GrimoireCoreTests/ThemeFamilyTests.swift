import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite(.mainActorGate) struct ThemeFamilyTests {
    let fixture = TestPreferences()

    func makeLibrary(_ scratch: Scratch) -> (ThemeLibrary, UserDefaults) {
        let defaults = fixture
        return (ThemeLibrary(folder: scratch.url.appending(path: "Themes"), defaults: defaults), defaults)
    }

    @Test func builtInFamiliesAreOrderedAndPaired() throws {
        defer { fixture.cleanUp() }
        let (library, _) = makeLibrary(try Scratch())

        #expect(
            library.families.map(\.name) == [
                "Bedrock",
                "Catppuccin Mocha",
                "Catppuccin Frappé",
                "Catppuccin Macchiato",
                "Atom One",
                "Dracula",
                "GitHub",
                "Gruvbox",
                "Rosé Pine",
                "Solarized",
                "Tokyo Night",
            ])

        let catppuccin = library.families.filter { $0.name.hasPrefix("Catppuccin ") }
        #expect(catppuccin.allSatisfy { $0.isPaired })
        #expect(catppuccin.allSatisfy { $0.light == Theme.latte })
        #expect(catppuccin.map(\.dark) == [Theme.mocha, Theme.frappe, Theme.macchiato])

        #expect(library.families.first { $0.name == "GitHub" }?.light == Theme.githubLight)
        #expect(library.families.first { $0.name == "GitHub" }?.dark == Theme.githubDark)
        #expect(library.families.first { $0.name == "Gruvbox" }?.light == Theme.gruvboxLight)
        #expect(library.families.first { $0.name == "Solarized" }?.light == Theme.solarizedLight)
        #expect(library.families.first { $0.name == "Rosé Pine" }?.light == Theme.rosePineDawn)
        #expect(library.families.first { $0.name == "Tokyo Night" }?.light == Theme.tokyoNightDay)
        #expect(library.families.first { $0.name == "Dracula" }?.light == Theme.alucard)
        #expect(library.families.first { $0.name == "Atom One" }?.light == Theme.oneLight)
        #expect(library.families.allSatisfy { $0.isPaired })
    }

    @Test func importedThemesFollowBuiltInFamiliesAsStandaloneFamilies() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let (library, _) = makeLibrary(scratch)
        let dark = try scratch.file("night-ink.json", ThemeImportTests.darkTheme)
        let light = try scratch.file("day-ink.json", ##"{ "name": "Day Ink", "type": "light", "colors": {} }"##)
        let builtInNames = library.families.map(\.name)

        try library.importThemes(from: dark)
        try library.importThemes(from: light)

        #expect(library.families.prefix(builtInNames.count).map(\.name) == builtInNames)
        #expect(library.families.dropFirst(builtInNames.count).map(\.name) == ["Day Ink", "Night Ink"])

        let night = try #require(library.families.first { $0.name == "Night Ink" })
        #expect(night.origin == .imported(fileName: "night-ink.json"))
        #expect(!night.isPaired)
        #expect(night.lightTheme == library.theme(library.imported[1].id))
        #expect(night.darkTheme == night.lightTheme)

        let day = try #require(library.families.first { $0.name == "Day Ink" })
        #expect(day.origin == .imported(fileName: "day-ink.json"))
        #expect(!day.isPaired)
        #expect(day.lightTheme == library.theme(library.imported[0].id))
    }

    @Test func selectingAPairedFamilySetsBothSlotsAndKeepsAppearance() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let (library, defaults) = makeLibrary(scratch)
        library.setAppearance(.light)
        let github = try #require(library.families.first { $0.name == "GitHub" })

        library.selectFamily(github)

        #expect(library.lightThemeID == Theme.githubLight.id)
        #expect(library.darkThemeID == Theme.githubDark.id)
        #expect(library.appearance == .light)

        let reopened = ThemeLibrary(folder: scratch.url.appending(path: "Themes"), defaults: defaults)
        #expect(reopened.lightThemeID == Theme.githubLight.id)
        #expect(reopened.darkThemeID == Theme.githubDark.id)
        #expect(reopened.appearance == .light)
    }

    @Test func selectingASingleAppearanceFamilySetsBothSlots() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let (library, _) = makeLibrary(scratch)
        library.setAppearance(.dark)
        try library.importThemes(from: try scratch.file("night-ink.json", ThemeImportTests.darkTheme))
        let nightInk = try #require(library.families.first { $0.name == "Night Ink" })
        let theme = try #require(nightInk.dark)

        library.selectFamily(nightInk)

        #expect(library.lightThemeID == theme.id)
        #expect(library.darkThemeID == theme.id)
        #expect(library.appearance == .dark)
    }

    @Test func activeFamilyReturnsTheExactSelection() throws {
        defer { fixture.cleanUp() }
        let (library, _) = makeLibrary(try Scratch())
        let github = try #require(library.families.first { $0.name == "GitHub" })
        library.selectFamily(github)

        #expect(library.activeFamily(isDark: false) == github)
        #expect(library.activeFamily(isDark: true) == github)

        let dracula = try #require(library.families.first { $0.name == "Dracula" })
        library.selectFamily(dracula)

        #expect(library.activeFamily(isDark: false) == dracula)
        #expect(library.activeFamily(isDark: true) == dracula)
    }

    @Test func activeFamilyResolvesLegacyMixedPairsByAppearanceWithoutChangingThem() throws {
        defer { fixture.cleanUp() }
        let (library, _) = makeLibrary(try Scratch())
        let github = try #require(library.families.first { $0.name == "GitHub" })
        library.setLightTheme(Theme.githubLight.id)
        library.setDarkTheme(Theme.dracula.id)

        #expect(library.activeFamily(isDark: false) == github)
        #expect(library.activeFamily(isDark: true).name == "Dracula")
        #expect(library.lightThemeID == Theme.githubLight.id)
        #expect(library.darkThemeID == Theme.dracula.id)
    }

    @Test func activeFamilyKeepsAFamilyPickedBeforeItGainedALightVariant() throws {
        defer { fixture.cleanUp() }
        let (library, _) = makeLibrary(try Scratch())
        library.setLightTheme(Theme.rosePine.id)
        library.setDarkTheme(Theme.rosePine.id)

        let rosePine = try #require(library.families.first { $0.name == "Rosé Pine" })
        #expect(library.activeFamily(isDark: false) == rosePine)
        #expect(library.activeFamily(isDark: true) == rosePine)
        #expect(library.lightThemeID == Theme.rosePine.id)
    }

    @Test func activeFamilyFallsBackToBedrockWhenImportedThemesAreMissing() throws {
        defer { fixture.cleanUp() }
        let (library, _) = makeLibrary(try Scratch())
        library.setLightTheme("imported-missing-light")
        library.setDarkTheme("imported-missing-dark")

        let bedrock = try #require(library.families.first { $0.name == "Bedrock" })
        #expect(library.activeFamily(isDark: false) == bedrock)
        #expect(library.activeFamily(isDark: true) == bedrock)
        #expect(library.lightThemeID == "imported-missing-light")
        #expect(library.darkThemeID == "imported-missing-dark")
    }
}
