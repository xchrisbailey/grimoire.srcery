import Foundation
import Testing

@testable import GrimoireCore

@MainActor
final class SyncTestClock {
    var now: Date

    init(_ start: TimeInterval = 1_000) {
        self.now = Date(timeIntervalSince1970: start)
    }

    func advance(_ seconds: TimeInterval = 10) {
        now.addTimeInterval(seconds)
    }
}

@MainActor
struct SyncTestEnvironment {
    let mac: ProjectLibrary
    let phone: ProjectLibrary
    let macKVS: InMemoryKeyValueStore
    let phoneKVS: InMemoryKeyValueStore
    let macProjectsFile: URL
    let phoneProjectsFile: URL
}

@MainActor
func makeSyncedLibraries(
    scratch: Scratch,
    cloud: InMemoryKeyValueCloud,
    clock: SyncTestClock,
    macCloudRoot: URL? = nil,
    phoneCloudRoot: URL? = nil
) -> SyncTestEnvironment {
    let macKVS = InMemoryKeyValueStore(cloud: cloud)
    let phoneKVS = InMemoryKeyValueStore(cloud: cloud)
    let macProjectsFile = scratch.url.appending(path: "mac/projects.json")
    let phoneProjectsFile = scratch.url.appending(path: "phone/projects.json")
    let mac = ProjectLibrary(
        store: ProjectStore(fileURL: macProjectsFile),
        keyValueStore: macKVS,
        iCloudDriveRoot: macCloudRoot,
        now: { clock.now })
    let phone = ProjectLibrary(
        store: ProjectStore(fileURL: phoneProjectsFile),
        keyValueStore: phoneKVS,
        iCloudDriveRoot: phoneCloudRoot,
        now: { clock.now })
    return SyncTestEnvironment(
        mac: mac,
        phone: phone,
        macKVS: macKVS,
        phoneKVS: phoneKVS,
        macProjectsFile: macProjectsFile,
        phoneProjectsFile: phoneProjectsFile)
}

@MainActor @Suite struct ProjectSyncTests {
    @Test func inMemoryKeyValueStoreDeliversChangesBetweenOnlineStores() {
        let cloud = InMemoryKeyValueCloud()
        let macStore = InMemoryKeyValueStore(cloud: cloud)
        let phoneStore = InMemoryKeyValueStore(cloud: cloud)

        var receivedKeys: [[String]] = []
        let token = phoneStore.observeExternalChanges { keys in
            receivedKeys.append(keys)
        }
        _ = token

        macStore.set(Data("hello".utf8), forKey: "project.test")
        #expect(macStore.synchronize())

        #expect(phoneStore.data(forKey: "project.test") == Data("hello".utf8))
        #expect(receivedKeys == [["project.test"]])

        phoneStore.setOnline(false)
        macStore.set(Data("updated".utf8), forKey: "project.test")
        macStore.synchronize()
        #expect(phoneStore.data(forKey: "project.test") == Data("hello".utf8))

        phoneStore.setOnline(true)
        #expect(phoneStore.data(forKey: "project.test") == Data("updated".utf8))
        #expect(receivedKeys == [["project.test"], ["project.test"]])
    }

    @Test func computesICloudRelativePaths() throws {
        let scratch = try Scratch()
        let cloudRoot = try scratch.folder("Library/Mobile Documents/com~apple~CloudDocs")
        let nested = try scratch.folder("Library/Mobile Documents/com~apple~CloudDocs/Writing/Novel")
        let local = try scratch.folder("Local/Notes")

        #expect(ICloudDrivePath.relativePath(for: cloudRoot) == "")
        #expect(ICloudDrivePath.relativePath(for: nested) == "Writing/Novel")
        #expect(ICloudDrivePath.relativePath(for: local) == nil)

        let customRoot = try scratch.folder("CustomCloud")
        let customChild = try scratch.folder("CustomCloud/Journal")
        #expect(ICloudDrivePath.relativePath(for: customChild, iCloudDriveRoot: customRoot) == "Journal")
        #expect(ICloudDrivePath.relativePath(for: local, iCloudDriveRoot: customRoot) == nil)
    }

    @Test func sharedFieldsSyncWhileDeviceOnlyFieldsStayLocalAndUnconnectedProjectsStaySeparate() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)
        let macCloudRoot = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs")
        let macFolder = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts")
        let loosePage = try scratch.file("mac/loose.md", "# Loose")
        let env = makeSyncedLibraries(scratch: scratch, cloud: cloud, clock: clock, macCloudRoot: macCloudRoot)

        clock.advance(10)
        let project = try env.mac.createProject(named: "Novel", icon: "sparkles")
        let root = try env.mac.bindFolder(macFolder, to: project.id)
        try env.mac.setAlias("Book Drafts", of: root.id, in: project.id)
        let ownerRef = FileReference(rootID: root.id, relativePath: "chapters")
        let sourceRef = FileReference(rootID: root.id, relativePath: "templates/chapter.md")
        try env.mac.update(project.id) { item in
            item.color = .lavender
            item.overrides = ProjectOverrides(
                fileExtensions: ["md"], imageLocation: .projectFolder, intelligenceOff: true)
            item.dictionary = ["grimoire", "spellcraft"]
            item.templateAssignments = [
                FolderTemplateAssignment(owner: ownerRef, choice: .useSource(sourceRef), state: .unresolved)
            ]
            item.expandedFolders = [ownerRef]
            item.lastOpenedFile = sourceRef
        }
        try env.mac.addLooseFile(loosePage, to: project.id)
        _ = env.mac.place([try scratch.file("mac/unsorted.md", "u")], unsortedName: "Unsorted")

        #expect(env.phone.projects.count == 1)
        let syncedOnPhone = try #require(env.phone.project(project.id))
        #expect(syncedOnPhone.name == "Novel")
        #expect(syncedOnPhone.icon == "sparkles")
        #expect(syncedOnPhone.color == .lavender)
        #expect(syncedOnPhone.dictionary == ["grimoire", "spellcraft"])
        #expect(syncedOnPhone.templateAssignments.first?.state == .active)
        #expect(syncedOnPhone.roots.isEmpty)
        #expect(syncedOnPhone.looseFiles.isEmpty)
        #expect(syncedOnPhone.expandedFolders.isEmpty)
        #expect(syncedOnPhone.lastOpenedFile == nil)
        #expect(env.phone.needsFolders(project.id))
        #expect(env.phone.unconnectedFolders(for: project.id).first?.iCloudRelativePath == "Writing/Drafts")
        #expect(env.phone.unconnectedFolders(for: project.id).first?.alias == "Book Drafts")
        #expect(try ProjectStore(fileURL: env.phoneProjectsFile).load().isEmpty)
    }

    @Test func connectingSyncedFoldersMovesProjectToProjectsStoreWithoutBumpingUpdatedAt() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)
        let macCloud = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs")
        let phoneCloud = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs")
        let macFolderA = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/A")
        let macFolderB = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/B")
        let phoneFolderA = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/A")
        let phoneFolderB = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/B")
        let env = makeSyncedLibraries(
            scratch: scratch, cloud: cloud, clock: clock, macCloudRoot: macCloud, phoneCloudRoot: phoneCloud)

        let project = try env.phone.createProject(named: "Two Folders")
        let rootA = try env.phone.bindFolder(phoneFolderA, to: project.id)
        let rootB = try env.phone.bindFolder(phoneFolderB, to: project.id)
        #expect(env.mac.needsFolders(project.id))
        #expect(try ProjectStore(fileURL: env.macProjectsFile).load().isEmpty)

        env.phoneKVS.setOnline(false)
        clock.now = Date(timeIntervalSince1970: 1_100)
        try env.phone.update(project.id) { $0.name = "Renamed on Phone" }

        clock.now = Date(timeIntervalSince1970: 2_000)
        let connectedA = try env.mac.bindFolder(macFolderA, to: project.id)
        #expect(connectedA.id == rootA.id)
        #expect(try ProjectStore(fileURL: env.macProjectsFile).load().first?.roots.map(\.id) == [rootA.id])
        #expect(env.mac.unconnectedFolders(for: project.id).map(\.id) == [rootB.id])

        env.phoneKVS.setOnline(true)
        #expect(env.mac.project(project.id)?.name == "Renamed on Phone")

        try env.mac.connectSyncedFolder(rootB.id, url: macFolderB, in: project.id)
        #expect(!env.mac.needsFolders(project.id))
        #expect(env.mac.iCloudRelativePath(for: rootA.id, in: project.id) == "Writing/A")
        #expect(env.mac.iCloudRelativePath(for: rootB.id, in: project.id) == "Writing/B")
    }
}
