import Bedrock
import GrimoireShell
import SwiftUI

/// The search field at the top of the iPhone command palette sheet.
struct PhonePaletteSearchField: View {
    let prompt: String
    @Binding var query: String
    @FocusState.Binding var focused: Bool
    let onSubmit: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: Space.s2) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Colors.textMuted)
                .accessibilityHidden(true)
            TextField(prompt, text: $query)
                .textFieldStyle(.plain)
                .bedrockType(.body)
                .focused($focused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(onSubmit)
                .onKeyPress(.upArrow) {
                    onMoveUp()
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    onMoveDown()
                    return .handled
                }
                .onKeyPress(.escape) {
                    onClose()
                    return .handled
                }
            if !query.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill", action: clearQuery)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Colors.textMuted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
        }
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s2)
        .background(Colors.bgSubtle, in: .rect(cornerRadius: Radius.md))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.md)
                .strokeBorder(Colors.border)
        }
        .padding(.horizontal, Space.s4)
        .padding(.vertical, Space.s2)
    }

    private func clearQuery() {
        query = ""
        focused = true
    }
}

#Preview("Palette Search Field (Light)") {
    @Previewable @State var query = "heading"
    @Previewable @FocusState var focused: Bool
    PhonePaletteSearchField(
        prompt: "Type a command",
        query: $query,
        focused: $focused,
        onSubmit: {},
        onMoveUp: {},
        onMoveDown: {},
        onClose: {}
    )
    .background(Colors.bg)
    .environment(\.colorScheme, .light)
}

#Preview("Palette Search Field (Dark)") {
    @Previewable @State var query = ""
    @Previewable @FocusState var focused: Bool
    PhonePaletteSearchField(
        prompt: "Type a command",
        query: $query,
        focused: $focused,
        onSubmit: {},
        onMoveUp: {},
        onMoveDown: {},
        onClose: {}
    )
    .background(Colors.bg)
    .environment(\.colorScheme, .dark)
}
