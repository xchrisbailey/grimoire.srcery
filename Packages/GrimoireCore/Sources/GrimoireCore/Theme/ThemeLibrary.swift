import Foundation
import Observation

/// Whether the app follows the system's light or dark appearance or stays in one.
public enum AppearanceMode: String, CaseIterable, Sendable {
    case system, light, dark
}

/// The built-in and imported themes, and which one is used for light and for dark.
///
/// Imported themes are saved as JSON in `Application Support/<bundle id>/Themes`. Nothing
/// is written next to the file they came from.
@MainActor @Observable
public final class ThemeLibrary {
    /// The app's library. Views that read colors from it redraw when the themes change.
    public static let shared = ThemeLibrary()

    public private(set) var imported: [Theme] = []
    public private(set) var lightThemeID: String
    public private(set) var darkThemeID: String
    public var appearance: AppearanceMode {
        didSet {
            guard appearance != oldValue else { return }
            defaults.set(appearance.rawValue, forKey: Key.appearance)
            notifySyncObservers(forKey: SyncKey.appearance)
        }
    }
    /// The last import or save failure, for the UI to show.
    public var lastError: Error?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var syncObservers: [WeakSettingsObserver] = []

    enum SyncKey {
        static let light = "settings.theme.light"
        static let dark = "settings.theme.dark"
        static let appearance = "settings.theme.appearance"
    }

    private enum Key {
        static let light = "theme.light"
        static let dark = "theme.dark"
        static let appearance = "theme.appearance"
    }

    public init(folder: URL? = nil, defaults: UserDefaults = .standard) {
        let bundle = Bundle.main.bundleIdentifier ?? "computer.srcery.grimoire"
        self.folder =
            folder
            ?? URL.applicationSupportDirectory.appending(path: bundle, directoryHint: .isDirectory)
            .appending(path: "Themes", directoryHint: .isDirectory)
        self.defaults = defaults
        lightThemeID = defaults.string(forKey: Key.light) ?? Theme.bedrockLight.id
        darkThemeID = defaults.string(forKey: Key.dark) ?? Theme.bedrockDark.id
        appearance = defaults.string(forKey: Key.appearance).flatMap(AppearanceMode.init) ?? .system
        imported = loadImported()
    }

    /// Built-in themes first, then imported ones by name.
    public var themes: [Theme] { Theme.builtIn + imported }

    /// Built-in families in display order, then imported families by localized standard name.
    public var families: [ThemeFamily] { ThemeFamily.builtIn + ThemeFamily.imported(imported) }

    public func theme(_ id: String) -> Theme? {
        themes.first { $0.id == id }
    }

    /// The theme used in light mode, falling back to Bedrock Light if it was removed.
    public var lightTheme: Theme { theme(lightThemeID) ?? .bedrockLight }
    /// The theme used in dark mode, falling back to Bedrock Dark if it was removed.
    public var darkTheme: Theme { theme(darkThemeID) ?? .bedrockDark }

    public func theme(dark: Bool) -> Theme { dark ? darkTheme : lightTheme }

    public func setLightTheme(_ id: String) {
        lightThemeID = id
        defaults.set(id, forKey: Key.light)
        notifySyncObservers(forKey: SyncKey.light)
    }

    public func setDarkTheme(_ id: String) {
        darkThemeID = id
        defaults.set(id, forKey: Key.dark)
        notifySyncObservers(forKey: SyncKey.dark)
    }

    public func setAppearance(_ mode: AppearanceMode) {
        appearance = mode
    }

    /// Selects a family for both appearances, leaving the app's appearance mode alone. A paired
    /// family fills each slot with its own theme; a single-appearance family fills both.
    public func selectFamily(_ family: ThemeFamily) {
        guard let light = family.lightTheme, let dark = family.darkTheme else { return }
        setLightTheme(light.id)
        setDarkTheme(dark.id)
    }

    /// The family the current selection stands for. A legacy or synced mixed pair resolves to
    /// the family matching `isDark` without changing the stored IDs, and a missing imported
    /// theme resolves to Bedrock because the theme lookups already fall back there.
    public func activeFamily(isDark: Bool) -> ThemeFamily {
        let selected = (light: lightTheme, dark: darkTheme)
        if let exact = families.first(where: {
            $0.lightTheme == selected.light && $0.darkTheme == selected.dark
        }) {
            return exact
        }
        let match = isDark ? selected.dark : selected.light
        // A family that gained a light variant after it was picked still holds the old
        // theme in its other slot, so match either slot before falling back to Bedrock.
        return
            families.first { isDark ? $0.darkTheme == match : $0.lightTheme == match }
            ?? families.first { $0.light == match || $0.dark == match }
            ?? ThemeFamily.builtIn[0]
    }

    func addSyncObserver(_ observer: any SettingsObserver) {
        syncObservers.removeAll { $0.observer == nil }
        if !syncObservers.contains(where: { $0.observer === observer }) {
            syncObservers.append(WeakSettingsObserver(observer: observer))
        }
    }

    private func notifySyncObservers(forKey key: String) {
        syncObservers.removeAll { $0.observer == nil }
        for entry in syncObservers {
            entry.observer?.settingDidChange(forKey: key)
        }
    }

    /// Imports the themes in a VS Code `.json` or `.vsix` file and saves them. A theme
    /// imported again from the same file replaces the earlier copy. The first imported family
    /// is selected, both slots at once, so the import shows at once.
    @discardableResult
    public func importThemes(from url: URL) throws -> [Theme] {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let themes = try ThemeImport.themes(from: url)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var added: [Theme] = []
        for var theme in themes {
            if let existing = imported.first(where: { $0.name == theme.name && $0.origin == theme.origin }) {
                theme.id = existing.id
            }
            try save(theme)
            imported.removeAll { $0.id == theme.id }
            imported.append(theme)
            added.append(theme)
        }
        imported.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if let first = added.first,
            let family = families.first(where: { $0.light?.id == first.id || $0.dark?.id == first.id })
        {
            selectFamily(family)
        }
        return added
    }

    /// Removes an imported family and every theme in it. Built-in families can't be removed.
    /// A slot using one of its themes falls back to Bedrock.
    public func removeFamily(_ family: ThemeFamily) {
        guard case .imported = family.origin else { return }
        let ids = Set([family.light?.id, family.dark?.id].compactMap { $0 })
        for id in ids { remove(id) }
    }

    /// Removes an imported theme. Built-in themes can't be removed.
    public func remove(_ id: String) {
        guard imported.contains(where: { $0.id == id }) else { return }
        imported.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: file(for: id))
        if lightThemeID == id { setLightTheme(Theme.bedrockLight.id) }
        if darkThemeID == id { setDarkTheme(Theme.bedrockDark.id) }
    }

    // MARK: - Storage

    private func file(for id: String) -> URL {
        folder.appending(path: id + ".json")
    }

    private func save(_ theme: Theme) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(theme).write(to: file(for: theme.id), options: .atomic)
    }

    private func loadImported() -> [Theme] {
        let files =
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        return
            files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(Theme.self, from: Data(contentsOf: $0)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
