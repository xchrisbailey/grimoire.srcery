import Bedrock
import GrimoireCore
import SwiftUI

/// The deleted-elsewhere banner, conflict banner, and save errors shown above the editor.
struct DocumentBanners: View {
    let document: OpenDocument
    let onRestore: @MainActor () async -> Void
    let onClose: @MainActor () -> Void

    /// The one repair running for this page, so repeated taps wait rather than overlap.
    private enum PendingAction: Equatable {
        case restore
        case retrySave
    }

    @State private var pendingAction: PendingAction?

    var body: some View {
        Group {
            if document.isDeletedElsewhere {
                DocumentBanner(
                    text: String(localized: "\(document.url.lastPathComponent) was deleted elsewhere."),
                    iconTint: Colors.warning,
                    textColor: Colors.warningText,
                    surface: Colors.warningSubtle
                ) {
                    Button("Restore", action: restore)
                        .buttonStyle(.borderedProminent)
                        .disabled(pendingAction != nil)
                    Button("Close", action: onClose)
                }
            }
            if document.hasConflict {
                DocumentConflictBanner(document: document)
            }
            if let error = document.saveError {
                DocumentBanner(
                    text: saveFailureMessage(error, name: document.url.lastPathComponent),
                    iconTint: Colors.danger,
                    textColor: Colors.dangerText,
                    surface: Colors.dangerSubtle
                ) {
                    if !document.hasConflict, !document.isDeletedElsewhere {
                        Button("Try Again", action: retrySave)
                            .disabled(pendingAction != nil)
                    }
                }
            }
        }
        .task(id: pendingAction) { await runPendingAction() }
        .onChange(of: document.url) { _, _ in pendingAction = nil }
    }

    private func restore() {
        request(.restore)
    }

    private func retrySave() {
        request(.retrySave)
    }

    private func request(_ action: PendingAction) {
        guard pendingAction == nil else { return }
        pendingAction = action
    }

    private func runPendingAction() async {
        guard let pendingAction else { return }
        defer { if self.pendingAction == pendingAction { self.pendingAction = nil } }
        switch pendingAction {
        case .restore: await onRestore()
        case .retrySave: await document.save()
        }
    }
}
