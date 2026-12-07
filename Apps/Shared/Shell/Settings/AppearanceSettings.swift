import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#endif

/// Settings › Appearance: light or dark, the fonts, the theme for each appearance, and
/// themes borrowed from VS Code.
struct AppearanceSettings: View {
    @State private var themes = ThemeLibrary.shared
    @State private var preferences = Preferences.shared
    @State private var isDropTargeted = false
    @State private var importError: ImportFailure?
    @State private var removing: Theme?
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
                    if let removing { themes.remove(removing.id) }
                }
            } message: {
                Text("The theme is removed from Grimoire. The file it came from isn't touched.")
            }
        #else
        ScrollView {
            content
        }
        #endif
    }

    private var content: some View {
        let effectiveThemes = ShellSettings.effectiveThemeIDs(in: themes)
        return VStack(alignment: .leading, spacing: Space.s4) {
            Picker("Appearance", selection: Binding(get: { themes.appearance }, set: setAppearance)) {
                Text("Match System").tag(AppearanceMode.system)
                Text("Light").tag(AppearanceMode.light)
                Text("Dark").tag(AppearanceMode.dark)
            }
            .pickerStyle(.segmented)
            .fixedSize()

            #if os(macOS)
            if capabilities.showsFontAndTextSize {
                fonts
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
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s4) {
                    themePicker(
                        String(localized: "Light"), dark: false, selection: effectiveThemes.light,
                        set: themes.setLightTheme)
                    themePicker(
                        String(localized: "Dark"), dark: true, selection: effectiveThemes.dark,
                        set: themes.setDarkTheme)
                }
                VStack(alignment: .leading, spacing: Space.s2) {
                    themePicker(
                        String(localized: "Light"), dark: false, selection: effectiveThemes.light,
                        set: themes.setLightTheme)
                    themePicker(
                        String(localized: "Dark"), dark: true, selection: effectiveThemes.dark,
                        set: themes.setDarkTheme)
                }
            }

            #if os(macOS)
            ScrollView {
                themeList
            }
            .frame(minHeight: 200, maxHeight: 280)
            #else
            themeList
            #endif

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
        }
        .padding(Space.s5)
    }

    private var themeList: some View {
        VStack(spacing: Space.s2) {
            ForEach(themes.themes) { theme in
                ThemeRow(
                    theme: theme, isLight: theme.id == themes.lightTheme.id,
                    isDark: theme.id == themes.darkTheme.id,
                    useForLight: { themes.setLightTheme(theme.id) },
                    useForDark: { themes.setDarkTheme(theme.id) },
                    remove: { removing = theme })
            }
        }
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
    /// The prose and code families and sizes, applied to open editors as they change.
    private var fonts: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            HStack(alignment: .firstTextBaseline) {
                Text("Fonts")
                    .bedrockType(.title3)
                Spacer()
                Button("Restore Default Fonts") { preferences.resetFonts() }
                    .disabled(usesDefaultFonts)
            }
            Grid(alignment: .leading, horizontalSpacing: Space.s3, verticalSpacing: Space.s2) {
                GridRow {
                    Text("Prose")
                        .gridColumnAlignment(.trailing)
                    FontPicker(
                        title: String(localized: "Prose font"), family: $preferences.proseFont,
                        brandFamily: Preferences.defaultProseFont, monospacedOnly: false
                    )
                    .labelsHidden()
                    sizeStepper(String(localized: "Prose size"), value: $preferences.proseSize, in: 11...28)
                }
                GridRow {
                    Text("Code")
                    FontPicker(
                        title: String(localized: "Code font"), family: $preferences.codeFont,
                        brandFamily: Preferences.defaultCodeFont, monospacedOnly: true
                    )
                    .labelsHidden()
                    sizeStepper(String(localized: "Code size"), value: $preferences.codeSize, in: 10...24)
                }
            }
        }
    }

    private var usesDefaultFonts: Bool {
        preferences.proseFont == Preferences.defaultProseFont && preferences.proseSize == 15.5
            && preferences.codeFont == Preferences.defaultCodeFont && preferences.codeSize == 14
    }

    private func sizeStepper(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        Stepper(value: value, in: range, step: 0.5) {
            Text("\(value.wrappedValue.formatted(.number.precision(.fractionLength(0...1)))) pt")
                .monospacedDigit()
                .frame(minWidth: 44, alignment: .trailing)
        }
        .accessibilityLabel(title)
        .fixedSize()
    }
    #endif

    /// Themes made for this appearance first, then the rest.
    private func themePicker(
        _ title: String, dark: Bool, selection: String, set: @escaping @Sendable @MainActor (String) -> Void
    ) -> some View {
        Picker(title, selection: Binding(get: { selection }, set: set)) {
            ForEach(themes.themes.filter { $0.isDark == dark }) { theme in
                Text(theme.name).tag(theme.id)
            }
            Divider()
            ForEach(themes.themes.filter { $0.isDark != dark }) { theme in
                Text(theme.name).tag(theme.id)
            }
        }
        .fixedSize()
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

/// One theme: a strip of its colors, its name and where it came from, and which
/// appearance uses it.
private struct ThemeRow: View {
    let theme: Theme
    let isLight: Bool
    let isDark: Bool
    let useForLight: () -> Void
    let useForDark: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: Space.s3) {
            HStack(spacing: Space.s0) {
                ForEach(Array(swatches.enumerated()), id: \.offset) { _, color in
                    Rectangle().fill(Color(color))
                }
            }
            .frame(width: 110, height: 26)
            .clipShape(.rect(cornerRadius: Radius.sm))
            .overlay { RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Colors.border) }

            VStack(alignment: .leading, spacing: Space.s0) {
                Text(theme.name)
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.text)
                Text(origin)
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
            }
            Spacer(minLength: Space.s2)
            pill(String(localized: "Light"), isOn: isLight, action: useForLight)
            pill(String(localized: "Dark"), isOn: isDark, action: useForDark)
        }
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s3)
        .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.md))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.md)
                .strokeBorder(isLight || isDark ? Colors.primary : Colors.border)
        }
        .contextMenu {
            Button("Use for Light", action: useForLight)
            Button("Use for Dark", action: useForDark)
            if case .imported = theme.origin {
                Divider()
                Button("Remove Theme…", role: .destructive, action: remove)
            }
        }
    }

    private var swatches: [PaletteColor] {
        let palette = theme.palette
        return [palette.page, palette.ink, palette.magic, palette.caret, palette.callout]
    }

    private var origin: String {
        switch theme.origin {
        case .builtIn: String(localized: "Built in")
        case .imported(let fileName): String(localized: "Imported from \(fileName)")
        }
    }

    private func pill(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title.uppercased())
                .bedrockType(.caption)
                .padding(.horizontal, Space.s2)
                .padding(.vertical, Space.s1)
                .foregroundStyle(isOn ? Colors.onPrimary : Colors.textMuted)
                .background(isOn ? Colors.primary : Colors.bgSubtle, in: .capsule)
                #if os(iOS)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
                #endif
        }
        .buttonStyle(.plain)
        .help(isOn ? Text("Used in \(title) mode") : Text("Use in \(title) mode"))
    }
}
