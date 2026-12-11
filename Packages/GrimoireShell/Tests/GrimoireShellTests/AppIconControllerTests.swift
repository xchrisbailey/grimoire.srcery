import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor
private final class FakeAppIconApplier: AppIconApplying {
    var currentAlternateIconName: String?
    var appliedIcons: [AppIcon] = []
    var appliedAlternateNames: [String?] = []
    var nextError: Error?

    init(currentAlternateIconName: String? = nil) {
        self.currentAlternateIconName = currentAlternateIconName
    }

    func apply(_ icon: AppIcon) async throws {
        if let error = nextError {
            throw error
        }
        appliedIcons.append(icon)
        appliedAlternateNames.append(icon.alternateIconName)
        currentAlternateIconName = icon.alternateIconName
    }
}

/// Records how changes overlap: the first icon takes a while, the second is immediate.
@MainActor
private final class PausingAppIconApplier: AppIconApplying {
    var currentAlternateIconName: String?
    var appliedIcons: [AppIcon] = []
    var delays: [AppIcon: Duration] = [:]
    private(set) var applyCount = 0

    func apply(_ icon: AppIcon) async throws {
        applyCount += 1
        if let delay = delays[icon] { try? await Task.sleep(for: delay) }
        appliedIcons.append(icon)
        currentAlternateIconName = icon.alternateIconName
    }
}

private enum FakeIconError: LocalizedError {
    case rejected

    var errorDescription: String? {
        switch self {
        case .rejected: "The system rejected the icon change."
        }
    }
}

@MainActor @Suite struct AppIconControllerTests {
    @Test func selectingEachIconAppliesAndPersistsIt() async {
        let defaults = TestDefaults()
        let preferences = Preferences(defaults: defaults)
        let applier = FakeAppIconApplier()
        let controller = AppIconController(preferences: preferences, applier: applier)

        #expect(controller.selectedIcon == .inkTome)
        #expect(controller.lastError == nil)

        await controller.select(.linenTome)
        #expect(controller.selectedIcon == .linenTome)
        #expect(preferences.appIcon == .linenTome)
        #expect(applier.currentAlternateIconName == "LinenTome")

        await controller.select(.obsidianSpine)
        #expect(controller.selectedIcon == .obsidianSpine)
        #expect(preferences.appIcon == .obsidianSpine)
        #expect(applier.currentAlternateIconName == "ObsidianSpine")

        await controller.select(.openFolio)
        #expect(controller.selectedIcon == .openFolio)
        #expect(preferences.appIcon == .openFolio)
        #expect(applier.currentAlternateIconName == "OpenFolio")

        await controller.select(.inkTome)
        #expect(controller.selectedIcon == .inkTome)
        #expect(preferences.appIcon == .inkTome)
        #expect(applier.currentAlternateIconName == nil)

        #expect(applier.appliedIcons == [.linenTome, .obsidianSpine, .openFolio, .inkTome])
        #expect(applier.appliedAlternateNames == ["LinenTome", "ObsidianSpine", "OpenFolio", nil])
    }

    @Test func overlappingSelectionsRunInOrderSoTheLastTapWins() async throws {
        let preferences = Preferences(defaults: TestDefaults())
        let applier = PausingAppIconApplier()
        applier.delays = [.linenTome: .milliseconds(40)]
        let controller = AppIconController(preferences: preferences, applier: applier)

        let first = Task { await controller.select(.linenTome) }
        try await until { applier.applyCount == 1 }
        let second = Task { await controller.select(.obsidianSpine) }
        await first.value
        await second.value

        #expect(applier.appliedIcons == [.linenTome, .obsidianSpine])
        #expect(controller.selectedIcon == .obsidianSpine)
        #expect(preferences.appIcon == .obsidianSpine)
        #expect(controller.lastError == nil)
    }

    @Test func reselectingActiveIconIsIdempotentNoOp() async {
        let preferences = Preferences(defaults: TestDefaults())
        preferences.appIcon = .linenTome
        let applier = FakeAppIconApplier(currentAlternateIconName: "LinenTome")
        let controller = AppIconController(preferences: preferences, applier: applier)

        await controller.select(.linenTome)
        #expect(applier.appliedIcons.isEmpty)
        #expect(controller.selectedIcon == .linenTome)
        #expect(controller.lastError == nil)
    }

    @Test func restoreOnLaunchAppliesSavedAlternateIconAndSkipsDefault() async {
        let defaultPrefs = Preferences(defaults: TestDefaults())
        let defaultApplier = FakeAppIconApplier()
        let defaultController = AppIconController(preferences: defaultPrefs, applier: defaultApplier)

        await defaultController.restoreOnLaunch()
        #expect(defaultApplier.appliedIcons.isEmpty)
        #expect(defaultController.selectedIcon == .inkTome)

        let alternatePrefs = Preferences(defaults: TestDefaults())
        alternatePrefs.appIcon = .obsidianSpine
        let alternateApplier = FakeAppIconApplier()
        let alternateController = AppIconController(preferences: alternatePrefs, applier: alternateApplier)

        await alternateController.restoreOnLaunch()
        #expect(alternateApplier.appliedIcons == [.obsidianSpine])
        #expect(alternateApplier.currentAlternateIconName == "ObsidianSpine")
        #expect(alternateController.selectedIcon == .obsidianSpine)

        // Calling restoreOnLaunch again when already active is a no-op.
        await alternateController.restoreOnLaunch()
        #expect(alternateApplier.appliedIcons == [.obsidianSpine])
    }

    @Test func reconcileWithSystemUpdatesSelectionAndPreferencesToMatchSystemState() {
        let preferences = Preferences(defaults: TestDefaults())
        preferences.appIcon = .linenTome
        let applier = FakeAppIconApplier(currentAlternateIconName: "OpenFolio")
        let controller = AppIconController(preferences: preferences, applier: applier)

        controller.reconcileWithSystem()
        #expect(controller.selectedIcon == .openFolio)
        #expect(preferences.appIcon == .openFolio)
        #expect(applier.appliedIcons.isEmpty)

        // Unknown or nil system name reconciles back to .inkTome.
        applier.currentAlternateIconName = "LegacyRemovedIcon"
        controller.reconcileWithSystem()
        #expect(controller.selectedIcon == .inkTome)
        #expect(preferences.appIcon == .inkTome)
    }

    @Test func failedSelectionRollsBackSelectionAndPublishesError() async {
        let preferences = Preferences(defaults: TestDefaults())
        preferences.appIcon = .linenTome
        let applier = FakeAppIconApplier(currentAlternateIconName: "LinenTome")
        let controller = AppIconController(preferences: preferences, applier: applier)

        applier.nextError = FakeIconError.rejected
        await controller.select(.obsidianSpine)

        #expect(controller.selectedIcon == .linenTome)
        #expect(preferences.appIcon == .linenTome)
        #expect(applier.currentAlternateIconName == "LinenTome")
        #expect(controller.lastError == FakeIconError.rejected.localizedDescription)

        // A subsequent successful selection clears lastError.
        applier.nextError = nil
        await controller.select(.openFolio)
        #expect(controller.selectedIcon == .openFolio)
        #expect(preferences.appIcon == .openFolio)
        #expect(controller.lastError == nil)
    }

    @Test func failedLaunchRestorationRollsBackSelectionToSystemStateAndPublishesError() async {
        let preferences = Preferences(defaults: TestDefaults())
        preferences.appIcon = .obsidianSpine
        let applier = FakeAppIconApplier(currentAlternateIconName: nil)
        applier.nextError = FakeIconError.rejected
        let controller = AppIconController(preferences: preferences, applier: applier)

        await controller.restoreOnLaunch()
        #expect(controller.selectedIcon == .inkTome)
        #expect(controller.lastError == FakeIconError.rejected.localizedDescription)
    }

    @Test func resetToDefaultAppliesInkTomeAndIsIdempotentWhenAlreadyDefault() async {
        let preferences = Preferences(defaults: TestDefaults())
        preferences.appIcon = .openFolio
        let applier = FakeAppIconApplier(currentAlternateIconName: "OpenFolio")
        let controller = AppIconController(preferences: preferences, applier: applier)

        await controller.resetToDefault()
        #expect(controller.selectedIcon == .inkTome)
        #expect(preferences.appIcon == .inkTome)
        #expect(applier.appliedIcons == [.inkTome])

        // Resetting again when already default is a no-op.
        await controller.resetToDefault()
        #expect(applier.appliedIcons == [.inkTome])

        // If resetToDefault fails after preferences were reset, both selection and preference roll back.
        await controller.select(.linenTome)
        preferences.appIcon = .inkTome
        applier.nextError = FakeIconError.rejected
        await controller.resetToDefault()
        #expect(controller.selectedIcon == .linenTome)
        #expect(preferences.appIcon == .linenTome)
        #expect(controller.lastError == FakeIconError.rejected.localizedDescription)
    }
}
