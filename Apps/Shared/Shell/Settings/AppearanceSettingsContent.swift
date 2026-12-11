import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

/// Settings › Appearance's form: the appearance, the app icon, the fonts, the Theme families,
/// themes borrowed from VS Code, and the wording toggle.
struct AppearanceSettingsContent: View {
    @Environment(AppIconController.self) private var appIconController
    @Environment(Preferences.self) private var preferences
    @Environment(ThemeLibrary.self) private var themes
    @Environment(\.colorScheme) private var colorScheme
    @State private var importError: ImportFailure?
    @State private var removing: ThemeFamily?
    private let capabilities = PlatformSettingsCapabilities.current

    var body: some View {
        @Bindable var themes = themes
        VStack(alignment: .leading, spacing: Space.s4) {
            Picker("Appearance", selection: $themes.appearance) {
                Text("Match System").tag(AppearanceMode.system)
                Text("Light").tag(AppearanceMode.light)
                Text("Dark").tag(AppearanceMode.dark)
            }
            .pickerStyle(.segmented)
            #if os(macOS)
            .fixedSize()
            #endif

            AppIconPickerSection()

            #if os(macOS)
            if capabilities.showsFontAndTextSize {
                AppearanceFontsSection(preferences: preferences)
            }
            #endif

            HStack(alignment: .firstTextBaseline) {
                Text("Themes")
                    .bedrockType(.title3)
                Spacer()
                #if os(macOS)
                if capabilities.showsThemeImport {
                    Button("Borrow a look from VS Code…", action: chooseFile)
                }
                #endif
            }

            #if os(macOS)
            ScrollView {
                themeGrid
            }
            .frame(minHeight: 220, maxHeight: 320)
            #else
            themeGrid
            #endif

            #if os(macOS)
            if capabilities.showsThemeImport {
                ThemeDropZone(importThemes: importTheme)

                Text(
                    // swiftlint:disable:next line_length
                    "Imported themes bring their editor and syntax colors. Semantic token colors aren't used, and anything a theme leaves out comes from Bedrock."
                )
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            }
            #endif

            WordingSection()

            Button("Restore Defaults", action: restoreDefaults)
                .buttonStyle(.bordered)
        }
        .padding(Space.s5)
        #if os(macOS)
        .onChange(of: themes.appearance) { themes.applyAppearance() }
        .alert(importError?.title ?? "", item: $importError) { _ in
        } message: { failure in
            Text(failure.message)
        }
        .confirmationDialog(
            String(localized: "Remove “\(removing?.name ?? "")”?"),
            item: $removing
        ) { family in
            Button("Remove Theme", role: .destructive) {
                themes.removeFamily(family)
            }
        } message: { _ in
            Text("The theme is removed from Grimoire. The file it came from isn't touched.")
        }
        #endif
    }

    private var themeGrid: some View {
        ThemeFamilyGrid(
            families: themes.families,
            activeFamilyID: themes.activeFamily(isDark: colorScheme == .dark).id,
            remove: capabilities.showsThemeImport ? { removing = $0 } : nil,
            select: { themes.selectFamily($0) })
    }

    private func restoreDefaults() {
        ShellSettings.resetAppearance(
            preferences,
            themes: themes,
            capabilities: capabilities,
            appIconController: appIconController)
        #if os(macOS)
        themes.applyAppearance()
        #endif
    }

    #if os(macOS)
    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json] + ["vsix", "tmTheme"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = true
        panel.message = String(localized: "Choose a VS Code theme (.json) or extension (.vsix).")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls { importTheme(from: url) }
    }

    private func importTheme(from url: URL) {
        do {
            try themes.importThemes(from: url)
        } catch {
            importError = ImportFailure(
                title: String(localized: "Couldn't import “\(url.lastPathComponent)”."),
                message: error.localizedDescription)
        }
    }
    #endif

    private struct ImportFailure {
        var title: String
        var message: String
    }
}
