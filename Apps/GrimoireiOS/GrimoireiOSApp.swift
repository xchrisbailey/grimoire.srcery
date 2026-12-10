import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

@main
struct GrimoireiOSApp: App {
    @State private var controller = PhoneLibraryController()
    @State private var appIconController = AppIconController(
        preferences: .shared,
        applier: IOSAppIconApplier())

    init() {
        BrandFont.register()
    }

    var body: some Scene {
        WindowGroup {
            PhoneContentView(controller: controller)
                .environment(controller.library)
                .environment(appIconController)
                .tint(Colors.primary)
                .bedrockFontSet(.geist)
                .task(reconcileAppIcon)
        }
        .commands {
            PhoneCommands()
        }
    }

    @Sendable
    private func reconcileAppIcon() async {
        appIconController.reconcileWithSystem()
    }
}
