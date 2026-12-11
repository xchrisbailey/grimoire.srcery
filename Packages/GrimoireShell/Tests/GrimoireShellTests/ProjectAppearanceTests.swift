import Foundation
import Testing

@testable import GrimoireShell

struct ProjectAppearanceTests {
    @Test func iconsCarryLocalizableLabels() throws {
        let icons = ProjectAppearance.icons

        #expect(!icons.isEmpty)
        #expect(Set(icons.map(\.symbol)).count == icons.count)
        #expect(icons.allSatisfy { !String(describing: $0.label.key).isEmpty })

        let book = try #require(icons.first { $0.symbol == "book.closed" })
        #expect(String(describing: book.label.key) == "Closed Book")
        #expect(String(localized: book.label) == "Closed Book")
    }
}
