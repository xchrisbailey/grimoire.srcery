import Foundation
import GrimoireCore
import UniformTypeIdentifiers

/// Platform-neutral payload extracted from a system pasteboard before pasting into `EditorCore`.
public struct PasteContent: Sendable {
    public var imageFileURLs: [URL]
    public var imageData: Data?
    public var csv: String?
    public var string: String?
    public var html: Data?

    public init(
        imageFileURLs: [URL] = [], imageData: Data? = nil, csv: String? = nil, string: String? = nil,
        html: Data? = nil
    ) {
        self.imageFileURLs = imageFileURLs
        self.imageData = imageData
        self.csv = csv
        self.string = string
        self.html = html
    }
}

/// Paste that understands markdown: images are saved next to the file, a URL pasted over
/// text makes a link, spreadsheet cells become a table, and rich text from browsers becomes markdown.
extension EditorCore {
    public func paste(_ content: PasteContent) -> Bool {
        let (images, failure) = savedImages(from: content)
        if let failure, images.isEmpty {
            onImageError?(ImageSaveError(underlying: failure))
            return true
        }
        if !images.isEmpty {
            insertPasted(images.map(imageLink).joined(separator: "\n\n"), actionName: String(localized: "Paste Image"))
            imagesAdded(images)
            return true
        }
        if mode == .preview, let table = tableMarkdown(csv: content.csv, string: content.string) {
            insertBlock(table, actionName: String(localized: "Paste Table"))
            return true
        }
        let selection = textView.editorSelection
        if selection.length > 0, let string = content.string,
            let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme != nil,
            url.host() != nil || url.scheme == "mailto"
        {
            let label = (textView.editorText as NSString).substring(with: selection)
            insertPasted("[\(label)](\(url.absoluteString))", actionName: String(localized: "Paste Link"))
            return true
        }
        // Rich text only when there's no plain markdown on the board already.
        if let html = content.html,
            content.string.map(Self.looksLikeMarkdown) != true,
            let markdown = HTMLToMarkdown.convert(html: html), !markdown.isEmpty
        {
            insertPasted(markdown, actionName: String(localized: "Paste"))
            return true
        }
        return false
    }

    private func insertPasted(_ text: String, actionName: String) {
        let selection = textView.editorSelection
        let end = selection.location + text.utf16.count
        apply(
            TextEdit(range: selection.location..<NSMaxRange(selection), replacement: text, selection: end..<end),
            actionName: actionName)
    }

    /// Saves pasted image data, or image files copied in Finder/Files, into the assets folder.
    private func savedImages(from content: PasteContent) -> (saved: [URL], failure: Error?) {
        guard let assets = assetsFolder else { return ([], nil) }
        var saved: [URL] = []
        var failure: Error?
        let files = content.imageFileURLs
        for file in files where UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) == true {
            do {
                saved.append(try copyIntoAssets(file, assets: assets))
            } catch {
                failure = error
            }
        }
        if saved.isEmpty, files.isEmpty, let data = content.imageData {
            let name = "pasted-\(Self.timestamp()).png"
            do {
                saved.append(try writePastedImage(data, named: name, assets: assets))
            } catch {
                failure = error
            }
        }
        return (saved, failure)
    }

    /// Where images go: `imageFolder` when set, else `assets/` next to the file.
    public var assetsFolder: URL? {
        imageFolder ?? fileURL?.deletingLastPathComponent().appending(path: "assets", directoryHint: .isDirectory)
    }

    /// `![name](path)` for an image saved at `url`, with the path relative to the file.
    public func imageLink(_ url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        guard let folder = fileURL?.deletingLastPathComponent() else { return "![\(name)](\(url.lastPathComponent))" }
        return "![\(name)](\(Self.relativePath(from: folder, to: url)))"
    }

    /// A percent-encoded path from `folder` to `file`, climbing with `..` where needed.
    public static func relativePath(from folder: URL, to file: URL) -> String {
        let base = folder.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let target = file.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        var shared = 0
        while shared < min(base.count, target.count), base[shared] == target[shared] { shared += 1 }
        let parts = Array(repeating: "..", count: base.count - shared) + target[shared...]
        return parts.map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? $0 }
            .joined(separator: "/")
    }

    public func copyIntoAssets(_ file: URL, assets: URL) throws -> URL {
        try ensureAssetsDirectory(assets)
        let destination = FileOperations.uniqueURL(
            in: assets, baseName: file.deletingPathExtension().lastPathComponent, extension: file.pathExtension)
        try FileCoordination.copySync(from: file, to: destination)
        return destination
    }

    private func writePastedImage(_ data: Data, named name: String, assets: URL) throws -> URL {
        try ensureAssetsDirectory(assets)
        let base = (name as NSString).deletingPathExtension
        let destination = FileOperations.uniqueURL(in: assets, baseName: base, extension: "png")
        try FileCoordination.writeSync(data, to: destination, options: [])
        return destination
    }

    private func ensureAssetsDirectory(_ assets: URL) throws {
        var isDirectory: ObjCBool = false
        if !FileManager.default.fileExists(atPath: assets.path(percentEncoded: false), isDirectory: &isDirectory)
            || !isDirectory.boolValue
        {
            try FileCoordination.createDirectorySync(at: assets, withIntermediateDirectories: true)
        }
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return formatter.string(from: Date())
    }

    /// Plain text that's already markdown (copied from another editor) pastes as itself.
    public static func looksLikeMarkdown(_ string: String) -> Bool {
        let markers = ["# ", "- ", "* ", "> ", "```", "](", "**"]
        return markers.contains { string.contains($0) }
    }
}

/// A pasted or picked image that couldn't be saved next to the page. The sandbox grants a
/// page opened on its own, not the folder around it.
public struct ImageSaveError: LocalizedError {
    public let underlying: Error

    public init(underlying: Error) {
        self.underlying = underlying
    }

    public var errorDescription: String? {
        String(localized: "The image couldn't be saved next to this page. \(underlying.localizedDescription)")
    }
}
