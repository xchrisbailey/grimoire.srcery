import Foundation
import GrimoireCore
import Observation

/// Platform-specific applier for changing the app icon at runtime.
@MainActor
public protocol AppIconApplying {
    /// The currently active alternate icon name reported by the platform, or `nil` for the default icon.
    var currentAlternateIconName: String? { get }
    /// Applies `icon` on the active platform.
    func apply(_ icon: AppIcon) async throws
}

/// Coordinates app icon selection, local persistence, launch restoration, and error rollback.
@MainActor @Observable
public final class AppIconController {
    public private(set) var selectedIcon: AppIcon
    public var lastError: String?

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let applier: any AppIconApplying
    @ObservationIgnored private var lastSelection: Task<Void, Never>?
    @ObservationIgnored private var selectionGeneration = 0

    public init(preferences: Preferences, applier: any AppIconApplying) {
        self.preferences = preferences
        self.applier = applier
        self.selectedIcon = preferences.appIcon
    }

    /// Applies `icon` via the platform applier and persists the choice on success.
    ///
    /// Selections run one at a time, in the order they were asked for, so a slow earlier
    /// change can't land after a later one and roll its selection back. The check that the
    /// icon differs from the current one happens when the change runs, not when it's requested.
    public func select(_ icon: AppIcon) async {
        selectionGeneration += 1
        let generation = selectionGeneration
        let previous = lastSelection
        let selection = Task { @MainActor [weak self] in
            await previous?.value
            await self?.performSelection(icon)
        }
        lastSelection = selection
        await selection.value
        // Release the finished chain once no later selection is waiting on it.
        if generation == selectionGeneration { lastSelection = nil }
    }

    private func performSelection(_ icon: AppIcon) async {
        guard icon != selectedIcon else { return }
        let previous = selectedIcon
        lastError = nil
        do {
            try await applier.apply(icon)
            selectedIcon = icon
            preferences.appIcon = icon
        } catch {
            selectedIcon = previous
            if preferences.appIcon != previous {
                preferences.appIcon = previous
            }
            lastError = error.localizedDescription
        }
    }

    /// Re-applies a saved alternate icon on launch, leaving the default icon untouched.
    public func restoreOnLaunch() async {
        let saved = preferences.appIcon
        selectedIcon = saved
        guard saved != .defaultIcon, applier.currentAlternateIconName != saved.alternateIconName else {
            return
        }
        lastError = nil
        do {
            try await applier.apply(saved)
        } catch {
            selectedIcon = AppIcon(alternateIconName: applier.currentAlternateIconName)
            lastError = error.localizedDescription
        }
    }

    /// Reconciles `selectedIcon` and persisted preference with the platform's active icon state.
    public func reconcileWithSystem() {
        let systemIcon = AppIcon(alternateIconName: applier.currentAlternateIconName)
        if selectedIcon != systemIcon {
            selectedIcon = systemIcon
        }
        if preferences.appIcon != systemIcon {
            preferences.appIcon = systemIcon
        }
    }

    /// Resets the active app icon back to `.inkTome`.
    public func resetToDefault() async {
        await select(.defaultIcon)
    }
}
