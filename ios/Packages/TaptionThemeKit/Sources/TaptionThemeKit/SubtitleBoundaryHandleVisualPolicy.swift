public enum PackagedSubtitleBoundaryHandleKind: Sendable {
    case arrow
    case diamond
}

public enum PackagedSubtitleBoundaryArrowMetrics {
    public static let legacyVisibleSize: Double = 24
    public static let visibleSize: Double = 24
    public static let visibleWidth: Double = visibleSize
    public static let visibleHeight: Double = visibleSize
    public static let legacyRectangularBodyWidthRatio: Double = 0.64
    public static let rectangularBodyWidthScale: Double = 0.78125
    public static let shaftHalfHeightRatio: Double = 0.25
    public static let rectangularBodyWidthRatio =
        legacyRectangularBodyWidthRatio * rectangularBodyWidthScale
    public static let headToNeckWidthRatio = 1 - rectangularBodyWidthRatio
    public static let bodyHeightRatio = shaftHalfHeightRatio * 2
}

public struct PackagedSubtitleBoundaryHandleRGB: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static func hex(_ value: UInt32) -> Self {
        Self(
            red: Double((value >> 16) & 0xff) / 255,
            green: Double((value >> 8) & 0xff) / 255,
            blue: Double(value & 0xff) / 255
        )
    }
}

public struct PackagedSubtitleBoundaryHandleColorPalette: Equatable, Sendable {
    public let arrowIdle: PackagedSubtitleBoundaryHandleRGB
    public let diamondIdle: PackagedSubtitleBoundaryHandleRGB
    public let arrowSelected: PackagedSubtitleBoundaryHandleRGB
    public let diamondSelected: PackagedSubtitleBoundaryHandleRGB
    public let mergePreview: PackagedSubtitleBoundaryHandleRGB
    public let moving: PackagedSubtitleBoundaryHandleRGB
    public let error: PackagedSubtitleBoundaryHandleRGB

    public init(
        arrowIdle: PackagedSubtitleBoundaryHandleRGB,
        diamondIdle: PackagedSubtitleBoundaryHandleRGB,
        arrowSelected: PackagedSubtitleBoundaryHandleRGB,
        diamondSelected: PackagedSubtitleBoundaryHandleRGB,
        mergePreview: PackagedSubtitleBoundaryHandleRGB,
        moving: PackagedSubtitleBoundaryHandleRGB,
        error: PackagedSubtitleBoundaryHandleRGB
    ) {
        self.arrowIdle = arrowIdle
        self.diamondIdle = diamondIdle
        self.arrowSelected = arrowSelected
        self.diamondSelected = diamondSelected
        self.mergePreview = mergePreview
        self.moving = moving
        self.error = error
    }
}

/// Copy-neutral semantic emphasis for the app's accessibility adapter.
public enum PackagedSubtitleBoundaryHandleEmphasis: Equatable, Sendable {
    case normal
    case selected
    case mergePreview
    case moving
}

public struct PackagedSubtitleBoundaryHandleVisualState: Equatable, Sendable {
    public let fill: PackagedSubtitleBoundaryHandleRGB
    public let scale: Double
    public let isHighlighted: Bool
    public let emphasis: PackagedSubtitleBoundaryHandleEmphasis

    public init(
        fill: PackagedSubtitleBoundaryHandleRGB,
        scale: Double,
        isHighlighted: Bool,
        emphasis: PackagedSubtitleBoundaryHandleEmphasis
    ) {
        self.fill = fill
        self.scale = scale
        self.isHighlighted = isHighlighted
        self.emphasis = emphasis
    }

    public static func resolve(
        kind: PackagedSubtitleBoundaryHandleKind,
        isSelected: Bool,
        isMergePreviewActive: Bool = false,
        isErrorSegment: Bool = false,
        isMovingMode: Bool = false,
        colors: PackagedSubtitleBoundaryHandleColorPalette
    ) -> Self {
        let highlighted = isSelected || isMergePreviewActive || isMovingMode
        let idleFill = kind == .arrow ? colors.arrowIdle : colors.diamondIdle
        let selectedFill = kind == .arrow
            ? (isMovingMode ? colors.moving : colors.arrowSelected)
            : colors.diamondSelected
        let errorFill = kind == .arrow ? colors.error : colors.mergePreview
        return Self(
            fill: isMovingMode && kind == .arrow
                ? colors.moving
                : (isErrorSegment
                    ? errorFill
                    : (isSelected
                        ? selectedFill
                        : (isMergePreviewActive ? colors.mergePreview : idleFill))),
            scale: kind == .diamond && isMergePreviewActive ? 1.36 : 1,
            isHighlighted: highlighted,
            emphasis: isMovingMode
                ? .moving
                : (isMergePreviewActive
                    ? .mergePreview
                    : (highlighted ? .selected : .normal))
        )
    }
}

public extension EditorThemePaletteCatalog {
    func subtitleBoundaryHandleColors(
        themeID: String,
        onLightSurface: Bool
    ) -> PackagedSubtitleBoundaryHandleColorPalette {
        let definition = theme(id: themeID)
        func handle(_ id: String) -> PackagedSubtitleBoundaryHandleRGB {
            let rgb = definition.pairedRGB(
                id,
                onLightSurface: onLightSurface
            )
            return PackagedSubtitleBoundaryHandleRGB(
                red: Double(rgb.red) / 255,
                green: Double(rgb.green) / 255,
                blue: Double(rgb.blue) / 255
            )
        }
        return PackagedSubtitleBoundaryHandleColorPalette(
            arrowIdle: handle(EditorThemeColorID.boundaryArrowIdle),
            diamondIdle: handle(EditorThemeColorID.boundaryDiamondIdle),
            arrowSelected: handle(EditorThemeColorID.boundaryArrowSelected),
            diamondSelected: handle(EditorThemeColorID.boundaryDiamondSelected),
            mergePreview: handle(EditorThemeColorID.boundaryMergePreview),
            moving: handle(EditorThemeColorID.boundaryMoving),
            error: handle(EditorThemeColorID.boundaryError)
        )
    }
}
