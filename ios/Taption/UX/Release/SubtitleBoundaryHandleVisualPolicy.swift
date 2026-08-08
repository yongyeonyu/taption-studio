import CoreGraphics
import Foundation

nonisolated enum SubtitleBoundaryHandleKind: Sendable {
    case arrow
    case diamond
}

nonisolated enum SubtitleBoundaryArrowMetrics {
    static let legacyVisibleSize: CGFloat = 24
    static let visibleSize: CGFloat = 24
    static let visibleWidth: CGFloat = visibleSize
    static let visibleHeight: CGFloat = visibleSize
    static let legacyRectangularBodyWidthRatio: CGFloat = 0.64
    static let rectangularBodyWidthScale: CGFloat = 0.78125
    static let shaftHalfHeightRatio: CGFloat = 0.25

    static let rectangularBodyWidthRatio: CGFloat =
        legacyRectangularBodyWidthRatio * rectangularBodyWidthScale

    static let headToNeckWidthRatio: CGFloat = 1 - rectangularBodyWidthRatio
    static let bodyHeightRatio: CGFloat = shaftHalfHeightRatio * 2
}

nonisolated struct SubtitleBoundaryHandleRGB: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    static let fluorescentGreen = SubtitleBoundaryHandleRGB(
        red: 68.0 / 255.0,
        green: 1.0,
        blue: 136.0 / 255.0
    )
    static let fluorescentYellow = SubtitleBoundaryHandleRGB(
        red: 1.0,
        green: 1.0,
        blue: 0.0
    )
    static let fluorescentPurple = SubtitleBoundaryHandleRGB(
        red: 196.0 / 255.0,
        green: 96.0 / 255.0,
        blue: 1.0
    )
    static let fluorescentRed = SubtitleBoundaryHandleRGB(
        red: 1.0,
        green: 0.07,
        blue: 0.47
    )
    static let arrowIdle = SubtitleBoundaryHandleRGB(
        red: 136.0 / 255.0,
        green: 136.0 / 255.0,
        blue: 136.0 / 255.0
    )
    static let diamondIdle = SubtitleBoundaryHandleRGB(
        red: 158.0 / 255.0,
        green: 166.0 / 255.0,
        blue: 174.0 / 255.0
    )

    static func hex(_ value: UInt32) -> SubtitleBoundaryHandleRGB {
        SubtitleBoundaryHandleRGB(
            red: Double((value >> 16) & 0xff) / 255.0,
            green: Double((value >> 8) & 0xff) / 255.0,
            blue: Double(value & 0xff) / 255.0
        )
    }
}

nonisolated struct SubtitleBoundaryHandleColorPalette: Equatable, Sendable {
    let arrowIdle: SubtitleBoundaryHandleRGB
    let diamondIdle: SubtitleBoundaryHandleRGB
    let arrowSelected: SubtitleBoundaryHandleRGB
    let diamondSelected: SubtitleBoundaryHandleRGB
    let mergePreview: SubtitleBoundaryHandleRGB
    let moving: SubtitleBoundaryHandleRGB
    let error: SubtitleBoundaryHandleRGB

    static let obsidianGoldDefault = SubtitleBoundaryHandleColorPalette(
        arrowIdle: .hex(0x8A8D94), diamondIdle: .hex(0xAAAEB6),
        arrowSelected: .hex(0xC9A227), diamondSelected: .hex(0xFF5A5F),
        mergePreview: .hex(0x42F57B), moving: .hex(0xFFD200), error: .hex(0xFF5A5F)
    )

    // Keep the old symbol as an internal compatibility alias for callers that
    // still resolve the original default palette directly.
    static let legacyBlue = obsidianGoldDefault
}

extension EditorAccentTheme {
    /// Timeline handle positions consume the same A/B/state roles as every
    /// other theme surface. The policy remains SwiftUI-free and Sendable by
    /// converting the catalog RGB values at this boundary.
    nonisolated var boundaryHandleColors: SubtitleBoundaryHandleColorPalette {
        let catalog = EditorThemePaletteCatalog.bundled
        let theme = catalog.theme(id: rawValue)
        let onLight = prefersLightAppearance

        func handle(_ rgb: EditorThemeRGB) -> SubtitleBoundaryHandleRGB {
            SubtitleBoundaryHandleRGB(
                red: Double(rgb.red) / 255,
                green: Double(rgb.green) / 255,
                blue: Double(rgb.blue) / 255
            )
        }

        func pair(_ id: String) -> SubtitleBoundaryHandleRGB {
            handle(
                theme.rgb("\(id).\(onLight ? "onLight" : "onDark")")
            )
        }

        func state(_ id: String) -> SubtitleBoundaryHandleRGB {
            if self == .pastelMonoLight {
                return pair(
                    id == EditorThemeStateColorID.destructive
                        || id == EditorThemeStateColorID.alert
                        ? EditorThemeColorID.accentA
                        : EditorThemeColorID.accentB
                )
            }
            return handle(catalog.stateRGB(id, onLightSurface: onLight))
        }

        return SubtitleBoundaryHandleColorPalette(
            arrowIdle: handle(theme.rgb(EditorThemeColorID.inkMuted)),
            diamondIdle: handle(theme.rgb(EditorThemeColorID.inkSecondary)),
            arrowSelected: pair(EditorThemeColorID.accentA),
            diamondSelected: pair(EditorThemeColorID.accentB),
            mergePreview: state(EditorThemeStateColorID.success),
            moving: pair(EditorThemeColorID.accentB),
            error: state(EditorThemeStateColorID.destructive)
        )
    }
}
nonisolated struct SubtitleBoundaryHandleVisualState: Equatable, Sendable {
    let fill: SubtitleBoundaryHandleRGB
    let scale: Double
    let isHighlighted: Bool
    let accessibilityValue: String

    static func resolve(
        kind: SubtitleBoundaryHandleKind,
        isSelected: Bool,
        isMergePreviewActive: Bool = false,
        isErrorSegment: Bool = false,
        isMovingMode: Bool = false,
        colors: SubtitleBoundaryHandleColorPalette = EditorAccentThemeRuntime.currentTheme.boundaryHandleColors
    ) -> SubtitleBoundaryHandleVisualState {
        let highlighted = isSelected || isMergePreviewActive || isMovingMode
        let idleFill: SubtitleBoundaryHandleRGB = kind == .arrow ? colors.arrowIdle : colors.diamondIdle
        let selectedFill: SubtitleBoundaryHandleRGB = kind == .arrow
            ? (isMovingMode ? colors.moving : colors.arrowSelected)
            : colors.diamondSelected
        let mergeFill = colors.mergePreview
        let errorFill: SubtitleBoundaryHandleRGB = kind == .arrow ? colors.error : colors.mergePreview
        return SubtitleBoundaryHandleVisualState(
            fill: isMovingMode && kind == .arrow
                ? colors.moving
                : (isErrorSegment
                ? errorFill
                : (isSelected
                ? selectedFill
                : (isMergePreviewActive ? mergeFill : idleFill))),
            scale: kind == .diamond && isMergePreviewActive ? 1.36 : 1.0,
            isHighlighted: highlighted,
            accessibilityValue: isMovingMode ? "moving" : (isMergePreviewActive ? "merge preview" : (highlighted ? "selected" : "normal"))
        )
    }
}
