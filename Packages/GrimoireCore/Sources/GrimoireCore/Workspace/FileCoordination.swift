import Foundation

/// Runs `NSFileCoordinator` reads and writes off the main actor so file provider
/// downloads and waiting on other presenters never stall the UI.
public enum FileCoordination {
    private static let queue = DispatchQueue(
        label: "computer.srcery.grimoire.file-coordination",
        qos: .userInitiated,
        attributes: .concurrent)

    /// Reads the file at `url` through `NSFileCoordinator` off the main actor.
    public static func read(from url: URL, filePresenter: (any NSFilePresenter)? = nil) async throws -> Data {
        try await coordinateRead(at: url, filePresenter: filePresenter) { actualURL in
            try Data(contentsOf: actualURL)
        }
    }

    /// Executes `body` inside a coordinated read of `url` off the main actor.
    public static func coordinateRead<T: Sendable>(
        at url: URL,
        options: NSFileCoordinator.ReadingOptions = [],
        filePresenter: (any NSFilePresenter)? = nil,
        _ body: @Sendable @escaping (URL) throws -> T
    ) async throws -> T {
        try Task.checkCancellation()
        let gate = CancelGate()
        let presenterBox = UncheckedPresenter(filePresenter)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    if gate.isCancelled || Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    let coordinator = NSFileCoordinator(filePresenter: presenterBox.value)
                    guard gate.setCoordinator(coordinator) else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    defer { gate.clearCoordinator() }
                    var coordinationError: NSError?
                    var readResult: Result<T, any Error>?
                    coordinator.coordinate(
                        readingItemAt: url, options: options, error: &coordinationError
                    ) { actualURL in
                        readResult = Result { try body(actualURL) }
                    }
                    if gate.isCancelled || Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                    } else if let readResult {
                        continuation.resume(with: readResult)
                    } else if let coordinationError {
                        continuation.resume(throwing: coordinationError)
                    } else {
                        continuation.resume(throwing: CocoaError(.fileReadUnknown))
                    }
                }
            }
        } onCancel: {
            gate.cancel()
        }
    }

    /// Reads UTF-8 text from `url` through `NSFileCoordinator` off the main actor.
    public static func readText(from url: URL, filePresenter: (any NSFilePresenter)? = nil) async throws -> String {
        String(decoding: try await read(from: url, filePresenter: filePresenter), as: UTF8.self)
    }

    /// Synchronously executes `body` inside a coordinated read of `url`.
    public static func coordinateReadSync<T>(
        at url: URL,
        options: NSFileCoordinator.ReadingOptions = [],
        filePresenter: (any NSFilePresenter)? = nil,
        _ body: (URL) throws -> T
    ) throws -> T {
        var coordinationError: NSError?
        var result: Result<T, any Error>?
        NSFileCoordinator(filePresenter: filePresenter).coordinate(
            readingItemAt: url, options: options, error: &coordinationError
        ) { actualURL in
            result = Result { try body(actualURL) }
        }
        if let result { return try result.get() }
        if let coordinationError { throw coordinationError }
        throw CocoaError(.fileReadUnknown)
    }

    /// Synchronously reads `url` through `NSFileCoordinator`.
    public static func readSync(
        from url: URL, options: Data.ReadingOptions = [], filePresenter: (any NSFilePresenter)? = nil
    ) throws -> Data {
        try coordinateReadSync(at: url, filePresenter: filePresenter) { actualURL in
            try Data(contentsOf: actualURL, options: options)
        }
    }

    /// Synchronously reads UTF-8 text from `url` through `NSFileCoordinator`.
    public static func readTextSync(from url: URL, filePresenter: (any NSFilePresenter)? = nil) throws -> String {
        String(decoding: try readSync(from: url, filePresenter: filePresenter), as: UTF8.self)
    }

    /// Atomically writes `data` to `url` through `NSFileCoordinator` off the main actor.
    public static func write(
        _ data: Data, to url: URL, filePresenter: (any NSFilePresenter)? = nil
    ) async throws {
        try Task.checkCancellation()
        let gate = CancelGate()
        let presenterBox = UncheckedPresenter(filePresenter)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                queue.async {
                    if gate.isCancelled || Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    let coordinator = NSFileCoordinator(filePresenter: presenterBox.value)
                    guard gate.setCoordinator(coordinator) else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    defer { gate.clearCoordinator() }
                    var coordinationError: NSError?
                    var writeError: (any Error)?
                    coordinator.coordinate(writingItemAt: url, options: [], error: &coordinationError) { actualURL in
                        do {
                            try data.write(to: actualURL, options: .atomic)
                        } catch {
                            writeError = error
                        }
                    }
                    if gate.isCancelled || Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                    } else if let writeError {
                        continuation.resume(throwing: writeError)
                    } else if let coordinationError {
                        continuation.resume(throwing: coordinationError)
                    } else {
                        continuation.resume()
                    }
                }
            }
        } onCancel: {
            gate.cancel()
        }
    }

    /// Synchronously writes `data` to `url` through `NSFileCoordinator`, for termination.
    public static func writeSync(
        _ data: Data, to url: URL, options: Data.WritingOptions = .atomic,
        filePresenter: (any NSFilePresenter)? = nil
    ) throws {
        try coordinateWriteSync(at: url, filePresenter: filePresenter) { actualURL in
            try data.write(to: actualURL, options: options)
        }
    }

    /// Synchronously executes `body` inside a coordinated write of `url`.
    public static func coordinateWriteSync<T>(
        at url: URL,
        options: NSFileCoordinator.WritingOptions = [],
        filePresenter: (any NSFilePresenter)? = nil,
        _ body: (URL) throws -> T
    ) throws -> T {
        var coordinationError: NSError?
        var result: Result<T, any Error>?
        NSFileCoordinator(filePresenter: filePresenter).coordinate(
            writingItemAt: url, options: options, error: &coordinationError
        ) { actualURL in
            result = Result { try body(actualURL) }
        }
        if let result { return try result.get() }
        if let coordinationError { throw coordinationError }
        throw CocoaError(.fileWriteUnknown)
    }

    /// Creates a directory at `url` through `NSFileCoordinator`.
    public static func createDirectorySync(at url: URL, withIntermediateDirectories createIntermediates: Bool = false)
        throws
    {
        try coordinateWriteSync(at: url) { actualURL in
            try FileManager.default.createDirectory(at: actualURL, withIntermediateDirectories: createIntermediates)
        }
    }

    /// Copies `source` to `destination` through `NSFileCoordinator`.
    public static func copySync(from source: URL, to destination: URL) throws {
        var coordinationError: NSError?
        var copyError: (any Error)?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: source, options: [],
            writingItemAt: destination, options: .forReplacing,
            error: &coordinationError
        ) { actualSource, actualDestination in
            do {
                try FileManager.default.copyItem(at: actualSource, to: actualDestination)
            } catch {
                copyError = error
            }
        }
        if let copyError { throw copyError }
        if let coordinationError { throw coordinationError }
    }

    /// Moves or renames `source` to `destination` through `NSFileCoordinator`.
    public static func moveSync(
        from source: URL, to destination: URL, filePresenter: (any NSFilePresenter)? = nil
    ) throws {
        var coordinationError: NSError?
        var moveError: (any Error)?
        let coordinator = NSFileCoordinator(filePresenter: filePresenter ?? scopedMovePresenter.value)
        coordinator.coordinate(
            writingItemAt: source, options: .forMoving,
            writingItemAt: destination, options: .forReplacing,
            error: &coordinationError
        ) { actualSource, actualDestination in
            // On case-insensitive volumes with an active presenter, NSFileCoordinator can
            // canonicalize `actualDestination` to the existing entry's case. Keep the caller's
            // requested filename case while using the coordinated parent directory.
            let target =
                actualDestination.lastPathComponent == destination.lastPathComponent
                ? actualDestination
                : actualDestination.deletingLastPathComponent().appending(path: destination.lastPathComponent)
            do {
                coordinator.item(at: actualSource, willMoveTo: target)
                try FileManager.default.moveItem(at: actualSource, to: target)
                coordinator.item(at: actualSource, didMoveTo: target)
            } catch {
                moveError = error
            }
        }
        if let moveError { throw moveError }
        if let coordinationError { throw coordinationError }
    }

    /// Moves the item at `url` to the Trash through `NSFileCoordinator`.
    @discardableResult
    public static func trashSync(at url: URL, filePresenter: (any NSFilePresenter)? = nil) throws -> URL? {
        try coordinateWriteSync(at: url, options: .forDeleting, filePresenter: filePresenter) { actualURL in
            var trashed: NSURL?
            try FileManager.default.trashItem(at: actualURL, resultingItemURL: &trashed)
            return trashed as URL?
        }
    }
    @TaskLocal static var scopedMovePresenter = UncheckedPresenter(nil)

    static func withScopedMovePresenter<T>(_ presenter: (any NSFilePresenter)?, _ body: () throws -> T) rethrows -> T {
        try $scopedMovePresenter.withValue(UncheckedPresenter(presenter), operation: body)
    }
}

extension FileCoordination {
    /// Executes `body` inside a coordinated write of `url` off the main actor.
    public static func coordinateWrite<T: Sendable>(
        at url: URL,
        options: NSFileCoordinator.WritingOptions = [],
        filePresenter: (any NSFilePresenter)? = nil,
        _ body: @Sendable @escaping (URL) throws -> T
    ) async throws -> T {
        try Task.checkCancellation()
        let gate = CancelGate()
        let presenterBox = UncheckedPresenter(filePresenter)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    if gate.isCancelled || Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    let coordinator = NSFileCoordinator(filePresenter: presenterBox.value)
                    guard gate.setCoordinator(coordinator) else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    defer { gate.clearCoordinator() }
                    var coordinationError: NSError?
                    var writeResult: Result<T, any Error>?
                    coordinator.coordinate(
                        writingItemAt: url, options: options, error: &coordinationError
                    ) { actualURL in
                        writeResult = Result { try body(actualURL) }
                    }
                    if gate.isCancelled || Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                    } else if let writeResult {
                        continuation.resume(with: writeResult)
                    } else if let coordinationError {
                        continuation.resume(throwing: coordinationError)
                    } else {
                        continuation.resume(throwing: CocoaError(.fileWriteUnknown))
                    }
                }
            }
        } onCancel: {
            gate.cancel()
        }
    }
}

struct UncheckedPresenter: @unchecked Sendable {
    let value: (any NSFilePresenter)?

    init(_ value: (any NSFilePresenter)?) {
        self.value = value
    }
}

private final class CancelGate: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    private var coordinator: NSFileCoordinator?

    var isCancelled: Bool { lock.withLock { cancelled } }

    func setCoordinator(_ coordinator: NSFileCoordinator) -> Bool {
        lock.withLock {
            guard !cancelled else { return false }
            self.coordinator = coordinator
            return true
        }
    }

    func clearCoordinator() {
        lock.withLock { coordinator = nil }
    }

    func cancel() {
        let active: NSFileCoordinator? = lock.withLock {
            cancelled = true
            return coordinator
        }
        active?.cancel()
    }
}
