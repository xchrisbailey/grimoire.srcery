#if os(macOS)
import AppKit
import PDFKit

extension PagePrinter {
    private static let retainedDocuments = RetainedDocuments()

    /// Shows the print panel for the loaded page, as a sheet on `parent`.
    public func print(attachedTo parent: NSWindow?, jobTitle: String) async throws {
        guard let document = PDFDocument(data: try await pdf()) else { throw PrintError.couldNotSave }
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.topMargin = 0
        info.bottomMargin = 0
        info.leftMargin = 0
        info.rightMargin = 0
        guard let operation = document.printOperation(for: info, scalingMode: .pageScaleDownToFit, autoRotate: true)
        else { throw PrintError.couldNotSave }
        operation.jobTitle = jobTitle
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        Self.retainedDocuments.store(document)
        if let parent {
            operation.runModal(for: parent, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }
}

@MainActor
private final class RetainedDocuments {
    private var latest: PDFDocument?

    func store(_ document: PDFDocument) {
        latest = document
    }
}
#endif
