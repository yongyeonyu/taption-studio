import Foundation
import SwiftUI

/// Stable color IDs shared by every editor theme.
///
/// Theme files may change HEX values, but not these IDs. Keeping the ID set
/// outside the UI is the extraction seam for a future standalone theme
/// library, while the JSON role bindings keep screen positions identical
/// across every palette.
nonisolated enum EditorThemeColorID {
    static let surfaceApp = "surface.app"
    static let surfacePanel = "surface.panel"
    static let surfaceElevated = "surface.elevated"
    static let surfaceRecessed = "surface.recessed"
    static let surfaceToolbar = "surface.toolbar"
    static let surfaceTopRail = "surface.topRail"
    static let surfaceScroll = "surface.scroll"
    static let surfaceTouchWidget = "surface.touchWidget"
    static let inkPrimary = "ink.primary"
    static let inkSecondary = "ink.secondary"
    static let inkMuted = "ink.muted"
    static let accentSignature = "accent.signature"
    static let accentA = "accent.a"
    static let accentB = "accent.b"
    static let segmentWhite = "segment.white"

    static let requiredThemeIDs: Set<String> = [
        surfaceApp, surfacePanel, surfaceElevated, surfaceRecessed,
        surfaceToolbar, surfaceTopRail, surfaceScroll, surfaceTouchWidget,
        inkPrimary, inkSecondary, inkMuted,
        "\(accentSignature).onLight", "\(accentSignature).onDark",
        "\(accentA).onLight", "\(accentA).onDark",
        "\(accentB).onLight", "\(accentB).onDark",
        "\(segmentWhite).onLight", "\(segmentWhite).onDark"
    ]
}

nonisolated enum EditorThemeRoleID {
    static let selection = "selection"
    static let timelineEmphasis = "timeline.emphasis"
    static let timelineEdit = "timeline.edit"
    static let timelineWaveform = "timeline.waveform"
    static let information = "information"
    static let secondaryAction = "secondary.action"
    static let globalCanvasSubtitle = "globalCanvas.subtitle"
    static let globalCanvasSilence = "globalCanvas.silence"

    static let required: Set<String> = [
        selection, timelineEmphasis, timelineEdit, timelineWaveform,
        information, secondaryAction, globalCanvasSubtitle,
        globalCanvasSilence
    ]
}

nonisolated enum EditorThemeStateColorID {
    static let destructive = "state.destructive"
    static let alert = "state.alert"
    static let warning = "state.warning"
    static let success = "state.success"

    static let required: Set<String> = [
        "\(destructive).onLight", "\(destructive).onDark",
        "\(alert).onLight", "\(alert).onDark",
        "\(warning).onLight", "\(warning).onDark",
        "\(success).onLight", "\(success).onDark"
    ]
}

nonisolated struct EditorThemeRGB: Equatable, Sendable {
    let red: UInt8
    let green: UInt8
    let blue: UInt8

    init(hex: String) throws {
        guard hex.count == 7, hex.first == "#",
              let value = UInt32(hex.dropFirst(), radix: 16) else {
            throw EditorThemePaletteCatalogError.invalidHex(hex)
        }
        red = UInt8((value >> 16) & 0xFF)
        green = UInt8((value >> 8) & 0xFF)
        blue = UInt8(value & 0xFF)
    }

    func mixed(with other: Self, fraction: Double) -> Self {
        let amount = min(1, max(0, fraction))
        func channel(_ lhs: UInt8, _ rhs: UInt8) -> UInt8 {
            UInt8(
                max(
                    0,
                    min(
                        255,
                        Int((Double(lhs) + (Double(rhs) - Double(lhs)) * amount).rounded())
                    )
                )
            )
        }
        return Self(
            red: channel(red, other.red),
            green: channel(green, other.green),
            blue: channel(blue, other.blue)
        )
    }

    var relativeLuminance: Double {
        func linear(_ channel: UInt8) -> Double {
            let value = Double(channel) / 255
            return value <= 0.04045
                ? value / 12.92
                : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red)
            + 0.7152 * linear(green)
            + 0.0722 * linear(blue)
    }

    private init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    static let nearBlack = Self(red: 0, green: 0, blue: 0)
    static let nearWhite = Self(red: 255, green: 255, blue: 255)
}

extension Color {
    init(editorThemeRGB color: EditorThemeRGB) {
        self.init(
            red: Double(color.red) / 255,
            green: Double(color.green) / 255,
            blue: Double(color.blue) / 255
        )
    }
}

nonisolated struct EditorThemePaletteDefinition: Decodable, Equatable, Sendable {
    let id: String
    let appearanceFamily: String
    let splitArrangement: String?
    let colors: [String: String]

    func rgb(_ id: String) -> EditorThemeRGB {
        guard let hex = colors[id],
              let rgb = try? EditorThemeRGB(hex: hex) else {
            preconditionFailure("Missing validated theme color \(self.id).\(id)")
        }
        return rgb
    }

    func color(_ id: String) -> Color {
        Color(editorThemeRGB: rgb(id))
    }

    func pairedColor(_ id: String, onLightSurface: Bool) -> Color {
        color("\(id).\(onLightSurface ? "onLight" : "onDark")")
    }
}

nonisolated struct EditorThemeStateRules: Decodable, Equatable, Sendable {
    let disabledOpacity: Double
    let colors: [String: String]
}

nonisolated enum EditorThemePaletteCatalogError: Error, Equatable {
    case resourceMissing
    case unsupportedSchema(Int)
    case duplicateThemeID(String)
    case invalidThemeColorIDs(theme: String)
    case invalidStateColorIDs
    case invalidRoleIDs
    case invalidRoleBinding(role: String, color: String)
    case invalidHex(String)
    case invalidDisabledOpacity(Double)
}

nonisolated struct EditorThemePaletteCatalog: Decodable, Equatable, Sendable {
    let schemaVersion: Int
    let roleBindings: [String: String]
    let stateRules: EditorThemeStateRules
    let themes: [EditorThemePaletteDefinition]

    private static let validRoleColorBases: Set<String> = [
        EditorThemeColorID.accentA,
        EditorThemeColorID.accentB,
        EditorThemeColorID.segmentWhite
    ]

    static let bundled: Self = {
        do {
            return try loadBundled()
        } catch {
            fatalError("Invalid bundled editor theme catalog: \(error)")
        }
    }()

    static func decode(_ data: Data) throws -> Self {
        let catalog = try JSONDecoder().decode(Self.self, from: data)
        try catalog.validate()
        return catalog
    }

    private static func loadBundled() throws -> Self {
        let bundles = [Bundle.main, Bundle(for: EditorThemePaletteBundleMarker.self)]
        guard let url = bundles.lazy.compactMap({
            $0.url(forResource: "editor-theme-palettes", withExtension: "json")
        }).first else {
            throw EditorThemePaletteCatalogError.resourceMissing
        }
        return try decode(Data(contentsOf: url))
    }

    func validate() throws {
        guard schemaVersion == 1 else {
            throw EditorThemePaletteCatalogError.unsupportedSchema(schemaVersion)
        }
        guard Set(roleBindings.keys) == EditorThemeRoleID.required else {
            throw EditorThemePaletteCatalogError.invalidRoleIDs
        }
        for (role, color) in roleBindings
        where !Self.validRoleColorBases.contains(color) {
            throw EditorThemePaletteCatalogError.invalidRoleBinding(
                role: role,
                color: color
            )
        }
        guard Set(stateRules.colors.keys) == EditorThemeStateColorID.required else {
            throw EditorThemePaletteCatalogError.invalidStateColorIDs
        }
        guard (0..<1).contains(stateRules.disabledOpacity) else {
            throw EditorThemePaletteCatalogError.invalidDisabledOpacity(
                stateRules.disabledOpacity
            )
        }

        for hex in stateRules.colors.values {
            _ = try EditorThemeRGB(hex: hex)
        }

        var seen = Set<String>()
        for theme in themes {
            guard seen.insert(theme.id).inserted else {
                throw EditorThemePaletteCatalogError.duplicateThemeID(theme.id)
            }
            guard Set(theme.colors.keys) == EditorThemeColorID.requiredThemeIDs else {
                throw EditorThemePaletteCatalogError.invalidThemeColorIDs(
                    theme: theme.id
                )
            }
            for hex in theme.colors.values {
                _ = try EditorThemeRGB(hex: hex)
            }
        }
    }

    func theme(id: String) -> EditorThemePaletteDefinition {
        guard let theme = themes.first(where: { $0.id == id }) else {
            preconditionFailure("Theme catalog is missing persisted id \(id)")
        }
        return theme
    }

    func roleColor(
        themeID: String,
        roleID: String,
        onLightSurface: Bool
    ) -> Color {
        guard let colorID = roleBindings[roleID] else {
            preconditionFailure("Theme catalog is missing role \(roleID)")
        }
        return theme(id: themeID).pairedColor(
            colorID,
            onLightSurface: onLightSurface
        )
    }

    func stateColor(_ id: String, onLightSurface: Bool) -> Color {
        Color(editorThemeRGB: stateRGB(id, onLightSurface: onLightSurface))
    }

    func stateRGB(_ id: String, onLightSurface: Bool) -> EditorThemeRGB {
        let key = "\(id).\(onLightSurface ? "onLight" : "onDark")"
        guard let hex = stateRules.colors[key],
              let rgb = try? EditorThemeRGB(hex: hex) else {
            preconditionFailure("Theme catalog is missing state color \(key)")
        }
        return rgb
    }

    /// Flat 50:50 bridge for a split canvas. Before mixing, the light surface
    /// is darkened slightly and the dark surface is lightened slightly. This
    /// implements the requested white-a-little-darker, dark-a-little-brighter
    /// midpoint without a gradient or an extra hand-authored color.
    func globalCanvasColor(themeID: String) -> Color {
        let theme = theme(id: themeID)
        guard theme.appearanceFamily == "split" else {
            return theme.color(EditorThemeColorID.surfaceRecessed)
        }

        let upper = theme.rgb(EditorThemeColorID.surfaceRecessed)
        let lower = theme.rgb(EditorThemeColorID.surfaceTouchWidget)
        let lightIsUpper = theme.splitArrangement == "lightUpperDarkLower"
        let light = lightIsUpper ? upper : lower
        let dark = lightIsUpper ? lower : upper
        let adjustedLight = light.mixed(with: .nearBlack, fraction: 0.08)
        let adjustedDark = dark.mixed(with: .nearWhite, fraction: 0.08)
        return Color(
            editorThemeRGB: adjustedLight.mixed(with: adjustedDark, fraction: 0.5)
        )
    }
}

private final class EditorThemePaletteBundleMarker {}
