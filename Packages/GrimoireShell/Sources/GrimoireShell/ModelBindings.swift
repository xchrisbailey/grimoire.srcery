import GrimoireCore
import SwiftUI

// Bindings for model values that have no stored property to project: a lookup keyed by an
// item, or a setter whose side effect belongs in the model. SwiftUI's guidance is a labeled
// subscript, which keeps the closure out of view bodies.

public extension Bindable where Value == WindowState {
    /// Whether `id` is the window's project, for the switcher's toggle.
    @MainActor
    subscript(isProject id: Project.ID) -> Binding<Bool> {
        Binding(
            get: { wrappedValue.projectID == id },
            set: { isOn in
                guard isOn else { return }
                Task { await wrappedValue.selectProject(id) }
            })
    }
}

public extension Bindable where Value == Preferences {
    /// Whether syntax highlighting colours `part`, for its toggle.
    @MainActor
    subscript(syntaxPart part: PartOfSpeech) -> Binding<Bool> {
        Binding(
            get: { wrappedValue.partsOfSpeech.contains(part) },
            set: { isOn in
                if isOn {
                    wrappedValue.partsOfSpeech.insert(part)
                } else {
                    wrappedValue.partsOfSpeech.remove(part)
                }
            })
    }

    /// The word-count value the settings picker shows, limited to what the platform offers.
    @MainActor
    subscript(wordCountFor capabilities: PlatformSettingsCapabilities) -> Binding<WordCountDisplay> {
        Binding(
            get: {
                ShellSettings.effectiveWordCountPickerValue(
                    for: wrappedValue.wordCount, capabilities: capabilities)
            },
            set: { wrappedValue.wordCount = $0 })
    }
}

public extension Bindable where Value == ProjectLibrary {
    /// Whether `id` keeps its own extension list, copying `defaultExtensions` when turned on.
    @MainActor
    func projectUsesOwnExtensions(_ id: Project.ID, defaultExtensions: [String]) -> Binding<Bool> {
        Binding(
            get: { wrappedValue.project(id)?.overrides.fileExtensions != nil },
            set: { usesOwn in
                _ = wrappedValue.editProject(id) {
                    $0.overrides.fileExtensions = usesOwn ? defaultExtensions : nil
                }
            })
    }

    /// Where `id` saves pasted images; nil follows the app-wide setting.
    @MainActor
    subscript(projectImageLocation id: Project.ID) -> Binding<ImageLocation?> {
        Binding(
            get: { wrappedValue.project(id)?.overrides.imageLocation },
            set: { location in
                _ = wrappedValue.editProject(id) { $0.overrides.imageLocation = location }
            })
    }

    /// Whether intelligence is off for `id`.
    @MainActor
    subscript(projectIntelligenceOff id: Project.ID) -> Binding<Bool> {
        Binding(
            get: { wrappedValue.project(id)?.overrides.intelligenceOff == true },
            set: { isOff in
                _ = wrappedValue.editProject(id) { $0.overrides.intelligenceOff = isOff ? true : nil }
            })
    }
}

public extension Bindable where Value == Workspace {
    /// A project root's disclosure state. Roots start expanded, so their stored reference
    /// marks a collapsed root.
    @MainActor
    subscript(rootExpansion reference: FileReference) -> Binding<Bool> {
        Binding(
            get: { !(wrappedValue.project?.expandedFolders.contains(reference) ?? false) },
            set: { expanded in
                guard let url = wrappedValue.url(for: reference) else { return }
                wrappedValue.setExpanded(url, !expanded)
            })
    }

    /// A nested folder's disclosure state.
    @MainActor
    subscript(folderExpansion url: URL) -> Binding<Bool> {
        Binding(
            get: { wrappedValue.isExpanded(url) },
            set: { wrappedValue.setExpanded(url, $0) })
    }
}
