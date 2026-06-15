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
    static let diamondSelected = SubtitleBoundaryHandleRGB(
        red: 1.0,
        green: 1.0,
        blue: 1.0
    )
    static let diamondIdle = SubtitleBoundaryHandleRGB(
        red: 158.0 / 255.0,
        green: 166.0 / 255.0,
        blue: 174.0 / 255.0
    )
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
        isMovingMode: Bool = false
    ) -> SubtitleBoundaryHandleVisualState {
        let highlighted = isSelected || isMergePreviewActive || isMovingMode
        let idleFill: SubtitleBoundaryHandleRGB = kind == .arrow ? .arrowIdle : .diamondIdle
        let selectedFill: SubtitleBoundaryHandleRGB = kind == .arrow
            ? (isMovingMode ? .fluorescentYellow : .fluorescentPurple)
            : .fluorescentRed
        let mergeFill: SubtitleBoundaryHandleRGB = kind == .arrow ? .fluorescentGreen : .fluorescentGreen
        let errorFill: SubtitleBoundaryHandleRGB = kind == .arrow ? .fluorescentRed : .fluorescentGreen
        return SubtitleBoundaryHandleVisualState(
            fill: isMovingMode && kind == .arrow
                ? .fluorescentYellow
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
