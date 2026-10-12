import Foundation

/// Stable top-level groups shared by every editor theme JSON object.
///
/// The order is authored data as well as validation data: it keeps the file
/// scannable for designers while the exact set prevents one theme from silently
/// omitting an independently editable item.
public enum EditorThemeColorGroupID {
    public static let ordered = [
        "surface", "ink", "accent", "subtitleEditor", "timeline",
        "boundary", "playhead", "globalCanvas", "videoCanvas", "state"
    ]

    public static let required = Set(ordered)
}

/// Stable leaf IDs shared by every editor theme.
///
/// Theme files may change HEX values, but not these IDs. Item-specific IDs are
/// intentionally separate even when their current HEX values match. That is
/// the extraction seam for a future standalone theme library and lets a later
/// palette edit change one control without recoloring an unrelated control.
public enum EditorThemeColorID {
    public static let surfaceApp = "surface.app"
    public static let surfacePanel = "surface.panel"
    public static let surfaceElevated = "surface.elevated"
    public static let surfaceRecessed = "surface.recessed"
    public static let surfaceToolbar = "surface.toolbar"
    public static let surfaceTopRail = "surface.topRail"
    public static let surfaceScroll = "surface.scroll"
    public static let surfaceTouchWidget = "surface.touchWidget"

    public static let inkPrimary = "ink.primary"
    public static let inkSecondary = "ink.secondary"
    public static let inkMuted = "ink.muted"

    public static let accentSignature = "accent.signature"
    public static let accentA = "accent.a"
    public static let accentB = "accent.b"

    public static let subtitleEditorSilenceAddActive = "subtitleEditor.silenceAdd.active"
    public static let subtitleEditorSilenceAddInactive = "subtitleEditor.silenceAdd.inactive"
    public static let subtitleEditorClose = "subtitleEditor.close"
    public static let subtitleEditorSelectionFill = "subtitleEditor.selection.fill"
    public static let subtitleEditorSelectionStroke = "subtitleEditor.selection.stroke"

    public static let timelineWaveform = "timeline.waveform"
    public static let timelineSubtitleSelectionFill = "timeline.subtitleSegment.selection.fill"
    public static let timelineSubtitleSelectionStroke = "timeline.subtitleSegment.selection.stroke"
    public static let timelineSilenceSelectionFill = "timeline.silenceSegment.selection.fill"
    public static let timelineSilenceSelectionStroke = "timeline.silenceSegment.selection.stroke"
    public static let timelineSilenceAdd = "timeline.silenceSegment.add"
    public static let timelineSilenceAddInactive = "timeline.silenceSegment.addInactive"
    public static let timelineFitDuration = "timeline.fitDuration"
    public static let timelineJumpInk = "timeline.transport.jump.ink"
    public static let timelineStepInk = "timeline.transport.step.ink"
    public static let timelineSliceClipInk = "timeline.transport.slice.clip.ink"
    public static let timelineSliceSubtitleInk = "timeline.transport.slice.subtitle.ink"
    public static let timelineEraseClipInk = "timeline.transport.erase.clip.ink"
    public static let timelineEraseSubtitleInk = "timeline.transport.erase.subtitle.ink"
    public static let timelineAlignHereInk = "timeline.transport.alignHere.ink"
    public static let timelinePlayFill = "timeline.transport.play.fill"
    public static let timelinePlayInk = "timeline.transport.play.ink"
    public static let timelinePauseFill = "timeline.transport.pause.fill"
    public static let timelinePauseInk = "timeline.transport.pause.ink"
    public static let timelineEditActive = "timeline.transport.edit.active"
    public static let timelineEditInactive = "timeline.transport.edit.inactive"

    public static let boundaryArrowIdle = "boundary.arrow.idle"
    public static let boundaryArrowSelected = "boundary.arrow.selected"
    public static let boundaryArrowStroke = "boundary.arrow.stroke"
    public static let boundaryDiamondIdle = "boundary.diamond.idle"
    public static let boundaryDiamondSelected = "boundary.diamond.selected"
    public static let boundaryMergePreview = "boundary.mergePreview"
    public static let boundaryMoving = "boundary.moving"
    public static let boundaryError = "boundary.error"

    public static let playheadTail = "playhead.tail"
    public static let playheadFrontKnob = "playhead.frontKnob"
    public static let playheadRearKnob = "playhead.rearKnob"

    public static let globalCanvasBackground = "globalCanvas.background"
    public static let globalCanvasClipSegment = "globalCanvas.clipSegment"
    public static let globalCanvasSubtitleSegment = "globalCanvas.subtitleSegment"
    public static let globalCanvasSilenceSegment = "globalCanvas.silenceSegment"

    public static let videoCanvasClose = "videoCanvas.close"

    public static let stateDestructive = "state.destructive"
    public static let stateAlert = "state.alert"
    public static let stateWarning = "state.warning"
    public static let stateSuccess = "state.success"
    public static let stateQueueFilenameCompleted = "state.queueFilename.completed"
    public static let stateQueueFilenameFailed = "state.queueFilename.failed"
    public static let stateQueueFilenameNoSpeech = "state.queueFilename.noSpeech"
    public static let stateProjectGroupIcon = "state.projectGroup.icon"

    /// Older saved custom themes predate these independently editable queue colors.
    static let backwardCompatibleQueueFilenameIDs: Set<String> = Set(
        [stateQueueFilenameCompleted, stateQueueFilenameFailed, stateQueueFilenameNoSpeech]
            .flatMap { ["\($0).onLight", "\($0).onDark"] }
    )

    /// User themes saved before the recent-project group icon was introduced.
    static let backwardCompatibleProjectGroupIconIDs: Set<String> = [
        "\(stateProjectGroupIcon).onLight",
        "\(stateProjectGroupIcon).onDark"
    ]

    static let backwardCompatibleAddedIDs = backwardCompatibleQueueFilenameIDs
        .union(backwardCompatibleProjectGroupIconIDs)

    public static let singleThemeIDs: Set<String> = [
        surfaceApp, surfacePanel, surfaceElevated, surfaceRecessed,
        surfaceToolbar, surfaceTopRail, surfaceScroll, surfaceTouchWidget,
        inkPrimary, inkSecondary, inkMuted, globalCanvasBackground
    ]

    public static let pairedThemeBases: Set<String> = [
        accentSignature, accentA, accentB,
        subtitleEditorSilenceAddActive, subtitleEditorSilenceAddInactive,
        subtitleEditorClose, subtitleEditorSelectionFill,
        subtitleEditorSelectionStroke,
        timelineWaveform, timelineSubtitleSelectionFill,
        timelineSubtitleSelectionStroke, timelineSilenceSelectionFill,
        timelineSilenceSelectionStroke, timelineSilenceAdd,
        timelineSilenceAddInactive,
        timelineFitDuration, timelineJumpInk, timelineStepInk,
        timelineSliceClipInk, timelineSliceSubtitleInk,
        timelineEraseClipInk, timelineEraseSubtitleInk,
        timelineAlignHereInk, timelinePlayFill, timelinePlayInk,
        timelinePauseFill, timelinePauseInk, timelineEditActive,
        timelineEditInactive,
        boundaryArrowIdle, boundaryArrowSelected, boundaryArrowStroke,
        boundaryDiamondIdle, boundaryDiamondSelected, boundaryMergePreview,
        boundaryMoving, boundaryError,
        playheadTail, playheadFrontKnob, playheadRearKnob,
        globalCanvasClipSegment, globalCanvasSubtitleSegment,
        globalCanvasSilenceSegment,
        videoCanvasClose,
        stateDestructive, stateAlert, stateWarning, stateSuccess,
        stateQueueFilenameCompleted, stateQueueFilenameFailed,
        stateQueueFilenameNoSpeech, stateProjectGroupIcon
    ]

    public static let requiredThemeIDs: Set<String> = {
        singleThemeIDs.union(
            pairedThemeBases.flatMap { base in
                ["\(base).onLight", "\(base).onDark"]
            }
        )
    }()
}

public enum EditorThemeRoleID {
    public static let selection = "selection"
    public static let timelineEmphasis = "timeline.emphasis"
    public static let timelineEdit = "timeline.edit"
    public static let information = "information"
    public static let secondaryAction = "secondary.action"
    public static let transportModeNormal = "transport.mode.normal"
    public static let transportModePrecise = "transport.mode.precise"
    public static let transportModeFast = "transport.mode.fast"

    public static let required: Set<String> = [
        selection, timelineEmphasis, timelineEdit, information, secondaryAction,
        transportModeNormal, transportModePrecise, transportModeFast
    ]
}

public struct EditorThemeRGB: Equatable, Sendable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    public init(hex: String) throws {
        guard hex.count == 7, hex.first == "#",
              let value = UInt32(hex.dropFirst(), radix: 16) else {
            throw EditorThemePaletteCatalogError.invalidHex(hex)
        }
        red = UInt8((value >> 16) & 0xFF)
        green = UInt8((value >> 8) & 0xFF)
        blue = UInt8(value & 0xFF)
    }

    public var relativeLuminance: Double {
        EditorThemeColorMath.relativeLuminance(
            .init(
                red: Int(red),
                green: Int(green),
                blue: Int(blue),
                alpha: 1_000
            )
        )
    }
}

public indirect enum EditorThemeColorNode: Decodable, Equatable, Sendable {
    case hex(String)
    case group([String: EditorThemeColorNode])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let hex = try? container.decode(String.self) {
            self = .hex(hex)
        } else {
            self = .group(try container.decode([String: Self].self))
        }
    }

    public func flatten(prefix: String, into result: inout [String: String]) {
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

public struct EditorThemePaletteDefinition: Decodable, Equatable, Sendable {
    public let id: String
    public let appearanceFamily: String
    public let splitArrangement: String?
    public let colorGroups: [String: EditorThemeColorNode]
    public let colors: [String: String]

    public init(
        id: String,
        appearanceFamily: String,
        splitArrangement: String?,
        colorGroups: [String: EditorThemeColorNode],
        colors: [String: String]
    ) {
        self.id = id
        self.appearanceFamily = appearanceFamily
        self.splitArrangement = splitArrangement
        self.colorGroups = colorGroups
        self.colors = colors
    }

    private enum CodingKeys: String, CodingKey {
        case id, appearanceFamily, splitArrangement, colorGroups
    }

    public init(from decoder: Decoder) throws {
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

    public func rgb(_ id: String) -> EditorThemeRGB {
        guard let hex = colors[id],
              let rgb = try? EditorThemeRGB(hex: hex) else {
            preconditionFailure("Missing validated theme color \(self.id).\(id)")
        }
        return rgb
    }

    public func pairedRGB(_ id: String, onLightSurface: Bool) -> EditorThemeRGB {
        rgb("\(id).\(onLightSurface ? "onLight" : "onDark")")
    }
}

public struct EditorThemeStateRules: Decodable, Equatable, Sendable {
    public let disabledOpacity: Double
}

public enum EditorThemePaletteCatalogError: Error, Equatable {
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

public struct EditorThemePaletteCatalog: Decodable, Equatable, Sendable {
    public let schemaVersion: Int
    public let colorGroupOrder: [String]
    public let roleBindings: [String: String]
    public let stateRules: EditorThemeStateRules
    public let themes: [EditorThemePaletteDefinition]
    public let customThemeDefault: EditorThemeCustomPalette?

    public init(
        schemaVersion: Int,
        colorGroupOrder: [String],
        roleBindings: [String: String],
        stateRules: EditorThemeStateRules,
        themes: [EditorThemePaletteDefinition],
        customThemeDefault: EditorThemeCustomPalette? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.colorGroupOrder = colorGroupOrder
        self.roleBindings = roleBindings
        self.stateRules = stateRules
        self.themes = themes
        self.customThemeDefault = customThemeDefault
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case colorGroupOrder
        case roleBindings
        case stateRules
        case themes
        case customThemeDefault
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        colorGroupOrder = try container.decode([String].self, forKey: .colorGroupOrder)
        roleBindings = try container.decode([String: String].self, forKey: .roleBindings)
        stateRules = try container.decode(EditorThemeStateRules.self, forKey: .stateRules)
        themes = try container.decode([EditorThemePaletteDefinition].self, forKey: .themes)
        customThemeDefault = try container.decodeIfPresent(
            EditorThemeCustomPalette.self,
            forKey: .customThemeDefault
        )
    }

    private static let validRoleColorBases: Set<String> = [
        EditorThemeColorID.accentA,
        EditorThemeColorID.accentB,
        EditorThemeColorID.timelinePlayFill,
        EditorThemeColorID.stateWarning,
        EditorThemeColorID.stateDestructive
    ]

    public static let bundled: Self = {
        do {
            return try loadBundled()
        } catch {
            fatalError("Invalid bundled editor theme catalog: \(error)")
        }
    }()

    public static func decode(_ data: Data) throws -> Self {
        let catalog = try JSONDecoder().decode(Self.self, from: data)
        try catalog.validate()
        return catalog
    }

    private static func loadBundled() throws -> Self {
        guard let url = Bundle.module.url(
            forResource: "editor-theme-palettes",
            withExtension: "json"
        ) else {
            throw EditorThemePaletteCatalogError.resourceMissing
        }
        return try decode(Data(contentsOf: url))
    }

    public func validate() throws {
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
        if let customThemeDefault {
            try customThemeDefault.validate(in: self)
        }
    }

    public func theme(id: String) -> EditorThemePaletteDefinition {
        guard let theme = themes.first(where: { $0.id == id }) else {
            preconditionFailure("Theme catalog is missing persisted id \(id)")
        }
        return theme
    }

    public func roleRGB(
        themeID: String,
        roleID: String,
        onLightSurface: Bool
    ) -> EditorThemeRGB {
        guard let colorID = roleBindings[roleID] else {
            preconditionFailure("Theme catalog is missing role \(roleID)")
        }
        return theme(id: themeID).pairedRGB(
            colorID,
            onLightSurface: onLightSurface
        )
    }

    public func itemRGB(
        themeID: String,
        colorID: String,
        onLightSurface: Bool
    ) -> EditorThemeRGB {
        theme(id: themeID).pairedRGB(
            colorID,
            onLightSurface: onLightSurface
        )
    }

    public func stateRGB(
        themeID: String,
        id: String,
        onLightSurface: Bool
    ) -> EditorThemeRGB {
        theme(id: themeID).rgb(
            "\(id).\(onLightSurface ? "onLight" : "onDark")"
        )
    }

    public func transportModeColor(
        themeID: String,
        mode: EditorThemeTransportMode,
        onLightSurface: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        let roleID: String
        switch mode {
        case .normal:
            roleID = EditorThemeRoleID.transportModeNormal
        case .precise:
            roleID = EditorThemeRoleID.transportModePrecise
        case .fast:
            roleID = EditorThemeRoleID.transportModeFast
        }
        let reference = roleRGB(
            themeID: themeID,
            roleID: roleID,
            onLightSurface: onLightSurface
        )
        let background = theme(id: themeID).rgb(EditorThemeColorID.surfaceTouchWidget)
        return EditorThemeTransportModeColorPolicy.color(
            for: mode,
            reference: .init(
                red: Int(reference.red),
                green: Int(reference.green),
                blue: Int(reference.blue),
                alpha: 1_000
            ),
            onLightSurface: onLightSurface,
            background: .init(
                red: Int(background.red),
                green: Int(background.green),
                blue: Int(background.blue),
                alpha: 1_000
            )
        )
    }

    /// The global canvas background is explicit theme data. Split palettes are
    /// initially authored from the lower touch surface, but future tuning now
    /// changes this one leaf without changing any other surface.
    public func globalCanvasRGB(themeID: String) -> EditorThemeRGB {
        theme(id: themeID).rgb(EditorThemeColorID.globalCanvasBackground)
    }

    public func globalCanvasUsesLightSurface(themeID: String) -> Bool {
        theme(id: themeID)
            .rgb(EditorThemeColorID.globalCanvasBackground)
            .relativeLuminance >= 0.5
    }
}
