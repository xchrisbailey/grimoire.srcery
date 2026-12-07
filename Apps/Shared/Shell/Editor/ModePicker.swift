import GrimoireEditor
import SwiftUI

/// Preview | Raw, at the trailing end of the title bar.
struct ModePicker: View {
    @Binding var mode: EditorMode

    var body: some View {
        Picker("Mode", selection: $mode) {
            Text("Preview").tag(EditorMode.preview)
            Text("Raw").tag(EditorMode.raw)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help(Text("Switch between the styled page and its markdown source (⇧⌘R)"))
    }
}
