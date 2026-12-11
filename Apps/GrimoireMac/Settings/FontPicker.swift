import AppKit
import CoreText
import SwiftUI

/// A font family menu: the brand font first, then everything installed.
struct FontPicker: View {
    let title: String
    @Binding var family: String
    let brandFamily: String
    let monospacedOnly: Bool

    /// Installed families, loaded once per mode rather than enumerated during `body`.
    @State private var installed: [String] = []

    var body: some View {
        Picker(title, selection: $family) {
            Text(brandFamily).tag(brandFamily)
            Divider()
            ForEach(installed, id: \.self) { name in
                Text(name).tag(name)
            }
        }
        .task(id: monospacedOnly) {
            installed = await Self.families(monospaced: monospacedOnly, excluding: brandFamily)
        }
    }

    /// Installed families, monospaced ones only for code, read off the main actor because
    /// enumerating and probing every font is slow.
    static func families(monospaced: Bool, excluding brandFamily: String) async -> [String] {
        let listed = await Task.detached(priority: .userInitiated) {
            let names = CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? []
            guard monospaced else { return names }
            return names.filter { name in
                let font = CTFontCreateWithName(name as CFString, 12, nil)
                return CTFontGetSymbolicTraits(font).contains(.traitMonoSpace)
            }
        }.value
        return listed.filter { $0 != brandFamily }
    }
}
