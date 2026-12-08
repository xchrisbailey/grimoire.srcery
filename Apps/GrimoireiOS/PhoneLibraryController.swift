import Foundation
import GrimoireCore
import GrimoireShell
import Observation
import UIKit

/// Coordinates the iPhone app's `ProjectLibrary`, settings sync, `WindowState` creation,
/// external link opening, and launch restoration.
@MainActor @Observable
final class PhoneLibraryController {
    let library: ProjectLibrary
    let preferences: Preferences
    let themes: ThemeLibrary
    let settingsSync: SettingsSync
    let fileModesDefaults: UserDefaults
    let versions: VersionStore
    let discardPrompt = PhoneDiscardPrompt()
    private let openExternalURL: (URL) -> Void

    /// Production initializer wired to iCloud key-value storage for projects and settings.
    convenience init() {
        let keyValueStore = UbiquitousKeyValueStore()
        let preferences = Preferences.shared
        let themes = ThemeLibrary.shared
        self.init(
            library: ProjectLibrary(keyValueStore: keyValueStore),
            preferences: preferences,
            themes: themes,
            keyValueStore: keyValueStore,
            fileModesDefaults: .standard,
            versions: .standard)
    }

    convenience init(
        store: ProjectStore,
        preferences: Preferences = .shared,
        themes: ThemeLibrary = .shared,
        fileModesDefaults: UserDefaults = .standard,
        versions: VersionStore = .standard,
        keyValueStore: (any KeyValueStore)? = nil,
        iCloudDriveRoot: URL? = nil,
        openExternalURL: @escaping (URL) -> Void = { url in
            UIApplication.shared.open(url)
        }
    ) {
        let library = ProjectLibrary(
            store: store,
            keyValueStore: keyValueStore,
            iCloudDriveRoot: iCloudDriveRoot)
        self.init(
            library: library,
            preferences: preferences,
            themes: themes,
            keyValueStore: keyValueStore ?? InMemoryKeyValueStore(),
            fileModesDefaults: fileModesDefaults,
            versions: versions,
            openExternalURL: openExternalURL)
    }

    init(
        library: ProjectLibrary,
        preferences: Preferences = .shared,
        themes: ThemeLibrary = .shared,
        keyValueStore: any KeyValueStore = InMemoryKeyValueStore(),
        fileModesDefaults: UserDefaults = .standard,
        versions: VersionStore = .standard,
        openExternalURL: @escaping (URL) -> Void = { url in
            UIApplication.shared.open(url)
        }
    ) {
        self.library = library
        self.preferences = preferences
        self.themes = themes
        self.settingsSync = SettingsSync(
            preferences: preferences,
            themes: themes,
            keyValueStore: keyValueStore)
        self.fileModesDefaults = fileModesDefaults
        self.versions = versions
        self.openExternalURL = openExternalURL
    }

    func makeWindow() -> WindowState {
        let window = WindowState(
            library: library,
            preferences: preferences,
            fileModesDefaults: fileModesDefaults,
            versions: versions)
        window.openExternalURL = openExternalURL
        window.confirmDiscardAsync = { [weak discardPrompt] refusal, name in
            guard let discardPrompt else { return false }
            return await discardPrompt.ask(about: refusal, name: name)
        }
        window.confirmDiscardLossAsync = { [weak discardPrompt] name in
            guard let discardPrompt else { return false }
            return await discardPrompt.confirmLoss(name: name)
        }
        return window
    }

    /// Ensures at least one project exists, selects the restored or fallback project, and
    /// reopens the last selected page when `restoresLastSession` is enabled.
    func restore(
        _ window: WindowState,
        projectID storedProject: String,
        file storedFile: String,
        fallbackProject: String
    ) async {
        guard library.loadError == nil else { return }
        if library.projects.isEmpty {
            do {
                try library.createProject(named: String(localized: "Grimoire"))
            } catch {
                window.actions.error = error
                return
            }
        }
        let ids = [storedProject, fallbackProject].compactMap(UUID.init(uuidString:))
        let id = ids.first { library.project($0) != nil } ?? library.projects.first?.id
        let reopens = preferences.restoresLastSession
        await window.selectProject(id, openLastFile: reopens)
        guard reopens, !storedFile.isEmpty, let url = window.restorationURL(for: storedFile),
            FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
        else { return }
        await window.select(url)
    }
}
