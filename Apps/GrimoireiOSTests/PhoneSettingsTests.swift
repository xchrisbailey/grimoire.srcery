import Foundation
import GrimoireCore
import GrimoireShell
import SwiftUI
import Testing

@testable import Grimoire

@Suite("PhoneSettings")
@MainActor
struct PhoneSettingsTests {
    @Test func phoneLibraryControllerSyncsSettingsBothWaysAndPreservesMacOnlySettings() throws {
        let scratch = try TestScratch()
        let cloud = InMemoryKeyValueCloud()

        let macDefaults = TestUserDefaults()
        let macPrefs = Preferences(defaults: macDefaults)
        let macThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "mac/themes", directoryHint: .isDirectory),
            defaults: macDefaults)
        let macSync = SettingsSync(
            preferences: macPrefs, themes: macThemes, keyValueStore: InMemoryKeyValueStore(cloud: cloud))
        _ = macSync

        macPrefs.opensInRaw = true
        macPrefs.autosaveDelay = 10
        macPrefs.usesMagicWording = true
        macPrefs.showsLineNumbers = true
        macPrefs.imageLocation = .projectFolder
        macPrefs.textReplacement = false
        macThemes.setLightTheme("imported.mac-light")

        let phoneDefaults = TestUserDefaults()
        let phonePrefs = Preferences(defaults: phoneDefaults)
        let phoneThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "phone/themes", directoryHint: .isDirectory),
            defaults: phoneDefaults)
        let controller = PhoneLibraryController(
            library: ProjectLibrary(store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json"))),
            preferences: phonePrefs,
            themes: phoneThemes,
            keyValueStore: InMemoryKeyValueStore(cloud: cloud),
            fileModesDefaults: phoneDefaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        _ = controller.settingsSync

        #expect(controller.preferences.opensInRaw)
        #expect(controller.preferences.autosaveDelay == 10)
        #expect(controller.preferences.usesMagicWording)
        #expect(controller.themes.lightThemeID == "imported.mac-light")
        #expect(ShellSettings.effectiveThemeIDs(in: controller.themes).light == Theme.bedrockLight.id)

        // Changing a visible setting on iPhone syncs back to the Mac.
        controller.preferences.autosaveDelay = 30
        controller.themes.setDarkTheme(Theme.mocha.id)
        #expect(macPrefs.autosaveDelay == 30)
        #expect(macThemes.darkThemeID == Theme.mocha.id)

        // Restoring defaults on iPhone resets visible settings without disturbing Mac-only settings.
        ShellSettings.resetAll(controller.preferences, themes: controller.themes, capabilities: .iOS)
        #expect(!macPrefs.opensInRaw)
        #expect(macPrefs.autosaveDelay == 1)
        #expect(!macPrefs.usesMagicWording)
        #expect(macPrefs.showsLineNumbers)
        #expect(macPrefs.imageLocation == .projectFolder)
        #expect(!macPrefs.textReplacement)
        #expect(!PlatformSettingsCapabilities.iOS.showsTextReplacement)
    }

    @Test func visibleIPhoneSectionsMatchSpecAndHaveTitles() {
        let sections = SettingsSection.visibleSections(for: .iOS)
        #expect(sections == [.general, .editor, .appearance, .spelling, .intelligence, .newPages])
        for section in sections {
            #expect(!section.title.isEmpty)
            #expect(!section.systemImage.isEmpty)
        }
    }

    @Test func preferencesChangedUpdatesWorkspaceAndOpenDocumentImmediately() async throws {
        let scratch = try TestScratch()
        let cloud = InMemoryKeyValueCloud()
        let folder = try scratch.folder("Notes")
        _ = try scratch.file("Notes/one.md", "# One")
        _ = try scratch.file("Notes/two.txt", "Plain text")

        let macDefaults = TestUserDefaults()
        let macPrefs = Preferences(defaults: macDefaults)
        let macThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "mac/themes", directoryHint: .isDirectory),
            defaults: macDefaults)
        let macSync = SettingsSync(
            preferences: macPrefs, themes: macThemes, keyValueStore: InMemoryKeyValueStore(cloud: cloud))
        _ = macSync

        let phoneDefaults = TestUserDefaults()
        let phonePrefs = Preferences(defaults: phoneDefaults)
        let phoneThemes = ThemeLibrary(
            folder: scratch.url.appending(path: "phone/themes", directoryHint: .isDirectory),
            defaults: phoneDefaults)
        let controller = PhoneLibraryController(
            library: ProjectLibrary(store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json"))),
            preferences: phonePrefs,
            themes: phoneThemes,
            keyValueStore: InMemoryKeyValueStore(cloud: cloud),
            fileModesDefaults: phoneDefaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        defer { window.cleanup() }

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await until { window.workspace?.folders.first?.status == .available }
        let pageURL = folder.appending(path: "one.md")
        #expect(await window.select(pageURL))
        await window.waitForOpen()
        #expect(
            window.workspace?.folders.first?.tree?.documents.contains { $0.url.lastPathComponent == "two.txt" } == false
        )

        // Synced changes from Mac update preferences immediately; preferencesChanged applies them live.
        macPrefs.fileExtensions = ["md", "txt"]
        macPrefs.autosaveDelay = 30
        window.preferencesChanged()
        try await until {
            window.workspace?.folders.first?.tree?.documents.contains { $0.url.lastPathComponent == "two.txt" } == true
        }

        #expect(window.document?.autosaveDelay == Duration.seconds(30))
        #expect(window.workspace?.extensions == ["md", "txt"])
    }

    @Test func settingsSheetPresentsForAllIPhoneSectionsAndRendersAppearanceFallback() {
        let sections = SettingsSection.visibleSections(for: .iOS)
        #expect(sections.count == 6)
        #expect(AppearanceMode.system.colorScheme == nil)
        #expect(AppearanceMode.light.colorScheme == .light)
        #expect(AppearanceMode.dark.colorScheme == .dark)

        // Verify PhoneSettingsSheet and each section view instantiate without crashing.
        _ = PhoneSettingsSheet()
        for section in sections {
            _ = PhoneSettingsSectionView(section: section)
        }
    }

    @Test func appIconControllerReconcilesWithSystemApplierOnIOS() {
        let defaults = TestUserDefaults()
        let prefs = Preferences(defaults: defaults)
        prefs.appIcon = .linenTome
        let applier = IOSAppIconApplier()
        let controller = AppIconController(preferences: prefs, applier: applier)

        controller.reconcileWithSystem()
        let expected = AppIcon(alternateIconName: applier.currentAlternateIconName)
        #expect(controller.selectedIcon == expected)
        #expect(prefs.appIcon == expected)
    }
}

private final class TestScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-settings-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: raw, withIntermediateDirectories: true)
        url = raw.resolvingSymlinksInPath()
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    func folder(_ path: String) throws -> URL {
        let folder = url.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func file(_ path: String, _ contents: String = "") throws -> URL {
        let file = url.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: file)
        return file
    }
}

private final class TestUserDefaults: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "grimoire-ios-settings-tests-\(UUID())")!
    }

    override func set(_ value: Any?, forKey key: String) {
        lock.withLock { values[key] = value }
    }

    override func object(forKey key: String) -> Any? {
        lock.withLock { values[key] } ?? super.object(forKey: key)
    }

    override func removeObject(forKey key: String) {
        set(nil, forKey: key)
    }
}

@MainActor
private func until(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("Timed out waiting for condition")
            return
        }
        try await Task.sleep(for: .milliseconds(2))
    }
}

@MainActor
private extension WindowState {
    func cleanup() {
        document?.discard()
        workspace?.deactivate()
    }
}
