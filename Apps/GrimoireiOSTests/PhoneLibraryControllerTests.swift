import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@testable import Grimoire

@Suite("PhoneLibraryController")
@MainActor
struct PhoneLibraryControllerTests {
    @Test func restoreCreatesDefaultProjectWhenLibraryIsEmpty() async throws {
        let scratch = try TestScratch()
        let library = ProjectLibrary(store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")))
        let defaults = TestUserDefaults()
        let controller = PhoneLibraryController(
            library: library,
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        defer { window.cleanup() }

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")

        #expect(library.projects.count == 1)
        #expect(window.projectID == library.projects.first?.id)
        #expect(window.workspace != nil)
    }

    @Test func restoreReopensPickedFolderAndSelectedPageAcrossRelaunch() async throws {
        let scratch = try TestScratch()
        let storeURL = scratch.url.appending(path: "projects.json")
        let versionsURL = scratch.url.appending(path: "versions", directoryHint: .isDirectory)
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/chapter-one.md", "# Chapter One\n\nHello iPhone")

        let firstDefaults = TestUserDefaults()
        let firstLibrary = ProjectLibrary(store: ProjectStore(fileURL: storeURL))
        let firstController = PhoneLibraryController(
            library: firstLibrary,
            preferences: Preferences(defaults: firstDefaults),
            fileModesDefaults: firstDefaults,
            versions: VersionStore(folder: versionsURL))
        let firstWindow = firstController.makeWindow()

        await firstController.restore(firstWindow, projectID: "", file: "", fallbackProject: "")
        firstWindow.bindFolders([folder])
        await firstWindow.projectRootsChanged()
        try await until { firstWindow.workspace?.folders.first?.status == .available }
        #expect(await firstWindow.select(page))
        await firstWindow.waitForOpen()
        #expect(firstWindow.document?.text == "# Chapter One\n\nHello iPhone")

        let storedProject = try #require(firstWindow.projectID?.uuidString)
        let storedFile = firstWindow.restorationFile
        #expect(!storedFile.isEmpty)
        firstWindow.cleanup()

        // Relaunch with a fresh library, controller, and window state reading the persisted store.
        let relaunchDefaults = TestUserDefaults()
        let relaunchLibrary = ProjectLibrary(store: ProjectStore(fileURL: storeURL))
        let relaunchController = PhoneLibraryController(
            library: relaunchLibrary,
            preferences: Preferences(defaults: relaunchDefaults),
            fileModesDefaults: relaunchDefaults,
            versions: VersionStore(folder: versionsURL))
        let relaunchWindow = relaunchController.makeWindow()
        defer { relaunchWindow.cleanup() }

        await relaunchController.restore(
            relaunchWindow, projectID: storedProject, file: storedFile, fallbackProject: "")
        await relaunchWindow.waitForOpen()
        try await until { relaunchWindow.workspace?.folders.first?.status == .available }

        #expect(relaunchWindow.projectID?.uuidString == storedProject)
        #expect(relaunchWindow.workspace?.folders.count == 1)
        #expect(relaunchWindow.document?.url.standardizedFileURL == page.standardizedFileURL)
        #expect(relaunchWindow.document?.text == "# Chapter One\n\nHello iPhone")
    }

    @Test func editingAutosavesAndSurvivesRelaunch() async throws {
        let scratch = try TestScratch()
        let storeURL = scratch.url.appending(path: "projects.json")
        let versionsURL = scratch.url.appending(path: "versions", directoryHint: .isDirectory)
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/draft.md", "Initial")

        let firstDefaults = TestUserDefaults()
        let firstPrefs = Preferences(defaults: firstDefaults)
        firstPrefs.autosaveDelay = 0.05
        let firstLibrary = ProjectLibrary(store: ProjectStore(fileURL: storeURL))
        let firstController = PhoneLibraryController(
            library: firstLibrary,
            preferences: firstPrefs,
            fileModesDefaults: firstDefaults,
            versions: VersionStore(folder: versionsURL))
        let firstWindow = firstController.makeWindow()

        await firstController.restore(firstWindow, projectID: "", file: "", fallbackProject: "")
        firstWindow.bindFolders([folder])
        await firstWindow.projectRootsChanged()
        try await until { firstWindow.workspace?.folders.first?.status == .available }
        #expect(await firstWindow.select(page))
        await firstWindow.waitForOpen()

        let doc = try #require(firstWindow.document)
        doc.text = "Initial\n\nEdited on iPhone"
        #expect(doc.isDirty)
        try await until { !doc.isDirty && !doc.isWriting }
        let storedProject = try #require(firstWindow.projectID?.uuidString)
        let storedFile = firstWindow.restorationFile
        firstWindow.cleanup()

        let relaunchDefaults = TestUserDefaults()
        let relaunchLibrary = ProjectLibrary(store: ProjectStore(fileURL: storeURL))
        let relaunchController = PhoneLibraryController(
            library: relaunchLibrary,
            preferences: Preferences(defaults: relaunchDefaults),
            fileModesDefaults: relaunchDefaults,
            versions: VersionStore(folder: versionsURL))
        let relaunchWindow = relaunchController.makeWindow()
        defer { relaunchWindow.cleanup() }

        await relaunchController.restore(
            relaunchWindow, projectID: storedProject, file: storedFile, fallbackProject: "")
        await relaunchWindow.waitForOpen()
        #expect(relaunchWindow.document?.text == "Initial\n\nEdited on iPhone")
    }

    @Test func restoreHonorsRestoresLastSessionFalse() async throws {
        let scratch = try TestScratch()
        let storeURL = scratch.url.appending(path: "projects.json")
        let versionsURL = scratch.url.appending(path: "versions", directoryHint: .isDirectory)
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/draft.md", "Draft")

        let library = ProjectLibrary(store: ProjectStore(fileURL: storeURL))
        let project = try library.createProject(named: "Writing")
        let root = try library.bindFolder(folder, to: project.id)
        let defaults = TestUserDefaults()
        let prefs = Preferences(defaults: defaults)
        prefs.restoresLastSession = false
        let controller = PhoneLibraryController(
            library: library,
            preferences: prefs,
            fileModesDefaults: defaults,
            versions: VersionStore(folder: versionsURL))
        let window = controller.makeWindow()
        defer { window.cleanup() }

        let storedFile = "\(root.id.uuidString)/\(page.lastPathComponent)"
        await controller.restore(window, projectID: project.id.uuidString, file: storedFile, fallbackProject: "")
        await window.waitForOpen()

        #expect(window.projectID == project.id)
        #expect(window.selectedFile == nil)
        #expect(window.document == nil)
    }

    @Test func makeWindowWiresExternalURLHandler() throws {
        let scratch = try TestScratch()
        let library = ProjectLibrary(store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")))
        let defaults = TestUserDefaults()
        var opened: [URL] = []
        let controller = PhoneLibraryController(
            library: library,
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)),
            openExternalURL: { opened.append($0) })
        let window = controller.makeWindow()
        defer { window.cleanup() }

        let target = URL(string: "https://example.com")!
        window.openExternalURL?(target)
        #expect(opened == [target])
    }
}

private final class TestScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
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

private final class TestUserDefaults: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "grimoire-ios-tests-\(UUID())")!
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
private func until(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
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
