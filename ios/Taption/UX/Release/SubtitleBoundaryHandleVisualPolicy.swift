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

    fileprivate init(
        definition: EditorThemePaletteDefinition,
        onLightSurface: Bool
    ) {
        func handle(_ id: String) -> SubtitleBoundaryHandleRGB {
            let rgb = definition.pairedRGB(id, onLightSurface: onLightSurface)
            return SubtitleBoundaryHandleRGB(
                red: Double(rgb.red) / 255,
                green: Double(rgb.green) / 255,
                blue: Double(rgb.blue) / 255
            )
        }
        arrowIdle = handle(EditorThemeColorID.boundaryArrowIdle)
        diamondIdle = handle(EditorThemeColorID.boundaryDiamondIdle)
        arrowSelected = handle(EditorThemeColorID.boundaryArrowSelected)
        diamondSelected = handle(EditorThemeColorID.boundaryDiamondSelected)
        mergePreview = handle(EditorThemeColorID.boundaryMergePreview)
        moving = handle(EditorThemeColorID.boundaryMoving)
        error = handle(EditorThemeColorID.boundaryError)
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
        let snapshot = EditorAccentThemeRuntime.currentSnapshot
        return boundaryHandleColors(
            customPalette: self == .custom && snapshot.theme == .custom
                ? snapshot.customPalette
                : nil
        )
    }

    nonisolated func boundaryHandleColors(
        customPalette: EditorThemeCustomPalette?
    ) -> SubtitleBoundaryHandleColorPalette {
        if self == .custom,
           let customPalette,
           let definition = try? customPalette.contrastSafeResolvedDefinition() {
            let onLightSurface: Bool
            switch customPalette.splitArrangement {
            case SplitArrangement.lightUpperDarkLower.rawValue:
                onLightSurface = true
            case SplitArrangement.darkUpperLightLower.rawValue:
                onLightSurface = false
            default:
                onLightSurface = customPalette.appearanceFamily == AppearanceFamily.light.rawValue
            }
            return SubtitleBoundaryHandleColorPalette(
                definition: definition,
                onLightSurface: onLightSurface
            )
        }
        let fallbackTheme = self == .custom ? EditorAccentTheme.blue : self
        return SubtitleBoundaryHandleColorPalette(
            EditorThemePaletteCatalog.bundled.subtitleBoundaryHandleColors(
                themeID: fallbackTheme.rawValue,
                onLightSurface: fallbackTheme.prefersLightAppearance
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
        let snapshot = EditorAccentThemeRuntime.currentSnapshot
        let packaged = TaptionThemeKit.PackagedSubtitleBoundaryHandleVisualState.resolve(
            kind: kind.packaged,
            isSelected: isSelected,
            isMergePreviewActive: isMergePreviewActive,
            isErrorSegment: isErrorSegment,
            isMovingMode: isMovingMode,
            colors: snapshot.theme.boundaryHandleColors(
                customPalette: snapshot.theme == .custom ? snapshot.customPalette : nil
            ).packaged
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
