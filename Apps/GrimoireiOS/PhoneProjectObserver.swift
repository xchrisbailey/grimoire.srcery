import GrimoireCore
import GrimoireShell
import SwiftUI

/// Keeps the active workspace and search index synced with project and preference changes.
struct PhoneProjectObserver: ViewModifier {
    let window: WindowState

    func body(content: Content) -> some View {
        content
            .onChange(of: window.project?.roots) { Task { await window.projectRootsChanged() } }
            .onChange(of: window.project?.looseFiles) { Task { await window.projectRootsChanged() } }
            .onChange(of: window.project?.templateAssignments) { window.workspace?.refreshTemplateAssignments() }
            .onChange(of: window.project == nil) { Task { await window.reconcileDeletedProject() } }
            .onChange(of: window.workspace?.scanCount) { window.workspaceScanned() }
            .onChange(of: window.workspace?.lastError != nil) { window.reportWorkspaceError() }
            .onChange(of: Preferences.shared.fileExtensions(for: window.project)) { window.preferencesChanged() }
            .onChange(of: Preferences.shared.autosaveDelay) { window.preferencesChanged() }
            .onChange(of: Preferences.shared.fileListing) { window.preferencesChanged() }
    }
}
