import GrimoireCore
import GrimoireShell
import SwiftUI

struct DocumentCreationSheet: View {
    @Bindable var actions: FileActions
    let workspace: Workspace

    var body: some View {
        Group {
            #if os(iOS)
            DocumentCreationIOSBody(
                actions: actions, workspace: workspace, validation: validation, confirmTitle: confirmTitle,
                confirm: confirmCreation, cancel: cancelCreation, createEmpty: createEmptyOnce)
            #else
            DocumentCreationMacBody(
                actions: actions, workspace: workspace, validation: validation, confirmTitle: confirmTitle,
                confirm: confirmCreation, cancel: cancelCreation, createEmpty: createEmptyOnce)
            #endif
        }
    }

    private var validation: String? {
        guard actions.creationNameEdited else { return nil }
        do {
            try DocumentNameError.validate(actions.creationStem)
            return nil
        } catch { return error.localizedDescription }
    }

    private var confirmTitle: String {
        actions.creationSourceFailed || actions.creationAttemptFailed
            ? String(localized: "Retry")
            : String(localized: "Create")
    }

    private func confirmCreation() {
        guard validation == nil else { return }
        actions.confirmCreation(workspace: workspace)
    }

    private func cancelCreation() {
        actions.cancelCreation(workspace: workspace)
    }

    private func createEmptyOnce() {
        actions.confirmCreation(workspace: workspace, recovery: .createEmptyOnce)
    }
}
