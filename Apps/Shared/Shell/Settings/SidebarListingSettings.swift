import GrimoireCore
import SwiftUI

/// The sidebar's sort order and whether hidden files show.
struct SidebarListingSettings: View {
    @Bindable var preferences: Preferences

    var body: some View {
        Section("Sidebar") {
            Picker("Sort by", selection: $preferences.fileSort) {
                Text("Name").tag(FileSort.name)
                Text("Date Modified").tag(FileSort.modified)
                Text("Date Created").tag(FileSort.created)
            }
            Toggle("Keep folders on top", isOn: $preferences.foldersFirst)
            Toggle("Show hidden files", isOn: $preferences.showsHiddenFiles)
        }
    }
}
