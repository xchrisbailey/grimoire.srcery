import CoreTransferable
import GrimoireEditor
import SwiftUI

/// The open page as a PDF made on demand, for the share menu.
struct SharedPDF: Transferable {
    let name: String
    let make: @MainActor () async throws -> Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { shared in
            let data = try await shared.make()
            let url = try PageExport.writeTemporaryFile(data: data, filename: shared.name + ".pdf")
            return SentTransferredFile(url)
        }
    }
}
