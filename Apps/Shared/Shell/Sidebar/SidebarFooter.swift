import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The foot of the sidebar: adding a folder, and on the Mac, Settings.
struct SidebarFooter: View {
    let window: WindowState

    var body: some View {
        HStack {
            Button(action: requestFolders) {
                Label(Phrase.addFolder.text(in: window.wording), systemImage: "plus")
                    .bedrockType(.callout)
                    #if os(iOS)
                .frame(minHeight: 44)
                .contentShape(.rect)
                    #endif
            }
            .buttonStyle(.plain)
            .foregroundStyle(Colors.textMuted)
            #if os(macOS)
            Spacer()
            SettingsLink {
                Label("Settings", systemImage: "gearshape")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Colors.textMuted)
            .help(Text("Settings"))
            #endif
        }
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s2)
        .overlay(alignment: .top) { Divider() }
    }

    private func requestFolders() {
        window.requestBindFolders()
    }
}
