import Foundation
import GrimoireCore
import GrimoireShell
import SwiftUI
import Testing
import UIKit

@testable import Grimoire
@testable import GrimoireEditor

@Suite("PhonePageToolbar & Headings")
@MainActor
struct PhonePageToolbarTests {
    @Test func pageToolbarActionsFollowSpecPriorityOrderAndValidSymbols() {
        #expect(PhonePageToolbarAction.allCases == [.previewMode, .commands, .share, .find])

        let previewPriority = PhonePageToolbarAction.previewMode.visibilityPriority
        let commandsPriority = PhonePageToolbarAction.commands.visibilityPriority
        let sharePriority = PhonePageToolbarAction.share.visibilityPriority
        let findPriority = PhonePageToolbarAction.find.visibilityPriority

        #expect(previewPriority > commandsPriority)
        #expect(commandsPriority > sharePriority)
        #expect(sharePriority > findPriority)

        #expect(PhonePageToolbarAction.previewMode.title(for: .preview, wording: .plain) == "Show Raw Source")
        #expect(PhonePageToolbarAction.previewMode.title(for: .raw, wording: .plain) == "Show Preview")
        #expect(PhonePageToolbarAction.commands.title(for: .preview, wording: .plain) == "Commands")
        #expect(PhonePageToolbarAction.commands.title(for: .preview, wording: .magic) == "Incantations")
        #expect(PhonePageToolbarAction.share.title(for: .preview, wording: .plain) == "Share")
        #expect(PhonePageToolbarAction.find.title(for: .preview, wording: .plain) == "Find")

        for action in PhonePageToolbarAction.allCases {
            for mode in [EditorMode.preview, .raw] {
                for wording in Wording.allCases {
                    let symbol = action.systemImage(for: mode, wording: wording)
                    #expect(UIImage(systemName: symbol) != nil, "Missing SF Symbol: \(symbol)")
                }
            }
        }
    }

    @Test func previewRawToggleUpdatesEditorAndPersistsPerPageAcrossRelaunch() async throws {
        let scratch = try TestScratch()
        let storeURL = scratch.url.appending(path: "projects.json")
        let versionsURL = scratch.url.appending(path: "versions", directoryHint: .isDirectory)
        let folder = try scratch.folder("Notes")
        let firstPage = try scratch.file("Notes/first.md", "# First\n\nBody")
        let secondPage = try scratch.file("Notes/second.md", "# Second\n\nBody")
        let persistedDefaults = TestUserDefaults()

        let firstController = makeController(
            storeURL: storeURL, versionsURL: versionsURL, defaults: persistedDefaults)
        let firstWindow = firstController.makeWindow()
        await firstController.restore(firstWindow, projectID: "", file: "", fallbackProject: "")
        firstWindow.bindFolders([folder])
        await firstWindow.projectRootsChanged()
        try await until { firstWindow.workspace?.folders.first?.status == .available }

        #expect(await firstWindow.select(firstPage))
        await firstWindow.waitForOpen()
        #expect(firstWindow.editorMode == .preview)

        let editorController = EditorController()
        editorController.load(firstWindow.document?.text ?? "", flavor: .markdown)
        editorController.mode = firstWindow.editorMode
        #expect(editorController.textView.caretLineColor == nil)

        firstWindow.toggleEditorMode()
        #expect(firstWindow.editorMode == .raw)
        editorController.mode = firstWindow.editorMode
        #expect(editorController.mode == .raw)
        #expect(editorController.textView.caretLineColor != nil)

        #expect(await firstWindow.select(secondPage))
        await firstWindow.waitForOpen()
        #expect(firstWindow.editorMode == .preview)

        let storedProject = try #require(firstWindow.projectID?.uuidString)
        let storedFile = firstWindow.restorationFile
        firstWindow.cleanup()

        let relaunchController = makeController(
            storeURL: storeURL, versionsURL: versionsURL, defaults: persistedDefaults)
        let relaunchWindow = relaunchController.makeWindow()
        defer { relaunchWindow.cleanup() }
        await relaunchController.restore(
            relaunchWindow, projectID: storedProject, file: storedFile, fallbackProject: "")
        await relaunchWindow.waitForOpen()
        #expect(relaunchWindow.document?.url.standardizedFileURL == secondPage.standardizedFileURL)
        #expect(relaunchWindow.editorMode == .preview)

        #expect(await relaunchWindow.select(firstPage))
        await relaunchWindow.waitForOpen()
        #expect(relaunchWindow.editorMode == .raw)
    }

    private func makeController(storeURL: URL, versionsURL: URL, defaults: UserDefaults) -> PhoneLibraryController {
        PhoneLibraryController(
            store: ProjectStore(fileURL: storeURL),
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: versionsURL))
    }

    @Test func headingsMenuExtractsHeadingsAndJumpsInTextKit2Editor() async throws {
        let scratch = try TestScratch()
        let folder = try scratch.folder("Notes")
        let filler = (1...40)
            .map { "Paragraph \($0). " + String(repeating: "Word ", count: 20) }
            .joined(separator: "\n\n")
        let markdown = "# First\n\n\(filler)\n\n## Second\n\nMore prose.\n\n### Third\n"
        let page = try scratch.file("Notes/outline.md", markdown)

        let defaults = TestUserDefaults()
        let controller = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")),
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        defer { window.cleanup() }

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await until { window.workspace?.folders.first?.status == .available }
        #expect(await window.select(page))
        await window.waitForOpen()

        let uiWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 466, height: 600))
        let editorController = EditorController()
        let textView = editorController.textView
        textView.frame = uiWindow.bounds
        uiWindow.addSubview(textView)
        editorController.proxy = window.editor
        window.editor.core = editorController.core
        editorController.load(markdown, flavor: .markdown)
        textView.layoutIfNeeded()

        let headings = window.headings
        #expect(headings.map(\.title) == ["First", "Second", "Third"])
        #expect(headings.map(\.level) == [1, 2, 3])

        let target = try #require(headings.first { $0.title == "Second" })
        window.reveal(NSRange(location: target.offset, length: 0))

        #expect(textView.selectedRange == NSRange(location: target.offset, length: 0))
        #expect(textView.contentOffset.y > 0)
        #expect(textView.textLayoutManager != nil)

        // Commands & Find toolbar actions wire cleanly to WindowState and EditorProxy.
        window.showPalette(.incantations)
        #expect(window.palette == .incantations)
        window.editor.showFind()
        #expect(window.editor.isFindVisible)
    }

    @Test func headingsMenuReportsEmptyWhenPageHasNoHeadings() async throws {
        let scratch = try TestScratch()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/plain.md", "Just a paragraph without headings.")

        let defaults = TestUserDefaults()
        let controller = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")),
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        defer { window.cleanup() }

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await until { window.workspace?.folders.first?.status == .available }
        #expect(await window.select(page))
        await window.waitForOpen()

        #expect(window.headings.isEmpty)
        _ = PhoneHeadingsMenu(window: window)
    }
}

private final class TestScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-toolbar-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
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
        super.init(suiteName: "grimoire-ios-toolbar-tests-\(UUID())")!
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
