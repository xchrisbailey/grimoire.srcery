import UIKit

/// Abstracts `UIApplication` background task lifetime so scene suspension can be tested
/// deterministically without relying on system expiration timers.
@MainActor
protocol BackgroundTaskManaging {
    func beginBackgroundTask(
        withName taskName: String?,
        expirationHandler handler: (@MainActor @Sendable () -> Void)?
    ) -> UIBackgroundTaskIdentifier

    func endBackgroundTask(_ identifier: UIBackgroundTaskIdentifier)
}
