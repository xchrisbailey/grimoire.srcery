import Foundation
import GrimoireCore
import Testing

@testable import GrimoireEditor

@MainActor @Suite struct EditorLinkAndFindHookTests {
    @Test func proxyForwardsFindActionsToPlatformFindHooksWhenPresent() {
        let fake = FakeEditorTextView()
        let core = EditorCore(textView: fake)
        fake.attach(to: core)
        core.load("Ink of recall. More ink.", flavor: .markdown)

        let proxy = EditorProxy()
        core.proxy = proxy
        proxy.core = core

        var events: [String] = []
        core.onShowFind = { replace, query in events.append("show:\(replace):\(query)") }
        core.onHideFind = { events.append("hide") }
        core.onFindNavigate = { backward in events.append("nav:\(backward)") }

        fake.editorSelection = (core.text as NSString).range(of: "recall")
        proxy.showFind(replace: true)
        proxy.findNext()
        proxy.findPrevious()
        proxy.hideFind()

        #expect(events == ["show:true:recall", "nav:false", "nav:true", "hide"])
        #expect(fake.renderingRanges(for: .backgroundColor).isEmpty)
    }

    @Test func linkResolverHandlesExternalMarkdownAndRelativeTargets() {
        let file = URL(filePath: "/notes/potions.md")
        #expect(
            EditorLink.resolve("https://srcery.computer/docs", from: file)
                == .external(URL(string: "https://srcery.computer/docs")!))
        #expect(EditorLink.resolve("runes.md#sigils", from: file) == .document(URL(filePath: "/notes/runes.md")))
        #expect(
            EditorLink.resolve("../lore/moon%20calendar.md", from: file)
                == .document(URL(filePath: "/lore/moon calendar.md")))
        #expect(
            EditorLink.resolve("chart.png", from: file)
                == .localFile(URL(filePath: "/notes/chart.png")))
        #expect(EditorLink.resolve("#heading-only", from: file) == nil)
    }
}
