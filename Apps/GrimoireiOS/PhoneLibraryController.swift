import Foundation
import GrimoireCore
import GrimoireShell
import Observation
import SwiftUI
import UIKit

/// Coordinates the iPhone app's `ProjectLibrary`, settings sync, `WindowState` creation,
/// external link opening, scene suspension/resume, and launch restoration.
@MainActor @Observable
final class PhoneLibraryController {
    let library: ProjectLibrary
    let preferences: Preferences
    let themes: ThemeLibrary
    let settingsSync: SettingsSync
    let fileModesDefaults: UserDefaults
    let versions: VersionStore
    let conflictVersionStore: any ConflictVersionStore
    private let openExternalURL: (URL) -> Void
    private let backgroundTaskManager: any BackgroundTaskManaging
    @ObservationIgnored private var backgroundedWindowIDs: Set<ObjectIdentifier> = []
    @ObservationIgnored private var sceneLifecycleTasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    @ObservationIgnored private var sceneLifecycleTaskIDs: [ObjectIdentifier: UInt64] = [:]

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
        conflictVersionStore: any ConflictVersionStore = FileVersionConflictStore(),
        keyValueStore: (any KeyValueStore)? = nil,
        iCloudDriveRoot: URL? = nil,
        openExternalURL: @escaping (URL) -> Void = { url in
            UIApplication.shared.open(url)
        },
        backgroundTaskManager: (any BackgroundTaskManaging)? = nil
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
            conflictVersionStore: conflictVersionStore,
            openExternalURL: openExternalURL,
            backgroundTaskManager: backgroundTaskManager)
    }

    init(
        library: ProjectLibrary,
        preferences: Preferences = .shared,
        themes: ThemeLibrary = .shared,
        keyValueStore: any KeyValueStore = InMemoryKeyValueStore(),
        fileModesDefaults: UserDefaults = .standard,
        versions: VersionStore = .standard,
        conflictVersionStore: any ConflictVersionStore = FileVersionConflictStore(),
        openExternalURL: @escaping (URL) -> Void = { url in
            UIApplication.shared.open(url)
        },
        backgroundTaskManager: (any BackgroundTaskManaging)? = nil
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
        self.conflictVersionStore = conflictVersionStore
        self.openExternalURL = openExternalURL
        self.backgroundTaskManager = backgroundTaskManager ?? SystemBackgroundTaskManager()
    }

    /// Creates one scene's window state, asking `discardPrompt` about discarding its unsaved edits.
    /// The prompt belongs to the scene, so two open scenes never share one alert.
    func makeWindow(discardPrompt: PhoneDiscardPrompt = PhoneDiscardPrompt()) -> WindowState {
        let window = WindowState(
            library: library,
            preferences: preferences,
            fileModesDefaults: fileModesDefaults,
            versions: versions,
            conflictVersionStore: conflictVersionStore)
        window.openExternalURL = openExternalURL
        window.confirmDiscardAsync = { [weak discardPrompt] refusal, name in
            guard let discardPrompt else { return false }
            return await discardPrompt.ask(about: refusal, name: name)
        }
        window.confirmDiscardLossAsync = { [weak discardPrompt] name in
            guard let discardPrompt else { return false }
            return await discardPrompt.confirmLoss(name: name)
        }
        window.withBackgroundTime = { [backgroundTaskManager] work in
            await Self.runWithBackgroundTime(using: backgroundTaskManager, name: "Suspend Grimoire Workspace", work)
        }
        return window
    }

    private static func beginScopedBackgroundTask(
        using manager: any BackgroundTaskManaging,
        name: String
    ) -> @MainActor () -> Void {
        var taskID: UIBackgroundTaskIdentifier = .invalid
        let finish: @MainActor () -> Void = {
            guard taskID != .invalid else { return }
            let current = taskID
            taskID = .invalid
            manager.endBackgroundTask(current)
        }
        taskID = manager.beginBackgroundTask(withName: name) {
            finish()
        }
        return finish
    }

    private static func runWithBackgroundTime(
        using manager: any BackgroundTaskManaging,
        name: String,
        _ work: @MainActor () async -> Void
    ) async {
        let finish = beginScopedBackgroundTask(using: manager, name: name)
        await work()
        finish()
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
        else {
            if backgroundedWindowIDs.contains(ObjectIdentifier(window)) {
                await window.suspend()
            }
            return
        }
        await window.select(url)
        if backgroundedWindowIDs.contains(ObjectIdentifier(window)) {
            await window.suspend()
        }
    }

    func handleScenePhase(_ phase: ScenePhase, for window: WindowState) {
        switch phase {
        case .background:
            suspendForBackground(window)
        case .active:
            library.synchronizeSync()
            let id = ObjectIdentifier(window)
            let wasBackgrounded = backgroundedWindowIDs.remove(id) != nil
            if wasBackgrounded || window.workspace?.isSuspended == true {
                resumeFromBackground(window)
            }
        case .inactive:
            break
        @unknown default:
            break
        }
    }

    func handleDidEnterBackground(for window: WindowState) {
        suspendForBackground(window)
    }

    func waitForSceneLifecycle(for window: WindowState) async {
        await sceneLifecycleTasks[ObjectIdentifier(window)]?.value
    }

    private func suspendForBackground(_ window: WindowState) {
        let id = ObjectIdentifier(window)
        guard backgroundedWindowIDs.insert(id).inserted else { return }
        // Claim background execution time synchronously before returning from the scene/notification
        // callback so iOS does not suspend the process before `window.suspend()` begins.
        let endOuterTask = Self.beginScopedBackgroundTask(
            using: backgroundTaskManager,
            name: "Suspend Grimoire Scene")
        enqueueSceneLifecycleTask(for: id) { [weak window] in
            defer { endOuterTask() }
            guard let window else { return }
            await window.suspend()
        }
    }

    private func resumeFromBackground(_ window: WindowState) {
        let id = ObjectIdentifier(window)
        enqueueSceneLifecycleTask(for: id) { [weak window] in
            guard let window else { return }
            await window.resume()
        }
    }

    private func enqueueSceneLifecycleTask(
        for id: ObjectIdentifier,
        operation: @escaping @MainActor () async -> Void
    ) {
        let previous = sceneLifecycleTasks[id]
        let nextID = (sceneLifecycleTaskIDs[id] ?? 0) &+ 1
        sceneLifecycleTaskIDs[id] = nextID
        let task = Task { @MainActor [weak self] in
            _ = await previous?.value
            await operation()
            if self?.sceneLifecycleTaskIDs[id] == nextID {
                self?.sceneLifecycleTasks.removeValue(forKey: id)
            }
        }
        sceneLifecycleTasks[id] = task
    }
}
