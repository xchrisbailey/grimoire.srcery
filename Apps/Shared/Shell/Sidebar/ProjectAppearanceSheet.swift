import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// Lets the writer change a project's name, icon, and colour from the sidebar menu,
/// syncing changes across Mac and iPhone.
struct ProjectAppearanceSheet: View {
    let project: Project
    let onSave: (String, String, ProjectColor) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @ScaledMetric(relativeTo: .body) private var swatchSize: CGFloat = 28
    @State private var name: String
    @State private var selectedIcon: String
    @State private var selectedColor: ProjectColor

    init(project: Project, onSave: @escaping (String, String, ProjectColor) -> Void) {
        self.project = project
        self.onSave = onSave
        _name = State(initialValue: project.name)
        _selectedIcon = State(initialValue: project.icon)
        _selectedColor = State(initialValue: project.color)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s5) {
                    previewCard
                    nameSection
                    iconSection
                    colorSection
                }
                .padding(Space.s4)
            }
            .background(Colors.bg)
            .navigationTitle("Edit Project")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel, action: cancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmedName.isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, idealWidth: 420, minHeight: 420)
        #endif
    }

    private var previewCard: some View {
        HStack(spacing: Space.s3) {
            Image(systemName: selectedIcon)
                .bedrockType(.title2)
                .foregroundStyle(Color.brand(selectedColor.brandRole))
                .accessibilityHidden(true)
            Text(trimmedName.isEmpty ? project.name : trimmedName)
                .bedrockType(.title3)
                .foregroundStyle(Colors.text)
                .lineLimit(1)
            Spacer(minLength: Space.s0)
        }
        .padding(Space.s3)
        .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.md))
        .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Colors.border) }
        .accessibilityElement(children: .combine)
    }

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("Name")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            TextField("Project Name", text: $name)
                .textFieldStyle(.plain)
                .bedrockType(.body)
                .padding(.horizontal, Space.s3)
                .padding(.vertical, Space.s2)
                .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.md))
                .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Colors.borderStrong) }
        }
    }

    private var iconSection: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("Icon")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: Space.s2)], spacing: Space.s2) {
                ForEach(ProjectAppearance.icons) { icon in
                    let isSelected = selectedIcon == icon.symbol
                    Button(icon.label, systemImage: icon.symbol) {
                        selectIcon(icon.symbol)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(
                        isSelected ? Color.brand(selectedColor.brandRole) : Colors.textMuted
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

    private var colorSection: some View {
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
                        selectColor(color)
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

    private func selectIcon(_ symbol: String) {
        selectedIcon = symbol
    }

    private func selectColor(_ color: ProjectColor) {
        selectedColor = color
    }

    private func cancel() {
        dismiss()
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        onSave(trimmedName, selectedIcon, selectedColor)
        dismiss()
    }
}

#Preview("Edit Project (Light)") {
    ProjectAppearanceSheet(
        project: Project(name: "Novel", icon: "sparkles", color: .lavender),
        onSave: { _, _, _ in }
    )
    .preferredColorScheme(.light)
}

#Preview("Edit Project (Dark)") {
    ProjectAppearanceSheet(
        project: Project(name: "Field Notes", icon: "book.closed", color: .callout),
        onSave: { _, _, _ in }
    )
    .preferredColorScheme(.dark)
}
