import CoreGraphics
import TaptionThemeKit

nonisolated enum SubtitleBoundaryHandleKind: Sendable {
    case arrow
    case diamond

    fileprivate var packaged: TaptionThemeKit.PackagedSubtitleBoundaryHandleKind {
        switch self {
        case .arrow: .arrow
        case .diamond: .diamond
        }
    }
}

nonisolated struct SubtitleBoundaryHandleRGB: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    fileprivate init(
        _ packaged: TaptionThemeKit.PackagedSubtitleBoundaryHandleRGB
    ) {
        red = packaged.red
        green = packaged.green
        blue = packaged.blue
    }

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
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

    fileprivate init(
        _ packaged: TaptionThemeKit.PackagedSubtitleBoundaryHandleColorPalette
    ) {
        arrowIdle = .init(packaged.arrowIdle)
        diamondIdle = .init(packaged.diamondIdle)
        arrowSelected = .init(packaged.arrowSelected)
        diamondSelected = .init(packaged.diamondSelected)
        mergePreview = .init(packaged.mergePreview)
        moving = .init(packaged.moving)
        error = .init(packaged.error)
    }

    fileprivate var packaged: TaptionThemeKit.PackagedSubtitleBoundaryHandleColorPalette {
        .init(
            arrowIdle: .init(
                red: arrowIdle.red,
                green: arrowIdle.green,
                blue: arrowIdle.blue
            ),
            diamondIdle: .init(
                red: diamondIdle.red,
                green: diamondIdle.green,
                blue: diamondIdle.blue
            ),
            arrowSelected: .init(
                red: arrowSelected.red,
                green: arrowSelected.green,
                blue: arrowSelected.blue
            ),
            diamondSelected: .init(
                red: diamondSelected.red,
                green: diamondSelected.green,
                blue: diamondSelected.blue
            ),
            mergePreview: .init(
                red: mergePreview.red,
                green: mergePreview.green,
                blue: mergePreview.blue
            ),
            moving: .init(
                red: moving.red,
                green: moving.green,
                blue: moving.blue
            ),
            error: .init(
                red: error.red,
                green: error.green,
                blue: error.blue
            )
        )
    }
}

enum SubtitleBoundaryArrowMetrics {
    static let legacyVisibleSize = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics.legacyVisibleSize
    )
    static let visibleSize = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics.visibleSize
    )
    static let visibleWidth = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics.visibleWidth
    )
    static let visibleHeight = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics.visibleHeight
    )
    static let legacyRectangularBodyWidthRatio = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics
            .legacyRectangularBodyWidthRatio
    )
    static let rectangularBodyWidthScale = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics.rectangularBodyWidthScale
    )
    static let shaftHalfHeightRatio = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics.shaftHalfHeightRatio
    )
    static let rectangularBodyWidthRatio = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics.rectangularBodyWidthRatio
    )
    static let headToNeckWidthRatio = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics.headToNeckWidthRatio
    )
    static let bodyHeightRatio = CGFloat(
        TaptionThemeKit.PackagedSubtitleBoundaryArrowMetrics.bodyHeightRatio
    )
}

extension EditorAccentTheme {
    nonisolated var boundaryHandleColors: SubtitleBoundaryHandleColorPalette {
        SubtitleBoundaryHandleColorPalette(
            EditorThemePaletteCatalog.bundled.subtitleBoundaryHandleColors(
                themeID: rawValue,
                onLightSurface: prefersLightAppearance
            )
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
        isMovingMode: Bool = false
    ) -> Self {
        let packaged = TaptionThemeKit.PackagedSubtitleBoundaryHandleVisualState.resolve(
            kind: kind.packaged,
            isSelected: isSelected,
            isMergePreviewActive: isMergePreviewActive,
            isErrorSegment: isErrorSegment,
            isMovingMode: isMovingMode,
            colors: EditorAccentThemeRuntime.currentTheme.boundaryHandleColors.packaged
        )
        let accessibilityValue: String
        switch packaged.emphasis {
        case .normal:
            accessibilityValue = "normal"
        case .selected:
            accessibilityValue = "selected"
        case .mergePreview:
            accessibilityValue = "merge preview"
        case .moving:
            accessibilityValue = "moving"
        }
        return Self(
            fill: .init(packaged.fill),
            scale: packaged.scale,
            isHighlighted: packaged.isHighlighted,
            accessibilityValue: accessibilityValue
        )
    }
}
