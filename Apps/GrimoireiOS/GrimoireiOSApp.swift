import Bedrock
import GrimoireEditor
import SwiftUI

/// Placeholder so the shared packages keep compiling for iOS (#17).
@main
struct GrimoireiOSApp: App {
    init() {
        BrandFont.register()
    }

    var body: some Scene {
        WindowGroup {
            Text("A blank page. Type / to cast a block.")
                .bedrockType(.body)
                .foregroundStyle(Colors.textMuted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Colors.bg)
                .tint(Colors.primary)
                .bedrockFontSet(.geist)
        }
    }
}
