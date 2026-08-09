import Foundation
import SwiftUI

/// Stable top-level groups shared by every editor theme JSON object.
///
/// The order is authored data as well as validation data: it keeps the file
/// scannable for designers while the exact set prevents one theme from silently
/// omitting an independently editable item.
nonisolated enum EditorThemeColorGroupID {
    static let ordered = [
        "surface", "ink", "accent", "subtitleEditor", "timeline",
        "boundary", "playhead", "globalCanvas", "videoCanvas", "state"
    ]

    static let required = Set(ordered)
}

/// Stable leaf IDs shared by every editor theme.
///
/// Theme files may change HEX values, but not these IDs. Item-specific IDs are
/// intentionally separate even when their current HEX values match. That is
/// the extraction seam for a future standalone theme library and lets a later
/// palette edit change one control without recoloring an unrelated control.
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

    static let subtitleEditorSilenceAddActive = "subtitleEditor.silenceAdd.active"
    static let subtitleEditorSilenceAddInactive = "subtitleEditor.silenceAdd.inactive"
    static let subtitleEditorClose = "subtitleEditor.close"
    static let subtitleEditorSelectionFill = "subtitleEditor.selection.fill"
    static let subtitleEditorSelectionStroke = "subtitleEditor.selection.stroke"

    static let timelineWaveform = "timeline.waveform"
    static let timelineSubtitleSelectionFill = "timeline.subtitleSegment.selection.fill"
    static let timelineSubtitleSelectionStroke = "timeline.subtitleSegment.selection.stroke"
    static let timelineSilenceSelectionFill = "timeline.silenceSegment.selection.fill"
    static let timelineSilenceSelectionStroke = "timeline.silenceSegment.selection.stroke"
    static let timelineSilenceAdd = "timeline.silenceSegment.add"
    static let timelineFitDuration = "timeline.fitDuration"
    static let timelinePlayFill = "timeline.transport.play.fill"
    static let timelinePlayInk = "timeline.transport.play.ink"
    static let timelinePauseFill = "timeline.transport.pause.fill"
    static let timelinePauseInk = "timeline.transport.pause.ink"
    static let timelineEditActive = "timeline.transport.edit.active"
    static let timelineEditInactive = "timeline.transport.edit.inactive"

    static let boundaryArrowIdle = "boundary.arrow.idle"
    static let boundaryArrowSelected = "boundary.arrow.selected"
    static let boundaryArrowStroke = "boundary.arrow.stroke"
    static let boundaryDiamondIdle = "boundary.diamond.idle"
    static let boundaryDiamondSelected = "boundary.diamond.selected"
    static let boundaryMergePreview = "boundary.mergePreview"
    static let boundaryMoving = "boundary.moving"
    static let boundaryError = "boundary.error"

    static let playheadTail = "playhead.tail"
    static let playheadFrontKnob = "playhead.frontKnob"
    static let playheadRearKnob = "playhead.rearKnob"

    static let globalCanvasBackground = "globalCanvas.background"
    static let globalCanvasSubtitleSegment = "globalCanvas.subtitleSegment"
    static let globalCanvasSilenceSegment = "globalCanvas.silenceSegment"

    static let videoCanvasClose = "videoCanvas.close"

    static let stateDestructive = "state.destructive"
    static let stateAlert = "state.alert"
    static let stateWarning = "state.warning"
    static let stateSuccess = "state.success"

    static let singleThemeIDs: Set<String> = [
        surfaceApp, surfacePanel, surfaceElevated, surfaceRecessed,
        surfaceToolbar, surfaceTopRail, surfaceScroll, surfaceTouchWidget,
        inkPrimary, inkSecondary, inkMuted, globalCanvasBackground
    ]

    static let pairedThemeBases: Set<String> = [
        accentSignature, accentA, accentB,
        subtitleEditorSilenceAddActive, subtitleEditorSilenceAddInactive,
        subtitleEditorClose, subtitleEditorSelectionFill,
        subtitleEditorSelectionStroke,
        timelineWaveform, timelineSubtitleSelectionFill,
        timelineSubtitleSelectionStroke, timelineSilenceSelectionFill,
        timelineSilenceSelectionStroke, timelineSilenceAdd,
        timelineFitDuration, timelinePlayFill, timelinePlayInk,
        timelinePauseFill, timelinePauseInk, timelineEditActive,
        timelineEditInactive,
        boundaryArrowIdle, boundaryArrowSelected, boundaryArrowStroke,
        boundaryDiamondIdle, boundaryDiamondSelected, boundaryMergePreview,
        boundaryMoving, boundaryError,
        playheadTail, playheadFrontKnob, playheadRearKnob,
        globalCanvasSubtitleSegment, globalCanvasSilenceSegment,
        videoCanvasClose,
        stateDestructive, stateAlert, stateWarning, stateSuccess
    ]

    static let requiredThemeIDs: Set<String> = {
        singleThemeIDs.union(
            pairedThemeBases.flatMap { base in
                ["\(base).onLight", "\(base).onDark"]
            }
        )
    }()
}

nonisolated enum EditorThemeRoleID {
    static let selection = "selection"
    static let timelineEmphasis = "timeline.emphasis"
    static let timelineEdit = "timeline.edit"
    static let information = "information"
    static let secondaryAction = "secondary.action"

    static let required: Set<String> = [
        selection, timelineEmphasis, timelineEdit, information, secondaryAction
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

nonisolated indirect enum EditorThemeColorNode: Decodable, Equatable, Sendable {
    case hex(String)
    case group([String: EditorThemeColorNode])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let hex = try? container.decode(String.self) {
            self = .hex(hex)
        } else {
            self = .group(try container.decode([String: Self].self))
        }
    }

    func flatten(prefix: String, into result: inout [String: String]) {
        switch self {
        case let .hex(value):
            result[prefix] = value
        case let .group(children):
            for (key, child) in children {
                child.flatten(prefix: "\(prefix).\(key)", into: &result)
            }
        }
    }
}

nonisolated struct EditorThemePaletteDefinition: Decodable, Equatable, Sendable {
    let id: String
    let appearanceFamily: String
    let splitArrangement: String?
    let colorGroups: [String: EditorThemeColorNode]
    let colors: [String: String]

    private enum CodingKeys: String, CodingKey {
        case id, appearanceFamily, splitArrangement, colorGroups
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        appearanceFamily = try container.decode(String.self, forKey: .appearanceFamily)
        splitArrangement = try container.decodeIfPresent(String.self, forKey: .splitArrangement)
        colorGroups = try container.decode(
            [String: EditorThemeColorNode].self,
            forKey: .colorGroups
        )
        var flattened: [String: String] = [:]
        for (groupID, node) in colorGroups {
            node.flatten(prefix: groupID, into: &flattened)
        }
        colors = flattened
    }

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
}

nonisolated enum EditorThemePaletteCatalogError: Error, Equatable {
    case resourceMissing
    case unsupportedSchema(Int)
    case invalidColorGroupOrder
    case duplicateThemeID(String)
    case invalidThemeColorGroups(theme: String)
    case invalidThemeColorIDs(theme: String)
    case invalidRoleIDs
    case invalidRoleBinding(role: String, color: String)
    case invalidHex(String)
    case invalidDisabledOpacity(Double)
}

nonisolated struct EditorThemePaletteCatalog: Decodable, Equatable, Sendable {
    let schemaVersion: Int
    let colorGroupOrder: [String]
    let roleBindings: [String: String]
    let stateRules: EditorThemeStateRules
    let themes: [EditorThemePaletteDefinition]

    private static let validRoleColorBases: Set<String> = [
        EditorThemeColorID.accentA,
        EditorThemeColorID.accentB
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
        guard schemaVersion == 2 else {
            throw EditorThemePaletteCatalogError.unsupportedSchema(schemaVersion)
        }
        guard colorGroupOrder == EditorThemeColorGroupID.ordered else {
            throw EditorThemePaletteCatalogError.invalidColorGroupOrder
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
        guard (0..<1).contains(stateRules.disabledOpacity) else {
            throw EditorThemePaletteCatalogError.invalidDisabledOpacity(
                stateRules.disabledOpacity
            )
        }

        var seen = Set<String>()
        for theme in themes {
            guard seen.insert(theme.id).inserted else {
                throw EditorThemePaletteCatalogError.duplicateThemeID(theme.id)
            }
            guard Set(theme.colorGroups.keys) == EditorThemeColorGroupID.required else {
                throw EditorThemePaletteCatalogError.invalidThemeColorGroups(
                    theme: theme.id
                )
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

    func itemColor(
        themeID: String,
        colorID: String,
        onLightSurface: Bool
    ) -> Color {
        theme(id: themeID).pairedColor(
            colorID,
            onLightSurface: onLightSurface
        )
    }

    func stateColor(
        themeID: String,
        id: String,
        onLightSurface: Bool
    ) -> Color {
        itemColor(
            themeID: themeID,
            colorID: id,
            onLightSurface: onLightSurface
        )
    }

    func stateRGB(
        themeID: String,
        id: String,
        onLightSurface: Bool
    ) -> EditorThemeRGB {
        theme(id: themeID).rgb(
            "\(id).\(onLightSurface ? "onLight" : "onDark")"
        )
    }

    /// The global canvas background is explicit theme data. Split palettes are
    /// initially authored from the lower touch surface, but future tuning now
    /// changes this one leaf without changing any other surface.
    func globalCanvasColor(themeID: String) -> Color {
        theme(id: themeID).color(EditorThemeColorID.globalCanvasBackground)
    }

    func globalCanvasUsesLightSurface(themeID: String) -> Bool {
        theme(id: themeID)
            .rgb(EditorThemeColorID.globalCanvasBackground)
            .relativeLuminance >= 0.5
    }
}

private final class EditorThemePaletteBundleMarker {}
