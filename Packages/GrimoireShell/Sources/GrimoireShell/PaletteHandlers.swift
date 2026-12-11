import GrimoireCore
import GrimoireEditor

/// Platform-specific callbacks and commands contributed by the host app (Mac or iOS) to
/// the shared command palette.
@MainActor
public struct PaletteHandlers {
    public var openSettings: (() -> Void)?
    public var bindFolders: (() -> Void)?
    public var castSpell: ((Spell) -> Void)?
    public var runIntelligenceAction: ((String) -> Void)?
    public var runImageAction: ((String) -> Void)?
    public var applyAppearance: ((AppearanceMode) -> Void)?
    public var includesAsk: Bool
    public var includesFocusMode: Bool
    public var includesIntelligence: Bool
    public var includesImageInsert: Bool
    public var includesImageActions: Bool
    public var extraFileCommands: [PaletteItem]
    public var editCommands: [PaletteItem]
    public var extraIntelligenceCommands: [PaletteItem]
    public var extraAppCommands: [PaletteItem]

    public init(
        openSettings: (() -> Void)? = nil,
        bindFolders: (() -> Void)? = nil,
        castSpell: ((Spell) -> Void)? = nil,
        runIntelligenceAction: ((String) -> Void)? = nil,
        runImageAction: ((String) -> Void)? = nil,
        applyAppearance: ((AppearanceMode) -> Void)? = nil,
        includesAsk: Bool = true,
        includesFocusMode: Bool = true,
        includesIntelligence: Bool = true,
        includesImageInsert: Bool = true,
        includesImageActions: Bool = true,
        extraFileCommands: [PaletteItem] = [],
        editCommands: [PaletteItem] = [],
        extraIntelligenceCommands: [PaletteItem] = [],
        extraAppCommands: [PaletteItem] = []
    ) {
        self.openSettings = openSettings
        self.bindFolders = bindFolders
        self.castSpell = castSpell
        self.runIntelligenceAction = runIntelligenceAction
        self.runImageAction = runImageAction
        self.applyAppearance = applyAppearance
        self.includesAsk = includesAsk
        self.includesFocusMode = includesFocusMode
        self.includesIntelligence = includesIntelligence
        self.includesImageInsert = includesImageInsert
        self.includesImageActions = includesImageActions
        self.extraFileCommands = extraFileCommands
        self.editCommands = editCommands
        self.extraIntelligenceCommands = extraIntelligenceCommands
        self.extraAppCommands = extraAppCommands
    }
}
