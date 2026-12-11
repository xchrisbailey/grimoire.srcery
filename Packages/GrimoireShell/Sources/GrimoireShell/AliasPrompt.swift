import GrimoireCore

/// A project folder awaiting an alias prompt, with the name it had when the prompt opened.
public struct AliasPrompt: Equatable, Sendable {
    public var id: FolderRoot.ID
    public var name: String

    public init(id: FolderRoot.ID, name: String) {
        self.id = id
        self.name = name
    }
}
