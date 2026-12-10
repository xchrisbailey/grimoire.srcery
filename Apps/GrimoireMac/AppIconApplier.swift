import AppKit
import GrimoireCore
import GrimoireShell

/// Applies and tracks the runtime macOS Dock, App Switcher, and About window icon.
@MainActor
final class MacAppIconApplier: AppIconApplying {
    private(set) var currentAlternateIconName: String?

    func apply(_ icon: AppIcon) async throws {
        if icon == .defaultIcon {
            NSApplication.shared.applicationIconImage = nil
            currentAlternateIconName = nil
            return
        }
        guard let image = NSImage(named: icon.previewAssetName) else {
            throw IconError.missingAsset(icon.previewAssetName)
        }
        NSApplication.shared.applicationIconImage = image
        currentAlternateIconName = icon.alternateIconName
    }

    private enum IconError: LocalizedError {
        case missingAsset(String)

        var errorDescription: String? {
            switch self {
            case .missingAsset(let name):
                String(localized: "Couldn’t load the “\(name)” app icon.")
            }
        }
    }
}
