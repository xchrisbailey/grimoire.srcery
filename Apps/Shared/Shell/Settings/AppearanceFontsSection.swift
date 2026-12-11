#if os(macOS)
import Bedrock
import GrimoireCore
import SwiftUI

/// Settings › Appearance › Fonts (macOS only; iPhone follows Dynamic Type).
struct AppearanceFontsSection: View {
    @Bindable var preferences: Preferences

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            HStack(alignment: .firstTextBaseline) {
                Text("Fonts")
                    .bedrockType(.title3)
                Spacer()
                Button("Restore Default Fonts", action: preferences.resetFonts)
                    .disabled(usesDefaultFonts)
            }
            Grid(alignment: .leading, horizontalSpacing: Space.s3, verticalSpacing: Space.s2) {
                GridRow {
                    Text("Prose")
                        .gridColumnAlignment(.trailing)
                    FontPicker(
                        title: String(localized: "Prose font"), family: $preferences.proseFont,
                        brandFamily: Preferences.defaultProseFont, monospacedOnly: false
                    )
                    .labelsHidden()
                    FontSizeStepper(
                        title: String(localized: "Prose size"), value: $preferences.proseSize, range: 11...28)
                }
                GridRow {
                    Text("Code")
                    FontPicker(
                        title: String(localized: "Code font"), family: $preferences.codeFont,
                        brandFamily: Preferences.defaultCodeFont, monospacedOnly: true
                    )
                    .labelsHidden()
                    FontSizeStepper(
                        title: String(localized: "Code size"), value: $preferences.codeSize, range: 10...24)
                }
            }
        }
    }

    private var usesDefaultFonts: Bool {
        preferences.proseFont == Preferences.defaultProseFont && preferences.proseSize == 15.5
            && preferences.codeFont == Preferences.defaultCodeFont && preferences.codeSize == 14
    }
}
#endif
