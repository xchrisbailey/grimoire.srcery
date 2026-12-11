import Foundation
import GrimoireCore
import GrimoireShell
import SwiftUI
import Testing

@testable import Grimoire

@Suite("PhoneUndownloadedPages")
@MainActor
struct PhoneUndownloadedPagesTests {
    @Test func searchSkipsUndownloadedContentsAndDownloadingSupportsCancel() async throws {
        let scratch = try ScratchDirectory()
        let folder = try scratch.folder("Notes")
        let local = try scratch.file("Notes/local.md", "# Local\n\nStarlight.\n")
        let cloud = try scratch.file("Notes/cloud.md", "# Cloud\n\nStarlight.\n")

        let (controller, window) = try await makeWindow(scratch: scratch, folder: folder)
        let workspace = try #require(window.workspace)
        defer {
            window.document?.discard()
            window.workspace?.deactivate()
        }

        let checker: @Sendable (URL) -> Bool = { $0.standardizedFileURL == local.standardizedFileURL }
        workspace.isURLDownloaded = checker
        window.isURLDownloaded = checker
        workspace.refreshAll()
        try await waitUntil { workspace.folders.first?.tree?.node(at: cloud)?.isDownloaded == false }
        window.workspaceScanned()
        await window.index.waitUntilRead()

        window.search.scope = .pages
        window.search.isActive = true
        window.search.query = "cloud"
        #expect(window.search.pageResults.map(\.name) == ["cloud"])
        #expect(window.search.pageResults.first?.isDownloaded == false)

        window.search.scope = .contents
        window.search.query = "Starlight"
        try await waitUntil { !window.search.isSearching && !window.search.results.isEmpty }
        #expect(window.search.results.map(\.document.name) == ["local"])

        _ = FileTreeView(workspace: workspace, selectedFile: .constant(nil), actions: window.actions)
        if let cloudIndexed = window.search.pageResults.first {
            _ = PageSearchRow(document: cloudIndexed)
        }

        let presenter = CoordinatedHoldPresenter(url: cloud)
        presenter.holdReads = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        #expect(await window.select(cloud))
        #expect(window.downloadState == .downloading(url: cloud, name: "cloud.md"))
        #expect(window.document == nil)
        _ = EditorArea(window: window)
        _ = PhoneSplitView(controller: controller, discardPrompt: PhoneDiscardPrompt(), window: window)
        try await waitUntil { presenter.readHoldCount == 1 }

        window.cancelDownload()
        #expect(window.downloadState == nil)
        #expect(window.selectedFile == nil)
        #expect(window.document == nil)
        presenter.holdReads = false
        presenter.releaseNextRead()
    }

    @Test func failedDownloadShowsErrorAndRetryLoadsPage() async throws {
        let scratch = try ScratchDirectory()
        let folder = try scratch.folder("Notes")
        let cloud = try scratch.file("Notes/cloud.md", "# Cloud\n")

        let (_, window) = try await makeWindow(scratch: scratch, folder: folder)
        let workspace = try #require(window.workspace)
        defer {
            window.document?.discard()
            window.workspace?.deactivate()
        }

        let lock = NSLock()
        nonisolated(unsafe) var downloaded = false
        let checker: @Sendable (URL) -> Bool = { _ in lock.withLock { downloaded } }
        workspace.isURLDownloaded = checker
        window.isURLDownloaded = checker
        workspace.refreshAll()
        try await waitUntil { workspace.folders.first?.tree?.node(at: cloud)?.isDownloaded == false }

        try FileManager.default.removeItem(at: cloud)
        #expect(await window.select(cloud))
        await window.waitForOpen()
        if case .failed(let failedURL, let name, _) = window.downloadState {
            #expect(failedURL.standardizedFileURL == cloud.standardizedFileURL)
            #expect(name == "cloud.md")
            _ = PageDownloadView(
                state: .failed(url: failedURL, name: name, message: "Offline"), onCancel: {}, onRetry: {})
        } else {
            Issue.record("Expected failed download state")
        }

        try Data("# Cloud Restored\n".utf8).write(to: cloud)
        lock.withLock { downloaded = true }
        window.retryDownload()
        await window.waitForOpen()

        #expect(window.downloadState == nil)
        #expect(window.document?.text == "# Cloud Restored\n")
        #expect(workspace.folders.first?.tree?.node(at: cloud)?.isDownloaded == true)
    }

    @Test func evictionOnIPhoneIsNeverTreatedAsDeletion() async throws {
        let scratch = try ScratchDirectory()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/page.md", "initial")

        let (_, window) = try await makeWindow(scratch: scratch, folder: folder)
        let workspace = try #require(window.workspace)
        defer {
            window.document?.discard()
            window.workspace?.deactivate()
        }

        let lock = NSLock()
        nonisolated(unsafe) var isDownloaded = true
        let checker: @Sendable (URL) -> Bool = { _ in lock.withLock { isDownloaded } }
        workspace.isURLDownloaded = checker
        workspace.evictionRescanGracePeriod = .milliseconds(120)
        window.isURLDownloaded = checker

        #expect(await window.select(page))
        await window.waitForOpen()
        let document = try #require(window.document)
        document.evictionGracePeriod = .milliseconds(120)
        document.text = "kept in memory"

        // Simulate Remove Download transient disappearance and reappearance as undownloaded.
        try FileManager.default.removeItem(at: page)
        workspace.refresh(try #require(workspace.folders.first?.id))
        try await Task.sleep(for: .milliseconds(30))
        lock.withLock { isDownloaded = false }
        try Data().write(to: page)

        try await Task.sleep(for: .milliseconds(140))
        #expect(!document.isDeletedElsewhere)
        #expect(document.text == "kept in memory")
        #expect(workspace.folders.first?.tree?.node(at: page)?.isDownloaded == false)
    }

    private func makeWindow(
        scratch: ScratchDirectory, folder: URL
    ) async throws -> (PhoneLibraryController, WindowState) {
        let defaults = UndownloadedTestDefaults()
        let controller = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")),
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await waitUntil { window.workspace?.folders.first?.status == .available }
        return (controller, window)
    }
}

private final class ScratchDirectory {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-cloud-\(UUID().uuidString)", directoryHint: .isDirectory)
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

private final class UndownloadedTestDefaults: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "grimoire-ios-cloud-\(UUID())")!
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

private final class CoordinatedHoldPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue = OperationQueue()
    private let lock = NSLock()
    private var _holdReads = false
    private var pendingReads: [() -> Void] = []

    var holdReads: Bool {
        get { lock.withLock { _holdReads } }
        set { lock.withLock { _holdReads = newValue } }
    }

    var readHoldCount: Int { lock.withLock { pendingReads.count } }

    init(url: URL) {
        self.presentedItemURL = url
        self.presentedItemOperationQueue.maxConcurrentOperationCount = 4
    }

    func relinquishPresentedItem(toReader reader: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        let held = lock.withLock {
            if _holdReads {
                pendingReads.append { reader(nil) }
                return true
            }
            return false
        }
        if !held { reader(nil) }
    }

    func releaseNextRead() {
        let next: (() -> Void)? = lock.withLock {
            guard !pendingReads.isEmpty else { return nil }
            return pendingReads.removeFirst()
        }
        next?()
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
