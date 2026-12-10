import Foundation
import Testing

@testable import GrimoireCore

@Suite struct AppIconTests {
    @Test func catalogDefinesFourIconsWithExpectedMetadata() {
        #expect(AppIcon.defaultIcon == .inkTome)
        #expect(AppIcon.allCases == [.inkTome, .linenTome, .obsidianSpine, .openFolio])

        #expect(AppIcon.inkTome.id == "inkTome")
        #expect(AppIcon.linenTome.id == "linenTome")
        #expect(AppIcon.obsidianSpine.id == "obsidianSpine")
        #expect(AppIcon.openFolio.id == "openFolio")

        #expect(AppIcon.inkTome.displayName == "Ink Tome")
        #expect(AppIcon.linenTome.displayName == "Linen Tome")
        #expect(AppIcon.obsidianSpine.displayName == "Obsidian Spine")
        #expect(AppIcon.openFolio.displayName == "Open Folio")

        #expect(AppIcon.inkTome.alternateIconName == nil)
        #expect(AppIcon.linenTome.alternateIconName == "LinenTome")
        #expect(AppIcon.obsidianSpine.alternateIconName == "ObsidianSpine")
        #expect(AppIcon.openFolio.alternateIconName == "OpenFolio")

        #expect(AppIcon.inkTome.previewAssetName == "AppIconPreview-InkTome")
        #expect(AppIcon.linenTome.previewAssetName == "AppIconPreview-LinenTome")
        #expect(AppIcon.obsidianSpine.previewAssetName == "AppIconPreview-ObsidianSpine")
        #expect(AppIcon.openFolio.previewAssetName == "AppIconPreview-OpenFolio")
    }

    @Test func initializesFromAlternateIconNameWithDefaultFallback() {
        #expect(AppIcon(alternateIconName: nil) == .inkTome)
        #expect(AppIcon(alternateIconName: "LinenTome") == .linenTome)
        #expect(AppIcon(alternateIconName: "ObsidianSpine") == .obsidianSpine)
        #expect(AppIcon(alternateIconName: "OpenFolio") == .openFolio)
        #expect(AppIcon(alternateIconName: "UnknownIcon") == .inkTome)
        #expect(AppIcon(alternateIconName: "") == .inkTome)
    }
}
