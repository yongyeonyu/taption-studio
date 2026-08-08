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
    /// Timeline-handle roles are RGB values because the interaction policy is a
    /// SwiftUI-free, Sendable UX primitive. Keeping the mapping here lets each
    /// theme carry its own handle family without coupling the policy to Color.
    nonisolated var boundaryHandleColors: SubtitleBoundaryHandleColorPalette {
        switch self {
        case .blue:
            return .obsidianGoldDefault
        case .orange:
            return .init(
                arrowIdle: .hex(0xAFA294), diamondIdle: .hex(0xDCD2C6),
                arrowSelected: .hex(0xFF8000), diamondSelected: .hex(0xE77B91),
                mergePreview: .hex(0x47D7A0), moving: .hex(0xE4B84A), error: .hex(0xFF6B6B)
            )
        case .green:
            return .init(
                arrowIdle: .hex(0x99B6A3), diamondIdle: .hex(0xC9DED0),
                arrowSelected: .hex(0x52E252), diamondSelected: .hex(0xF18DB1),
                mergePreview: .hex(0x57E389), moving: .hex(0xD5F76A), error: .hex(0xFF6B6B)
            )
        case .yellow:
            return .init(
                arrowIdle: .hex(0x9BB0BE), diamondIdle: .hex(0xCCDAE4),
                arrowSelected: .hex(0x64C4FF), diamondSelected: .hex(0xF29AAC),
                mergePreview: .hex(0x66E0A0), moving: .hex(0xFFC964), error: .hex(0xFF6B6B)
            )
        case .violetNoir:
            return .init(
                arrowIdle: .hex(0xAAB3BE), diamondIdle: .hex(0xD4D9DF),
                arrowSelected: .hex(0x27F4D2), diamondSelected: .hex(0xEB94AF),
                mergePreview: .hex(0x60D98B), moving: .hex(0xC8D0D6), error: .hex(0xFF6B6B)
            )
        case .arcticBlue:
            return .init(
                arrowIdle: .hex(0x615A4C), diamondIdle: .hex(0x453F35),
                arrowSelected: .hex(0x8F6C00), diamondSelected: .hex(0xB23A78),
                mergePreview: .hex(0x267A42), moving: .hex(0xA35A00), error: .hex(0xB91C1C)
            )
        case .rosePaper:
            return .init(
                arrowIdle: .hex(0x655157), diamondIdle: .hex(0x4A3D42),
                arrowSelected: .hex(0xD6169E), diamondSelected: .hex(0xB4235D),
                mergePreview: .hex(0x267A4A), moving: .hex(0x8A5A00), error: .hex(0xB91C1C)
            )
        case .sageStudio:
            return .init(
                arrowIdle: .hex(0x59665C), diamondIdle: .hex(0x3E4A41),
                arrowSelected: .hex(0x1C7E5D), diamondSelected: .hex(0xB4236A),
                mergePreview: .hex(0x267A42), moving: .hex(0x8A5A00), error: .hex(0xB91C1C)
            )
        case .warmSand:
            return .init(
                arrowIdle: .hex(0x62686F), diamondIdle: .hex(0x464B51),
                arrowSelected: .hex(0x1E2A52), diamondSelected: .hex(0xB4232A),
                mergePreview: .hex(0x267A42), moving: .hex(0x8A5A00), error: .hex(0xB91C1C)
            )
        case .lavenderFog:
            return .init(
                arrowIdle: .hex(0x62686D), diamondIdle: .hex(0x464B50),
                arrowSelected: .hex(0x0079AE), diamondSelected: .hex(0x996B00),
                mergePreview: .hex(0x267A42), moving: .hex(0x8A5A00), error: .hex(0xB91C1C)
            )
        case .auroraContrast:
            return .init(
                arrowIdle: .hex(0x475569), diamondIdle: .hex(0x64748B),
                arrowSelected: .hex(0x836200), diamondSelected: .hex(0xBE185D),
                mergePreview: .hex(0x047857), moving: .hex(0xA16207), error: .hex(0xB91C1C)
            )
        case .fluorescentSplit:
            return .init(
                arrowIdle: .hex(0x46525B), diamondIdle: .hex(0x68737C),
                arrowSelected: .hex(0x159947), diamondSelected: .hex(0xD91680),
                mergePreview: .hex(0x047857), moving: .hex(0xA16207), error: .hex(0xB91C1C)
            )
        case .neonSplit:
            return .init(
                arrowIdle: .hex(0x44505E), diamondIdle: .hex(0x66758A),
                arrowSelected: .hex(0x007F8B), diamondSelected: .hex(0xB91C75),
                mergePreview: .hex(0x047857), moving: .hex(0xA16207), error: .hex(0xB91C1C)
            )
        case .monoContrast:
            return .init(
                arrowIdle: .hex(0x4B5563), diamondIdle: .hex(0x6B7280),
                arrowSelected: .hex(0x0F7A6E), diamondSelected: .hex(0xB91C1C),
                mergePreview: .hex(0x047857), moving: .hex(0xB45309), error: .hex(0xB91C1C)
            )
        case .cobaltSplit:
            return .init(
                arrowIdle: .hex(0x91A0C4), diamondIdle: .hex(0xA6B4D4),
                arrowSelected: .hex(0xFFC906), diamondSelected: .hex(0xC2410C),
                mergePreview: .hex(0x047857), moving: .hex(0xA16207), error: .hex(0xDC2626)
            )
        case .watercolorSplit:
            return .init(
                arrowIdle: .hex(0x7E91A6), diamondIdle: .hex(0xAAB8C8),
                arrowSelected: .hex(0x7FC6B8), diamondSelected: .hex(0xD989A6),
                mergePreview: .hex(0x70B895), moving: .hex(0xD6AE70), error: .hex(0xD65A6F)
            )
        case .amberShieldLight:
            return .init(
                arrowIdle: .hex(0x7A6650), diamondIdle: .hex(0x8A7258),
                arrowSelected: .hex(0xDA291C), diamondSelected: .hex(0xB42318),
                mergePreview: .hex(0x5C7F27), moving: .hex(0xA86F08), error: .hex(0xB42318)
            )
        case .amberShieldDark:
            return .init(
                arrowIdle: .hex(0xB79D7F), diamondIdle: .hex(0xC8AB89),
                arrowSelected: .hex(0xE8302D), diamondSelected: .hex(0xC86B55),
                mergePreview: .hex(0xA7C85C), moving: .hex(0xF1B84B), error: .hex(0xE2644F)
            )
        }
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
