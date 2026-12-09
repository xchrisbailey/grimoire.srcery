import CoreGraphics
import CoreText
import Foundation
import WebKit

#if os(macOS)
import AppKit
#endif

/// Lays an exported HTML page out in a web view and turns it into a paginated PDF, for
/// Export as PDF, Print and sharing. Pages break between blocks where they can, with the
/// title in the header and the page number in the footer.
@MainActor
public final class PagePrinter: NSObject, WKNavigationDelegate {
    private let webView: WKWebView
    private var loaded: CheckedContinuation<Void, Error>?

    /// The paper, in points.
    public var pageSize: CGSize
    public var margin: CGFloat = 54
    /// Shown at the top of every page; empty for no header.
    public var title = ""

    public enum PrintError: LocalizedError {
        case couldNotLoad
        case couldNotSave

        public var errorDescription: String? {
            switch self {
            case .couldNotLoad: String(localized: "The page couldn't be laid out for printing.")
            case .couldNotSave: String(localized: "The PDF couldn't be made.")
            }
        }
    }

    public static var defaultPageSize: CGSize {
        #if os(macOS)
        let size = NSPrintInfo.shared.paperSize
        return size.width > 0 ? size : CGSize(width: 612, height: 792)
        #else
        return Locale.current.measurementSystem == .us
            ? CGSize(width: 612, height: 792)
            : CGSize(width: 595.28, height: 841.89)
        #endif
    }

    public init(pageSize: CGSize = PagePrinter.defaultPageSize) {
        self.pageSize = pageSize.width > 0 ? pageSize : CGSize(width: 612, height: 792)
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        super.init()
        webView.navigationDelegate = self
    }

    private var contentSize: CGSize {
        CGSize(width: pageSize.width - margin * 2, height: pageSize.height - margin * 2 - 24)
    }

    /// Loads `html` laid out at the page's text width, and waits for it to finish.
    public func load(_ html: String) async throws {
        if let pending = loaded {
            loaded = nil
            webView.stopLoading()
            pending.resume(throwing: CancellationError())
        }
        webView.frame = CGRect(x: 0, y: 0, width: contentSize.width, height: contentSize.height)
        try await withCheckedThrowingContinuation { continuation in
            loaded = continuation
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    // MARK: - PDF

    /// The loaded page as a PDF, one sheet of paper per page.
    public func pdf() async throws -> Data {
        let layout = try await pageLayout()
        let breaks = Self.pageBreaks(height: layout.height, blockTops: layout.tops, pageHeight: contentSize.height)
        let output = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
            let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
        else { throw PrintError.couldNotSave }
        for (number, slice) in breaks.enumerated() {
            let configuration = WKPDFConfiguration()
            configuration.rect = CGRect(
                x: 0, y: slice.lowerBound, width: contentSize.width, height: slice.upperBound - slice.lowerBound)
            let data = try await webView.pdf(configuration: configuration)
            guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
                let page = document.page(at: 1)
            else { throw PrintError.couldNotSave }
            context.beginPDFPage(nil)
            let box = page.getBoxRect(.mediaBox)
            // Top-align the slice inside the margins.
            context.saveGState()
            context.translateBy(x: margin, y: pageSize.height - margin - 24 - box.height)
            context.drawPDFPage(page)
            context.restoreGState()
            drawChrome(in: context, page: number + 1, of: breaks.count)
            context.endPDFPage()
        }
        context.closePDF()
        return output as Data
    }

    public func savePDF(to url: URL) async throws {
        try await pdf().write(to: url, options: .atomic)
    }

    // MARK: - Layout

    private struct Layout {
        var height: CGFloat
        var tops: [CGFloat]
    }

    /// The page's height and where each block starts, so pages can break between blocks.
    private func pageLayout() async throws -> Layout {
        let script = """
            (() => {
              const tops = [];
              const walk = (element) => {
                for (const child of element.children) {
                  tops.push(child.getBoundingClientRect().top + window.scrollY);
                  if (['UL', 'OL', 'TABLE', 'TBODY', 'THEAD', 'BLOCKQUOTE'].includes(child.tagName)) walk(child);
                }
              };
              walk(document.querySelector('main'));
              return [document.documentElement.scrollHeight].concat(tops);
            })()
            """
        let result = try await webView.evaluateJavaScript(script)
        let numbers = (result as? [NSNumber])?.map { CGFloat($0.doubleValue) } ?? []
        guard let height = numbers.first else { throw PrintError.couldNotLoad }
        return Layout(height: height, tops: Array(numbers.dropFirst()))
    }

    /// Where each page starts and ends: at the last block start that fits, unless that
    /// would leave the page less than half full, in which case the page is cut at its foot.
    static func pageBreaks(height: CGFloat, blockTops: [CGFloat], pageHeight: CGFloat) -> [Range<CGFloat>] {
        guard height > 0, pageHeight > 0 else { return [0..<max(1, height)] }
        let tops = blockTops.sorted()
        var pages: [Range<CGFloat>] = []
        var start: CGFloat = 0
        while start < height - 1 {
            let limit = start + pageHeight
            if limit >= height {
                pages.append(start..<height)
                break
            }
            let candidate = tops.last { $0 > start + pageHeight / 2 && $0 <= limit }
            let end = candidate ?? limit
            pages.append(start..<end)
            start = end
        }
        return pages
    }

    private func drawChrome(in context: CGContext, page: Int, of count: Int) {
        let font = BrandFont.ctFont(.metadata, size: 9)
        let color = CGColor(gray: 0.45, alpha: 1)
        func draw(_ text: String, at point: CGPoint, alignRight: Bool = false) {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            ]
            let attributed = NSAttributedString(string: text, attributes: attributes)
            let line = CTLineCreateWithAttributedString(attributed)
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            context.textPosition = CGPoint(x: alignRight ? point.x - width : point.x, y: point.y)
            CTLineDraw(line, context)
        }
        if !title.isEmpty { draw(title, at: CGPoint(x: margin, y: pageSize.height - margin + 12)) }
        draw("\(page) / \(count)", at: CGPoint(x: pageSize.width - margin, y: margin - 24), alignRight: true)
    }

    // MARK: - Navigation

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded?.resume()
        loaded = nil
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loaded?.resume(throwing: PrintError.couldNotLoad)
        loaded = nil
    }

    public func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        loaded?.resume(throwing: PrintError.couldNotLoad)
        loaded = nil
    }
}
