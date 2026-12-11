import Foundation

public struct CreatedDocumentOpenError: LocalizedError {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public var errorDescription: String? {
        String(
            localized:
                """
                The document was created at \(url.path(percentEncoded: false)), but couldn’t be opened.
                Open that file; don’t create another copy.
                """
        )
    }
}
