import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite struct ProjectSyncConflictTests {
    @Test func deviceOnlyChangesNeverUndoRemoteRename() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)
        let macFolder = try scratch.folder("mac/Notes")
        let phoneFolder = try scratch.folder("phone/Notes")
        let loosePage = try scratch.file("phone/loose.md", "# Loose")
        let env = makeSyncedLibraries(scratch: scratch, cloud: cloud, clock: clock)

        let project = try env.mac.createProject(named: "Original")
        let root = try env.mac.bindFolder(macFolder, to: project.id)
        let ownerRef = FileReference(rootID: root.id, relativePath: "sub")
        let sourceRef = FileReference(rootID: root.id, relativePath: "t/note.md")
        try env.mac.update(project.id) {
            $0.templateAssignments = [
                FolderTemplateAssignment(owner: ownerRef, choice: .useSource(sourceRef), state: .active)
            ]
        }
        try env.phone.connectSyncedFolder(root.id, url: phoneFolder, in: project.id)

        env.macKVS.setOnline(false)
        env.phoneKVS.setOnline(false)
        clock.now = Date(timeIntervalSince1970: 1_050)
        try env.mac.update(project.id) { $0.name = "Renamed on Mac" }

        clock.now = Date(timeIntervalSince1970: 2_000)
        try env.phone.update(project.id) {
            $0.lastOpenedFile = FileReference(rootID: root.id, relativePath: "sub/a.md")
            $0.expandedFolders = [ownerRef]
            $0.templateAssignments[0].state = .unresolved
        }
        try env.phone.addLooseFile(loosePage, to: project.id)
        try env.phone.replaceBookmark(of: root.id, in: project.id, with: phoneFolder)

        env.macKVS.setOnline(true)
        env.phoneKVS.setOnline(true)
        let phoneProject = try #require(env.phone.project(project.id))
        #expect(phoneProject.name == "Renamed on Mac")
        #expect(phoneProject.templateAssignments.first?.state == .unresolved)
        #expect(env.mac.project(project.id)?.templateAssignments.first?.state == .active)
    }

    @Test func projectDictionaryMergesAsASetWhileLastWriterWinsOtherFields() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)
        let env = makeSyncedLibraries(scratch: scratch, cloud: cloud, clock: clock)

        let project = try env.mac.createProject(named: "Original")
        try env.mac.update(project.id) { $0.dictionary = ["alpha", "beta"] }

        env.macKVS.setOnline(false)
        env.phoneKVS.setOnline(false)
        clock.now = Date(timeIntervalSince1970: 3_000)
        try env.phone.update(project.id) {
            $0.name = "Phone Old Name"
            $0.dictionary = ["alpha", "beta", "gamma"]
        }
        clock.now = Date(timeIntervalSince1970: 4_000)
        try env.mac.update(project.id) {
            $0.name = "Mac Final Name"
            $0.dictionary = ["alpha", "beta", "delta"]
        }
        env.macKVS.setOnline(true)
        env.phoneKVS.setOnline(true)
        #expect(env.mac.project(project.id)?.name == "Mac Final Name")
        #expect(env.phone.project(project.id)?.name == "Mac Final Name")
        #expect(Set(env.mac.project(project.id)?.dictionary ?? []) == ["alpha", "beta", "gamma", "delta"])
        #expect(Set(env.phone.project(project.id)?.dictionary ?? []) == ["alpha", "beta", "gamma", "delta"])
    }

    @Test func deletedProjectLeavesDeletionMarkerAndSleepingDeviceDeletesLocalCopyWithoutTouchingDisk() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)
        let macFolder = try scratch.folder("mac/Notes")
        let macPage = try scratch.file("mac/Notes/page.md", "# Keep me")
        let phoneFolder = try scratch.folder("phone/Notes")
        let phonePage = try scratch.file("phone/Notes/page.md", "# Keep me too")
        let env = makeSyncedLibraries(scratch: scratch, cloud: cloud, clock: clock)

        let project = try env.mac.createProject(named: "Ephemeral")
        let root = try env.mac.bindFolder(macFolder, to: project.id)
        try env.phone.connectSyncedFolder(root.id, url: phoneFolder, in: project.id)

        env.phoneKVS.setOnline(false)
        clock.now = Date(timeIntervalSince1970: 1_500)
        try env.phone.update(project.id) {
            $0.lastOpenedFile = FileReference(rootID: root.id, relativePath: "page.md")
        }

        clock.now = Date(timeIntervalSince1970: 1_200)
        try env.mac.deleteProject(project.id)
        #expect(env.mac.project(project.id) == nil)
        #expect(FileManager.default.fileExists(atPath: macPage.path(percentEncoded: false)))

        env.phoneKVS.setOnline(true)
        #expect(env.phone.project(project.id) == nil)
        #expect(FileManager.default.fileExists(atPath: phonePage.path(percentEncoded: false)))

        let relaunchedMac = ProjectLibrary(store: ProjectStore(fileURL: env.macProjectsFile), keyValueStore: env.macKVS)
        let relaunchedPhone = ProjectLibrary(
            store: ProjectStore(fileURL: env.phoneProjectsFile), keyValueStore: env.phoneKVS)
        #expect(relaunchedMac.project(project.id) == nil)
        #expect(relaunchedPhone.project(project.id) == nil)
    }

    @Test func firstSyncCombinesProjectsByIDAndUploadsExistingMacProjects() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)
        let macProjectsFile = scratch.url.appending(path: "mac/projects.json")
        let sharedID = UUID()
        let macOnly = Project(name: "Mac Only", icon: "laptopcomputer")
        let macShared = Project(id: sharedID, name: "PreSync Mac Name", dictionary: ["macword"])
        let macUnsorted = Project(name: "Unsorted", icon: "tray", kind: .unsorted)
        try ProjectStore(fileURL: macProjectsFile).save([macOnly, macShared, macUnsorted])

        let phoneKVS = InMemoryKeyValueStore(cloud: cloud)
        let phoneLibrary = ProjectLibrary(
            store: ProjectStore(fileURL: scratch.url.appending(path: "phone/projects.json")),
            keyValueStore: phoneKVS,
            now: { clock.now })
        let phoneOnly = try phoneLibrary.createProject(named: "Phone Only", icon: "iphone")
        let remoteShared = SyncedProject(
            id: sharedID, name: "Cloud Shared Name", icon: "cloud", color: .callout,
            overrides: ProjectOverrides(fileExtensions: ["md"], imageLocation: .besideFile, intelligenceOff: false),
            dictionary: ["phoneword"],
            folders: [SyncedFolder(id: UUID(), name: "Shared", iCloudRelativePath: "Shared")],
            templateAssignments: [], updatedAt: Date(timeIntervalSince1970: 900))
        let encoded = try JSONEncoder().encode(SyncedProjectRecord.project(remoteShared))
        phoneKVS.set(encoded, forKey: "project.\(sharedID.uuidString)")
        phoneKVS.synchronize()

        let macKVS = InMemoryKeyValueStore(cloud: cloud)
        let macLibrary = ProjectLibrary(
            store: ProjectStore(fileURL: macProjectsFile), keyValueStore: macKVS, now: { clock.now })

        #expect(macLibrary.project(macOnly.id)?.name == "Mac Only")
        #expect(macLibrary.project(phoneOnly.id)?.name == "Phone Only")
        #expect(macLibrary.needsFolders(phoneOnly.id))
        #expect(macLibrary.project(macUnsorted.id)?.kind == .unsorted)
        #expect(macLibrary.project(sharedID)?.name == "Cloud Shared Name")
        #expect(Set(macLibrary.project(sharedID)?.dictionary ?? []) == ["macword", "phoneword"])
        #expect(phoneLibrary.project(macOnly.id)?.name == "Mac Only")
        #expect(phoneLibrary.project(macUnsorted.id) == nil)
        #expect(Set(phoneLibrary.project(sharedID)?.dictionary ?? []) == ["macword", "phoneword"])
    }

    @Test func iCloudRelativePathUpdatesOnReplaceBookmarkAndWorkspaceRenameAndMove() async throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)
        let cloudRoot = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs")
        let parentFolder = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing")
        let archiveFolder = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Archive")
        let notesFolder = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts")
        let env = makeSyncedLibraries(scratch: scratch, cloud: cloud, clock: clock, macCloudRoot: cloudRoot)

        let parentProject = try env.mac.createProject(named: "Parent")
        _ = try env.mac.bindFolder(parentFolder, to: parentProject.id)
        _ = try env.mac.bindFolder(archiveFolder, to: parentProject.id)

        let notesProject = try env.mac.createProject(named: "Notes")
        let notesRoot = try env.mac.bindFolder(notesFolder, to: notesProject.id)
        #expect(env.mac.iCloudRelativePath(for: notesRoot.id, in: notesProject.id) == "Writing/Drafts")

        let workspace = Workspace(projectID: parentProject.id, library: env.mac)
        workspace.activate()
        try await until { workspace.folders.count == 2 && workspace.folders.allSatisfy { $0.status == .available } }

        clock.advance(10)
        let renameResult = workspace.rename(notesFolder, to: "Chapters")
        let renamedURL = try #require(renameResult.movedURL ?? renameResult.legacyMovedURL)
        #expect(env.mac.iCloudRelativePath(for: notesRoot.id, in: notesProject.id) == "Writing/Chapters")
        #expect(env.phone.unconnectedFolders(for: notesProject.id).first?.iCloudRelativePath == "Writing/Chapters")

        clock.advance(10)
        _ = workspace.move(renamedURL, into: archiveFolder)
        #expect(env.mac.iCloudRelativePath(for: notesRoot.id, in: notesProject.id) == "Archive/Chapters")
        #expect(env.phone.unconnectedFolders(for: notesProject.id).first?.iCloudRelativePath == "Archive/Chapters")
        workspace.deactivate()

        let localFolder = try scratch.folder("mac/LocalOnly")
        clock.advance(10)
        try env.mac.replaceBookmark(of: notesRoot.id, in: notesProject.id, with: localFolder)
        #expect(env.mac.iCloudRelativePath(for: notesRoot.id, in: notesProject.id) == nil)
        #expect(env.phone.unconnectedFolders(for: notesProject.id).first?.iCloudRelativePath == nil)
    }

    @Test func unbindingFolderSyncsRemovalAndUnsortedStaysPerDevice() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)
        let macFolder = try scratch.folder("mac/Notes")
        let phoneFolder = try scratch.folder("phone/Notes")
        let phonePage = try scratch.file("phone/Notes/page.md", "# Page")
        let env = makeSyncedLibraries(scratch: scratch, cloud: cloud, clock: clock)

        let project = try env.mac.createProject(named: "Shared")
        let root = try env.mac.bindFolder(macFolder, to: project.id)
        try env.phone.connectSyncedFolder(root.id, url: phoneFolder, in: project.id)
        try env.phone.update(project.id) {
            $0.expandedFolders = [FileReference(rootID: root.id, relativePath: "sub")]
            $0.lastOpenedFile = FileReference(rootID: root.id, relativePath: "page.md")
        }

        _ = env.mac.place([try scratch.file("mac/unsorted.md", "# M")], unsortedName: "Unsorted")
        _ = env.phone.place([try scratch.file("phone/unsorted.md", "# P")], unsortedName: "Unsorted")
        let macUnsorted = try #require(env.mac.unsortedProject)
        let phoneUnsorted = try #require(env.phone.unsortedProject)
        try env.mac.deleteProject(macUnsorted.id)
        #expect(env.phone.unsortedProject?.id == phoneUnsorted.id)

        clock.advance(10)
        try env.mac.unbindFolder(root.id, from: project.id)
        let phoneProject = try #require(env.phone.project(project.id))
        #expect(phoneProject.roots.isEmpty)
        #expect(phoneProject.expandedFolders.isEmpty)
        #expect(phoneProject.lastOpenedFile == nil)
        #expect(FileManager.default.fileExists(atPath: phonePage.path(percentEncoded: false)))
    }
}
