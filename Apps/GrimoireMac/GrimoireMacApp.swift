import AppKit
import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import GrimoireShell
import SwiftUI

@main
struct GrimoireMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let library = ExternalOpens.shared.library
    @State private var appIconController = AppIconController(
        preferences: .shared,
        applier: MacAppIconApplier())
    @Environment(\.openWindow) private var openWindow
    @State private var updater = AppUpdater()

    init() {
        BrandFont.register()
        DiagnosticReporter.start()
    }

    var body: some Scene {
        // `ExternalOpens` opens windows for files from Finder. Those opens can arrive before
        // any window appears, so the action is handed over here in the scene body rather than
        // from a window's `onChange(of: scenePhase)`, which would run too late to open the window.
        // swiftlint:disable:next redundant_discardable_let
        let _ = ExternalOpens.shared.openWindow = { openWindow(id: "project") }
        WindowGroup(id: "project") {
            ContentView()
                .environment(library)
                .environment(appIconController)
                .environment(Preferences.shared)
                .environment(ThemeLibrary.shared)
                .environment(IntelligenceService.shared)
                .tint(Colors.primary)
                .bedrockFontSet(.geist)
                .task(restoreAppIcon)
        }
        // Files from Finder are routed by `ExternalOpens`; SwiftUI would open a window for each.
        .handlesExternalEvents(matching: [])
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Grimoire") { AboutPanel.show() }
            }
            UpdateCommands(updater: updater)
            TextEditingCommands()
            GrimoireCommands()
            DiagnosticCommands()
        }
        Settings {
            SettingsView()
                .environment(library)
                .environment(appIconController)
                .environment(Preferences.shared)
                .environment(ThemeLibrary.shared)
                .environment(IntelligenceService.shared)
                .tint(Colors.primary)
                .bedrockFontSet(.geist)
                .task(restoreAppIcon)
        }
    }

    @Sendable
    private func restoreAppIcon() async {
        await appIconController.restoreOnLaunch()
    }
}

/// The About box, with the brand's credit line.
@MainActor
enum AboutPanel {
    static func show() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let line = Phrase.aboutLine(version: version, in: Preferences.shared.wording)
        NSApplication.shared.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(
                string: line,
                attributes: [
                    .font: BrandFont.ctFont(.metadata),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ]),
            .init(rawValue: "Copyright"): "",
        ])
    }
}
