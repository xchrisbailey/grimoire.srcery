import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The project's icon, in the colour the project is being given.
struct ProjectIconPicker: View {
    @Binding var selectedIcon: String
    let selectedColor: ProjectColor

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("Icon")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: Space.s2)], spacing: Space.s2) {
                ForEach(ProjectAppearance.icons) { icon in
                    let isSelected = selectedIcon == icon.symbol
                    Button(icon.label, systemImage: icon.symbol) {
                        selectedIcon = icon.symbol
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(
                        isSelected
                            ? AnyShapeStyle(Color.brand(selectedColor.brandRole)) : AnyShapeStyle(Colors.textMuted)
                    )
                    .background(
                        isSelected ? Colors.bgSubtle : Colors.bgSurface,
                        in: .rect(cornerRadius: Radius.md)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.md)
                            .strokeBorder(isSelected ? Colors.primary : Colors.border, lineWidth: isSelected ? 2 : 1)
                    }
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }
}
