#if os(macOS)
import AppKit

/// Pasteboard reading on macOS: extracts images, CSV, plain string, and HTML, then
/// delegates markdown conversion and insertion to `EditorCore`.
extension EditorController {
    func paste(from pasteboard: NSPasteboard) -> Bool {
        let files =
            (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        let csvType = NSPasteboard.PasteboardType("public.comma-separated-values-text")
        let content = PasteContent(
            imageFileURLs: files,
            imageData: files.isEmpty ? pngData(from: pasteboard) : nil,
            csv: pasteboard.string(forType: csvType),
            string: pasteboard.string(forType: .string),
            html: pasteboard.data(forType: .html))
        return core.paste(content)
    }

    var assetsFolder: URL? { core.assetsFolder }

    func imageLink(_ url: URL) -> String {
        core.imageLink(url)
    }

    static func relativePath(from folder: URL, to file: URL) -> String {
        EditorCore.relativePath(from: folder, to: file)
    }

    func pngData(from pasteboard: NSPasteboard) -> Data? {
        if let png = pasteboard.data(forType: .png) { return png }
        guard let tiff = pasteboard.data(forType: .tiff), let image = NSBitmapImageRep(data: tiff) else { return nil }
        return image.representation(using: .png, properties: [:])
    }

    func copyIntoAssets(_ file: URL, assets: URL) throws -> URL {
        try core.copyIntoAssets(file, assets: assets)
    }

    static func looksLikeMarkdown(_ string: String) -> Bool {
        EditorCore.looksLikeMarkdown(string)
    }
}
#endif
