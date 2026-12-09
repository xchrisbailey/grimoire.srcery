import CoreGraphics
import Foundation
import GrimoireCore
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import GrimoireEditor

@MainActor @Suite(.serialized) struct EditorFileCoordinationTests {
    @Test func documentExportReadsImagesThroughFileCoordinator() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-export-coord-\(UUID().uuidString)")
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: folder.appending(path: "assets"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let imageURL = folder.appending(path: "assets/ink.png")
        try Self.makePNG().write(to: imageURL)
        let pageURL = folder.appending(path: "page.md")
        let markdown = "![Ink](assets/ink.png)\n"

        let presenter = EditorTestPresenter(url: imageURL)
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let html = DocumentExport.html(
            markdown: markdown, fileURL: pageURL, title: "page", style: .print, embedFonts: false)
        #expect(html.contains("data:image/png;base64,"))
        #expect(presenter.readCount == 1)
    }

    @Test func imageCacheLoadsThroughFileCoordinatorOffMainActor() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-image-coord-\(UUID().uuidString)")
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let imageURL = folder.appending(path: "sample.png")
        try Self.makePNG().write(to: imageURL)

        let presenter = EditorTestPresenter(url: imageURL)
        presenter.holdReads = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let cache = ImageCache()
        var loadedImage: CGImage?
        var finished = false
        cache.load(imageURL) { image in
            loadedImage = image
            finished = true
        }

        try await until { presenter.readHoldCount == 1 }
        presenter.holdReads = false
        presenter.releaseNextRead()
        try await until { finished }

        #expect(loadedImage != nil)
        #expect(presenter.readCount == 1)
    }

    @Test func pasteCopiesAndWritesAssetsThroughFileCoordinator() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-paste-coord-\(UUID().uuidString)")
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(
            at: folder.appending(path: "external"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder.appending(path: "notes"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let sourceImage = folder.appending(path: "external/flask.png")
        try Self.makePNG().write(to: sourceImage)
        let sourcePresenter = EditorTestPresenter(url: sourceImage)
        let destinationPresenter = EditorTestPresenter(url: folder.appending(path: "notes/assets/flask.png"))
        NSFileCoordinator.addFilePresenter(sourcePresenter)
        NSFileCoordinator.addFilePresenter(destinationPresenter)
        defer {
            NSFileCoordinator.removeFilePresenter(sourcePresenter)
            NSFileCoordinator.removeFilePresenter(destinationPresenter)
        }

        let core = EditorCore(textView: FakeEditorTextView())
        core.fileURL = folder.appending(path: "notes/page.md")
        #expect(core.paste(PasteContent(imageFileURLs: [sourceImage])))
        #expect(sourcePresenter.readCount == 1)
        #expect(destinationPresenter.writeCount == 1)
    }

    private static func makePNG() throws -> Data {
        let space = CGColorSpaceCreateDeviceRGB()
        guard
            let context = CGContext(
                data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let cgImage = context.makeImage()
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return data as Data
    }
}

@MainActor
private func until(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("Timed out waiting for condition")
            return
        }
        try await Task.sleep(for: .milliseconds(2))
    }
}

private final class EditorTestPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue
    private let lock = NSLock()
    private var _holdReads = false
    private var _readCount = 0
    private var _writeCount = 0
    private var pendingReads: [() -> Void] = []

    var holdReads: Bool {
        get { lock.withLock { _holdReads } }
        set { lock.withLock { _holdReads = newValue } }
    }

    var readCount: Int { lock.withLock { _readCount } }
    var writeCount: Int { lock.withLock { _writeCount } }
    var readHoldCount: Int { lock.withLock { pendingReads.count } }

    init(url: URL) {
        self.presentedItemURL = url
        self.presentedItemOperationQueue = OperationQueue()
        self.presentedItemOperationQueue.maxConcurrentOperationCount = 4
    }

    func relinquishPresentedItem(toReader reader: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        let shouldHold: Bool = lock.withLock {
            _readCount += 1
            if _holdReads {
                pendingReads.append { reader(nil) }
                return true
            }
            return false
        }
        if !shouldHold { reader(nil) }
    }

    func relinquishPresentedItem(toWriter writer: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        lock.withLock { _writeCount += 1 }
        writer(nil)
    }

    func releaseNextRead() {
        let release: (() -> Void)? = lock.withLock {
            pendingReads.isEmpty ? nil : pendingReads.removeFirst()
        }
        release?()
    }
}
