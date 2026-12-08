import Foundation

/// Presents a single open `OpenDocument` to `NSFileCoordinator` so other apps see
/// pending edits before reading and Grimoire follows external moves, changes, and deletions.
final class PagePresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemOperationQueue: OperationQueue

    private let lock = NSLock()
    private var _url: URL
    private var isRegistered = false
    private weak var document: OpenDocument?

    var presentedItemURL: URL? {
        lock.withLock { _url }
    }

    init(url: URL) {
        self._url = url
        let queue = OperationQueue()
        queue.name = "computer.srcery.grimoire.page-presenter"
        queue.maxConcurrentOperationCount = 1
        self.presentedItemOperationQueue = queue
        super.init()
    }

    func setDocument(_ document: OpenDocument) {
        lock.withLock { self.document = document }
    }

    func updateURL(_ newURL: URL) {
        lock.withLock { _url = newURL }
    }

    func attach() {
        let shouldAdd: Bool = lock.withLock {
            guard !isRegistered else { return false }
            isRegistered = true
            return true
        }
        guard shouldAdd else { return }
        PresenterRegistry.shared.register(self)
        NSFileCoordinator.addFilePresenter(self)
    }

    func detach() {
        let shouldRemove: Bool = lock.withLock {
            guard isRegistered else { return false }
            isRegistered = false
            return true
        }
        guard shouldRemove else { return }
        PresenterRegistry.shared.unregister(self)
        NSFileCoordinator.removeFilePresenter(self)
    }

    static func activePresenter(for url: URL) -> (any NSFilePresenter)? {
        PresenterRegistry.shared.activePresenter(for: url)
    }

    static func activePresenter(forOrInside url: URL) -> (any NSFilePresenter)? {
        PresenterRegistry.shared.activePresenter(forOrInside: url)
    }

    // MARK: - NSFilePresenter

    func relinquishPresentedItem(toReader reader: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        let doc = lock.withLock { document }
        Task { @MainActor [weak doc] in
            await doc?.saveForPresenterRead()
            reader(nil)
        }
    }

    func savePresentedItemChanges(completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        let doc = lock.withLock { document }
        Task { @MainActor [weak doc] in
            await doc?.saveForPresenterRead()
            completionHandler(nil)
        }
    }

    func presentedItemDidChange() {
        let doc = lock.withLock { document }
        Task { @MainActor [weak doc] in
            await doc?.checkDisk()
        }
    }

    func presentedItemDidGain(_ version: NSFileVersion) {
        guard version.isConflict else { return }
        presentedItemDidChange()
    }

    func presentedItemDidLose(_ version: NSFileVersion) {
        guard version.isConflict else { return }
        presentedItemDidChange()
    }

    func presentedItemDidResolveConflict(_ version: NSFileVersion) {
        presentedItemDidChange()
    }

    func presentedItemDidMove(to newURL: URL) {
        updateURL(newURL)
        let doc = lock.withLock { document }
        Task { @MainActor [weak doc] in
            doc?.moved(to: newURL)
        }
    }

    func accommodatePresentedItemDeletion(completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        completionHandler(nil)
        let doc = lock.withLock { document }
        Task { @MainActor [weak doc] in
            await doc?.handlePresentedDeletion()
        }
    }
}

private final class PresenterRegistry: @unchecked Sendable {
    static let shared = PresenterRegistry()

    private let lock = NSLock()
    private var entries: [WeakPresenter] = []

    func register(_ presenter: PagePresenter) {
        lock.withLock {
            entries.removeAll { $0.value == nil || $0.value === presenter }
            entries.append(WeakPresenter(value: presenter))
        }
    }

    func unregister(_ presenter: PagePresenter) {
        lock.withLock {
            entries.removeAll { $0.value == nil || $0.value === presenter }
        }
    }

    func activePresenter(for url: URL) -> (any NSFilePresenter)? {
        let target = normalizedPath(url)
        return lock.withLock {
            entries.removeAll { $0.value == nil }
            return entries.compactMap(\.value).first { presenter in
                guard let presented = presenter.presentedItemURL else { return false }
                return normalizedPath(presented) == target
            }
        }
    }

    func activePresenter(forOrInside url: URL) -> (any NSFilePresenter)? {
        let itemPath = normalizedPath(url)
        let prefix = itemPath.hasSuffix("/") ? itemPath : itemPath + "/"
        return lock.withLock {
            entries.removeAll { $0.value == nil }
            return entries.compactMap(\.value).first { presenter in
                guard let presented = presenter.presentedItemURL else { return false }
                let presentedPath = normalizedPath(presented)
                return presentedPath == itemPath || presentedPath.hasPrefix(prefix)
            }
        }
    }

    private func normalizedPath(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
    }
}

private struct WeakPresenter {
    weak var value: PagePresenter?
}
