import GrimoireCore

/// What a destructive lifecycle sheet says, for the plan it applies to.
struct DestructiveLifecycleCopy {
    let plan: DestructiveLifecyclePlan

    func title(in wording: Wording) -> String {
        switch plan.action {
        case .unbind: Phrase.removeFolder.text(in: wording)
        case .trash: Phrase.moveToTrashConfirmation.text(in: wording)
        case .finishTrash: String(localized: "Finish configuration removal…")
        }
    }

    var explanation: String {
        switch plan.action {
        case .unbind:
            String(
                localized:
                    """
                    This removes the project folder and its owned template assignments and opt-outs.
                    Files on disk stay unchanged. Adding the folder again starts unconfigured.
                    """
            )
        case .trash:
            String(
                localized:
                    """
                    This item goes to the Trash.
                    Its explicit and descendant choices are removed only after successful trash.
                    Restoring it requires reassignment.
                    Remaining assignments keep broken source references without a fallback.
                    """
            )
        case .finishTrash:
            String(
                localized:
                    """
                    This applies only the recorded configuration removals and clears this trash recovery record.
                    It does not move, delete, or restore any file.
                    The item's trash outcome is unknown, even if it has reappeared.
                    Removed choices require reassignment.
                    Remaining assignments retain their source references, which may be broken.
                    """
            )
        }
    }
}
