import Foundation
import GrimoireCore
import GrimoireShell
import SwiftUI
import Testing
import UIKit

@testable import Grimoire

@Suite("PhoneBackgroundAndExternalChanges")
@MainActor
struct PhoneBackgroundAndExternalChangesTests {
    @Test func suspendHoldsBackgroundTaskUntilWriteLands() async throws {
        let scratch = try BackgroundTestScratch()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/page.md", "initial")
        let backgroundTasks = FakeBackgroundTaskManager()
        let (_, window) = try await makeHostedWindow(
            scratch: scratch, folder: folder, backgroundTasks: backgroundTasks)
        defer { window.cleanup() }

        let holdPresenter = HoldWritePresenter(url: page)
        holdPresenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(holdPresenter)
        defer { NSFileCoordinator.removeFilePresenter(holdPresenter) }

        #expect(await window.select(page))
        await window.waitForOpen()
        let document = try #require(window.document)

        document.text = "pending background save"
        let suspendTask = Task { await window.suspend() }
        try await waitUntil { holdPresenter.writeHoldCount == 1 }

        #expect(backgroundTasks.beganTasks.count == 1)
        #expect(backgroundTasks.endedTaskIDs.isEmpty)
        #expect(window.workspace?.isSuspended == false)

        holdPresenter.holdWrites = false
        holdPresenter.releaseNextWrite()
        await suspendTask.value

        #expect(backgroundTasks.endedTaskIDs == [backgroundTasks.beganTasks[0].id])
        #expect(window.workspace?.isSuspended == true)
        #expect(!document.isDirty)
        #expect(try String(contentsOf: page, encoding: .utf8) == "pending background save")
    }

    @Test func suspendExpirationHandlerEndsBackgroundTaskOnce() async throws {
        let scratch = try BackgroundTestScratch()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/page.md", "initial")
        let backgroundTasks = FakeBackgroundTaskManager()
        let (_, window) = try await makeHostedWindow(
            scratch: scratch, folder: folder, backgroundTasks: backgroundTasks)
        defer { window.cleanup() }

        let holdPresenter = HoldWritePresenter(url: page)
        holdPresenter.holdWrites = true
        NSFileCoordinator.addFilePresenter(holdPresenter)
        defer { NSFileCoordinator.removeFilePresenter(holdPresenter) }

        #expect(await window.select(page))
        await window.waitForOpen()
        let document = try #require(window.document)

        document.text = "expiring background save"
        let expiringSuspend = Task { await window.suspend() }
        try await waitUntil { holdPresenter.writeHoldCount == 1 }

        let task = try #require(backgroundTasks.beganTasks.first)
        task.expirationHandler?()
        #expect(backgroundTasks.endedTaskIDs == [task.id])

        holdPresenter.holdWrites = false
        holdPresenter.releaseNextWrite()
        await expiringSuspend.value

        #expect(backgroundTasks.endedTaskIDs == [task.id])
        #expect(window.workspace?.isSuspended == true)
        #expect(try String(contentsOf: page, encoding: .utf8) == "expiring background save")
    }

    @Test func sceneBackgroundAndDidEnterBackgroundSuspendOnceAndActiveResumesAndCatchesUp() async throws {
        let scratch = try BackgroundTestScratch()
        let folder = try scratch.folder("Notes")
        let alpha = try scratch.file("Notes/alpha.md", "initial")
        let backgroundTasks = FakeBackgroundTaskManager()
        let spyKVS = SpyKeyValueStore()
        let (controller, window) = try await makeHostedWindow(
            scratch: scratch, folder: folder, keyValueStore: spyKVS, backgroundTasks: backgroundTasks)
        defer { window.cleanup() }

        #expect(await window.select(alpha))
        await window.waitForOpen()
        let document = try #require(window.document)

        let syncsBeforeLaunchActive = spyKVS.synchronizeCalls
        controller.handleScenePhase(.active, for: window)
        await controller.waitForSceneLifecycle(for: window)
        #expect(spyKVS.synchronizeCalls == syncsBeforeLaunchActive + 1)
        #expect(window.workspace?.isSuspended == false)

        document.text = "saved before leaving"
        controller.handleScenePhase(.background, for: window)
        controller.handleDidEnterBackground(for: window)
        await controller.waitForSceneLifecycle(for: window)

        #expect(backgroundTasks.beganTasks.count == 2)
        #expect(Set(backgroundTasks.endedTaskIDs) == Set(backgroundTasks.beganTasks.map(\.id)))
        #expect(window.workspace?.isSuspended == true)
        #expect(try String(contentsOf: alpha, encoding: .utf8) == "saved before leaving")

        let beta = folder.appending(path: "beta.md")
        try await Task.detached {
            try FileCoordination.writeSync(Data("# Beta\n".utf8), to: beta)
            try FileCoordination.writeSync(Data("updated while away".utf8), to: alpha)
        }.value

        let syncsBeforeReturn = spyKVS.synchronizeCalls
        controller.handleScenePhase(.active, for: window)
        await controller.waitForSceneLifecycle(for: window)

        #expect(spyKVS.synchronizeCalls == syncsBeforeReturn + 1)
        #expect(window.workspace?.isSuspended == false)
        #expect(window.workspace?.folders.first?.tree?.documents.map(\.name) == ["alpha.md", "beta.md"])
        #expect(document.text == "updated while away")
        #expect(!document.isDirty)
    }
}

@MainActor
private extension WindowState {
    func cleanup() {
        document?.discard()
        workspace?.deactivate()
    }
}

@MainActor
private final class SpyKeyValueStore: KeyValueStore {
    private let inner = InMemoryKeyValueStore()
    var synchronizeCalls = 0

    func data(forKey key: String) -> Data? { inner.data(forKey: key) }
    func set(_ data: Data?, forKey key: String) { inner.set(data, forKey: key) }
    func removeObject(forKey key: String) { inner.removeObject(forKey: key) }
    func dictionaryRepresentation() -> [String: Any] { inner.dictionaryRepresentation() }
    func observeExternalChanges(_ handler: @escaping @MainActor @Sendable ([String]) -> Void) -> AnyObject {
        inner.observeExternalChanges(handler)
    }
    @discardableResult
    func synchronize() -> Bool {
        synchronizeCalls += 1
        return inner.synchronize()
    }
}

private final class HoldWritePresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue = OperationQueue()
    private let lock = NSLock()
    private var _holdWrites = false
    private var pendingWrites: [() -> Void] = []

    var holdWrites: Bool {
        get { lock.withLock { _holdWrites } }
        set { lock.withLock { _holdWrites = newValue } }
    }

    var writeHoldCount: Int { lock.withLock { pendingWrites.count } }

    init(url: URL) {
        self.presentedItemURL = url
        self.presentedItemOperationQueue.maxConcurrentOperationCount = 4
    }

    func relinquishPresentedItem(toWriter writer: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        let held = lock.withLock {
            if _holdWrites {
                pendingWrites.append { writer(nil) }
                return true
            }
            return false
        }
        if !held { writer(nil) }
    }

    func releaseNextWrite() {
        let next: (() -> Void)? = lock.withLock {
            guard !pendingWrites.isEmpty else { return nil }
            return pendingWrites.removeFirst()
        }
        next?()
    }
}
