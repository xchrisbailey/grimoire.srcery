import Bedrock
import GrimoireShell
import SwiftUI

/// One command, page, or heading row inside the iPhone command palette sheet.
struct PhonePaletteRow: View {
    let item: PaletteItem
    let isSelected: Bool
    let action: () -> Void

    @ScaledMetric private var iconSize: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s2) {
                if let icon = item.icon {
                    Image(systemName: icon)
                        .foregroundStyle(isSelected ? Colors.primaryText : Colors.textMuted)
                        .frame(width: iconSize, height: iconSize)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Space.s0) {
                    Text(item.title)
                        .bedrockType(.body)
                        .foregroundStyle(isSelected ? Colors.primaryText : Colors.text)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                            .truncationMode(.head)
                    }
                }
                .padding(.leading, CGFloat(item.indent) * Space.s3)
                Spacer(minLength: Space.s2)
                if !item.shortcut.isEmpty {
                    Text(item.shortcut)
                        .bedrockType(.caption.numeric)
                        .foregroundStyle(Colors.textMuted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(isSelected ? Colors.primarySubtle : Colors.bg)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("Palette Row (Light)") {
    List {
        PhonePaletteRow(
            item: PaletteItem(
                id: "view.raw",
                title: "Show Raw Source",
                subtitle: "Switch editor mode",
                shortcut: "⇧⌘R",
                icon: "chevron.left.forwardslash.chevron.right",
                perform: {}),
            isSelected: false,
            action: {})
        PhonePaletteRow(
            item: PaletteItem(
                id: "spell.h2",
                title: "Insert Heading 2",
                shortcut: "##",
                icon: "textformat.size",
                perform: {}),
            isSelected: true,
            action: {})
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .background(Colors.bg)
    .environment(\.colorScheme, .light)
}

#Preview("Palette Row (Dark)") {
    List {
        PhonePaletteRow(
            item: PaletteItem(
                id: "view.raw",
                title: "Show Raw Source",
                subtitle: "Switch editor mode",
                shortcut: "⇧⌘R",
                icon: "chevron.left.forwardslash.chevron.right",
                perform: {}),
            isSelected: false,
            action: {})
        PhonePaletteRow(
            item: PaletteItem(
                id: "spell.h2",
                title: "Insert Heading 2",
                shortcut: "##",
                icon: "textformat.size",
                perform: {}),
            isSelected: true,
            action: {})
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .background(Colors.bg)
    .environment(\.colorScheme, .dark)
}
