import Foundation
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI
import Testing
import UIKit

@testable import Grimoire

@Suite("PhoneExternalChangesEditor")
@MainActor
struct PhoneExternalChangesEditorTests {
    @Test func replaceTextKeepsClampedSelectionAndUpdatesRevealedBlock() {
        let controller = EditorController()
        let textView = controller.textView
        let initial = "# First\n\nMiddle paragraph\n\n# Third"
        controller.load(initial, flavor: .markdown)

        let thirdOffset = (initial as NSString).range(of: "Third").location
        textView.selectedRange = NSRange(location: thirdOffset, length: 2)
        controller.textViewDidChangeSelection(textView)
        #expect(controller.core.revealed == 2)

        let updated = "# First\n\nUpdated paragraph\n\n# Third"
        controller.replaceText(updated, flavor: .markdown)
        #expect(textView.selectedRange == NSRange(location: thirdOffset, length: 0))
        #expect(controller.core.revealed == 2)

        controller.replaceText("# Short", flavor: .markdown)
        #expect(textView.selectedRange == NSRange(location: 7, length: 0))
        #expect(controller.core.revealed == 0)
        #expect(textView.textLayoutManager != nil)
    }

    @Test func liveEditorReloadsOnResumeAndLoadTheirsWithoutSpuriousAutosave() async throws {
        let scratch = try BackgroundTestScratch()
        let folder = try scratch.folder("Notes")
        let initial = "# Title\n\nBody paragraph\n\n## Tail"
        let page = try scratch.file("Notes/alpha.md", initial)
        let (controller, window) = try await makeHostedWindow(
            scratch: scratch, folder: folder, autosaveDelay: 0.05)
        let host = EditorHostWindow(rootView: EditorArea(window: window))
        defer {
            host.teardown()
            window.document?.discard()
            window.workspace?.deactivate()
        }

        #expect(await window.select(page))
        await window.waitForOpen()
        let document = try #require(window.document)
        try await waitUntil { host.textView?.text == initial }
        let textView = try #require(host.textView)
        textView.selectedRange = NSRange(location: (initial as NSString).range(of: "Tail").location, length: 0)

        controller.handleScenePhase(.background, for: window)
        await controller.waitForSceneLifecycle(for: window)
        let external = "# Title\n\nRemote update\n\n## Updated Tail"
        try await coordinatedWrite(external, to: page)
        controller.handleScenePhase(.active, for: window)
        await controller.waitForSceneLifecycle(for: window)

        try await waitUntil { textView.text == external }
        #expect(!document.isDirty)
        #expect(window.headings.map(\.title) == ["Title", "Updated Tail"])
        #expect(textView.textLayoutManager != nil)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!document.isDirty)

        document.autosaveDelay = .seconds(60)
        document.text = "Local unsaved edit"
        try await waitUntil { textView.text == "Local unsaved edit" }
        try Data("# Disk\n\nDisk wins".utf8).write(to: page)
        await document.checkDisk()
        #expect(document.conflict == "# Disk\n\nDisk wins")

        document.autosaveDelay = .milliseconds(50)
        document.loadTheirs()
        try await waitUntil { textView.text == "# Disk\n\nDisk wins" }
        #expect(!document.hasConflict && !document.isDirty)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!document.isDirty)
        #expect(try String(contentsOf: page, encoding: .utf8) == "# Disk\n\nDisk wins")
    }

    @Test func conflictVersionsUpdateLiveEditorAndMarkResolvedAfterWrite() async throws {
        let scratch = try BackgroundTestScratch()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/shared.md", "disk baseline")
        let conflictStore = TestConflictVersionStore()
        let (controller, window) = try await makeHostedWindow(
            scratch: scratch, folder: folder, conflictVersionStore: conflictStore)
        let host = EditorHostWindow(rootView: EditorArea(window: window))
        defer {
            host.teardown()
            window.document?.discard()
            window.workspace?.deactivate()
        }

        #expect(await window.select(page))
        await window.waitForOpen()
        let document = try #require(window.document)
        try await waitUntil { host.textView?.text == "disk baseline" }
        let textView = try #require(host.textView)

        controller.handleScenePhase(.background, for: window)
        await controller.waitForSceneLifecycle(for: window)
        let phoneVersion = FileConflictVersion(id: "v-phone", text: "from iphone", savingComputerName: "iPhone")
        let ipadVersion = FileConflictVersion(id: "v-ipad", text: "from ipad", savingComputerName: "iPad")
        await conflictStore.setVersions([phoneVersion, ipadVersion], for: page)
        try await coordinatedWrite("disk newer", to: page)
        document.text = "local edit"
        controller.handleScenePhase(.active, for: window)
        await controller.waitForSceneLifecycle(for: window)

        #expect(document.conflictVersions == [phoneVersion, ipadVersion])
        #expect(document.conflict == "disk newer")
        _ = DocumentConflictBanner(document: document)

        #expect(await document.loadConflictVersion(ipadVersion))
        try await waitUntil { textView.text == "from ipad" }
        #expect(!document.hasConflict && !document.isDirty)
        #expect(try String(contentsOf: page, encoding: .utf8) == "from ipad")
        #expect(await conflictStore.resolvedCalls(for: page) == [Set(["v-phone", "v-ipad"])])
    }

    @Test func keepMineAndLoadCurrentDiskUpdateLiveEditorAndClearConflictVersions() async throws {
        let scratch = try BackgroundTestScratch()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/shared.md", "disk baseline")
        let conflictStore = TestConflictVersionStore()
        let (_, window) = try await makeHostedWindow(
            scratch: scratch, folder: folder, autosaveDelay: 60, conflictVersionStore: conflictStore)
        let host = EditorHostWindow(rootView: EditorArea(window: window))
        defer {
            host.teardown()
            window.document?.discard()
            window.workspace?.deactivate()
        }

        #expect(await window.select(page))
        await window.waitForOpen()
        let document = try #require(window.document)
        try await waitUntil { host.textView?.text == "disk baseline" }
        let textView = try #require(host.textView)

        let macVersion = FileConflictVersion(id: "v-mac", text: "from mac", savingComputerName: "Mac")
        await conflictStore.setVersions([macVersion], for: page)
        document.text = "kept mine"
        await document.checkDisk()
        #expect(document.conflictVersions == [macVersion])
        #expect(await document.keepMine())
        #expect(!document.hasConflict)
        #expect(try String(contentsOf: page, encoding: .utf8) == "kept mine")

        let secondVersion = FileConflictVersion(id: "v-mac-2", text: "mac 2", savingComputerName: "Mac")
        await conflictStore.setVersions([secondVersion], for: page)
        document.text = "unsaved local"
        try Data("disk latest".utf8).write(to: page)
        await document.checkDisk()
        #expect(document.conflict == "disk latest" && document.conflictVersions == [secondVersion])
        #expect(await document.loadCurrentDisk())
        try await waitUntil { textView.text == "disk latest" }
        #expect(!document.hasConflict && !document.isDirty)
    }

    @Test func deletedElsewhereBannerRestoreAndCloseWorkAcrossSuspensionOnIPhone() async throws {
        let scratch = try BackgroundTestScratch()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/ephemeral.md", "initial")
        let (controller, window) = try await makeHostedWindow(scratch: scratch, folder: folder)
        let host = EditorHostWindow(rootView: EditorArea(window: window))
        defer {
            host.teardown()
            window.document?.discard()
            window.workspace?.deactivate()
        }

        #expect(await window.select(page))
        await window.waitForOpen()
        let document = try #require(window.document)
        try await waitUntil { host.textView?.text == "initial" }

        document.text = "draft to keep"
        try await coordinatedDelete(page)
        try await waitUntil { document.isDeletedElsewhere }

        controller.handleScenePhase(.background, for: window)
        await controller.waitForSceneLifecycle(for: window)
        #expect(!FileManager.default.fileExists(atPath: page.path(percentEncoded: false)))

        controller.handleScenePhase(.active, for: window)
        await controller.waitForSceneLifecycle(for: window)
        #expect(document.isDeletedElsewhere)
        #expect(!FileManager.default.fileExists(atPath: page.path(percentEncoded: false)))

        #expect(await window.restoreDeletedDocument())
        #expect(!document.isDeletedElsewhere && !document.isDirty)
        #expect(try String(contentsOf: page, encoding: .utf8) == "draft to keep")

        try await coordinatedDelete(page)
        try await waitUntil { document.isDeletedElsewhere }
        window.closeDeletedDocument()
        #expect(window.document == nil && window.selectedFile == nil)
        #expect(!FileManager.default.fileExists(atPath: page.path(percentEncoded: false)))
    }

    @Test func undownloadedPageCancelAndFailedRetryMountLiveEditorCleanly() async throws {
        let scratch = try BackgroundTestScratch()
        let folder = try scratch.folder("Notes")
        let cloud = try scratch.file("Notes/cloud.md", "# Cloud Page\n\nArrived.")
        let (_, window) = try await makeHostedWindow(scratch: scratch, folder: folder)
        let host = EditorHostWindow(rootView: EditorArea(window: window))
        defer {
            host.teardown()
            window.document?.discard()
            window.workspace?.deactivate()
        }

        let workspace = try #require(window.workspace)
        let lock = NSLock()
        nonisolated(unsafe) var isDownloaded = false
        let checker: @Sendable (URL) -> Bool = { _ in lock.withLock { isDownloaded } }
        workspace.isURLDownloaded = checker
        window.isURLDownloaded = checker
        workspace.refreshAll()
        try await waitUntil { workspace.folders.first?.tree?.node(at: cloud)?.isDownloaded == false }

        let readHold = HoldReadPresenter(url: cloud)
        readHold.holdReads = true
        NSFileCoordinator.addFilePresenter(readHold)
        defer { NSFileCoordinator.removeFilePresenter(readHold) }
        #expect(await window.select(cloud))
        #expect(window.downloadState == .downloading(url: cloud, name: "cloud.md"))
        try await waitUntil { readHold.readHoldCount == 1 }
        window.cancelDownload()
        #expect(window.downloadState == nil && window.preferredCompactColumn == .sidebar)
        readHold.holdReads = false
        readHold.releaseNextRead()

        try FileManager.default.removeItem(at: cloud)
        #expect(await window.select(cloud))
        await window.waitForOpen()
        if case .failed = window.downloadState {} else { Issue.record("Expected failed download state") }

        try Data("# Cloud Page\n\nArrived.".utf8).write(to: cloud)
        lock.withLock { isDownloaded = true }
        window.retryDownload()
        await window.waitForOpen()
        try await waitUntil { host.textView?.text == "# Cloud Page\n\nArrived." }
        #expect(window.downloadState == nil && host.textView?.textLayoutManager != nil)
    }
}

private actor TestConflictVersionStore: ConflictVersionStore {
    private var storage: [String: [FileConflictVersion]] = [:]
    private var resolvedLog: [String: [Set<String>]] = [:]

    func setVersions(_ versions: [FileConflictVersion], for url: URL) { storage[key(for: url)] = versions }
    func resolvedCalls(for url: URL) -> [Set<String>] { resolvedLog[key(for: url)] ?? [] }
    func unresolvedVersions(of url: URL) async -> [FileConflictVersion] { storage[key(for: url)] ?? [] }

    func resolve(
        _ versionIDs: Set<String>, of url: URL, filePresenter: (any NSFilePresenter & Sendable)?
    ) async throws {
        let pathKey = key(for: url)
        resolvedLog[pathKey, default: []].append(versionIDs)
        storage[pathKey] = (storage[pathKey] ?? []).filter { !versionIDs.contains($0.id) }
    }

    private func key(for url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
    }
}

private final class HoldReadPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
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
        let next: (() -> Void)? = lock.withLock { pendingReads.isEmpty ? nil : pendingReads.removeFirst() }
        next?()
    }
}

private func coordinatedWrite(_ text: String, to url: URL) async throws {
    try await Task.detached {
        try FileCoordination.writeSync(Data(text.utf8), to: url)
    }.value
}

private func coordinatedDelete(_ url: URL) async throws {
    try await Task.detached {
        var coordinationError: NSError?
        var removeError: (any Error)?
        NSFileCoordinator(filePresenter: nil).coordinate(
            writingItemAt: url, options: .forDeleting, error: &coordinationError
        ) { actualURL in
            do { try FileManager.default.removeItem(at: actualURL) } catch { removeError = error }
        }
        if let removeError { throw removeError }
        if let coordinationError { throw coordinationError }
    }.value
}
