import AppKit
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Receives the files Finder and the Dock hand over, and finds a window for each.
///
/// A file opens in the window that already shows its project. A project no window shows
/// waits in `pending` until a new window takes it, so the window never shows a restored
/// file first. A window showing another project is never taken over.
@MainActor
final class ExternalOpens {
    static let shared = ExternalOpens()

    private let keyValueStore = UbiquitousKeyValueStore()
    /// The one library of the app, since files can arrive before any window exists.
    let library: ProjectLibrary
    /// Keeps shared preferences and theme selections in step through iCloud key-value storage.
    let settingsSync: SettingsSync
    /// Opens a new project window. Set by the first window to appear.
    var openWindow: (() -> Void)?

    private init() {
        library = ProjectLibrary(keyValueStore: keyValueStore)
        settingsSync = SettingsSync(preferences: .shared, themes: .shared, keyValueStore: keyValueStore)
    }

    /// Finder's files arrive after the first windows appear but before launching ends, so
    /// windows hold off restoring until then.
    private var hasLaunched = false
    private var afterLaunch: [() -> Void] = []
    private var launchWaiters: [CheckedContinuation<Void, Never>] = []
    private var windows: [WeakWindow] = []
    private var pending = PendingOpens()
    private var blockedWindows: [WindowState] = []
    private var preparingDeletion = false

    private struct WeakWindow {
        weak var window: WindowState?
    }

    /// Creates a window state wired to this coordinator and the Mac's alerts and windows.
    func makeWindow() -> WindowState {
        let window = WindowState(library: library)
        configure(window)
        return window
    }

    func configure(_ window: WindowState) {
        window.confirmDiscard = { refusal, name in
            DiscardPrompt.ask(about: refusal, name: name) == .discard
        }
        window.confirmDiscardLoss = { name in
            DiscardPrompt.confirmLoss(name: name) == .discard
        }
        window.onBindFolders = { [weak window] in
            window?.bindFolders()
        }
        window.onGrantParentFolder = { [weak window] in
            window?.grantParentFolderPanel()
        }
        window.onConnectSyncedFolder = { [weak window] folder in
            window?.connectSyncedFolderPanel(folder)
        }
        window.onDeleteProject = { [weak self, weak window] id in
            guard let self, let window else { return false }
            return try await deleteProject(id, in: window.library)
        }
        window.openExternalURL = { NSWorkspace.shared.open($0) }
        window.onImageCommand = { [weak window] cast in
            window?.runImageCommand(cast) ?? false
        }
        window.onBringToFront = { [weak window] in
            window?.hostWindow?.makeKeyAndOrderFront(nil)
        }
        configureLifecycleHooks(window)
    }

    private func configureLifecycleHooks(_ window: WindowState) {
        window.onDidSave = { [weak self, weak window] in
            guard let self, let window else { return }
            saved(window)
        }
        window.onItemMoved = { [weak self, weak window] from, to in
            self?.itemMoved(from: from, to: to, in: window?.projectID)
        }
        window.onItemTrashed = { [weak self, weak window] url in
            self?.itemTrashed(url, in: window?.projectID)
        }
        window.onWillRelease = { [weak self, weak window] in
            guard let self, let window else { return false }
            return await prepareRelease(in: window.projectID)
        }
        window.onDidUnbind = { [weak self, weak window] in
            self?.rootsRemoved(in: window?.projectID)
        }
        window.onWillPerformDestructiveOperation = { [weak self, weak window] plan in
            guard let self, let window else { return false }
            return await prepareDestructiveOperation(plan, in: window.projectID)
        }
        window.onCloseBlocked = { [weak self, weak window] in
            guard let self, let window else { return }
            retainBlocked(window)
        }
        window.onClosed = { [weak self, weak window] in
            guard let self, let window else { return }
            unregister(window)
        }
    }

    /// Runs `work` once the app has finished launching, and at once if it has.
    func whenLaunched(_ work: @escaping () -> Void) {
        if hasLaunched { work() } else { afterLaunch.append(work) }
    }

    func open(_ urls: [URL]) {
        let files = urls.filter { $0.isFileURL && !$0.hasDirectoryPath }
        library.lastError = nil
        let placements = pending.place(files, in: library, unsortedName: String(localized: "Unsorted"))
        if let error = library.lastError {
            library.lastError = nil
            report(error)
        }
        for placement in placements {
            if let window = windowShowing(placement.projectID) {
                window.bringToFront()
                Task {
                    await window.open(placement.urls)
                    window.bringToFront()
                }
            } else {
                pending.add(placement)
            }
        }
        NSApp.activate()
        requestWindows()
    }

    func retryLibraryLoad() {
        library.retryLoad()
        guard library.loadError == nil else { return }
        open([])
    }

    /// Tells the user a file couldn't be opened: in a window's alert, or on its own when
    /// the app has none yet.
    private func report(_ error: Error) {
        if let window = windows.compactMap(\.window).first {
            window.actions.error = error
        } else {
            Task { NSAlert(error: error).runModal() }
        }
    }

    /// A window that is about to restore itself asks what Finder left for it: the files of
    /// the project it showed last time, or, for a new window, those of any project waiting.
    func claim(preferring project: Project.ID?, isNew: Bool) -> ProjectLibrary.Placement? {
        pending.claim(preferring: project, isNew: isNew)
    }

    /// Windows show their project through this once restored, and are found by it until
    /// they go.
    func register(_ window: WindowState) {
        windows.removeAll { $0.window == nil }
        if !windows.contains(where: { $0.window === window }) { windows.append(WeakWindow(window: window)) }
        requestWindows()
    }

    func unregister(_ window: WindowState) {
        windows.removeAll { $0.window == nil || $0.window === window }
        blockedWindows.removeAll { $0 === window }
    }

    func retainBlocked(_ window: WindowState) {
        guard !blockedWindows.contains(where: { $0 === window }) else { return }
        blockedWindows.append(window)
        window.hostWindow = nil
        // Direct native close can bypass the veto. Rehome the exact state, not disk text.
        openWindow?()
    }

    func reclaimBlocked() -> WindowState? {
        guard !blockedWindows.isEmpty else { return nil }
        return blockedWindows.removeFirst()
    }

    func saved(_ window: WindowState) {
        guard !preparingDeletion, blockedWindows.contains(where: { $0 === window }), window.deferredDocuments.isEmpty
        else { return }
        Task { await window.close() }
    }

    @discardableResult func deleteProject(_ id: Project.ID, in library: ProjectLibrary) async throws -> Bool {
        var affected = windows.compactMap(\.window).filter { $0.library === library && $0.projectID == id }
        for window in blockedWindows where window.library === library && window.projectID == id {
            if !affected.contains(where: { $0 === window }) { affected.append(window) }
        }
        // Saving a retained state must not release its access/ownership before the store commit.
        preparingDeletion = true
        defer { preparingDeletion = false }
        while true {
            var allowed = true
            for window in affected where await !window.prepareProjectDeletion() { allowed = false }
            guard allowed else { return false }
            let needsSave = affected.contains {
                ($0.document?.isDeletedElsewhere == false && $0.document?.isDirty == true)
                    || $0.document?.isWriting == true || !$0.deferredDocuments.isEmpty
            }
            if !needsSave { break }
        }
        try library.deleteProject(id)
        let fallback = library.projects.first?.id
        // No suspension between preparation, persistence, and retiring every old authorizer.
        for window in affected {
            let transitioned = await window.selectProject(fallback, openLastFile: false)
            precondition(transitioned, "A prepared project deletion must retire its saved documents")
            if blockedWindows.contains(where: { $0 === window }) { await window.close() }
        }
        return true
    }

    func prepareRelease(in project: Project.ID?) async -> Bool {
        var allowed = true
        for window in affectedWindows(in: project) where await !window.prepareForRelease() { allowed = false }
        return allowed
    }

    private func affectedWindows(in project: Project.ID?) -> [WindowState] {
        var affected = windows.compactMap(\.window).filter { $0.projectID == project }
        for window in blockedWindows where window.projectID == project {
            if !affected.contains(where: { $0 === window }) { affected.append(window) }
        }
        return affected
    }

    func rootsRemoved(in project: Project.ID?) {
        for window in affectedWindows(in: project) {
            Task { await window.projectRootsChanged() }
        }
    }

    func itemTrashed(_ url: URL, in project: Project.ID?) {
        for window in allManagedWindows { window.itemTrashed(url) }
    }

    private var allManagedWindows: [WindowState] {
        var all = windows.compactMap(\.window)
        for window in blockedWindows where !all.contains(where: { $0 === window }) { all.append(window) }
        return all
    }

    func prepareDestructiveOperation(_ plan: DestructiveLifecyclePlan, in project: Project.ID?) async -> Bool {
        var allowed = true
        // Retained states stay owned until persistence succeeds, including when their
        // pre-save drains a published-document queue.
        preparingDeletion = true
        defer { preparingDeletion = false }
        for window in allManagedWindows {
            let physical =
                plan.action != .unbind
                && (window.selectedFile.map { (try? DestructiveLifecyclePlan.affects(plan.item, document: $0)) ?? true }
                    ?? false)
            if window.projectID == project || physical {
                if await !window.prepareForRelease() { allowed = false }
            }
        }
        return allowed
    }

    func itemMoved(from: URL, to: URL, in project: Project.ID?) {
        for window in windows.compactMap(\.window) where window.projectID == project {
            window.itemMoved(from: from, to: to)
        }
    }

    func prepareTermination() -> Bool {
        var allowed = true
        for window in windows.compactMap(\.window) {
            // Each window with a document that can't be saved asks for itself. Once the user
            // keeps editing in one, quitting is off, so the rest only save, without pulling
            // focus away from the window the user chose to stay in.
            if allowed {
                if !window.prepareTermination() { allowed = false }
            } else {
                window.saveSync()
            }
        }
        return allowed
    }

    private func windowShowing(_ project: Project.ID) -> WindowState? {
        let showing = windows.compactMap(\.window).filter { $0.projectID == project }
        return showing.first { $0.hostWindow?.isKeyWindow == true } ?? showing.first
    }

    /// Opens a window for each project still waiting, once windows can be opened.
    private func requestWindows() {
        guard hasLaunched, let openWindow else { return }
        for _ in 0..<pending.windowsToRequest() { openWindow() }
    }
}

extension ExternalOpens {
    /// Suspends until the app has finished launching, returning at once if it already has.
    func waitForLaunch() async {
        guard !hasLaunched else { return }
        await withCheckedContinuation { continuation in
            launchWaiters.append(continuation)
        }
    }

    func finishLaunching() {
        hasLaunched = true
        let waiters = launchWaiters
        launchWaiters = []
        for waiter in waiters { waiter.resume() }
        let waiting = afterLaunch
        afterLaunch = []
        for work in waiting { work() }
        requestWindows()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated { ExternalOpens.shared.prepareTermination() ? .terminateNow : .terminateCancel }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { ExternalOpens.shared.finishLaunching() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { ExternalOpens.shared.open(urls) }
    }
}

/// Hands the window that hosts a view to `onWindow`, once per window.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WindowReaderView {
        let view = WindowReaderView()
        view.coordinator = context.coordinator
        context.coordinator.onWindow = onWindow
        return view
    }

    func updateNSView(_ view: WindowReaderView, context: Context) {
        context.coordinator.onWindow = onWindow
        context.coordinator.report(view.window)
    }

    /// Holds the handler and the window last handed over, so an update that leaves the
    /// hosting window alone doesn't mutate the state being observed.
    @MainActor
    final class Coordinator {
        var onWindow: ((NSWindow?) -> Void)?
        private weak var lastReportedWindow: NSWindow?

        func report(_ window: NSWindow?) {
            guard let window, window !== lastReportedWindow else { return }
            lastReportedWindow = window
            let handler = onWindow
            // Leave the synchronous view update before the handler mutates window state.
            Task { @MainActor in handler?(window) }
        }
    }

    final class WindowReaderView: NSView {
        weak var coordinator: Coordinator?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            coordinator?.report(window)
        }
    }
}
