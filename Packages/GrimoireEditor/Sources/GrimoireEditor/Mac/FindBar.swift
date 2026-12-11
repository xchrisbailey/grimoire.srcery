#if os(macOS)
import Bedrock
import GrimoireCore
import SwiftUI

/// The find and replace bar above the editor: ⌘F to find, ⌥⌘F to replace, ↩ for the
/// next match, ⇧↩ for the previous, esc to close.
public struct FindBar: View {
    @Bindable var proxy: EditorProxy
    @FocusState private var findFocused: Bool

    public init(proxy: EditorProxy) {
        self.proxy = proxy
    }

    public var body: some View {
        VStack(spacing: Space.s2) {
            HStack(spacing: Space.s2) {
                TextField("Find", text: $proxy.findQuery)
                    .textFieldStyle(.roundedBorder)
                    .focused($findFocused)
                    .onSubmit {
                        if NSEvent.modifierFlags.contains(.shift) { proxy.findPrevious() } else { proxy.findNext() }
                    }
                    .frame(minWidth: 180)
                FindOptionToggle(
                    label: "Aa", isOn: $proxy.caseSensitive, help: String(localized: "Match case"))
                FindOptionToggle(
                    label: ".*", isOn: $proxy.regex, help: String(localized: "Regular expression"))
                FindOptionToggle(
                    label: "W", isOn: $proxy.wholeWord, help: String(localized: "Whole words"))
                Text(status)
                    .bedrockType(.caption.numeric)
                    .foregroundStyle(proxy.search.isInvalid ? Colors.dangerText : Colors.textMuted)
                    .frame(minWidth: 70, alignment: .trailing)
                Button("Previous", systemImage: "chevron.up", action: proxy.findPrevious)
                    .labelStyle(.iconOnly)
                    .help(Text("Previous match (⇧⌘G)"))
                Button("Next", systemImage: "chevron.down", action: proxy.findNext)
                    .labelStyle(.iconOnly)
                    .help(Text("Next match (⌘G)"))
                Button("Done", action: proxy.hideFind)
            }
            if proxy.showsReplace {
                HStack(spacing: Space.s2) {
                    TextField("Replace", text: $proxy.replacement)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { proxy.replaceCurrent() }
                        .frame(minWidth: 180)
                    Button("Replace", action: proxy.replaceCurrent)
                        .disabled(proxy.matchCount == 0)
                    Button("Replace All", action: proxy.replaceAll)
                        .disabled(proxy.matchCount == 0)
                    Spacer()
                }
            }
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.horizontal, Space.s4)
        .padding(.vertical, Space.s2)
        .background(Colors.bgSurface)
        .overlay(alignment: .bottom) { Divider() }
        .onKeyPress(.escape) {
            proxy.hideFind()
            return .handled
        }
        .onChange(of: proxy.findFocusRequest, initial: true) { findFocused = true }
    }

    private var status: String {
        if proxy.search.isInvalid { return String(localized: "Invalid pattern") }
        guard !proxy.findQuery.isEmpty else { return "" }
        guard proxy.matchCount > 0 else { return String(localized: "No matches") }
        if let current = proxy.currentMatch { return String(localized: "\(current + 1) of \(proxy.matchCount)") }
        return CountText.matches(proxy.matchCount)
    }
}
#endif
