import Bedrock
import GrimoireCore
import SwiftUI

/// The project's colour, named as well as shown when colour alone can't tell them apart.
struct ProjectColorPicker: View {
    @Binding var selectedColor: ProjectColor

    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @ScaledMetric(relativeTo: .body) private var swatchSize: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("Colour")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            LazyVGrid(
                columns: [
                    GridItem(.adaptive(minimum: differentiateWithoutColor ? 76 : 44), spacing: Space.s2)
                ],
                spacing: Space.s2
            ) {
                ForEach(ProjectColor.allCases, id: \.self) { color in
                    let isSelected = selectedColor == color
                    // The ring sits outside the swatch, so it grows with the swatch instead
                    // of closing in on it at large text sizes.
                    let ringSize = swatchSize + Space.s2
                    Button {
                        selectedColor = color
                    } label: {
                        VStack(spacing: Space.s1) {
                            ZStack {
                                Circle()
                                    .fill(Color.brand(color.brandRole))
                                    .frame(width: swatchSize, height: swatchSize)
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .bedrockType(.caption)
                                        .bold()
                                        .foregroundStyle(Colors.onPrimary)
                                }
                            }
                            .frame(width: max(44, ringSize), height: max(44, ringSize))
                            .overlay {
                                if isSelected {
                                    Circle()
                                        .strokeBorder(Colors.primary, lineWidth: 2)
                                        .frame(width: ringSize, height: ringSize)
                                }
                            }
                            if differentiateWithoutColor {
                                Text(color.displayName)
                                    .bedrockType(.caption)
                                    .foregroundStyle(Colors.textMuted)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(color.displayName))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }
}
