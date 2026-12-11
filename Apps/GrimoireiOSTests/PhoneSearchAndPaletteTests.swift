import Foundation
import GrimoireCore
import GrimoireShell
import SwiftUI
import Testing
import UIKit

@testable import Grimoire
@testable import GrimoireEditor

@Suite("Phone Search & Command Palette")
@MainActor
struct PhoneSearchAndPaletteTests {
    @Test func sidebarSearchPagesScopeFindsAndOpensPages() async throws {
        let scratch = try TestScratch()
        let folder = try scratch.folder("Notes")
        _ = try scratch.file("Notes/potions/felix.md", "# Felix Felicis\n\nLiquid luck.\n")
        let lumosURL = try scratch.file("Notes/charms/lumos.md", "# Lumos\n\nLight spell.\n")
        _ = try scratch.file("Notes/cloud/evicted.md", "# Evicted\n\nCloud file.\n")

        let controller = makeController(scratch: scratch, defaults: TestUserDefaults())
        let window = controller.makeWindow()
        defer { window.cleanup() }

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await until { window.workspace?.folders.first?.status == .available }

        window.index.isURLDownloaded = { $0.lastPathComponent != "evicted.md" }
        window.workspaceScanned()
        await window.index.waitUntilRead()

        window.search.scope = .pages
        window.search.isActive = true
        window.search.query = "lumos"
        #expect(window.search.pageResults.map(\.name) == ["lumos"])

        let lumosResult = try #require(window.search.pageResults.first)
        #expect(await window.select(lumosResult.url))
        await window.waitForOpen()
        #expect(window.selectedFile?.standardizedFileURL == lumosURL.standardizedFileURL)
        #expect(window.preferredCompactColumn == .detail)

        window.search.query = "evict"
        #expect(window.search.pageResults.map(\.name) == ["evicted"])
    }

    @Test func sidebarSearchContentsScopeSkipsUndownloadedAndRevealsMatchInTextKit2Editor() async throws {
        let scratch = try TestScratch()
        let folder = try scratch.folder("Notes")
        let filler = (1...40)
            .map { "Paragraph \($0). " + String(repeating: "Word ", count: 20) }
            .joined(separator: "\n\n")
        _ = try scratch.file("Notes/potions/felix.md", "# Felix Felicis\n\n\(filler)\n\nLiquid luck in a bottle.\n")
        _ = try scratch.file("Notes/cloud/evicted.md", "# Evicted\n\nLiquid luck in cloud.\n")

        let controller = makeController(scratch: scratch, defaults: TestUserDefaults())
        let window = controller.makeWindow()
        defer { window.cleanup() }

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await until { window.workspace?.folders.first?.status == .available }

        window.index.isURLDownloaded = { $0.lastPathComponent != "evicted.md" }
        window.workspaceScanned()
        await window.index.waitUntilRead()

        window.search.begin(with: "Liquid luck", scope: .contents)
        try await until { !window.search.isSearching && !window.search.results.isEmpty }
        #expect(window.search.results.map(\.document.name) == ["felix"])

        let hit = try #require(window.search.results.first)
        let match = try #require(hit.matches.first)

        await window.open(hit.document.url, revealing: match.range)
        await window.waitForOpen()
        let opened = try #require(window.document)
        #expect(window.preferredCompactColumn == .detail)

        let uiWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 466, height: 600))
        let editorController = EditorController()
        let textView = editorController.textView
        textView.frame = uiWindow.bounds
        uiWindow.addSubview(textView)
        editorController.proxy = window.editor
        window.editor.core = editorController.core
        editorController.fileURL = opened.url
        editorController.load(opened.text, flavor: .markdown)
        textView.layoutIfNeeded()
        window.editor.applyPendingReveal()

        #expect(textView.selectedRange == match.range)
        #expect(textView.contentOffset.y > 0)
    }

    @Test func commandPaletteSheetFollowsWordingFiltersAndExecutesActions() async throws {
        let scratch = try TestScratch()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/spellbook.md", "# Chapter One\n\nBody text.")

        let defaults = TestUserDefaults()
        let controller = makeController(scratch: scratch, defaults: defaults)
        let window = controller.makeWindow()
        defer { window.cleanup() }

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await until { window.workspace?.folders.first?.status == .available }
        #expect(await window.select(page))
        await window.waitForOpen()

        window.showPalette(.incantations)
        let palette = try #require(window.palette)
        #expect(palette == .incantations)

        window.preferences.usesMagicWording = false
        #expect(window.wording == .plain)
        #expect(palette.title(in: window.wording) == "Commands")
        #expect(PhonePageToolbarAction.commands.title(for: .preview, wording: window.wording) == "Commands")

        let themeLibrary = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory), defaults: defaults)
        let plainItems = CommandPalette.phoneItems(for: palette, in: window, themeLibrary: themeLibrary)
        let filteredRaw = CommandPalette.filter(plainItems, query: "raw")
        #expect(filteredRaw.contains { $0.id == "view.raw" })

        try #require(plainItems.first { $0.id == "app.wording" }).perform()
        #expect(window.wording == .magic)
        #expect(palette.title(in: window.wording) == "Incantations")
        #expect(Palette.summon.title(in: window.wording) == "Summon a page")
        #expect(PhonePageToolbarAction.commands.title(for: .preview, wording: window.wording) == "Incantations")

        let magicItems = CommandPalette.phoneItems(for: palette, in: window, themeLibrary: themeLibrary)
        try #require(magicItems.first { $0.id == "view.raw" }).perform()
        #expect(window.editorMode == .raw)

        try #require(magicItems.first { $0.id == "find.show" }).perform()
        #expect(window.editor.isFindVisible)

        try #require(magicItems.first { $0.id == "file.versions" }).perform()
        #expect(window.showsVersions)

        try #require(magicItems.first { $0.id == "app.settings" }).perform()
        #expect(window.showsSettings)

        // Views construct cleanly with the wired WindowState.
        _ = SidebarView(window: window)
        _ = SearchResultsView(window: window)
        _ = PhonePaletteSheet(window: window, palette: palette, onSelect: { _ in })
        _ = PhoneSplitView(controller: controller, discardPrompt: PhoneDiscardPrompt(), window: window)
    }

    private func makeController(scratch: TestScratch, defaults: UserDefaults) -> PhoneLibraryController {
        PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")),
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
    }
}

private final class TestScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-search-palette-\(UUID().uuidString)", directoryHint: .isDirectory)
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
        super.init(suiteName: "grimoire-ios-search-palette-\(UUID())")!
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
