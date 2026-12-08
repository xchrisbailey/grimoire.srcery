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
    let fileModesDefaults: UserDefaults
    let versions: VersionStore
    let settingsSync: SettingsSync?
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
            fileModesDefaults: .standard,
            versions: .standard,
            settingsSync: SettingsSync(preferences: preferences, themes: themes, keyValueStore: keyValueStore))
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
        let sync = keyValueStore.map {
            SettingsSync(preferences: preferences, themes: themes, keyValueStore: $0)
        }
        self.init(
            library: library,
            preferences: preferences,
            themes: themes,
            fileModesDefaults: fileModesDefaults,
            versions: versions,
            settingsSync: sync,
            openExternalURL: openExternalURL)
    }

    init(
        library: ProjectLibrary,
        preferences: Preferences = .shared,
        themes _: ThemeLibrary = .shared,
        fileModesDefaults: UserDefaults = .standard,
        versions: VersionStore = .standard,
        settingsSync: SettingsSync? = nil,
        openExternalURL: @escaping (URL) -> Void = { url in
            UIApplication.shared.open(url)
        }
    ) {
        self.library = library
        self.preferences = preferences
        self.fileModesDefaults = fileModesDefaults
        self.versions = versions
        self.settingsSync = settingsSync
        self.openExternalURL = openExternalURL
    }

    func makeWindow() -> WindowState {
        let window = WindowState(
            library: library,
            preferences: preferences,
            fileModesDefaults: fileModesDefaults,
            versions: versions)
        window.openExternalURL = openExternalURL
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
