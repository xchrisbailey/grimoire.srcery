import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@testable import Grimoire

@Suite("PhonePageCreationAndTrash")
@MainActor
struct PhonePageCreationAndTrashTests {
    @Test func createsNewPageInSelectedFolderOrProjectRootAndRespectsWording() async throws {
        let scratch = try PageTestScratch()
        let folder = try scratch.folder("Notes")
        let sub = try scratch.folder("Notes/Chapters")
        let existing = try scratch.file("Notes/Chapters/one.md", "# One")

        let prefs = Preferences(defaults: PageTestDefaults())
        let fixture = try await makeWindow(scratch: scratch, folder: folder, preferences: prefs)
        let window = fixture.window
        defer { window.cleanup() }

        window.newFile()
        await window.waitForOpen()
        let rootPage = try #require(window.selectedFile)
        #expect(rootPage.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL)
        #expect(window.actions.renaming?.standardizedFileURL == rootPage.standardizedFileURL)
        window.actions.renaming = nil

        #expect(await window.select(existing))
        await window.waitForOpen()
        window.newFile()
        await window.waitForOpen()
        let subPage = try #require(window.selectedFile)
        #expect(subPage.deletingLastPathComponent().standardizedFileURL == sub.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: subPage.path(percentEncoded: false)))

        #expect(Phrase.newPage.text(in: prefs.wording) == "New Page")
        #expect(Phrase.moveToTrashItem.text(in: prefs.wording) == "Move to Trash…")
        prefs.usesMagicWording = true
        #expect(Phrase.newPage.text(in: prefs.wording) == "Conjure a page")
        #expect(Phrase.moveToTrashItem.text(in: prefs.wording) == "Banish…")

        _ = SidebarView(window: window)
        _ = PhoneSplitView(controller: fixture.controller, discardPrompt: fixture.discardPrompt, window: window)
    }

    @Test func newPageInFolderWithTemplateAssignmentExpandsPlaceholders() async throws {
        let scratch = try PageTestScratch()
        let folder = try scratch.folder("Notes")
        let journal = try scratch.folder("Notes/Journal")
        let daily = try scratch.file("Notes/Templates/daily.md", "# {title}\nFile: {filename}\n")
        let seed = try scratch.file("Notes/Journal/seed.md", "Seed")

        let window = try await makeWindow(scratch: scratch, folder: folder).window
        defer { window.cleanup() }

        let workspace = try #require(window.workspace)
        try workspace.assignTemplate(daily, to: journal)
        #expect(await window.select(seed))
        await window.waitForOpen()

        window.newFile()
        let plan = try #require(window.actions.creationPlan)
        #expect(plan.requiresNaming)
        #expect(plan.destination.standardizedFileURL == journal.standardizedFileURL)
        _ = DocumentCreationSheet(actions: window.actions, workspace: workspace)

        window.actions.creationStem = "Monday Log"
        window.actions.creationNameEdited = true
        window.actions.confirmCreation(workspace: workspace)
        #expect(window.actions.creationPlan == nil)
        window.actions.creationDismissed()
        await window.waitForOpen()

        #expect(window.selectedFile?.lastPathComponent == "Monday Log.md")
        #expect(window.document?.text == "# Monday Log\nFile: Monday Log.md\n")
    }

    @Test func templateSourceFailureRecoversViaReplacementOrCreateEmptyOnce() async throws {
        let scratch = try PageTestScratch()
        let folder = try scratch.folder("Notes")
        let journal = try scratch.folder("Notes/Journal")
        let daily = try scratch.file("Notes/Templates/daily.md", "# {title}\n")
        let fallback = try scratch.file("Notes/Templates/fallback.md", "## {title}\nRecovered\n")
        let seed = try scratch.file("Notes/Journal/seed.md", "Seed")

        let window = try await makeWindow(scratch: scratch, folder: folder).window
        defer { window.cleanup() }

        let workspace = try #require(window.workspace)
        try workspace.assignTemplate(daily, to: journal)
        #expect(await window.select(seed))
        await window.waitForOpen()

        try FileManager.default.removeItem(at: daily)
        window.newFile()
        window.actions.creationStem = "Tuesday Log"
        window.actions.creationNameEdited = true
        window.actions.confirmCreation(workspace: workspace)
        #expect(window.actions.creationSourceFailed)
        #expect(window.actions.creationNotice != nil)

        window.actions.replaceCreationSource(fallback, workspace: workspace)
        #expect(!window.actions.creationSourceFailed)
        window.actions.confirmCreation(workspace: workspace)
        window.actions.creationDismissed()
        await window.waitForOpen()
        #expect(window.document?.text == "## Tuesday Log\nRecovered\n")

        try FileManager.default.removeItem(at: fallback)
        window.newFile()
        window.actions.creationStem = "Empty Once"
        window.actions.creationNameEdited = true
        window.actions.confirmCreation(workspace: workspace)
        #expect(window.actions.creationSourceFailed)
        window.actions.confirmCreation(workspace: workspace, recovery: .createEmptyOnce)
        window.actions.creationDismissed()
        await window.waitForOpen()
        #expect(window.selectedFile?.lastPathComponent == "Empty Once.md")
        #expect(window.document?.text == "")
    }

    @Test func wiresDiscardPromptForConflict() async throws {
        let scratch = try PageTestScratch()
        let folder = try scratch.folder("Notes")
        let one = try scratch.file("Notes/one.md", "initial")
        let two = try scratch.file("Notes/two.md", "second")
        let versionsURL = scratch.url.appending(path: "versions", directoryHint: .isDirectory)

        let fixture = try await makeWindow(scratch: scratch, folder: folder, versionsURL: versionsURL)
        let window = fixture.window
        let discardPrompt = fixture.discardPrompt
        defer { window.cleanup() }

        #expect(await window.select(one))
        await window.waitForOpen()
        window.document?.text = "local edits"
        try Data("disk edits".utf8).write(to: one)
        await window.document?.checkDisk()

        let keepTask = Task { await window.select(two) }
        try await waitUntil { discardPrompt.current != nil }
        if case .refusal(.conflict, name: "one.md") = discardPrompt.current?.kind {
        } else {
            Issue.record("Expected conflict discard prompt for one.md")
        }
        discardPrompt.resolve(false)
        #expect(await !keepTask.value)
        #expect(window.refusedSelections == 1)

        let discardTask = Task { await window.select(two) }
        try await waitUntil { discardPrompt.current != nil }
        discardPrompt.resolve(true)
        #expect(await discardTask.value)
        await window.waitForOpen()
        #expect(window.document?.url.standardizedFileURL == two.standardizedFileURL)
        #expect(VersionStore(folder: versionsURL).versions(of: one).count == 1)
    }

    @Test func wiresDiscardLossPromptWhenVersionCannotBeKept() async throws {
        let scratch = try PageTestScratch()
        let folder = try scratch.folder("Notes")
        let one = try scratch.file("Notes/one.md", "initial")
        let two = try scratch.file("Notes/two.md", "second")
        let blocker = try scratch.file("not-a-directory", "blocker")

        let fixture = try await makeWindow(scratch: scratch, folder: folder, versionsURL: blocker)
        let window = fixture.window
        let discardPrompt = fixture.discardPrompt
        defer { window.cleanup() }

        #expect(await window.select(one))
        await window.waitForOpen()
        window.document?.text = "unsaved loss"
        try Data("newer disk".utf8).write(to: one)
        await window.document?.checkDisk()

        let refuseLoss = Task { await window.select(two) }
        try await waitUntil { discardPrompt.current != nil }
        discardPrompt.resolve(true)
        try await waitUntil {
            if case .loss(name: "one.md") = discardPrompt.current?.kind { return true }
            return false
        }
        discardPrompt.resolve(false)
        #expect(await !refuseLoss.value)
        #expect(window.document?.text == "unsaved loss")

        let confirmLoss = Task { await window.select(two) }
        try await waitUntil { discardPrompt.current != nil }
        discardPrompt.resolve(true)
        try await waitUntil {
            if case .loss(name: "one.md") = discardPrompt.current?.kind { return true }
            return false
        }
        discardPrompt.resolve(true)
        #expect(await confirmLoss.value)
        await window.waitForOpen()
        #expect(window.document?.url.standardizedFileURL == two.standardizedFileURL)
    }

    @Test func trashesPageAndFolderAndRunsRepairRetry() async throws {
        let scratch = try PageTestScratch()
        let folder = try scratch.folder("Notes")
        let sub = try scratch.folder("Notes/Sub")
        let template = try scratch.file("Notes/template.md", "# {title}\n")
        let doomed = try scratch.file("Notes/doomed.md", "Initial")
        let subPage = try scratch.file("Notes/Sub/inside.md", "Inside")

        let window = try await makeWindow(scratch: scratch, folder: folder).window
        defer { window.cleanup() }

        let workspace = try #require(window.workspace)
        try workspace.assignTemplate(template, to: sub)

        #expect(await window.select(doomed))
        await window.waitForOpen()
        window.document?.text = "Edited before trash"

        window.actions.banish(doomed, workspace: workspace)
        #expect(window.actions.destructivePlan?.action == .trash)
        await window.actions.confirmDestructiveOperation(workspace: workspace)
        #expect(window.actions.destructiveNotice != nil)
        #expect(window.document?.isDirty == false)

        await window.actions.confirmDestructiveOperation(workspace: workspace)
        #expect(window.actions.destructivePlan == nil)
        assertTrashedOrUnsupported(url: doomed, actions: window.actions) {
            #expect(window.document == nil)
            #expect(window.selectedFile == nil)
        }

        window.actions.banish(sub, workspace: workspace)
        #expect(window.actions.destructivePlan?.removedChoices.count == 1)
        await window.actions.confirmDestructiveOperation(workspace: workspace)
        #expect(window.actions.destructivePlan == nil)
        assertTrashedOrUnsupported(url: subPage, actions: window.actions) {
            #expect(window.project?.templateAssignments.isEmpty == true)
        }

        await window.actions.retryReconciliation?()
        #expect(window.actions.error == nil)
        #expect(!workspace.hasPendingLifecycleOperations)
    }

    private func assertTrashedOrUnsupported(
        url: URL, actions: FileActions, onTrashed: () -> Void
    ) {
        if let recoveryError = actions.error as? TrashRecoveryError,
            (recoveryError.cause as NSError).domain == NSCocoaErrorDomain,
            (recoveryError.cause as NSError).code == NSFeatureUnsupportedError
        {
            #expect(!recoveryError.actualTrashSucceeded)
            #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
            actions.error = nil
        } else {
            #expect(actions.error == nil)
            #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
            onTrashed()
        }
    }

    private struct PageWindow {
        let controller: PhoneLibraryController
        let window: WindowState
        let discardPrompt: PhoneDiscardPrompt
    }

    private func makeWindow(
        scratch: PageTestScratch,
        folder: URL,
        preferences: Preferences = Preferences(defaults: PageTestDefaults()),
        versionsURL: URL? = nil
    ) async throws -> PageWindow {
        let versions = VersionStore(
            folder: versionsURL ?? scratch.url.appending(path: "versions", directoryHint: .isDirectory))
        let controller = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects-\(UUID()).json")),
            preferences: preferences,
            fileModesDefaults: PageTestDefaults(),
            versions: versions)
        let discardPrompt = PhoneDiscardPrompt()
        let window = controller.makeWindow(discardPrompt: discardPrompt)
        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await waitUntil { window.workspace?.folders.first?.status == .available }
        return PageWindow(controller: controller, window: window, discardPrompt: discardPrompt)
    }
}

private final class PageTestScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-page-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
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

private final class PageTestDefaults: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "grimoire-ios-page-tests-\(UUID())")!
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
private func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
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
