import Bedrock
import GrimoireCore
import GrimoireEditor
import SwiftUI

/// The current shortcut as a button; clicked, it waits for the next key press.
struct ShortcutRecorder: View {
    enum Result {
        case cancel, clear
        case combo(KeyCombo)
    }

    let action: ShortcutAction
    let title: LocalizedStringResource
    let combo: KeyCombo?
    let isRecording: Bool
    let begin: () -> Void
    let finish: (Result) -> Void
    @State private var monitor: Any?

    var body: some View {
        Button(action: begin) {
            Text(label)
                .bedrockType(.caption.numeric)
                .foregroundStyle(isRecording ? Colors.primaryText : Colors.text)
                .frame(minWidth: 72)
                .padding(.horizontal, Space.s2)
                .padding(.vertical, Space.s1)
                .background(Colors.bgSubtle, in: .rect(cornerRadius: Radius.sm))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .strokeBorder(isRecording ? Colors.primary : Colors.border)
                }
        }
        .buttonStyle(.plain)
        .help(Text("Click, then press the new shortcut"))
        .accessibilityLabel(Text(LocalizedStringResource("\(title) shortcut")))
        .accessibilityValue(Text(isRecording ? label : combo?.display ?? String(localized: "None")))
        .onChange(of: isRecording, initial: true) { _, isOn in isOn ? startMonitoring() : stopMonitoring() }
        .onDisappear(perform: stopMonitoring)
        .contextMenu {
            if combo != action.defaultCombo {
                Button("Use Default (\(action.defaultCombo.display))") {
                    finish(.combo(action.defaultCombo))
                }
            }
            if combo != nil {
                Button("Remove Shortcut") { finish(.clear) }
            }
        }
    }

    private var label: String {
        if isRecording { return String(localized: "Type shortcut…") }
        return combo?.display ?? String(localized: "None")
    }

    private func startMonitoring() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let combo = KeyCombo(event: event)
            if combo == KeyCombo(.escape, []) {
                finish(.cancel)
            } else if combo == KeyCombo(.delete, []) || combo == KeyCombo(.forwardDelete, []) {
                finish(.clear)
            } else if let combo {
                finish(.combo(combo))
            }
            return nil
        }
    }

    private func stopMonitoring() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
