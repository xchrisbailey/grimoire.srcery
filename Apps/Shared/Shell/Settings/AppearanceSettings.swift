import Bedrock
import GrimoireCore
import SwiftUI

/// Settings › Appearance: light or dark, the app icon, the fonts, the Theme families, and
/// themes borrowed from VS Code.
struct AppearanceSettings: View {
    var body: some View {
        #if os(macOS)
        AppearanceSettingsContent()
        #else
        ScrollView {
            AppearanceSettingsContent()
        }
        .background(Colors.bg)
        #endif
    }
}

#Preview("Appearance Settings (Light)") {
    AppearanceSettings()
        .background(Colors.bg)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(PreviewAppIconApplier.makeController())
        .environment(Preferences.shared)
        .environment(ThemeLibrary.shared)
        .environment(\.colorScheme, .light)
}

#Preview("Appearance Settings (Dark)") {
    AppearanceSettings()
        .background(Colors.bg)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(PreviewAppIconApplier.makeController(selectedIcon: .linenTome))
        .environment(Preferences.shared)
        .environment(ThemeLibrary.shared)
        .environment(\.colorScheme, .dark)
}
