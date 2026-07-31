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

    static let legacyBlue = SubtitleBoundaryHandleColorPalette(
        arrowIdle: .arrowIdle,
        diamondIdle: .diamondIdle,
        arrowSelected: .fluorescentPurple,
        diamondSelected: .fluorescentRed,
        mergePreview: .fluorescentGreen,
        moving: .fluorescentYellow,
        error: .fluorescentRed
    )
}

extension EditorAccentTheme {
    /// Timeline-handle roles are RGB values because the interaction policy is a
    /// SwiftUI-free, Sendable UX primitive. Keeping the mapping here removes
    /// the old fixed fluorescent palette without coupling the policy to Color.
    nonisolated var boundaryHandleColors: SubtitleBoundaryHandleColorPalette {
        switch self {
        case .blue:
            return .legacyBlue
        case .orange:
            return .init(
                arrowIdle: .hex(0x8F7F76), diamondIdle: .hex(0xA68F82),
                arrowSelected: .hex(0x73DACA), diamondSelected: .hex(0xF7768E),
                mergePreview: .hex(0x7DCFFF), moving: .hex(0xE0AF68), error: .hex(0xF7768E)
            )
        case .green:
            return .init(
                arrowIdle: .hex(0x7C8D78), diamondIdle: .hex(0x91A18C),
                arrowSelected: .hex(0xBB9AF7), diamondSelected: .hex(0xFF7A6E),
                mergePreview: .hex(0x73DACA), moving: .hex(0xFFC468), error: .hex(0xFF7A6E)
            )
        case .yellow:
            return .init(
                arrowIdle: .hex(0x91866F), diamondIdle: .hex(0xA89A7F),
                arrowSelected: .hex(0xFF9E64), diamondSelected: .hex(0xBB568F),
                mergePreview: .hex(0x2AC3DE), moving: .hex(0xFFCA71), error: .hex(0xD66578)
            )
        case .violetNoir:
            return .init(
                arrowIdle: .hex(0x9B86B4), diamondIdle: .hex(0xB39ACB),
                arrowSelected: .hex(0x22D3EE), diamondSelected: .hex(0xF472B6),
                mergePreview: .hex(0x4ADE80), moving: .hex(0xFDE047), error: .hex(0xFB7185)
            )
        case .arcticBlue:
            return .init(
                arrowIdle: .hex(0x64748B), diamondIdle: .hex(0x6B7A91),
                arrowSelected: .hex(0x7C3AED), diamondSelected: .hex(0xC2410C),
                mergePreview: .hex(0x047857), moving: .hex(0xB45309), error: .hex(0xDC2626)
            )
        case .rosePaper:
            return .init(
                arrowIdle: .hex(0x7C6B73), diamondIdle: .hex(0x7A6874),
                arrowSelected: .hex(0x6D28D9), diamondSelected: .hex(0xBE123C),
                mergePreview: .hex(0x0F766E), moving: .hex(0xA16207), error: .hex(0xDC2626)
            )
        case .sageStudio:
            return .init(
                arrowIdle: .hex(0x64756B), diamondIdle: .hex(0x6B7F74),
                arrowSelected: .hex(0x0284C7), diamondSelected: .hex(0xC026D3),
                mergePreview: .hex(0x177F53), moving: .hex(0xA16207), error: .hex(0xDC2626)
            )
        case .warmSand:
            return .init(
                arrowIdle: .hex(0x7C7064), diamondIdle: .hex(0x7C6F5E),
                arrowSelected: .hex(0x4F46E5), diamondSelected: .hex(0xDB2777),
                mergePreview: .hex(0x047857), moving: .hex(0xB45309), error: .hex(0xDC2626)
            )
        case .lavenderFog:
            return .init(
                arrowIdle: .hex(0x766781), diamondIdle: .hex(0x81708D),
                arrowSelected: .hex(0xBE185D), diamondSelected: .hex(0xC2410C),
                mergePreview: .hex(0x0369A1), moving: .hex(0xA16207), error: .hex(0xDC2626)
            )
        case .auroraContrast:
            return .init(
                arrowIdle: .hex(0x475569), diamondIdle: .hex(0x64748B),
                arrowSelected: .hex(0x7E22CE), diamondSelected: .hex(0xBE185D),
                mergePreview: .hex(0x047857), moving: .hex(0xA16207), error: .hex(0xB91C1C)
            )
        case .monoContrast:
            return .init(
                arrowIdle: .hex(0x4B5563), diamondIdle: .hex(0x6B7280),
                arrowSelected: .hex(0x6B21A8), diamondSelected: .hex(0xB91C1C),
                mergePreview: .hex(0x047857), moving: .hex(0xB45309), error: .hex(0xB91C1C)
            )
        case .roseSplit:
            return .init(
                arrowIdle: .hex(0x6B5B64), diamondIdle: .hex(0x735D69),
                arrowSelected: .hex(0x7E22CE), diamondSelected: .hex(0x9F1239),
                mergePreview: .hex(0x0F766E), moving: .hex(0xA16207), error: .hex(0xB91C1C)
            )
        case .sageSplit:
            return .init(
                arrowIdle: .hex(0x52675C), diamondIdle: .hex(0x5B7165),
                arrowSelected: .hex(0x0369A1), diamondSelected: .hex(0xA21CAF),
                mergePreview: .hex(0x047857), moving: .hex(0xA16207), error: .hex(0xB91C1C)
            )
        case .sandSplit:
            return .init(
                arrowIdle: .hex(0x716457), diamondIdle: .hex(0x796A59),
                arrowSelected: .hex(0x4338CA), diamondSelected: .hex(0xBE185D),
                mergePreview: .hex(0x047857), moving: .hex(0x92400E), error: .hex(0xB91C1C)
            )
        case .cobaltSplit:
            return .init(
                arrowIdle: .hex(0x91A0C4), diamondIdle: .hex(0xA6B4D4),
                arrowSelected: .hex(0x0E7490), diamondSelected: .hex(0xC2410C),
                mergePreview: .hex(0x047857), moving: .hex(0xA16207), error: .hex(0xDC2626)
            )
        case .amberShieldLight:
            return .init(
                arrowIdle: .hex(0x7A6650), diamondIdle: .hex(0x8A7258),
                arrowSelected: .hex(0x9A3412), diamondSelected: .hex(0xB91C18),
                mergePreview: .hex(0x4D7C0F), moving: .hex(0xA16207), error: .hex(0xB91C18)
            )
        case .amberShieldDark:
            return .init(
                arrowIdle: .hex(0xB89A72), diamondIdle: .hex(0xC8AA78),
                arrowSelected: .hex(0xF0A868), diamondSelected: .hex(0xE88A6A),
                mergePreview: .hex(0xA8C36A), moving: .hex(0xE8C06A), error: .hex(0xF08A6A)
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
