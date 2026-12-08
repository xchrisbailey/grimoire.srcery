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
                Button("Restore Default Fonts") { preferences.resetFonts() }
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
                    sizeStepper(String(localized: "Prose size"), value: $preferences.proseSize, in: 11...28)
                }
                GridRow {
                    Text("Code")
                    FontPicker(
                        title: String(localized: "Code font"), family: $preferences.codeFont,
                        brandFamily: Preferences.defaultCodeFont, monospacedOnly: true
                    )
                    .labelsHidden()
                    sizeStepper(String(localized: "Code size"), value: $preferences.codeSize, in: 10...24)
                }
            }
        }
    }

    private var usesDefaultFonts: Bool {
        preferences.proseFont == Preferences.defaultProseFont && preferences.proseSize == 15.5
            && preferences.codeFont == Preferences.defaultCodeFont && preferences.codeSize == 14
    }

    private func sizeStepper(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        Stepper(value: value, in: range, step: 0.5) {
            Text("\(value.wrappedValue.formatted(.number.precision(.fractionLength(0...1)))) pt")
                .monospacedDigit()
                .frame(minWidth: 44, alignment: .trailing)
        }
        .accessibilityLabel(title)
        .fixedSize()
    }
}
#endif
