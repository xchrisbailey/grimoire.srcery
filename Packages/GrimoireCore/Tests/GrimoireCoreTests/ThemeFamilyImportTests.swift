import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite(.mainActorGate) struct ThemeFamilyImportTests {
    let fixture = TestPreferences()

    func makeLibrary(_ scratch: Scratch) -> (ThemeLibrary, UserDefaults) {
        let defaults = fixture
        return (ThemeLibrary(folder: scratch.url.appending(path: "Themes"), defaults: defaults), defaults)
    }

    @Test func aVsixWithOneLightAndOneDarkPairsThemUnderTheirSharedPrefix() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let vsix = try scratch.vsix(
            named: "ink-styles.vsix",
            [
                ("Ink Light", ThemeImportTests.lightTheme),
                ("Ink Dark", ThemeImportTests.darkTheme),
            ])
        let (library, _) = makeLibrary(scratch)
        let builtInNames = library.families.map(\.name)

        try library.importThemes(from: vsix)

        #expect(library.families.prefix(builtInNames.count).map(\.name) == builtInNames)
        #expect(library.families.count == builtInNames.count + 1)
        let family = try #require(library.families.last)
        #expect(family.name == "Ink")
        #expect(family.isPaired)
        #expect(family.light?.name == "Ink Light")
        #expect(family.dark?.name == "Ink Dark")
        #expect(family.origin == .imported(fileName: "ink-styles.vsix"))
    }

    @Test func aPairedVsixWithoutACleanSharedPrefixUsesTheFileBaseName() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let vsix = try scratch.vsix(
            named: "ink-styles.vsix",
            [
                ("Day Ink", ThemeImportTests.lightTheme),
                ("Night Ink", ThemeImportTests.darkTheme),
            ])
        let (library, _) = makeLibrary(scratch)

        try library.importThemes(from: vsix)

        let family = try #require(library.families.last)
        #expect(family.name == "ink-styles")
        #expect(family.isPaired)
        #expect(family.light?.name == "Day Ink")
        #expect(family.dark?.name == "Night Ink")
    }

    @Test func aVsixWithAnyOtherLightAndDarkCountKeepsEveryThemeStandalone() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let vsix = try scratch.vsix(
            named: "ink-pack.vsix",
            [
                ("Ink Dark", ThemeImportTests.darkTheme),
                ("Ink Darker", ThemeImportTests.darkTheme),
                ("Ink Light", ThemeImportTests.lightTheme),
            ])
        let (library, _) = makeLibrary(scratch)

        try library.importThemes(from: vsix)

        #expect(library.families.suffix(3).map(\.name) == ["Ink Dark", "Ink Darker", "Ink Light"])
        #expect(library.families.suffix(3).allSatisfy { !$0.isPaired })
    }

    @Test func separateJsonImportsStayStandaloneEvenWhenTheirNamesLookPaired() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let (library, _) = makeLibrary(scratch)
        let light = try scratch.file(
            "Ink Light.json", ##"{ "name": "Ink Light", "type": "light", "colors": {} }"##)
        let dark = try scratch.file("Ink Dark.json", ##"{ "name": "Ink Dark", "type": "dark", "colors": {} }"##)

        try library.importThemes(from: light)
        try library.importThemes(from: dark)

        #expect(library.families.suffix(2).map(\.name) == ["Ink Dark", "Ink Light"])
        #expect(library.families.suffix(2).allSatisfy { !$0.isPaired })
    }

    @Test func importedFamiliesFollowBuiltInsSortedByName() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let (library, _) = makeLibrary(scratch)
        let vsix = try scratch.vsix(
            named: "zebra-styles.vsix",
            [
                ("Zebra Light", ThemeImportTests.lightTheme),
                ("Zebra Dark", ThemeImportTests.darkTheme),
            ])
        let aardvark = try scratch.file("aardvark.json", ##"{ "type": "dark", "colors": {} }"##)
        let builtInNames = library.families.map(\.name)

        try library.importThemes(from: vsix)
        try library.importThemes(from: aardvark)

        #expect(library.families.prefix(builtInNames.count).map(\.name) == builtInNames)
        #expect(library.families.dropFirst(builtInNames.count).map(\.name) == ["aardvark", "Zebra"])
    }

    @Test func importingAPairedVsixActivatesBothOfItsSlots() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let vsix = try scratch.vsix(
            named: "ink-styles.vsix",
            [
                ("Ink Light", ThemeImportTests.lightTheme),
                ("Ink Dark", ThemeImportTests.darkTheme),
            ])
        let (library, _) = makeLibrary(scratch)

        try library.importThemes(from: vsix)

        let family = try #require(library.families.last)
        #expect(library.lightThemeID == family.light?.id)
        #expect(library.darkThemeID == family.dark?.id)
        #expect(library.lightTheme.name == "Ink Light")
        #expect(library.darkTheme.name == "Ink Dark")
    }

    @Test func importingStandaloneThemesActivatesTheFirstImportedFamily() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let vsix = try scratch.vsix(
            named: "ink-pack.vsix",
            [
                ("Zulu Ink", ThemeImportTests.darkTheme),
                ("Aardvark Ink", ThemeImportTests.darkTheme),
            ])
        let (library, _) = makeLibrary(scratch)

        try library.importThemes(from: vsix)

        #expect(library.families.suffix(2).map(\.name) == ["Aardvark Ink", "Zulu Ink"])
        #expect(library.lightTheme.name == "Zulu Ink")
        #expect(library.darkTheme.name == "Zulu Ink")
    }

    @Test func removingAnImportedFamilyDeletesEveryThemeInItAndResetsToBedrock() throws {
        defer { fixture.cleanUp() }
        let scratch = try Scratch()
        let vsix = try scratch.vsix(
            named: "ink-styles.vsix",
            [
                ("Ink Light", ThemeImportTests.lightTheme),
                ("Ink Dark", ThemeImportTests.darkTheme),
            ])
        let (library, defaults) = makeLibrary(scratch)
        try library.importThemes(from: vsix)
        let family = try #require(library.families.last)
        #expect(library.imported.count == 2)

        library.removeFamily(family)

        #expect(library.imported.isEmpty)
        #expect(library.families.map(\.name) == ThemeFamily.builtIn.map(\.name))
        #expect(library.lightTheme == .bedrockLight)
        #expect(library.darkTheme == .bedrockDark)
        let reopened = ThemeLibrary(folder: scratch.url.appending(path: "Themes"), defaults: defaults)
        #expect(reopened.imported.isEmpty)
    }

    @Test func builtInFamiliesCannotBeRemoved() throws {
        defer { fixture.cleanUp() }
        let (library, _) = makeLibrary(try Scratch())
        let github = try #require(library.families.first { $0.name == "GitHub" })

        library.removeFamily(github)

        #expect(library.families.contains(github))
        #expect(library.themes == Theme.builtIn)
    }
}

extension Scratch {
    /// A `.vsix` archive contributing `themes`: each a label and the theme file's contents.
    @discardableResult
    func vsix(named name: String, _ themes: [(label: String, body: String)]) throws -> URL {
        let folder = "\(name)-contents"
        let entries = themes.enumerated().map { index, theme in
            ["label": theme.label, "path": "themes/theme-\(index).json"]
        }
        let manifest = try JSONSerialization.data(withJSONObject: ["contributes": ["themes": entries]])
        try file("\(folder)/extension/package.json", String(decoding: manifest, as: UTF8.self))
        for (index, theme) in themes.enumerated() {
            try file("\(folder)/extension/themes/theme-\(index).json", theme.body)
        }
        return try zip("\(folder)/extension", to: name)
    }
}
