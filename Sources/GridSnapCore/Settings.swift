import Foundation

/// A global shortcut. Modifiers use Carbon's bit values so they can be handed straight to
/// `RegisterEventHotKey`.
public struct HotKeySpec: Codable, Equatable, Hashable {
    public static let cmd: UInt32 = 0x100
    public static let shift: UInt32 = 0x200
    public static let option: UInt32 = 0x800
    public static let control: UInt32 = 0x1000

    public var keyCode: UInt32
    public var modifiers: UInt32
    /// Human-readable key name, captured when the shortcut was recorded.
    public var label: String

    public init(keyCode: UInt32, modifiers: UInt32, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    public var displayString: String {
        var s = ""
        if modifiers & Self.control != 0 { s += "⌃" }
        if modifiers & Self.option != 0 { s += "⌥" }
        if modifiers & Self.shift != 0 { s += "⇧" }
        if modifiers & Self.cmd != 0 { s += "⌘" }
        return s + label
    }

    /// Glyphs for keys whose `charactersIgnoringModifiers` isn't printable.
    public static let specialKeyLabels: [UInt32: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 117: "⌦",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]
}

/// A saved layout bound to a global shortcut (Divvy's "shortcuts").
public struct Preset: Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var hotKey: HotKeySpec?
    public var grid: GridSize
    public var selection: GridSelection

    public init(id: UUID = UUID(), name: String, hotKey: HotKeySpec?, grid: GridSize, selection: GridSelection) {
        self.id = id
        self.name = name
        self.hotKey = hotKey
        self.grid = grid
        self.selection = selection
    }

    /// Rectangle-style defaults: ⌃⌥ + arrows for halves, ⌃⌥↩ for maximize, ⌃⌥D/F/G for thirds.
    public static func defaults() -> [Preset] {
        let mods = HotKeySpec.control | HotKeySpec.option
        func key(_ code: UInt32, _ label: String) -> HotKeySpec { HotKeySpec(keyCode: code, modifiers: mods, label: label) }
        let g2 = GridSize(cols: 2, rows: 2)
        let g3 = GridSize(cols: 3, rows: 1)
        return [
            Preset(name: "Left Half", hotKey: key(123, "←"), grid: GridSize(cols: 2, rows: 1), selection: GridSelection(col0: 0, row0: 0, col1: 0, row1: 0)),
            Preset(name: "Right Half", hotKey: key(124, "→"), grid: GridSize(cols: 2, rows: 1), selection: GridSelection(col0: 1, row0: 0, col1: 1, row1: 0)),
            Preset(name: "Top Half", hotKey: key(126, "↑"), grid: GridSize(cols: 1, rows: 2), selection: GridSelection(col0: 0, row0: 0, col1: 0, row1: 0)),
            Preset(name: "Bottom Half", hotKey: key(125, "↓"), grid: GridSize(cols: 1, rows: 2), selection: GridSelection(col0: 0, row0: 1, col1: 0, row1: 1)),
            Preset(name: "Maximize", hotKey: key(36, "↩"), grid: GridSize(cols: 1, rows: 1), selection: GridSelection(col0: 0, row0: 0, col1: 0, row1: 0)),
            Preset(name: "First Third", hotKey: key(2, "D"), grid: g3, selection: GridSelection(col0: 0, row0: 0, col1: 0, row1: 0)),
            Preset(name: "Center Third", hotKey: key(3, "F"), grid: g3, selection: GridSelection(col0: 1, row0: 0, col1: 1, row1: 0)),
            Preset(name: "Last Third", hotKey: key(5, "G"), grid: g3, selection: GridSelection(col0: 2, row0: 0, col1: 2, row1: 0)),
            Preset(name: "Top Left Quarter", hotKey: nil, grid: g2, selection: GridSelection(col0: 0, row0: 0, col1: 0, row1: 0)),
            Preset(name: "Top Right Quarter", hotKey: nil, grid: g2, selection: GridSelection(col0: 1, row0: 0, col1: 1, row1: 0)),
            Preset(name: "Bottom Left Quarter", hotKey: nil, grid: g2, selection: GridSelection(col0: 0, row0: 1, col1: 0, row1: 1)),
            Preset(name: "Bottom Right Quarter", hotKey: nil, grid: g2, selection: GridSelection(col0: 1, row0: 1, col1: 1, row1: 1)),
        ]
    }
}

public struct AppSettings: Codable, Equatable {
    public var panelHotKey: HotKeySpec?
    public var defaultGrid: GridSize
    public var resetGridOnShow: Bool
    public var keepPanelOpen: Bool
    public var showPreview: Bool
    public var animations: Bool
    public var margins: Margins
    public var presets: [Preset]

    public init() {
        panelHotKey = HotKeySpec(keyCode: 49, modifiers: HotKeySpec.control | HotKeySpec.option, label: "Space")
        defaultGrid = GridSize(cols: 6, rows: 6)
        resetGridOnShow = true
        keepPanelOpen = false
        showPreview = true
        animations = true
        margins = Margins()
        presets = Preset.defaults()
    }

    private enum CodingKeys: String, CodingKey {
        case panelHotKey, defaultGrid, resetGridOnShow, keepPanelOpen, showPreview, animations, margins, presets
    }

    /// Tolerant decoding: any missing key falls back to its default so old settings files keep working.
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if c.contains(.panelHotKey) { panelHotKey = try c.decodeIfPresent(HotKeySpec.self, forKey: .panelHotKey) }
        defaultGrid = try c.decodeIfPresent(GridSize.self, forKey: .defaultGrid) ?? defaultGrid
        resetGridOnShow = try c.decodeIfPresent(Bool.self, forKey: .resetGridOnShow) ?? resetGridOnShow
        keepPanelOpen = try c.decodeIfPresent(Bool.self, forKey: .keepPanelOpen) ?? keepPanelOpen
        showPreview = try c.decodeIfPresent(Bool.self, forKey: .showPreview) ?? showPreview
        animations = try c.decodeIfPresent(Bool.self, forKey: .animations) ?? animations
        margins = try c.decodeIfPresent(Margins.self, forKey: .margins) ?? margins
        presets = try c.decodeIfPresent([Preset].self, forKey: .presets) ?? presets
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(panelHotKey, forKey: .panelHotKey) // nil encodes as null so "cleared" survives a relaunch
        try c.encode(defaultGrid, forKey: .defaultGrid)
        try c.encode(resetGridOnShow, forKey: .resetGridOnShow)
        try c.encode(keepPanelOpen, forKey: .keepPanelOpen)
        try c.encode(showPreview, forKey: .showPreview)
        try c.encode(animations, forKey: .animations)
        try c.encode(margins, forKey: .margins)
        try c.encode(presets, forKey: .presets)
    }
}
