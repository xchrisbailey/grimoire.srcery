import Bedrock
import GrimoireCore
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
            Text(Phrase.blankPagePlaceholder.text(in: .plain))
                .bedrockType(.body)
                .foregroundStyle(Colors.textMuted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Colors.bg)
                .tint(Colors.primary)
                .bedrockFontSet(.geist)
        }
    }
}
