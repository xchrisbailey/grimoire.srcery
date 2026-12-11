import Foundation
import Observation

/// One file the index knows: where it is and how to show it.
public struct IndexedDocument: Identifiable, Hashable, Sendable {
    public var url: URL
    /// The file name without its extension.
    public var name: String
    /// The path inside its bound folder, starting with the folder's name: `notes/potions.md`.
    public var path: String
    /// Whether the page is currently downloaded locally.
    public var isDownloaded: Bool

    public var id: URL { url }

    public init(url: URL, name: String, path: String, isDownloaded: Bool = true) {
        self.url = url
        self.name = name
        self.path = path
        self.isDownloaded = isDownloaded
    }
}

/// One match in a file, with its line for showing in results.
public struct LineMatch: Hashable, Identifiable, Sendable {
    /// The match in the whole file (UTF-16).
    public var range: NSRange
    /// 1-based line number.
    public var line: Int
    /// The line's text, trimmed to a readable length around the match.
    public var preview: String
    /// The match inside `preview`.
    public var previewRange: NSRange

    /// A match is unique within its file by where it is.
    public var id: NSRange { range }
}

/// A document the index has read, with when it last changed and its text.
public struct ReadDocument: Sendable {
    public var document: IndexedDocument
    public var modified: Date
    public var text: String
}

public struct FileMatches: Identifiable, Hashable, Sendable {
    public var document: IndexedDocument
    public var matches: [LineMatch]

    public var id: URL { document.url }
}

/// Every document in an open project with its text, read in the background and kept
/// current as the file trees change, for quick open and project search.
@MainActor @Observable
public final class ProjectIndex {
    /// The project's documents, ordered by path.
    public private(set) var documents: [IndexedDocument] = []
    /// Whether file contents are still being read.
    public private(set) var isReading = false

    /// Called each time new or changed files have been read.
    @ObservationIgnored public var onRead: (() -> Void)?
    /// Returns whether the file at `url` is downloaded locally and safe to index without
    /// triggering an iCloud download.
    @ObservationIgnored public var isURLDownloaded: @Sendable (URL) -> Bool = ProjectIndex.isDownloaded

    @ObservationIgnored private var texts: [URL: (modified: Date, text: String)] = [:]
    @ObservationIgnored private var reading: Task<Void, Never>?

    public init() {}

    /// Takes the current trees: lists their documents and rereads any file that changed.
    public func update(from folders: [BoundFolder]) {
        var documents: [IndexedDocument] = []
        for folder in folders {
            guard let tree = folder.tree, let root = folder.url else { continue }
            let rootPath = root.standardizedFileURL.path(percentEncoded: false)
            for node in tree.documents {
                let full = node.url.standardizedFileURL.path(percentEncoded: false)
                let relative = full.hasPrefix(rootPath) ? String(full.dropFirst(rootPath.count)) : node.name
                let path = folder.root.displayName + "/" + relative.trimmingPrefix("/")
                documents.append(
                    IndexedDocument(
                        url: node.url,
                        name: node.url.deletingPathExtension().lastPathComponent,
                        path: path,
                        isDownloaded: node.isDownloaded)
                )
            }
        }
        documents.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        self.documents = documents
        readChanged()
    }

    /// Reads files that are new or changed since they were last read, off the main thread,
    /// skipping files that aren't downloaded locally.
    private func readChanged() {
        reading?.cancel()
        let downloadedURLs = Set(documents.filter(\.isDownloaded).map(\.url))
        let urls = documents.filter(\.isDownloaded).map(\.url)
        let known = texts.mapValues(\.modified)
        let isDownloaded = isURLDownloaded
        texts = texts.filter { url, _ in downloadedURLs.contains(url) }
        isReading = true
        reading = Task { [weak self] in
            let worker = Task.detached(priority: .utility) {
                await Self.read(urls, known: known, isDownloaded: isDownloaded)
            }
            let result = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled, let self else { return }
            for url in result.evicted { self.texts.removeValue(forKey: url) }
            for (url, entry) in result.fresh { self.texts[url] = entry }
            self.isReading = false
            self.onRead?()
        }
    }

    /// Returns whether `url` is downloaded locally and safe to read without triggering a download.
    public nonisolated static func isDownloaded(_ url: URL) -> Bool {
        FileScanner.isDownloaded(url)
    }

    private nonisolated static func read(
        _ urls: [URL], known: [URL: Date], isDownloaded: @Sendable (URL) -> Bool
    ) async -> (fresh: [URL: (modified: Date, text: String)], evicted: [URL]) {
        var fresh: [URL: (modified: Date, text: String)] = [:]
        var evicted: [URL] = []
        for url in urls {
            guard !Task.isCancelled else { break }
            guard isDownloaded(url) else {
                if known[url] != nil { evicted.append(url) }
                continue
            }
            // Not URL resource values: those are cached on the URL and miss later edits.
            let attributes = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
            let modified = attributes?[.modificationDate] as? Date ?? .distantPast
            if let date = known[url], date == modified { continue }
            guard
                let entry = try? await FileCoordination.coordinateRead(
                    at: url,
                    { actualURL -> (modified: Date, text: String) in
                        let currentAttributes = try? FileManager.default.attributesOfItem(
                            atPath: actualURL.path(percentEncoded: false))
                        let currentModified = currentAttributes?[.modificationDate] as? Date ?? modified
                        let data = try Data(contentsOf: actualURL)
                        return (currentModified, String(decoding: data, as: UTF8.self))
                    })
            else { continue }
            fresh[url] = entry
        }
        return (fresh, evicted)
    }

    /// Waits until every file has been read; for tests and for searching right after opening.
    public func waitUntilRead() async {
        await reading?.value
    }

    /// Searches every document's text. Results keep the documents' order, with at most
    /// `limit` matches in all.
    public func search(_ search: TextSearch, limit: Int = 2_000) async -> [FileMatches] {
        let snapshot = documents.compactMap { document in texts[document.url].map { (document, $0.text) } }
        return await Task.detached(priority: .userInitiated) {
            var results: [FileMatches] = []
            var total = 0
            for (document, text) in snapshot where total < limit {
                let ranges = search.matches(in: text, limit: limit - total)
                guard !ranges.isEmpty else { continue }
                total += ranges.count
                results.append(FileMatches(document: document, matches: Self.lineMatches(ranges, in: text)))
            }
            return results
        }.value
    }

    /// Every document that has been read, with when it last changed and its text.
    public var readDocuments: [ReadDocument] {
        documents.compactMap { document in
            texts[document.url].map { ReadDocument(document: document, modified: $0.modified, text: $0.text) }
        }
    }

    /// The text the index holds for `url`, if it has read it.
    public func text(of url: URL) -> String? {
        texts[url]?.text
    }

    nonisolated static func lineMatches(_ ranges: [NSRange], in text: String) -> [LineMatch] {
        let string = text as NSString
        var line = 1
        var scanned = 0
        return ranges.map { range in
            // Count line breaks up to this match, continuing from the last one.
            var index = scanned
            while index < range.location {
                if string.character(at: index) == 10 { line += 1 }
                index += 1
            }
            scanned = range.location
            let lineRange = string.lineRange(for: NSRange(location: range.location, length: 0))
            var content = string.substring(with: lineRange).trimmingCharacters(in: .newlines)
            var start = range.location - lineRange.location
            // Keep long lines readable: up to 40 characters before the match.
            let leading = content.prefix { $0 == " " || $0 == "\t" }.utf16.count
            let cut = max(leading, start - 40)
            if cut > 0 {
                content = String((content as NSString).substring(from: cut))
                start -= cut
                if cut > leading {
                    content = "…" + content
                    start += 1
                }
            }
            let length = min(range.length, (content as NSString).length - start)
            return LineMatch(
                range: range, line: line, preview: String(content.prefix(240)),
                previewRange: NSRange(location: start, length: max(0, length)))
        }
    }
}
