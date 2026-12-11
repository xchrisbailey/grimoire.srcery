import Foundation
import GrimoireCore

/// Where a template source or owning folder is, for the sheets that list template choices.
@MainActor
enum TemplatePathText {
    /// The file's path, or the project folder and relative path when the file isn't reachable.
    static func of(_ reference: FileReference, in workspace: Workspace?) -> String {
        if let url = workspace?.url(for: reference) { return url.path(percentEncoded: false) }
        let root = workspace?.project?.root(reference.rootID)?.displayName ?? reference.rootID.uuidString
        return root + " [" + reference.rootID.uuidString + "]/" + reference.relativePath
    }

    /// The path a creation plan reads its template from, or how it inherits one.
    static func of(_ plan: DocumentCreationPlan, in workspace: Workspace) -> String {
        if let source = plan.source { return source.path(percentEncoded: false) }
        if case .useSource(let reference) = plan.assignment?.choice { return of(reference, in: workspace) }
        return String(localized: "No template")
    }
}
