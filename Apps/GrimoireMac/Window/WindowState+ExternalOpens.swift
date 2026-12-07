import Foundation
import GrimoireCore
import GrimoireShell

extension WindowState {
    /// Reopens the project and file a window last showed, unless files from Finder are
    /// waiting for this window.
    func restore(projectID storedProject: String, file storedFile: String, fallbackProject: String) {
        defer { ExternalOpens.shared.register(self) }
        let opens = ExternalOpens.shared
        if let waiting = opens.claim(preferring: UUID(uuidString: storedProject), isNew: storedProject.isEmpty),
            library.project(waiting.projectID) != nil
        {
            selectProject(waiting.projectID, openLastFile: false)
            open(waiting.urls)
            return
        }
        let ids = [storedProject, fallbackProject].compactMap(UUID.init(uuidString:))
        let id = ids.first { library.project($0) != nil } ?? library.projects.first?.id
        let reopens = Preferences.shared.restoresLastSession
        selectProject(id, openLastFile: reopens)
        guard reopens, !storedFile.isEmpty, let url = restorationURL(for: storedFile),
            FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
        else { return }
        select(url)
    }
}
