import Foundation
import GrimoireCore
import GrimoireShell
import Observation
import UIKit

/// Coordinates the iPhone app's `ProjectLibrary`, `WindowState` creation, external link
/// opening, and launch restoration.
@MainActor @Observable
final class PhoneLibraryController {
    let library: ProjectLibrary
    let preferences: Preferences
    let themes: ThemeLibrary
    let settingsSync: SettingsSync
    let fileModesDefaults: UserDefaults
    let versions: VersionStore
    private let openExternalURL: (URL) -> Void

    init(
        library: ProjectLibrary = ProjectLibrary(),
        preferences: Preferences = .shared,
        themes: ThemeLibrary = .shared,
        keyValueStore: any KeyValueStore = UbiquitousKeyValueStore(),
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
