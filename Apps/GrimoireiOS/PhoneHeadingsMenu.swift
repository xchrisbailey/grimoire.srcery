import GrimoireShell
import SwiftUI

/// The page title menu listing the open document's headings and jumping to the chosen one.
struct PhoneHeadingsMenu: View {
    let window: WindowState

    var body: some View {
        if window.document != nil {
            let headings = window.headings
            if headings.isEmpty {
                Button("No Headings", action: noAction)
                    .disabled(true)
            } else {
                ForEach(headings) { heading in
                    Button {
                        jump(to: heading)
                    } label: {
                        Text(heading.title.isEmpty ? String(localized: "Untitled Heading") : heading.title)
                        Text(String(repeating: "#", count: heading.level))
                    }
                    .accessibilityLabel(Text(heading.spokenTitle))
                }
            }
        }
    }

    private func jump(to heading: DocumentHeading) {
        window.reveal(NSRange(location: heading.offset, length: 0))
    }

    private func noAction() {}
}
