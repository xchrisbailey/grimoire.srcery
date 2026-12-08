#if os(iOS)
import Foundation

/// Retains `NotificationCenter` tokens on behalf of `@MainActor` controllers and removes them on `deinit`.
final class UndoObserverBag: @unchecked Sendable {
    private var tokens: [any NSObjectProtocol] = []

    func add(_ token: any NSObjectProtocol) {
        tokens.append(token)
    }

    deinit {
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
    }
}
#endif
