/// Which settings capabilities the active platform supports and shows.
public struct PlatformSettingsCapabilities: Equatable, Sendable {
    public var showsImagePasteOptions: Bool
    public var showsProjectOverrides: Bool
    public var showsFocusMode: Bool
    public var showsLineNumbers: Bool
    public var showsFontAndTextSize: Bool
    public var showsThemeImport: Bool
    public var showsProjectDictionary: Bool
    public var showsTextReplacement: Bool
    public var showsAltTextSetting: Bool
    public var showsShortcutsSection: Bool

    public init(
        showsImagePasteOptions: Bool,
        showsProjectOverrides: Bool,
        showsFocusMode: Bool,
        showsLineNumbers: Bool,
        showsFontAndTextSize: Bool,
        showsThemeImport: Bool,
        showsProjectDictionary: Bool,
        showsTextReplacement: Bool = true,
        showsAltTextSetting: Bool,
        showsShortcutsSection: Bool
    ) {
        self.showsImagePasteOptions = showsImagePasteOptions
        self.showsProjectOverrides = showsProjectOverrides
        self.showsFocusMode = showsFocusMode
        self.showsLineNumbers = showsLineNumbers
        self.showsFontAndTextSize = showsFontAndTextSize
        self.showsThemeImport = showsThemeImport
        self.showsProjectDictionary = showsProjectDictionary
        self.showsTextReplacement = showsTextReplacement
        self.showsAltTextSetting = showsAltTextSetting
        self.showsShortcutsSection = showsShortcutsSection
    }

    public static let macOS = PlatformSettingsCapabilities(
        showsImagePasteOptions: true,
        showsProjectOverrides: true,
        showsFocusMode: true,
        showsLineNumbers: true,
        showsFontAndTextSize: true,
        showsThemeImport: true,
        showsProjectDictionary: true,
        showsTextReplacement: true,
        showsAltTextSetting: true,
        showsShortcutsSection: true
    )

    public static let iOS = PlatformSettingsCapabilities(
        showsImagePasteOptions: false,
        showsProjectOverrides: false,
        showsFocusMode: false,
        showsLineNumbers: false,
        showsFontAndTextSize: false,
        showsThemeImport: false,
        showsProjectDictionary: false,
        showsTextReplacement: false,
        showsAltTextSetting: false,
        showsShortcutsSection: false
    )

    public static var current: PlatformSettingsCapabilities {
        #if os(macOS)
        .macOS
        #else
        .iOS
        #endif
    }
}
