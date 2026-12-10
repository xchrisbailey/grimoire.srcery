import GrimoireCore
import GrimoireShell
import UIKit

/// Applies and reads the persistent iOS Home Screen and App Switcher icon.
@MainActor
final class IOSAppIconApplier: AppIconApplying {
    var currentAlternateIconName: String? {
        UIApplication.shared.alternateIconName
    }

    func apply(_ icon: AppIcon) async throws {
        try await UIApplication.shared.setAlternateIconName(icon.alternateIconName)
    }
}
