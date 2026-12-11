import CoreText
import Foundation
import Testing

@testable import GrimoireEditor

@Suite(.serialized) struct BrandFontTests {
    /// The repo's bundled fonts, so the test doesn't need an app bundle.
    static func registerRepoFonts() {
        let fonts = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../Resources/Fonts").standardized
        let urls = ((try? FileManager.default.contentsOfDirectory(at: fonts, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "ttf" }
        BrandFont.register(fontURLs: urls)
    }

    @Test func stylesResolveToGeistAtBrandWeights() {
        Self.registerRepoFonts()
        #expect(BrandFont.isRegistered)
        for style in BrandFont.Style.allCases {
            let font = BrandFont.ctFont(style)
            let family = CTFontCopyFamilyName(font) as String
            #expect(family == (style.isMonospaced ? "Geist Mono" : "Geist"), "\(style)")
            #expect(CTFontGetSize(font) == style.size)
            let variation = CTFontCopyVariation(font) as? [NSNumber: NSNumber]
            // Core Text leaves the axis out when it sits at the font's default, 400.
            let weight = variation?[NSNumber(value: 0x7767_6874)]?.doubleValue ?? 400
            #expect(weight == Double(style.weight), "\(style)")
        }
    }

    private static var repoFontURLs: [URL] {
        let fonts = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../Resources/Fonts").standardized
        return
            ((try? FileManager.default.contentsOfDirectory(at: fonts, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "ttf" && $0.lastPathComponent.hasPrefix("Geist") }
    }

    @Test func registeredFontURLsReportTheFilesExportsEmbed() {
        let urls = Self.repoFontURLs
        #expect(!urls.isEmpty)
        #expect(BrandFont.register(fontURLs: urls))
        #expect(
            Set(BrandFont.registeredFontURLs.map(\.lastPathComponent))
                == Set(urls.map(\.lastPathComponent)))
    }

    @Test func registeredFontURLsCanBeReadWhileRegistering() async {
        let urls = Self.repoFontURLs
        #expect(!urls.isEmpty)
        await withTaskGroup(of: Int.self) { group in
            for _ in 0..<20 {
                group.addTask { BrandFont.registeredFontURLs.count }
                group.addTask { BrandFont.register(fontURLs: urls) ? urls.count : 0 }
            }
            for await count in group {
                #expect(count == 0 || count == urls.count)
            }
        }
        #expect(BrandFont.registeredFontURLs.count == urls.count)
    }

    @Test func typeScaleMatchesTheBrandBook() {
        #expect(BrandFont.Style.title.size == 34)
        #expect(BrandFont.Style.title.weight == 700)
        #expect(BrandFont.Style.heading.weight == 650)
        #expect(BrandFont.Style.body.lineHeight == 1.7)
        #expect(BrandFont.Style.raw.lineHeight == 1.9)
    }

    @Test func missingFontFamilyReportsUninstalledAndFallsBackPerRole() {
        Self.registerRepoFonts()
        #expect(BrandFont.isFamilyInstalled("Geist"))
        #expect(BrandFont.isFamilyInstalled("Geist Mono"))
        #expect(BrandFont.isFamilyInstalled("Helvetica Neue"))
        #expect(!BrandFont.isFamilyInstalled("Not Installed Font Family"))
        #expect(!BrandFont.isFamilyInstalled(""))

        let prose = BrandFont.ctFont(monospaced: false, size: 15, weight: 400, family: "Not Installed Font Family")
        let code = BrandFont.ctFont(monospaced: true, size: 14, weight: 400, family: "Not Installed Mono Family")
        #expect((CTFontCopyFamilyName(prose) as String) == "Geist")
        #expect((CTFontCopyFamilyName(code) as String) == "Geist Mono")
    }
}
