import Foundation
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI
import Testing
import UIKit

@testable import Grimoire

@MainActor
final class FakeBackgroundTaskManager: BackgroundTaskManaging {
    struct Entry {
        let id: UIBackgroundTaskIdentifier
        let name: String?
        let expirationHandler: (@MainActor @Sendable () -> Void)?
    }

    var nextRawID = 100
    var beganTasks: [Entry] = []
    var endedTaskIDs: [UIBackgroundTaskIdentifier] = []

    func beginBackgroundTask(
        withName taskName: String?,
        expirationHandler handler: (@MainActor @Sendable () -> Void)?
    ) -> UIBackgroundTaskIdentifier {
        let id = UIBackgroundTaskIdentifier(rawValue: nextRawID)
        nextRawID += 1
        beganTasks.append(Entry(id: id, name: taskName, expirationHandler: handler))
        return id
    }

    func endBackgroundTask(_ identifier: UIBackgroundTaskIdentifier) {
        endedTaskIDs.append(identifier)
    }
}

final class BackgroundTestScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-bg-\(UUID().uuidString)", directoryHint: .isDirectory)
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

final class BackgroundTestDefaults: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "grimoire-ios-bg-\(UUID())")!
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
final class EditorHostWindow {
    private let uiWindow: UIWindow
    private let hostingController: UIViewController

    init<Content: View>(rootView: Content) {
        let controller = UIHostingController(rootView: rootView.environment(Preferences.shared))
        let uiWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 466, height: 800))
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            uiWindow.windowScene = scene
        }
        controller.view.frame = uiWindow.bounds
        uiWindow.addSubview(controller.view)
        uiWindow.makeKeyAndVisible()
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        uiWindow.layoutIfNeeded()
        self.uiWindow = uiWindow
        self.hostingController = controller
    }

    var textView: MarkdownTextView? {
        hostingController.view.setNeedsLayout()
        hostingController.view.layoutIfNeeded()
        return findMarkdownTextView(in: uiWindow)
    }

    func teardown() {
        hostingController.view.removeFromSuperview()
        uiWindow.isHidden = true
    }

    private func findMarkdownTextView(in view: UIView) -> MarkdownTextView? {
        if let textView = view as? MarkdownTextView { return textView }
        for subview in view.subviews {
            if let match = findMarkdownTextView(in: subview) { return match }
        }
        return nil
    }
}

@MainActor
func makeHostedWindow(
    scratch: BackgroundTestScratch,
    folder: URL,
    autosaveDelay: Double = 1.0,
    keyValueStore: any KeyValueStore = InMemoryKeyValueStore(),
    conflictVersionStore: any ConflictVersionStore = FileVersionConflictStore(),
    backgroundTasks: FakeBackgroundTaskManager = FakeBackgroundTaskManager()
) async throws -> (PhoneLibraryController, WindowState) {
    let defaults = BackgroundTestDefaults()
    let preferences = Preferences(defaults: defaults)
    preferences.autosaveDelay = autosaveDelay
    let controller = PhoneLibraryController(
        store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")),
        preferences: preferences,
        fileModesDefaults: defaults,
        versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)),
        conflictVersionStore: conflictVersionStore,
        keyValueStore: keyValueStore,
        backgroundTaskManager: backgroundTasks)
    let window = controller.makeWindow()
    await controller.restore(window, projectID: "", file: "", fallbackProject: "")
    window.bindFolders([folder])
    await window.projectRootsChanged()
    try await waitUntil { window.workspace?.folders.first?.status == .available }
    return (controller, window)
}

@MainActor
func waitUntil(
    timeout: Duration = .seconds(5),
    fileID: String = #fileID,
    filePath: String = #filePath,
    line: Int = #line,
    column: Int = #column,
    _ condition: () -> Bool
) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record(
                "Timed out waiting for condition",
                sourceLocation: SourceLocation(fileID: fileID, filePath: filePath, line: line, column: column))
            return
        }
        try await Task.sleep(for: .milliseconds(2))
    }
}
