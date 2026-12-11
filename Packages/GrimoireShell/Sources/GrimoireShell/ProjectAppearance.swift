import Foundation

/// Shared catalog of project icons for sidebar project customization.
public enum ProjectAppearance {
    public static let icons: [ProjectIcon] = [
        ProjectIcon(symbol: "book.closed", label: LocalizedStringResource("Closed Book")),
        ProjectIcon(symbol: "book", label: LocalizedStringResource("Open Book")),
        ProjectIcon(symbol: "text.book.closed", label: LocalizedStringResource("Journal")),
        ProjectIcon(symbol: "doc.text", label: LocalizedStringResource("Document")),
        ProjectIcon(symbol: "note.text", label: LocalizedStringResource("Notes")),
        ProjectIcon(symbol: "folder", label: LocalizedStringResource("Folder")),
        ProjectIcon(symbol: "bookmark", label: LocalizedStringResource("Bookmark")),
        ProjectIcon(symbol: "pencil", label: LocalizedStringResource("Pencil")),
        ProjectIcon(symbol: "sparkles", label: LocalizedStringResource("Sparkles")),
        ProjectIcon(symbol: "wand.and.stars", label: LocalizedStringResource("Wand")),
        ProjectIcon(symbol: "star", label: LocalizedStringResource("Star")),
        ProjectIcon(symbol: "leaf", label: LocalizedStringResource("Leaf")),
        ProjectIcon(symbol: "lightbulb", label: LocalizedStringResource("Idea")),
        ProjectIcon(symbol: "globe", label: LocalizedStringResource("World")),
        ProjectIcon(symbol: "tray", label: LocalizedStringResource("Inbox")),
    ]
}
