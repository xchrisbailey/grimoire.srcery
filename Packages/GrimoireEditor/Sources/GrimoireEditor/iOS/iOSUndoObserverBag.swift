#if os(iOS)
import Foundation

/// Retains `NotificationCenter` tokens on behalf of `@MainActor` controllers and removes them on `deinit`.
///
/// Main-actor isolation keeps `tokens` free of races without a lock, and `isolated deinit`
/// lets the bag still clean up when its last reference is released off the main actor.
@MainActor
final class UndoObserverBag {
    private var tokens: [any NSObjectProtocol] = []

    func add(_ token: any NSObjectProtocol) {
        tokens.append(token)
    }

    isolated deinit {
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
    }
}
#endif
