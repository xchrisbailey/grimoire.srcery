#if DEBUG
import Foundation
import GrimoireCore
import GrimoireShell

/// No-op `AppIconApplying` implementation and controller factory for Xcode previews.
@MainActor
final class PreviewAppIconApplier: AppIconApplying {
    private(set) var currentAlternateIconName: String?

    init(currentAlternateIconName: String? = nil) {
        self.currentAlternateIconName = currentAlternateIconName
    }

    func apply(_ icon: AppIcon) async throws {
        currentAlternateIconName = icon.alternateIconName
    }

    /// Creates an isolated `AppIconController` that never mutates `UserDefaults.standard`.
    static func makeController(selectedIcon: AppIcon = .inkTome) -> AppIconController {
        let suiteName = "computer.srcery.grimoire.preview.app-icon.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defaults.removePersistentDomain(forName: suiteName)
        let preferences = Preferences(defaults: defaults)
        preferences.appIcon = selectedIcon
        return AppIconController(
            preferences: preferences,
            applier: PreviewAppIconApplier(currentAlternateIconName: selectedIcon.alternateIconName))
    }
}
#endif
