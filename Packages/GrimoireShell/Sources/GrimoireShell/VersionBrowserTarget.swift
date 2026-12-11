import GrimoireCore

/// Identifies the open document presented in the Version Browser sheet.
public struct VersionBrowserTarget: Identifiable, Equatable {
    public let document: OpenDocument
    public var id: ObjectIdentifier { ObjectIdentifier(document) }

    public init(document: OpenDocument) {
        self.document = document
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }
}
