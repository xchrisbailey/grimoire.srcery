import Bedrock
import GrimoireCore
import GrimoireEditor
import SwiftUI

@main
struct GrimoireiOSApp: App {
    @State private var controller = PhoneLibraryController()

    init() {
        BrandFont.register()
    }

    var body: some Scene {
        WindowGroup {
            PhoneContentView(controller: controller)
                .environment(controller.library)
                .tint(Colors.primary)
                .bedrockFontSet(.geist)
        }
        .commands {
            PhoneCommands()
        }
    }
}
