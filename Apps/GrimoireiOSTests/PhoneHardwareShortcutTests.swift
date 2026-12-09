import Foundation
import GrimoireCore
import GrimoireShell
import SwiftUI
import Testing

@testable import Grimoire

@Suite("Phone Hardware Shortcuts")
@MainActor
struct PhoneHardwareShortcutTests {
    @Test func shortcutsMatchMacDefaultsAndFollowWording() {
        #expect(PhoneHardwareShortcut.allCases == [.commandPalette, .quickOpen, .jumpToHeading])
        #expect(PhoneHardwareShortcut.commandPalette.action == .incantations)
        #expect(PhoneHardwareShortcut.commandPalette.defaultCombo == KeyCombo("k"))
        #expect(
            PhoneHardwareShortcut.commandPalette.keyboardShortcut
                == ShortcutAction.incantations.defaultCombo.keyboardShortcut)

        #expect(PhoneHardwareShortcut.quickOpen.action == .openQuickly)
        #expect(PhoneHardwareShortcut.quickOpen.defaultCombo == KeyCombo("p"))
        #expect(
            PhoneHardwareShortcut.quickOpen.keyboardShortcut
                == ShortcutAction.openQuickly.defaultCombo.keyboardShortcut)

        #expect(PhoneHardwareShortcut.jumpToHeading.action == .jumpToHeading)
        #expect(PhoneHardwareShortcut.jumpToHeading.defaultCombo == KeyCombo("j", [.shift, .command]))
        #expect(
            PhoneHardwareShortcut.jumpToHeading.keyboardShortcut
                == ShortcutAction.jumpToHeading.defaultCombo.keyboardShortcut)

        #expect(PhoneHardwareShortcut.commandPalette.title(in: .plain) == "Command Palette…")
        #expect(PhoneHardwareShortcut.commandPalette.title(in: .magic) == "Incantations…")
        #expect(PhoneHardwareShortcut.quickOpen.title(in: .plain) == "Open Quickly")
        #expect(PhoneHardwareShortcut.quickOpen.title(in: .magic) == "Summon a page")
        #expect(PhoneHardwareShortcut.jumpToHeading.title(in: .plain) == "Jump to Heading…")
        #expect(PhoneHardwareShortcut.jumpToHeading.title(in: .magic) == "Jump to Heading…")

        #expect(!PhoneHardwareShortcut.commandPalette.isEnabled(for: nil))
        #expect(!PhoneHardwareShortcut.quickOpen.isEnabled(for: nil))
        #expect(!PhoneHardwareShortcut.jumpToHeading.isEnabled(for: nil))
    }

    @Test func shortcutsGateAndOpenPalettesAcrossProjectAndDocumentStates() async throws {
        let scratch = try TestScratch()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/spell.md", "# Chapter One\n\nBody.")
        let defaults = TestUserDefaults()
        let controller = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")),
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        defer {
            window.document?.discard()
            window.workspace?.deactivate()
        }

        // Before a project or document is selected: only command palette is enabled.
        #expect(PhoneHardwareShortcut.commandPalette.isEnabled(for: window))
        #expect(!PhoneHardwareShortcut.quickOpen.isEnabled(for: window))
        #expect(!PhoneHardwareShortcut.jumpToHeading.isEnabled(for: window))

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await until { window.workspace?.folders.first?.status == .available }

        // With a project but no document: Quick Open is enabled, Jump to Heading stays disabled.
        #expect(PhoneHardwareShortcut.quickOpen.isEnabled(for: window))
        #expect(!PhoneHardwareShortcut.jumpToHeading.isEnabled(for: window))

        #expect(await window.select(page))
        await window.waitForOpen()
        #expect(PhoneHardwareShortcut.jumpToHeading.isEnabled(for: window))

        // Performing each shortcut opens the corresponding palette and toggles cleanly.
        PhoneHardwareShortcut.commandPalette.perform(in: window)
        #expect(window.palette == .incantations)

        PhoneHardwareShortcut.quickOpen.perform(in: window)
        #expect(window.palette == .summon)

        PhoneHardwareShortcut.jumpToHeading.perform(in: window)
        #expect(window.palette == .headings)

        PhoneHardwareShortcut.jumpToHeading.perform(in: window)
        #expect(window.palette == nil)
    }
}

private final class TestScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-shortcuts-\(UUID().uuidString)", directoryHint: .isDirectory)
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
        super.init(suiteName: "grimoire-ios-shortcuts-\(UUID())")!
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
