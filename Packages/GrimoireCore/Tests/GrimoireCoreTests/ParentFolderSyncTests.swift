import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite struct ParentFolderSyncTests {
    @Test func descendantRelativePathChecksComponentBoundaries() {
        #expect(ICloudDrivePath.descendantRelativePath(from: "", to: "Writing/Drafts") == "Writing/Drafts")
        #expect(ICloudDrivePath.descendantRelativePath(from: "Writing", to: "Writing/Drafts") == "Drafts")
        #expect(ICloudDrivePath.descendantRelativePath(from: "Writing/Drafts", to: "Writing/Drafts") == "")
        #expect(ICloudDrivePath.descendantRelativePath(from: "Writ", to: "Writing/Drafts") == nil)
        #expect(ICloudDrivePath.descendantRelativePath(from: "Archive", to: "Writing/Drafts") == nil)
        #expect(ICloudDrivePath.descendantRelativePath(from: "Writing/Drafts", to: "Writing") == nil)
    }

    @Test func grantingParentFolderAutoConnectsExistingAndFutureICloudFolders() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)

        let macCloud = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs")
        let phoneCloud = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs")
        let macDrafts = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts")
        let macNotes = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Notes")
        let macLocal = try scratch.folder("mac/LocalOnly")

        let phoneWriting = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing")
        let phoneDrafts = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts")
        let phoneNotes = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/Notes")

        let env = makeSyncedLibraries(
            scratch: scratch, cloud: cloud, clock: clock, macCloudRoot: macCloud, phoneCloudRoot: phoneCloud)

        clock.advance(10)
        let novel = try env.mac.createProject(named: "Novel")
        _ = try env.mac.bindFolder(macDrafts, to: novel.id)
        _ = try env.mac.bindFolder(macLocal, to: novel.id)
        let notes = try env.mac.createProject(named: "Notes")
        _ = try env.mac.bindFolder(macNotes, to: notes.id)

        // Granting Writing connects both Writing/Drafts and Writing/Notes, leaving LocalOnly unconnected.
        #expect(try env.phone.grantParentFolderAccess(phoneWriting) == 2)
        #expect(env.phone.project(novel.id)?.roots.map(\.lastKnownPath) == [phoneDrafts.path(percentEncoded: false)])
        #expect(env.phone.unconnectedFolders(for: novel.id).map(\.name) == ["LocalOnly"])
        #expect(!env.phone.needsFolders(notes.id))
        #expect(env.phone.project(notes.id)?.roots.map(\.lastKnownPath) == [phoneNotes.path(percentEncoded: false)])

        // Parent bookmark stays local and never leaks into KVS.
        let parentStore = ParentFolderStore.alongside(ProjectStore(fileURL: env.phoneProjectsFile))
        #expect(try parentStore.load().parents.map(\.iCloudRelativePath) == ["Writing"])
        #expect(env.phoneKVS.dictionaryRepresentation().keys.allSatisfy { $0.hasPrefix("project.") })

        // Future project synced from Mac connects automatically via the saved parent bookmark.
        clock.advance(10)
        let macJournal = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Journal")
        let phoneJournal = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/Journal")
        let journal = try env.mac.createProject(named: "Journal")
        _ = try env.mac.bindFolder(macJournal, to: journal.id)
        #expect(!env.phone.needsFolders(journal.id))
        #expect(env.phone.project(journal.id)?.roots.map(\.lastKnownPath) == [phoneJournal.path(percentEncoded: false)])
    }

    @Test func savedParentBookmarkAutoConnectsOfflineSyncAfterRelaunch() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)

        let macCloud = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs")
        let phoneCloud = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs")
        let phoneWriting = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing")
        let macEssays = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Essays")
        let phoneEssays = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/Essays")

        let env = makeSyncedLibraries(
            scratch: scratch, cloud: cloud, clock: clock, macCloudRoot: macCloud, phoneCloudRoot: phoneCloud)
        try env.phone.grantParentFolderAccess(phoneWriting, iCloudRelativePath: "Writing")

        env.phoneKVS.setOnline(false)
        clock.advance(10)
        let essays = try env.mac.createProject(named: "Essays")
        _ = try env.mac.bindFolder(macEssays, to: essays.id)

        env.phoneKVS.setOnline(true)
        let relaunchedPhone = ProjectLibrary(
            store: ProjectStore(fileURL: env.phoneProjectsFile),
            keyValueStore: env.phoneKVS,
            iCloudDriveRoot: phoneCloud)
        #expect(!relaunchedPhone.needsFolders(essays.id))
        #expect(
            relaunchedPhone.project(essays.id)?.roots.map(\.lastKnownPath) == [phoneEssays.path(percentEncoded: false)])
    }

    @Test func connectingSyncedFolderWithParentURLConnectsDescendantAndSavesParent() throws {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)

        let macCloud = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs")
        let macA = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Alpha")
        let macB = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Beta")

        // Simulate iOS FileProvider path that does not contain Mobile Documents/com~apple~CloudDocs.
        let phoneProviderRoot = try scratch.folder("phone/FileProvider/iCloudDrive")
        let phoneAlpha = try scratch.folder("phone/FileProvider/iCloudDrive/Writing/Alpha")
        let phoneBeta = try scratch.folder("phone/FileProvider/iCloudDrive/Writing/Beta")

        let env = makeSyncedLibraries(scratch: scratch, cloud: cloud, clock: clock, macCloudRoot: macCloud)
        let project = try env.mac.createProject(named: "Book")
        let rootA = try env.mac.bindFolder(macA, to: project.id)
        let rootB = try env.mac.bindFolder(macB, to: project.id)

        // User taps Connect on Alpha and selects the iCloud Drive root folder.
        let connectedA = try env.phone.connectSyncedFolder(rootA.id, url: phoneProviderRoot, in: project.id)
        #expect(connectedA.id == rootA.id)
        #expect(connectedA.lastKnownPath == phoneAlpha.path(percentEncoded: false))
        // Beta auto-connected from the same parent pick.
        #expect(!env.phone.needsFolders(project.id))
        #expect(env.phone.project(project.id)?.root(rootB.id)?.lastKnownPath == phoneBeta.path(percentEncoded: false))
    }

    @Test func workspaceResolvesDescendantThroughParentBookmarkAcrossRelaunchAndMarksUnreadableAsNeedsAccess()
        async throws
    {
        let scratch = try Scratch()
        let cloud = InMemoryKeyValueCloud()
        let clock = SyncTestClock(1_000)
        let macCloud = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs")
        let phoneCloud = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs")
        let macDrafts = try scratch.folder("mac/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts")
        let phoneWriting = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing")
        let phoneDrafts = try scratch.folder("phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts")
        let page = try scratch.file(
            "phone/Library/Mobile Documents/com~apple~CloudDocs/Writing/Drafts/scene.md", "# Hi")

        let env = makeSyncedLibraries(
            scratch: scratch, cloud: cloud, clock: clock, macCloudRoot: macCloud, phoneCloudRoot: phoneCloud)
        let project = try env.mac.createProject(named: "Story")
        let macRoot = try env.mac.bindFolder(macDrafts, to: project.id)

        _ = try env.phone.grantParentFolderAccess(phoneWriting)

        // Simulate child bookmark failing to resolve directly (e.g. parent-scoped access only after relaunch).
        try env.phone.update(project.id) { item in
            item.roots[0].bookmark = Data()
        }

        let relaunchedPhone = ProjectLibrary(
            store: ProjectStore(fileURL: env.phoneProjectsFile),
            keyValueStore: env.phoneKVS,
            iCloudDriveRoot: phoneCloud)
        let workspace = Workspace(projectID: project.id, library: relaunchedPhone)
        workspace.activate()
        try await until { workspace.folders.first?.status == .available }
        #expect(workspace.folders.first?.url?.standardizedFileURL == phoneDrafts.standardizedFileURL)
        #expect(workspace.folders.first?.tree?.documents.map(\.url.standardizedFileURL) == [page.standardizedFileURL])

        // If the folder becomes inaccessible on disk, refresh marks it .needsAccess instead of empty.
        try FileManager.default.removeItem(at: phoneDrafts)
        workspace.refresh(macRoot.id)
        try await until { workspace.folders.first?.status == .needsAccess }
        workspace.deactivate()
    }
}
