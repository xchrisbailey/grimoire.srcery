import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Settings › Appearance › App Icon: lets the writer choose among the four bundled app icons.
struct AppIconPickerSection: View {
    @Environment(AppIconController.self) private var controller
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var requestedIcon: AppIcon?

    private var prefersTwoColumnGrid: Bool {
        dynamicTypeSize.isAccessibilitySize
            || (horizontalSizeClass == .compact && dynamicTypeSize >= .xxLarge)
    }

    var body: some View {
        @Bindable var controller = controller
        VStack(alignment: .leading, spacing: Space.s3) {
            Text("App Icon")
                .bedrockType(.title3)
                .foregroundStyle(Colors.text)

            if prefersTwoColumnGrid {
                grid(columns: 2)
            } else {
                ViewThatFits(in: .horizontal) {
                    grid(columns: 4)
                    grid(columns: 2)
                }
            }

            #if os(macOS)
            Text("Alternate icons apply while Grimoire is running.")
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            #endif
        }
        .alert("Couldn’t Change App Icon", item: $controller.lastError) { _ in
        } message: { message in
            Text(message)
        }
        .task(id: requestedIcon) {
            guard let requestedIcon else { return }
            await controller.select(requestedIcon)
            if self.requestedIcon == requestedIcon { self.requestedIcon = nil }
        }
    }

    private func grid(columns: Int) -> some View {
        AppIconGrid(
            columnCount: columns,
            selectedIcon: controller.selectedIcon,
            onSelect: select)
    }

    /// Taps only record the latest choice; one task runs it, so rapid taps can't overlap.
    private func select(_ icon: AppIcon) {
        requestedIcon = icon
    }
}

#Preview("App Icon Picker (Light)") {
    AppIconPickerSection()
        .padding(Space.s5)
        .background(Colors.bg)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(PreviewAppIconApplier.makeController())
        .environment(\.colorScheme, .light)
}

#Preview("App Icon Picker (Dark)") {
    AppIconPickerSection()
        .padding(Space.s5)
        .background(Colors.bg)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(PreviewAppIconApplier.makeController(selectedIcon: .obsidianSpine))
        .environment(\.colorScheme, .dark)
}
