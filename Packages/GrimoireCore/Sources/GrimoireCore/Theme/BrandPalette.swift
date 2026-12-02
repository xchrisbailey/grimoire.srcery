import Foundation

/// An sRGB color as 8-bit components, platform-neutral so GrimoireCore stays free of
/// AppKit and UIKit.
public struct PaletteColor: Hashable, Sendable, CustomStringConvertible {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// `0x1e1e2e` style literal.
    public init(hex: UInt32) {
        self.init(red: UInt8((hex >> 16) & 0xFF), green: UInt8((hex >> 8) & 0xFF), blue: UInt8(hex & 0xFF))
    }

    public var description: String {
        "#" + [red, green, blue].map { String($0, radix: 16).leftPadded(to: 2) }.joined()
    }

    /// A CSS-style hex color: `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa`. A color with alpha
    /// is laid over `background`, since the editor draws themes as opaque colors.
    public init?(hex string: String, over background: PaletteColor? = nil) {
        var digits = string.trimmingCharacters(in: .whitespaces)
        guard digits.hasPrefix("#") else { return nil }
        digits.removeFirst()
        if digits.count == 3 || digits.count == 4 { digits = String(digits.flatMap { [$0, $0] }) }
        guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else { return nil }
        if digits.count == 6 {
            self.init(hex: UInt32(value))
            return
        }
        let color = PaletteColor(hex: UInt32(value >> 8))
        let alpha = Double(value & 0xFF) / 255
        self = (background ?? color).mixed(with: color, amount: alpha)
    }

    /// This color moved `amount` (0...1) of the way toward `other`.
    public func mixed(with other: PaletteColor, amount: Double) -> PaletteColor {
        let fraction = min(max(amount, 0), 1)
        func channel(_ from: UInt8, _ to: UInt8) -> UInt8 {
            UInt8((Double(from) + (Double(to) - Double(from)) * fraction).rounded())
        }
        return PaletteColor(
            red: channel(red, other.red), green: channel(green, other.green), blue: channel(blue, other.blue))
    }

    /// Relative luminance (0 black ... 1 white), for telling dark themes from light ones.
    public var luminance: Double {
        func linear(_ channel: UInt8) -> Double {
            let value = Double(channel) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

extension PaletteColor: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let color = PaletteColor(hex: string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a hex color: \(string)")
        }
        self = color
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// The color roles for editor themes.
///
/// Bedrock Dark and Bedrock Light are the default themes; Catppuccin Mocha, Latte, and
/// other classic palettes are also built in, and imported VS Code themes fill the same roles.
public struct BrandPalette: Codable, Hashable, Sendable {
    public var name: String
    public var isDark: Bool

    /// Page background (base).
    public var page: PaletteColor
    /// Sidebar (mantle).
    public var sidebar: PaletteColor
    public var crust: PaletteColor
    public var surface0: PaletteColor
    public var surface1: PaletteColor
    public var overlay0: PaletteColor
    public var overlay1: PaletteColor
    public var subtext: PaletteColor
    /// Body text.
    public var ink: PaletteColor
    /// Selection, active item, headings in Raw (mauve).
    public var magic: PaletteColor
    /// Caret, unsaved dot, list markers (peach).
    public var caret: PaletteColor
    /// Callouts (yellow).
    public var callout: PaletteColor
    /// Sparkles and MDX tags (pink).
    public var sparkle: PaletteColor
    /// The second sparkle (lavender).
    public var lavender: PaletteColor
    /// Links and keys.
    public var link: PaletteColor
    /// Strings.
    public var string: PaletteColor
    /// Quotes.
    public var quote: PaletteColor
    /// Errors.
    public var error: PaletteColor

    public static let bedrockDark = BrandPalette(
        name: "Bedrock Dark", isDark: true,
        page: PaletteColor(hex: 0x1f1e1c), sidebar: PaletteColor(hex: 0x252420), crust: PaletteColor(hex: 0x27241d),
        surface0: PaletteColor(hex: 0x3b3a36), surface1: PaletteColor(hex: 0x6d6c67),
        overlay0: PaletteColor(hex: 0x878681), overlay1: PaletteColor(hex: 0xa2a19d),
        subtext: PaletteColor(hex: 0xbebdb9), ink: PaletteColor(hex: 0xf8f7f3),
        magic: PaletteColor(hex: 0x7e9afe), caret: PaletteColor(hex: 0xec7e65), callout: PaletteColor(hex: 0xe0a23b),
        sparkle: PaletteColor(hex: 0xe17f97), lavender: PaletteColor(hex: 0xaf8ceb),
        link: PaletteColor(hex: 0x6ba7d9), string: PaletteColor(hex: 0x90aa8d), quote: PaletteColor(hex: 0x62b1b0),
        error: PaletteColor(hex: 0xf17870)
    )

    public static let bedrockLight = BrandPalette(
        name: "Bedrock Light", isDark: false,
        page: PaletteColor(hex: 0xf2f1ec), sidebar: PaletteColor(hex: 0xf8f7f3), crust: PaletteColor(hex: 0xefebe2),
        surface0: PaletteColor(hex: 0xd8d7d2), surface1: PaletteColor(hex: 0x878681),
        overlay0: PaletteColor(hex: 0x878681), overlay1: PaletteColor(hex: 0x6d6c67),
        subtext: PaletteColor(hex: 0x4f5259), ink: PaletteColor(hex: 0x1f1e1c),
        magic: PaletteColor(hex: 0x3b4fd2), caret: PaletteColor(hex: 0xe2664c), callout: PaletteColor(hex: 0xb17900),
        sparkle: PaletteColor(hex: 0xaf3d60), lavender: PaletteColor(hex: 0x7d4dbe),
        link: PaletteColor(hex: 0x3171a1), string: PaletteColor(hex: 0x5b7457), quote: PaletteColor(hex: 0x077b7c),
        error: PaletteColor(hex: 0xc13b3a)
    )

    public static let mocha = BrandPalette(
        name: "Catppuccin Mocha", isDark: true,
        page: PaletteColor(hex: 0x1e1e2e), sidebar: PaletteColor(hex: 0x181825), crust: PaletteColor(hex: 0x11111b),
        surface0: PaletteColor(hex: 0x313244), surface1: PaletteColor(hex: 0x45475a),
        overlay0: PaletteColor(hex: 0x6c7086), overlay1: PaletteColor(hex: 0x7f849c),
        subtext: PaletteColor(hex: 0xa6adc8), ink: PaletteColor(hex: 0xcdd6f4),
        magic: PaletteColor(hex: 0xcba6f7), caret: PaletteColor(hex: 0xfab387), callout: PaletteColor(hex: 0xf9e2af),
        sparkle: PaletteColor(hex: 0xf5c2e7), lavender: PaletteColor(hex: 0xb4befe),
        link: PaletteColor(hex: 0x89b4fa), string: PaletteColor(hex: 0xa6e3a1), quote: PaletteColor(hex: 0x94e2d5),
        error: PaletteColor(hex: 0xf38ba8)
    )

    public static let latte = BrandPalette(
        name: "Catppuccin Latte", isDark: false,
        page: PaletteColor(hex: 0xeff1f5), sidebar: PaletteColor(hex: 0xe6e9ef), crust: PaletteColor(hex: 0xdce0e8),
        surface0: PaletteColor(hex: 0xccd0da), surface1: PaletteColor(hex: 0xbcc0cc),
        overlay0: PaletteColor(hex: 0x9ca0b0), overlay1: PaletteColor(hex: 0x8c8fa1),
        subtext: PaletteColor(hex: 0x6c6f85), ink: PaletteColor(hex: 0x4c4f69),
        magic: PaletteColor(hex: 0x8839ef), caret: PaletteColor(hex: 0xfe640b), callout: PaletteColor(hex: 0xdf8e1d),
        sparkle: PaletteColor(hex: 0xea76cb), lavender: PaletteColor(hex: 0x7287fd),
        link: PaletteColor(hex: 0x1e66f5), string: PaletteColor(hex: 0x40a02b), quote: PaletteColor(hex: 0x179299),
        error: PaletteColor(hex: 0xd20f39)
    )

    /// The default built-in palettes, dark first.
    public static let builtIn = [bedrockDark, bedrockLight]

    public static func `default`(dark: Bool) -> BrandPalette { dark ? bedrockDark : bedrockLight }
}

extension String {
    fileprivate func leftPadded(to length: Int) -> String {
        String(repeating: "0", count: max(0, length - count)) + self
    }
}
