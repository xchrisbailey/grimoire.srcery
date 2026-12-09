import Foundation
import GrimoireCore

/// Shared localized copy for the unsaved-changes discard prompts on Mac and iPhone.
enum DiscardPromptCopy {
    static func title(for name: String) -> String {
        String(localized: "Your changes to \(name) haven't been saved.")
    }

    static func detail(for refusal: ReleaseRefusal, name: String) -> String {
        let reason: String
        switch refusal {
        case .conflict:
            reason = String(
                localized:
                    """
                    \(name) changed on disk while you were editing, so Grimoire hasn't saved your changes. \
                    Keep Editing to choose Keep Mine or Load Theirs.
                    """)
        case .saveFailed(let error):
            reason =
                saveFailureMessage(error, name: name) + "\n"
                + String(localized: "Keep Editing to try again.")
        }
        return reason + "\n\n"
            + String(
                localized:
                    """
                    If you discard them, Grimoire keeps a copy in this file's version history. \
                    Open a file at this path and choose Browse Versions… to get it back. \
                    The file itself isn't touched.
                    """)
    }

    static func lossTitle(for name: String) -> String {
        String(localized: "Grimoire couldn't keep a copy of your changes to \(name).")
    }

    static func lossDetail() -> String {
        String(
            localized:
                "If you discard them now, they will be lost. The file itself isn't touched.")
    }
}
