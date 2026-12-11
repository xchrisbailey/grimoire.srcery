import Foundation
import GrimoireCore

public struct CreatedDocumentsOpenError: LocalizedError {
    public let failures: [CreatedDocumentOpenError]

    public init(failures: [CreatedDocumentOpenError]) {
        self.failures = failures
    }

    public var errorDescription: String? {
        failures.compactMap(\.errorDescription).joined(separator: "\n\n")
    }
}
