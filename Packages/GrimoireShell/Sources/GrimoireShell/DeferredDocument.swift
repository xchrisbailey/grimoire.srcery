import Foundation
import GrimoireCore

/// A published file is never created again just because opening its editor was deferred.
public struct DeferredDocument: Sendable {
    public var url: URL
    public let publication: PublishedDocument

    public init(url: URL, publication: PublishedDocument) {
        self.url = url
        self.publication = publication
    }
}
