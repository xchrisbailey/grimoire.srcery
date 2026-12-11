#if os(macOS)
import SwiftUI

/// A font size stepper with its value beside it, for Settings › Appearance › Fonts.
struct FontSizeStepper: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        Stepper(value: $value, in: range, step: 0.5) {
            Text("\(value, format: .number.precision(.fractionLength(0...1))) pt")
                .monospacedDigit()
                .frame(minWidth: 44, alignment: .trailing)
        }
        .accessibilityLabel(title)
        .fixedSize()
    }
}
#endif
