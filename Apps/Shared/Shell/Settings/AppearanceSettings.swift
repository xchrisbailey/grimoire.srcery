import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#endif

/// Settings › Appearance: light or dark, the app icon, the fonts, the Theme families, and
/// themes borrowed from VS Code.
struct AppearanceSettings: View {
    @Environment(AppIconController.self) private var appIconController
    @Environment(\.colorScheme) private var colorScheme
    @State private var themes = ThemeLibrary.shared
    @State private var preferences = Preferences.shared
    @State private var isDropTargeted = false
    @State private var importError: ImportFailure?
    @State private var removing: ThemeFamily?
    private let capabilities = PlatformSettingsCapabilities.current

    var body: some View {
        #if os(macOS)
        content
            .alert(
                importError?.title ?? "",
                isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importError?.message ?? "")
            }
            .confirmationDialog(
                String(localized: "Remove “\(removing?.name ?? "")”?"),
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
            ) {
                Button("Remove Theme", role: .destructive) {
                    if let removing { themes.removeFamily(removing) }
                }
            } message: {
                Text("The theme is removed from Grimoire. The file it came from isn't touched.")
            }
        #else
        ScrollView {
            content
        }
        .background(Colors.bg)
        #endif
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            Picker("Appearance", selection: Binding(get: { themes.appearance }, set: setAppearance)) {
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

            VStack(alignment: .leading, spacing: Space.s3) {
                Text("Choosing a family sets the theme for Light and Dark together.")
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                #if os(macOS)
                ScrollView {
                    themeGrid
                }
                .frame(minHeight: 220, maxHeight: 320)
                #else
                themeGrid
                #endif
            }

            #if os(macOS)
            if capabilities.showsThemeImport {
                dropZone

                Text(
                    // swiftlint:disable:next line_length
                    "Imported themes bring their editor and syntax colors. Semantic token colors aren't used, and anything a theme leaves out comes from Bedrock."
                )
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            }
            #endif

            wording

            Button("Restore Defaults", action: restoreDefaults)
                .buttonStyle(.bordered)
        }
        .padding(Space.s5)
    }

    private var themeGrid: some View {
        ThemeFamilyGrid(
            families: themes.families,
            activeFamilyID: themes.activeFamily(isDark: colorScheme == .dark).id,
            remove: capabilities.showsThemeImport ? { removing = $0 } : nil,
            select: { themes.selectFamily($0) })
    }

    /// The wording toggle, at the foot of Appearance.
    private var wording: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("Wording")
                .bedrockType(.title3)
            Toggle("Use magic wording", isOn: $preferences.usesMagicWording)
            Text(
                // swiftlint:disable:next line_length
                "Names features in fantasy terms: Incantations for the command palette, Spells for the block menu, Summon to open a page. Only the names change."
            )
            .bedrockType(.caption)
            .foregroundStyle(Colors.textMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    #if os(macOS)
    private var dropZone: some View {
        HStack(spacing: Space.s3) {
            Image(systemName: "sparkle")
                .bedrockType(.title3)
                .foregroundStyle(Colors.primary)
                .accessibilityHidden(true)
            Text("Drop a VS Code theme here (.json or .vsix) to borrow its look.")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            Spacer(minLength: Space.s0)
        }
        .padding(Space.s4)
        .frame(maxWidth: .infinity)
        .background(isDropTargeted ? Colors.primarySubtle : .clear, in: .rect(cornerRadius: Radius.lg))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.lg)
                .strokeBorder(
                    isDropTargeted ? Colors.primary : Colors.borderStrong,
                    style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
        .dropDestination(for: URL.self) { urls, _ in
            for url in urls { importThemes(from: url) }
            return !urls.isEmpty
        } isTargeted: {
            isDropTargeted = $0
        }
    }
    #endif

    private func setAppearance(_ mode: AppearanceMode) {
        themes.setAppearance(mode)
        #if os(macOS)
        themes.applyAppearance()
        #endif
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
        for url in panel.urls { importThemes(from: url) }
    }

    private func importThemes(from url: URL) {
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

#Preview("Appearance Settings (Light)") {
    AppearanceSettings()
        .background(Colors.bg)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(PreviewAppIconApplier.makeController())
        .environment(\.colorScheme, .light)
}

#Preview("Appearance Settings (Dark)") {
    AppearanceSettings()
        .background(Colors.bg)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(PreviewAppIconApplier.makeController(selectedIcon: .linenTome))
        .environment(\.colorScheme, .dark)
}
