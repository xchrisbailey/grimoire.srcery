import Bedrock
import GrimoireCore
import SwiftUI

/// The deleted-elsewhere banner, conflict banner, and save errors shown above the editor.
struct DocumentBanners: View {
    let document: OpenDocument
    let onRestore: @MainActor () async -> Void
    let onClose: @MainActor () -> Void

    var body: some View {
        if document.isDeletedElsewhere {
            DocumentBanner(
                text: String(localized: "\(document.url.lastPathComponent) was deleted elsewhere."),
                iconTint: Colors.warning,
                textColor: Colors.warningText,
                surface: Colors.warningSubtle
            ) {
                Button("Restore", action: restore)
                    .buttonStyle(.borderedProminent)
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
                }
            }
        }
    }

    private func restore() {
        Task { await onRestore() }
    }

    private func retrySave() {
        Task { await document.save() }
    }
}
