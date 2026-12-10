import Foundation
import GrimoireCore
import GrimoireEditor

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

/// Top-level sections in Settings.
public enum SettingsSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case general
    case editor
    case appearance
    case spelling
    case intelligence
    case newPages
    case shortcuts

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .editor: "character.cursor.ibeam"
        case .appearance: "paintpalette"
        case .spelling: "textformat.abc.dottedunderline"
        case .intelligence: "sparkles"
        case .newPages: "doc.badge.plus"
        case .shortcuts: "command"
        }
    }

    /// Sections exposed on the given platform. On Mac, New Pages lives inside General.
    public static func visibleSections(
        for capabilities: PlatformSettingsCapabilities = .current
    ) -> [SettingsSection] {
        if capabilities.showsShortcutsSection {
            [.general, .editor, .appearance, .spelling, .intelligence, .shortcuts]
        } else {
            [.general, .editor, .appearance, .spelling, .intelligence, .newPages]
        }
    }
}

/// Shared Settings presentation and reset logic across Mac and iOS.
@MainActor
public enum ShellSettings {
    /// Whether the word count status bar shows. When the platform has no focus mode,
    /// `WordCountDisplay.focusMode` always shows the count.
    public static func showsWordCount(
        display: WordCountDisplay,
        inFocusMode: Bool,
        capabilities: PlatformSettingsCapabilities = .current
    ) -> Bool {
        switch display {
        case .always:
            true
        case .focusMode:
            capabilities.showsFocusMode ? inFocusMode : true
        case .never:
            false
        }
    }

    /// Maps the stored `WordCountDisplay` to the visible Picker option on platforms
    /// without focus mode, without altering the underlying synced value.
    public static func effectiveWordCountPickerValue(
        for display: WordCountDisplay,
        capabilities: PlatformSettingsCapabilities = .current
    ) -> WordCountDisplay {
        if !capabilities.showsFocusMode, display == .focusMode {
            return .always
        }
        return display
    }

    /// Resets only the Editor settings that the given platform exposes, leaving
    /// platform-hidden settings (such as line numbers and focus mode on iOS) intact.
    public static func resetEditor(
        _ preferences: Preferences,
        capabilities: PlatformSettingsCapabilities = .current
    ) {
        if capabilities.showsFocusMode && capabilities.showsLineNumbers {
            preferences.resetEditor()
            return
        }
        preferences.lineHeight = 1.7
        preferences.maxLineWidth = 680
        preferences.limitsLineWidth = true
        preferences.autoPairs = true
        preferences.highlightsSyntax = false
        preferences.partsOfSpeech = Set(PartOfSpeech.allCases)
        preferences.showsMarkers = false
        preferences.typewriterScrolling = false
        preferences.readingSpeed = 230
        preferences.tabWidth = 4
        preferences.indentsWithTabs = false
        if capabilities.showsFocusMode {
            preferences.focusUnit = .paragraph
            preferences.focusDimming = true
            preferences.wordCount = .focusMode
        } else if preferences.wordCount == .never {
            preferences.wordCount = .always
        }
        if capabilities.showsLineNumbers {
            preferences.showsLineNumbers = false
        }
    }

    /// Resets only the General settings that the given platform exposes, leaving
    /// platform-hidden settings (such as image paste location and, on iOS, New Pages) intact.
    public static func resetGeneral(
        _ preferences: Preferences,
        capabilities: PlatformSettingsCapabilities = .current
    ) {
        preferences.opensInRaw = false
        preferences.restoresLastSession = true
        preferences.autosaveDelay = 1
        preferences.fileExtensions = Preferences.defaultExtensions
        preferences.fileSort = .name
        preferences.foldersFirst = true
        preferences.showsHiddenFiles = false
        preferences.strictLineBreaks = true
        if capabilities.showsImagePasteOptions {
            preferences.imageLocation = .besideFile
        }
        if !SettingsSection.visibleSections(for: capabilities).contains(.newPages) {
            resetNewPages(preferences)
        }
    }

    /// Resets only the Appearance settings that the given platform exposes, leaving
    /// platform-hidden settings (such as font families and sizes on iOS) intact.
    public static func resetAppearance(
        _ preferences: Preferences,
        themes: ThemeLibrary,
        capabilities: PlatformSettingsCapabilities = .current,
        appIconController: AppIconController? = nil
    ) {
        themes.setAppearance(.system)
        themes.setLightTheme(Theme.bedrockLight.id)
        themes.setDarkTheme(Theme.bedrockDark.id)
        preferences.usesMagicWording = false
        if let appIconController {
            Task { @MainActor in
                await appIconController.resetToDefault()
            }
        } else {
            preferences.appIcon = .inkTome
        }
        if capabilities.showsFontAndTextSize {
            preferences.resetFonts()
        }
    }

    /// Resets the Spelling & Substitutions toggles visible on the active platform to their defaults.
    public static func resetSpelling(
        _ preferences: Preferences,
        capabilities: PlatformSettingsCapabilities = .current
    ) {
        preferences.checksSpelling = true
        preferences.checksGrammar = true
        preferences.correctsSpelling = true
        preferences.smartQuotes = true
        preferences.smartDashes = true
        if capabilities.showsTextReplacement {
            preferences.textReplacement = true
        }
    }

    /// Resets only the Intelligence settings that the given platform exposes, leaving
    /// platform-hidden settings (such as alt text on iOS) intact.
    public static func resetIntelligence(
        _ preferences: Preferences,
        capabilities: PlatformSettingsCapabilities = .current
    ) {
        preferences.intelligenceEnabled = true
        preferences.allowsPrivateCloud = false
        if capabilities.showsAltTextSetting {
            preferences.altText = .ask
        }
    }

    /// Resets the New Pages settings to their defaults.
    public static func resetNewPages(_ preferences: Preferences) {
        preferences.newFileLocation = .besideSelection
        preferences.newFileFolder = "Inbox"
        preferences.newFileName = FileNaming.defaultTemplate
    }

    /// Resets the settings belonging to `section` that the given platform exposes.
    public static func reset(
        _ section: SettingsSection,
        preferences: Preferences,
        themes: ThemeLibrary,
        capabilities: PlatformSettingsCapabilities = .current,
        appIconController: AppIconController? = nil
    ) {
        switch section {
        case .general:
            resetGeneral(preferences, capabilities: capabilities)
        case .editor:
            resetEditor(preferences, capabilities: capabilities)
        case .appearance:
            resetAppearance(
                preferences,
                themes: themes,
                capabilities: capabilities,
                appIconController: appIconController)
        case .spelling:
            resetSpelling(preferences, capabilities: capabilities)
        case .intelligence:
            resetIntelligence(preferences, capabilities: capabilities)
        case .newPages:
            resetNewPages(preferences)
        case .shortcuts:
            if capabilities.showsShortcutsSection {
                preferences.resetShortcuts()
            }
        }
    }

    /// Resets all settings visible on the given platform, leaving platform-hidden
    /// settings untouched locally and in sync.
    public static func resetAll(
        _ preferences: Preferences,
        themes: ThemeLibrary,
        capabilities: PlatformSettingsCapabilities = .current,
        appIconController: AppIconController? = nil
    ) {
        for section in SettingsSection.visibleSections(for: capabilities) {
            reset(
                section,
                preferences: preferences,
                themes: themes,
                capabilities: capabilities,
                appIconController: appIconController)
        }
    }

    /// Returns the effective light and dark theme IDs for UI pickers, falling back to
    /// Bedrock themes when a synced theme ID isn't present on this device without
    /// altering the stored IDs.
    public static func effectiveThemeIDs(in library: ThemeLibrary) -> (light: String, dark: String) {
        (library.lightTheme.id, library.darkTheme.id)
    }

    /// Returns the effective prose and code font families for this device, falling back to
    /// the default font for each role when a synced font isn't installed without altering
    /// the stored preference values.
    public static func effectiveFontFamilies(
        in preferences: Preferences,
        isInstalled: (String) -> Bool = BrandFont.isFamilyInstalled
    ) -> (prose: String, code: String) {
        let prose = isInstalled(preferences.proseFont) ? preferences.proseFont : Preferences.defaultProseFont
        let code = isInstalled(preferences.codeFont) ? preferences.codeFont : Preferences.defaultCodeFont
        return (prose, code)
    }
}

@MainActor
public extension ProjectLibrary {
    /// Settings bindings cannot throw. Keep their displayed value in the committed
    /// snapshot and report failures in the Settings window instead of accepting the edit.
    @discardableResult
    func editProject(_ id: Project.ID, _ change: (inout Project) -> Void) -> Bool {
        do {
            try update(id, change)
            return true
        } catch {
            lastError = error
            return false
        }
    }

    /// Adds `word` to the project's dictionary, once.
    func learnWord(_ word: String, in id: Project.ID) throws {
        try update(id) { project in
            guard !project.dictionary.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) else {
                return
            }
            project.dictionary.append(word)
            project.dictionary.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
    }
}

@MainActor
public extension ThemeLibrary {
    /// The editor's look: the chosen light and dark themes, with the fonts and sizes from
    /// Settings › Appearance and the layout from Settings › Editor.
    func editorTheme(_ preferences: Preferences) -> EditorTheme {
        var theme = EditorTheme(light: lightTheme, dark: darkTheme)
        theme.bodySize = preferences.proseSize
        theme.codeSize = preferences.codeSize
        let fonts = ShellSettings.effectiveFontFamilies(in: preferences)
        theme.proseFamily = fonts.prose
        theme.codeFamily = fonts.code
        theme.setLineHeight(preferences.lineHeight)
        // Without the limit the column fills the window.
        theme.maxLineWidth = preferences.limitsLineWidth ? preferences.maxLineWidth : 100_000
        theme.tabWidth = preferences.tabWidth
        theme.partsOfSpeech = preferences.highlightsSyntax ? preferences.partsOfSpeech : []
        return theme
    }
}

@MainActor
public extension Preferences {
    /// The checks as the editor takes them.
    var textChecking: TextChecking {
        TextChecking(
            spelling: checksSpelling, grammar: checksSpelling && checksGrammar, correction: correctsSpelling,
            smartQuotes: smartQuotes, smartDashes: smartDashes, textReplacement: textReplacement)
    }

    /// Takes a change made from the Edit menu.
    func update(from checking: TextChecking) {
        checksSpelling = checking.spelling
        if checking.spelling { checksGrammar = checking.grammar }
        correctsSpelling = checking.correction
        smartQuotes = checking.smartQuotes
        smartDashes = checking.smartDashes
        textReplacement = checking.textReplacement
    }
}
