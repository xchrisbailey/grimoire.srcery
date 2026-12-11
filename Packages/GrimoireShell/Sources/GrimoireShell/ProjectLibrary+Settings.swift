import GrimoireCore

@MainActor
public extension ProjectLibrary {
    /// Settings bindings cannot throw. Keep their displayed value in the committed
    /// snapshot and report failures in the Settings window instead of accepting the edit.
    @discardableResult
    func editProject(_ id: Project.ID, _ change: (inout Project) -> Void) -> Bool {
        do {
            try update(id, change)
            return true
        } catch {
            lastError = error
            return false
        }
    }

    /// Adds `word` to the project's dictionary, once.
    func learnWord(_ word: String, in id: Project.ID) throws {
        try update(id) { project in
            guard !project.dictionary.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) else {
                return
            }
            project.dictionary.append(word)
            project.dictionary.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
    }
}
