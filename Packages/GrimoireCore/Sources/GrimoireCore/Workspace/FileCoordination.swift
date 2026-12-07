import Foundation

/// Runs `NSFileCoordinator` reads and writes off the main actor so file provider
/// downloads and waiting on other presenters never stall the UI.
public enum FileCoordination {
    private static let queue = DispatchQueue(
        label: "computer.srcery.grimoire.file-coordination",
        qos: .userInitiated,
        attributes: .concurrent)

    /// Reads the file at `url` through `NSFileCoordinator` off the main actor.
    public static func read(from url: URL) async throws -> Data {
        try Task.checkCancellation()
        let gate = CancelGate()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    if gate.isCancelled || Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    let coordinator = NSFileCoordinator(filePresenter: nil)
                    guard gate.setCoordinator(coordinator) else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    defer { gate.clearCoordinator() }
                    var coordinationError: NSError?
                    var readResult: Result<Data, any Error>?
                    coordinator.coordinate(readingItemAt: url, options: [], error: &coordinationError) { actualURL in
                        readResult = Result { try Data(contentsOf: actualURL) }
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
    public static func readText(from url: URL) async throws -> String {
        String(decoding: try await read(from: url), as: UTF8.self)
    }

    /// Atomically writes `data` to `url` through `NSFileCoordinator` off the main actor.
    public static func write(_ data: Data, to url: URL) async throws {
        try Task.checkCancellation()
        let gate = CancelGate()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                queue.async {
                    if gate.isCancelled || Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    let coordinator = NSFileCoordinator(filePresenter: nil)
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
    public static func writeSync(_ data: Data, to url: URL) throws {
        var coordinationError: NSError?
        var writeError: (any Error)?
        NSFileCoordinator(filePresenter: nil).coordinate(
            writingItemAt: url, options: [], error: &coordinationError
        ) { actualURL in
            do {
                try data.write(to: actualURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let writeError { throw writeError }
        if let coordinationError { throw coordinationError }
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
