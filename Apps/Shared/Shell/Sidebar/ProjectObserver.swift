import GrimoireCore
import GrimoireShell
import SwiftUI

/// Keeps the active workspace, search index, and editor in step with project and preference changes.
struct ProjectObserver: ViewModifier {
    let window: WindowState

    func body(content: Content) -> some View {
        content
            .onChange(of: window.project?.roots) { Task { await window.projectRootsChanged() } }
            .onChange(of: window.project?.looseFiles) { Task { await window.projectRootsChanged() } }
            .onChange(of: window.project?.templateAssignments) { window.workspace?.refreshTemplateAssignments() }
            .onChange(of: window.project == nil) { Task { await window.reconcileDeletedProject() } }
            .onChange(of: window.workspace?.scanCount) { window.workspaceScanned() }
            .onChange(of: window.workspace?.lastError != nil) { window.reportWorkspaceError() }
            .onChange(of: window.preferences.fileExtensions(for: window.project)) { window.preferencesChanged() }
            .onChange(of: window.preferences.autosaveDelay) { window.preferencesChanged() }
            .onChange(of: window.preferences.fileListing) { window.preferencesChanged() }
            #if os(macOS)
        .onChange(of: ThemeLibrary.shared.appearance) { ThemeLibrary.shared.applyAppearance() }
            #endif
    }
}
