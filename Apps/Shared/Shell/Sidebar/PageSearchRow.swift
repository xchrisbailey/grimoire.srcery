import Bedrock
import GrimoireCore
import SwiftUI

/// One matching page row in the iOS sidebar's Pages search scope.
struct PageSearchRow: View {
    let document: IndexedDocument

    var body: some View {
        HStack(spacing: Space.s2) {
            Label {
                VStack(alignment: .leading, spacing: Space.s0) {
                    Text(document.name)
                        .bedrockType(.callout)
                        .foregroundStyle(Colors.text)
                        .lineLimit(1)
                    Text(document.path)
                        .bedrockType(.caption)
                        .foregroundStyle(Colors.textMuted)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            } icon: {
                Image(systemName: "doc.text")
                    .foregroundStyle(Colors.textMuted)
            }
            if !document.isDownloaded {
                Spacer(minLength: Space.s1)
                Image(systemName: "icloud.and.arrow.down")
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
                    .accessibilityLabel(Text("Not downloaded"))
                    .help(Text("Not downloaded"))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }
}

#Preview("Page Search Row (Light)") {
    PageSearchRow(
        document: IndexedDocument(
            url: URL(filePath: "/tmp/notes/potions/felix.md"),
            name: "felix",
            path: "notes/potions/felix.md")
    )
    .padding()
    .background(Colors.bg)
    .environment(\.colorScheme, .light)
}

#Preview("Page Search Row (Dark)") {
    PageSearchRow(
        document: IndexedDocument(
            url: URL(filePath: "/tmp/notes/potions/felix.md"),
            name: "felix",
            path: "notes/potions/felix.md",
            isDownloaded: false)
    )
    .padding()
    .background(Colors.bg)
    .environment(\.colorScheme, .dark)
}
