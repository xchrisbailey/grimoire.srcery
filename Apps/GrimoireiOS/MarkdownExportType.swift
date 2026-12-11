import UniformTypeIdentifiers

enum MarkdownExportType: PhoneExportContentType {
    static var contentType: UTType { UTType(filenameExtension: "md") ?? .plainText }
}
