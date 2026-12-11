import Bedrock
import SwiftUI

/// The folder's content template choices, side by side or stacked when the sheet is narrow.
struct TemplateChoiceButtons: View {
    let inherit: () -> Void
    let chooseExisting: () -> Void
    /// Creating one is a Mac-only convenience; iPhone picks an existing file.
    var create: (() -> Void)?
    let noTemplate: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s2) { buttons }
            VStack(alignment: .leading, spacing: Space.s2) { buttons }
        }
    }

    @ViewBuilder private var buttons: some View {
        Button("Inherit", action: inherit)
        Menu("Use a template") {
            Button("Choose Existing File…", action: chooseExisting)
            #if os(macOS)
            if let create { Button("Create Template…", action: create) }
            #endif
        }
        Button("No template", action: noTemplate)
    }
}
