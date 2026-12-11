import Sparkle

/// Hears from Sparkle when an update cycle, started by the user or not, is over.
final class UpdateCycleObserver: NSObject, SPUUpdaterDelegate {
    @MainActor var onFinish: () -> Void = {}

    func updater(
        _ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?
    ) {
        Task { @MainActor in onFinish() }
    }
}
