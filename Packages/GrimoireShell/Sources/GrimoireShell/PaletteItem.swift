/// One row in a palette: a page to open, a command, a heading.
public struct PaletteItem: Identifiable {
    public var id: String
    public var title: String
    public var subtitle: String
    /// The keyboard shortcut, shown at the row's end.
    public var shortcut: String
    public var icon: String?
    /// Extra text the filter matches, such as a file's path.
    public var keywords: String
    /// Heading level, for indenting the outline.
    public var indent: Int
    public var perform: () -> Void

    public init(
        id: String, title: String, subtitle: String = "", shortcut: String = "", icon: String? = nil,
        keywords: String = "", indent: Int = 0, perform: @escaping () -> Void
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.shortcut = shortcut
        self.icon = icon
        self.keywords = keywords
        self.indent = indent
        self.perform = perform
    }
}
