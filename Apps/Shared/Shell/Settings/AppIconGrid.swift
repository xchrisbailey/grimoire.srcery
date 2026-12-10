import Bedrock
import GrimoireCore
import SwiftUI

/// Arranges the app icon tiles in a fixed number of equal-width columns.
struct AppIconGrid: View {
    let columnCount: Int
    let selectedIcon: AppIcon
    let onSelect: (AppIcon) -> Void

    var body: some View {
        if columnCount == 4 {
            HStack(alignment: .top, spacing: Space.s2) {
                ForEach(AppIcon.allCases) { icon in
                    AppIconTile(icon: icon, isSelected: selectedIcon == icon) {
                        onSelect(icon)
                    }
                    .frame(minWidth: 72, maxWidth: .infinity)
                }
            }
        } else {
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: Space.s3, alignment: .top),
                    count: columnCount
                ),
                spacing: Space.s3
            ) {
                ForEach(AppIcon.allCases) { icon in
                    AppIconTile(icon: icon, isSelected: selectedIcon == icon) {
                        onSelect(icon)
                    }
                }
            }
        }
    }
}
