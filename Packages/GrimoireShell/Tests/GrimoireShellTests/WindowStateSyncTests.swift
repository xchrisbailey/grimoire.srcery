import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor @Suite struct WindowStateSyncTests {
    @Test func connectsSyncedFoldersAndReconcilesRemotelyDeletedProject() async throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let macKVS = InMemoryKeyValueStore(cloud: cloud)
        let phoneKVS = InMemoryKeyValueStore(cloud: cloud)

        let macLibrary = ProjectLibrary(
            store: ProjectStore(fileURL: scratch.url.appending(path: "mac/projects.json")),
            keyValueStore: macKVS)
        let phoneLibrary = ProjectLibrary(
            store: ProjectStore(fileURL: scratch.url.appending(path: "phone/projects.json")),
            keyValueStore: phoneKVS)

        let phoneFolder = try scratch.folder("phone/Notes")
        let macFolder = try scratch.folder("mac/Notes")
        _ = try scratch.file("mac/Notes/page.md", "# Hello")

        let syncedProject = try phoneLibrary.createProject(named: "Synced")
        let phoneRoot = try phoneLibrary.bindFolder(phoneFolder, to: syncedProject.id)
        let fallback = try macLibrary.createProject(named: "Fallback")

        let window = WindowState(
            library: macLibrary,
            preferences: Preferences(defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!),
            fileModesDefaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!,
            versions: VersionStore(folder: scratch.url.appending(path: "versions")))
        defer { window.cleanup() }

        #expect(await window.selectProject(syncedProject.id, openLastFile: false))
        let pending = try #require(macLibrary.unconnectedFolders(for: syncedProject.id).first)
        #expect(pending.id == phoneRoot.id)

        window.requestConnectSyncedFolder(pending)
        #expect(window.connectingSyncedFolder == pending)
        window.connectingSyncedFolder = nil

        var hookedFolder: SyncedFolder?
        window.onConnectSyncedFolder = { hookedFolder = $0 }
        window.requestConnectSyncedFolder(pending)
        #expect(hookedFolder == pending)

        await window.connectSyncedFolder(pending.id, url: macFolder)
        #expect(!macLibrary.needsFolders(syncedProject.id))
        try await until { window.workspace?.folders.first?.status == .available }

        try phoneLibrary.deleteProject(syncedProject.id)
        #expect(macLibrary.project(syncedProject.id) == nil)
        await window.reconcileDeletedProject()
        #expect(window.projectID == fallback.id)
    }
}
