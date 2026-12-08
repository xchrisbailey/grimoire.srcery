import Foundation

@MainActor
protocol SettingsObserver: AnyObject {
    func settingDidChange(forKey key: String)
}

@MainActor
struct WeakSettingsObserver {
    weak var observer: (any SettingsObserver)?
}

/// Coordinates two-way sync of shared preferences and theme selections through a
/// `KeyValueStore` (ADR 0002), leaving text size and Mac-only settings local and
/// passing unrecognized or hidden keys through unchanged.
@MainActor
public final class SettingsSync: SettingsObserver {
    private struct SyncedSetting<Value: Codable>: Codable {
        var value: Value
    }

    private struct Descriptor {
        let key: String
        let encode: @MainActor (Preferences, ThemeLibrary) -> Data?
        let apply: @MainActor (Data, Preferences, ThemeLibrary) -> Bool
    }

    private let preferences: Preferences
    private let themes: ThemeLibrary
    private let keyValueStore: any KeyValueStore
    private let descriptors: [Descriptor]
    private let descriptorsByKey: [String: Descriptor]
    private var isApplyingRemote = false
    private var externalObserverToken: AnyObject?

    public init(
        preferences: Preferences,
        themes: ThemeLibrary,
        keyValueStore: any KeyValueStore
    ) {
        self.preferences = preferences
        self.themes = themes
        self.keyValueStore = keyValueStore
        let built = Self.buildDescriptors()
        self.descriptors = built
        self.descriptorsByKey = Dictionary(uniqueKeysWithValues: built.map { ($0.key, $0) })

        performInitialSync()
        preferences.addSyncObserver(self)
        themes.addSyncObserver(self)
        externalObserverToken = keyValueStore.observeExternalChanges { [weak self] keys in
            self?.applyExternalChanges(keys: keys)
        }
    }

    func settingDidChange(forKey key: String) {
        guard !isApplyingRemote, let descriptor = descriptorsByKey[key] else { return }
        guard let data = descriptor.encode(preferences, themes) else { return }
        if keyValueStore.data(forKey: key) != data {
            keyValueStore.set(data, forKey: key)
            keyValueStore.synchronize()
        }
    }

    private func performInitialSync() {
        keyValueStore.synchronize()
        isApplyingRemote = true
        defer { isApplyingRemote = false }

        var uploaded = false
        for descriptor in descriptors {
            if let existing = keyValueStore.data(forKey: descriptor.key),
                descriptor.apply(existing, preferences, themes)
            {
                continue
            }
            if let localData = descriptor.encode(preferences, themes) {
                keyValueStore.set(localData, forKey: descriptor.key)
                uploaded = true
            }
        }
        if uploaded {
            keyValueStore.synchronize()
        }
    }

    private func applyExternalChanges(keys: [String]) {
        isApplyingRemote = true
        defer { isApplyingRemote = false }

        let targetKeys = keys.isEmpty ? keyValueStore.dictionaryRepresentation().keys.sorted() : keys
        for key in targetKeys {
            guard let descriptor = descriptorsByKey[key], let data = keyValueStore.data(forKey: key) else {
                continue
            }
            _ = descriptor.apply(data, preferences, themes)
        }
    }

    // MARK: - Descriptors

    private static func descriptor<Value: Codable>(
        key: String,
        get: @escaping @MainActor (Preferences, ThemeLibrary) -> Value,
        set: @escaping @MainActor (Value, Preferences, ThemeLibrary) -> Void
    ) -> Descriptor {
        Descriptor(
            key: key,
            encode: { preferences, themes in
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                return try? encoder.encode(SyncedSetting(value: get(preferences, themes)))
            },
            apply: { data, preferences, themes in
                guard let decoded = try? JSONDecoder().decode(SyncedSetting<Value>.self, from: data) else {
                    return false
                }
                set(decoded.value, preferences, themes)
                return true
            })
    }

    private static func pref<Value: Codable>(
        _ key: String,
        _ keyPath: ReferenceWritableKeyPath<Preferences, Value>
    ) -> Descriptor {
        descriptor(
            key: key,
            get: { prefs, _ in prefs[keyPath: keyPath] },
            set: { value, prefs, _ in prefs[keyPath: keyPath] = value })
    }

    private static func rawPref<Value: RawRepresentable>(
        _ key: String,
        _ keyPath: ReferenceWritableKeyPath<Preferences, Value>
    ) -> Descriptor where Value.RawValue == String {
        descriptor(
            key: key,
            get: { prefs, _ in prefs[keyPath: keyPath].rawValue },
            set: { raw, prefs, _ in
                if let value = Value(rawValue: raw) {
                    prefs[keyPath: keyPath] = value
                }
            })
    }

    private static func buildDescriptors() -> [Descriptor] {
        generalDescriptors()
            + appearanceDescriptors()
            + editorDescriptors()
            + spellingAndIntelligenceDescriptors()
    }

    private static func generalDescriptors() -> [Descriptor] {
        typealias Key = Preferences.Key
        return [
            pref(Key.opensInRaw, \.opensInRaw),
            pref(Key.restoresLastSession, \.restoresLastSession),
            pref(Key.autosaveDelay, \.autosaveDelay),
            pref(Key.fileExtensions, \.fileExtensions),
            rawPref(Key.newFileLocation, \.newFileLocation),
            pref(Key.newFileFolder, \.newFileFolder),
            pref(Key.newFileName, \.newFileName),
            rawPref(Key.fileSort, \.fileSort),
            pref(Key.foldersFirst, \.foldersFirst),
            pref(Key.showsHiddenFiles, \.showsHiddenFiles),
            pref(Key.strictLineBreaks, \.strictLineBreaks),
        ]
    }

    private static func appearanceDescriptors() -> [Descriptor] {
        typealias Key = Preferences.Key
        return [
            pref(Key.usesMagicWording, \.usesMagicWording),
            pref(Key.proseFont, \.proseFont),
            pref(Key.codeFont, \.codeFont),
            descriptor(
                key: ThemeLibrary.SyncKey.light,
                get: { _, themes in themes.lightThemeID },
                set: { id, _, themes in themes.setLightTheme(id) }),
            descriptor(
                key: ThemeLibrary.SyncKey.dark,
                get: { _, themes in themes.darkThemeID },
                set: { id, _, themes in themes.setDarkTheme(id) }),
            descriptor(
                key: ThemeLibrary.SyncKey.appearance,
                get: { _, themes in themes.appearance.rawValue },
                set: { raw, _, themes in
                    if let mode = AppearanceMode(rawValue: raw) {
                        themes.setAppearance(mode)
                    }
                }),
        ]
    }

    private static func editorDescriptors() -> [Descriptor] {
        typealias Key = Preferences.Key
        return [
            pref(Key.lineHeight, \.lineHeight),
            pref(Key.maxLineWidth, \.maxLineWidth),
            pref(Key.limitsLineWidth, \.limitsLineWidth),
            pref(Key.autoPairs, \.autoPairs),
            pref(Key.highlightsSyntax, \.highlightsSyntax),
            descriptor(
                key: Key.partsOfSpeech,
                get: { prefs, _ in prefs.partsOfSpeech.map(\.rawValue).sorted() },
                set: { raw, prefs, _ in
                    prefs.partsOfSpeech = Set(raw.compactMap(PartOfSpeech.init))
                }),
            pref(Key.showsMarkers, \.showsMarkers),
            pref(Key.typewriterScrolling, \.typewriterScrolling),
            rawPref(Key.wordCount, \.wordCount),
            pref(Key.readingSpeed, \.readingSpeed),
            pref(Key.tabWidth, \.tabWidth),
            pref(Key.indentsWithTabs, \.indentsWithTabs),
        ]
    }

    private static func spellingAndIntelligenceDescriptors() -> [Descriptor] {
        typealias Key = Preferences.Key
        return [
            pref(Key.checksSpelling, \.checksSpelling),
            pref(Key.checksGrammar, \.checksGrammar),
            pref(Key.correctsSpelling, \.correctsSpelling),
            pref(Key.smartQuotes, \.smartQuotes),
            pref(Key.smartDashes, \.smartDashes),
            pref(Key.textReplacement, \.textReplacement),
            pref(Key.intelligenceEnabled, \.intelligenceEnabled),
            pref(Key.allowsPrivateCloud, \.allowsPrivateCloud),
        ]
    }
}
