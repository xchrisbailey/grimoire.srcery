import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Settings › Appearance › App Icon: lets the writer choose among the four bundled app icons.
struct AppIconPickerSection: View {
    @Environment(AppIconController.self) private var controller
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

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
                AppIconGrid(
                    columnCount: 2,
                    selectedIcon: controller.selectedIcon,
                    onSelect: select)
            } else {
                ViewThatFits(in: .horizontal) {
                    AppIconGrid(
                        columnCount: 4,
                        selectedIcon: controller.selectedIcon,
                        onSelect: select)
                    AppIconGrid(
                        columnCount: 2,
                        selectedIcon: controller.selectedIcon,
                        onSelect: select)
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
    }

    private func select(_ icon: AppIcon) {
        Task {
            await controller.select(icon)
        }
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
