import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Settings › Editor: line height and width, how the page behaves, Raw mode and the word
/// count. Fonts are in Settings › Appearance.
struct EditorSettings: View {
    @Environment(Preferences.self) private var preferences
    private let capabilities = PlatformSettingsCapabilities.current

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section {
                #if os(macOS)
                LabeledContent("Line height") {
                    HStack(spacing: Space.s3) {
                        Slider(value: $preferences.lineHeight, in: 1.2...2.2, step: 0.05) {
                            Text("Line height")
                        }
                        .labelsHidden()
                        Text(preferences.lineHeight, format: .number.precision(.fractionLength(2)))
                            .bedrockType(.callout.numeric)
                    }
                }
                Toggle("Limit line length for easier reading", isOn: $preferences.limitsLineWidth)
                LabeledContent("Line width") {
                    HStack(spacing: Space.s3) {
                        Slider(value: $preferences.maxLineWidth, in: 480...1200, step: 20) {
                            Text("Line width")
                        }
                        .labelsHidden()
                        points(preferences.maxLineWidth)
                            .bedrockType(.callout.numeric)
                    }
                }
                .disabled(!preferences.limitsLineWidth)
                #else
                VStack(alignment: .leading, spacing: Space.s2) {
                    LabeledContent("Line height") {
                        Text(preferences.lineHeight, format: .number.precision(.fractionLength(2)))
                    }
                    Slider(value: $preferences.lineHeight, in: 1.2...2.2, step: 0.05) {
                        Text("Line height")
                    }
                }
                Toggle("Limit line length for easier reading", isOn: $preferences.limitsLineWidth)
                VStack(alignment: .leading, spacing: Space.s2) {
                    LabeledContent("Line width") { points(preferences.maxLineWidth) }
                    Slider(value: $preferences.maxLineWidth, in: 480...1200, step: 20) {
                        Text("Line width")
                    }
                }
                .disabled(!preferences.limitsLineWidth)
                #endif
            }
            Section {
                Toggle("Show markdown markers on every line", isOn: $preferences.showsMarkers)
                Toggle("Typewriter scrolling", isOn: $preferences.typewriterScrolling)
                Toggle("Pair brackets, quotes and markdown markers", isOn: $preferences.autoPairs)
                if capabilities.showsFocusMode {
                    Toggle("Fade other text in focus mode", isOn: $preferences.focusDimming)
                    Picker("Keep lit in focus mode", selection: $preferences.focusUnit) {
                        Text("Paragraph").tag(FocusUnit.paragraph)
                        Text("Sentence").tag(FocusUnit.sentence)
                    }
                    .disabled(!preferences.focusDimming)
                }
            } footer: {
                Text(
                    // swiftlint:disable:next line_length
                    "Markers like # and ** normally show only on the block you're writing in. Typewriter scrolling keeps that line in the middle of the window."
                )
                .foregroundStyle(.secondary)
            }
            SyntaxHighlightSettings(preferences: preferences)
            Section {
                if capabilities.showsLineNumbers {
                    Toggle("Show line numbers", isOn: $preferences.showsLineNumbers)
                }
                Stepper(value: $preferences.tabWidth, in: 1...8) {
                    LabeledContent("Tab width") { Text(CountText.spaces(preferences.tabWidth)) }
                }
                Picker("Indent with", selection: $preferences.indentsWithTabs) {
                    Text("Spaces").tag(false)
                    Text("Tabs").tag(true)
                }
            } header: {
                Text("Raw mode")
            } footer: {
                Text(
                    // swiftlint:disable:next line_length
                    "Tab width and indenting also apply to code blocks in Preview. List items always indent with spaces."
                )
                .foregroundStyle(.secondary)
            }
            Section("Word count") {
                Picker("Show word count", selection: $preferences[wordCountFor: capabilities]) {
                    Text("Always").tag(WordCountDisplay.always)
                    if capabilities.showsFocusMode {
                        Text("In Focus Mode").tag(WordCountDisplay.focusMode)
                    }
                    Text("Never").tag(WordCountDisplay.never)
                }
                Stepper(value: $preferences.readingSpeed, in: 100...500, step: 10) {
                    LabeledContent(
                        "Reading speed",
                        value: String(localized: "\(Int(preferences.readingSpeed)) words a minute"))
                }
                .disabled(
                    ShellSettings.effectiveWordCountPickerValue(
                        for: preferences.wordCount, capabilities: capabilities) == .never)
            }
            Section {
                Button("Restore Defaults", action: restoreDefaults)
            }
        }
        .formStyle(.grouped)
        #if os(iOS)
        .scrollContentBackground(.hidden)
        .background(Colors.bg)
        #endif
    }

    private func restoreDefaults() {
        ShellSettings.resetEditor(preferences, capabilities: capabilities)
    }

    private func points(_ value: Double) -> Text {
        Text("\(value, format: .number.precision(.fractionLength(0...1))) pt")
    }
}
