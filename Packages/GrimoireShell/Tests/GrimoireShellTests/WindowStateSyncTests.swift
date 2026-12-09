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

    @Test func grantParentFolderConnectsSyncedFoldersAndAppearanceEditsSync() async throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let macKVS = InMemoryKeyValueStore(cloud: cloud)
        let phoneKVS = InMemoryKeyValueStore(cloud: cloud)

        let macCloud = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs")
        let phoneCloud = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs")
        let macDrafts = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts")
        let phoneWriting = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing")
        let phoneDrafts = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts")
        _ = try scratch.file("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts/ch1.md", "# Chapter 1")

        let macLibrary = ProjectLibrary(
            store: ProjectStore(fileURL: scratch.url.appending(path: "mac/projects.json")),
            keyValueStore: macKVS,
            iCloudDriveRoot: macCloud)
        let phoneLibrary = ProjectLibrary(
            store: ProjectStore(fileURL: scratch.url.appending(path: "phone/projects.json")),
            keyValueStore: phoneKVS,
            iCloudDriveRoot: phoneCloud)

        let project = try macLibrary.createProject(named: "Novel")
        _ = try macLibrary.bindFolder(macDrafts, to: project.id)

        let window = WindowState(
            library: phoneLibrary,
            preferences: Preferences(defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!),
            fileModesDefaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!,
            versions: VersionStore(folder: scratch.url.appending(path: "versions")))
        defer { window.cleanup() }

        #expect(await window.selectProject(project.id, openLastFile: false))
        #expect(phoneLibrary.needsFolders(project.id))

        window.requestGrantParentFolder()
        #expect(window.isGrantingParentFolder)
        window.isGrantingParentFolder = false

        var hookCalled = false
        window.onGrantParentFolder = { hookCalled = true }
        window.requestGrantParentFolder()
        #expect(hookCalled)

        await window.grantParentFolderAccess(phoneWriting)
        #expect(!phoneLibrary.needsFolders(project.id))
        try await until { window.workspace?.folders.first?.status == .available }
        #expect(window.workspace?.folders.first?.url?.standardizedFileURL == phoneDrafts.standardizedFileURL)
    }

    @Test func projectAppearanceEditsSyncAcrossLibraries() throws {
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

        let project = try macLibrary.createProject(named: "Novel")
        let chosenIcon = ProjectAppearance.icons.first { $0.symbol == "sparkles" }?.symbol ?? "sparkles"
        let edited = phoneLibrary.editProject(project.id) {
            $0.name = "Novel Revised"
            $0.icon = chosenIcon
            $0.color = .lavender
        }
        #expect(edited)

        let syncedOnMac = try #require(macLibrary.project(project.id))
        #expect(syncedOnMac.name == "Novel Revised")
        #expect(syncedOnMac.icon == "sparkles")
        #expect(syncedOnMac.color == .lavender)
        #expect(ProjectColor.lavender.brandRole == \.lavender)
    }
}
