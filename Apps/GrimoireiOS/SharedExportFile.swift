import CoreTransferable

struct SharedExportFile<Kind: PhoneExportContentType>: Transferable {
    let make: @MainActor () async throws -> URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: Kind.contentType) { item in
            SentTransferredFile(try await item.make())
        }
    }
}
