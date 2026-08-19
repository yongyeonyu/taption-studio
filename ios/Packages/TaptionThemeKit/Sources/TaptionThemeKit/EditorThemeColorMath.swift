import Foundation

/// UI-free color arithmetic shared by every editor-theme consumer.
///
/// Theme data and all numerical decisions now live in TaptionThemeKit. App
/// code only converts SwiftUI `Color` values to and from this quantized type
/// and maps product roles to catalog IDs.
public enum EditorThemeColorMath {
    /// `red`/`green`/`blue` are `0...255`; `alpha` is `0...1000`.
    public struct QuantizedColor: Hashable, Sendable {
        public let red: Int
        public let green: Int
        public let blue: Int
        public let alpha: Int

        public init(red: Int, green: Int, blue: Int, alpha: Int) {
            self.red = red
            self.green = green
            self.blue = blue
            self.alpha = alpha
        }

        public var isOpaque: Bool { alpha >= 999 }

        public var hexString: String {
            String(format: "#%02X%02X%02X", red, green, blue)
        }
    }

    public static let maximumLowBlueOverRedRatio = 0.90

    public static func satisfiesLowBlueContract(
        red: Double,
        green: Double,
        blue: Double,
        maximumBlueOverRedRatio: Double = Self.maximumLowBlueOverRedRatio
    ) -> Bool {
        blue < red
            && blue < green
            && blue <= maximumBlueOverRedRatio * red
    }

    public static func quantize(_ value: Double, scale: Double) -> Int {
        Int((min(max(value, 0), 1) * scale).rounded())
    }

    public static func channelDistance(
        _ lhs: QuantizedColor,
        _ rhs: QuantizedColor
    ) -> Int {
        max(
            abs(lhs.red - rhs.red),
            max(abs(lhs.green - rhs.green), abs(lhs.blue - rhs.blue))
        )
    }

    public static func chroma(_ color: QuantizedColor) -> Double {
        let high = max(color.red, max(color.green, color.blue))
        let low = min(color.red, min(color.green, color.blue))
        return Double(high - low) / 255
    }

    public static func saturation(_ color: QuantizedColor) -> Double {
        let high = max(color.red, max(color.green, color.blue))
        guard high > 0 else { return 0 }
        let low = min(color.red, min(color.green, color.blue))
        return Double(high - low) / Double(high)
    }

    public static func hueDegrees(_ color: QuantizedColor) -> Double? {
        let red = Double(color.red) / 255
        let green = Double(color.green) / 255
        let blue = Double(color.blue) / 255
        let high = max(red, max(green, blue))
        let low = min(red, min(green, blue))
        let span = high - low
        guard span > 0 else { return nil }

        let hue: Double
        if high == red {
            hue = 60 * (((green - blue) / span).truncatingRemainder(dividingBy: 6))
        } else if high == green {
            hue = 60 * (((blue - red) / span) + 2)
        } else {
            hue = 60 * (((red - green) / span) + 4)
        }
        return hue < 0 ? hue + 360 : hue
    }

    public static func hueDistanceDegrees(_ lhs: Double, _ rhs: Double) -> Double {
        let raw = abs(lhs - rhs).truncatingRemainder(dividingBy: 360)
        return min(raw, 360 - raw)
    }

    public static func color(
        hue: Double,
        saturation: Double,
        value: Double
    ) -> QuantizedColor {
        let normalizedHue = ((hue.truncatingRemainder(dividingBy: 360)) + 360)
            .truncatingRemainder(dividingBy: 360)
        let sector = normalizedHue / 60
        let chroma = value * saturation
        let second = chroma
            * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let match = value - chroma

        let rgb: (Double, Double, Double)
        switch Int(sector) {
        case 0: rgb = (chroma, second, 0)
        case 1: rgb = (second, chroma, 0)
        case 2: rgb = (0, chroma, second)
        case 3: rgb = (0, second, chroma)
        case 4: rgb = (second, 0, chroma)
        default: rgb = (chroma, 0, second)
        }

        return QuantizedColor(
            red: quantize(rgb.0 + match, scale: 255),
            green: quantize(rgb.1 + match, scale: 255),
            blue: quantize(rgb.2 + match, scale: 255),
            alpha: 1000
        )
    }

    public static func contrastRatio(
        of foreground: QuantizedColor,
        on background: QuantizedColor
    ) -> Double {
        let resolved = foreground.isOpaque
            ? foreground
            : composite(foreground, over: background)
        let foregroundLuminance = relativeLuminance(resolved)
        let backgroundLuminance = relativeLuminance(background)
        let lighter = max(foregroundLuminance, backgroundLuminance)
        let darker = min(foregroundLuminance, backgroundLuminance)
        return (((lighter + 0.05) / (darker + 0.05)) * 100).rounded() / 100
    }

    public static func composite(
        _ foreground: QuantizedColor,
        over background: QuantizedColor
    ) -> QuantizedColor {
        let alpha = Double(foreground.alpha) / 1000
        func blend(_ front: Int, _ back: Int) -> Int {
            Int((Double(front) * alpha + Double(back) * (1 - alpha)).rounded())
        }
        return QuantizedColor(
            red: blend(foreground.red, background.red),
            green: blend(foreground.green, background.green),
            blue: blend(foreground.blue, background.blue),
            alpha: 1000
        )
    }

    public static func relativeLuminance(_ color: QuantizedColor) -> Double {
        func channel(_ value: Int) -> Double {
            let normalized = Double(value) / 255
            return normalized <= 0.03928
                ? normalized / 12.92
                : pow((normalized + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(color.red)
            + 0.7152 * channel(color.green)
            + 0.0722 * channel(color.blue)
    }
}

public enum EditorThemeTransportMode: String, CaseIterable, Sendable {
    case normal
    case precise
    case fast
}

/// Theme-relative transport colors. The mode families stay recognizable while
/// saturation follows the authored theme and value follows surface polarity.
public enum EditorThemeTransportModeColorPolicy {
    public static func color(
        for mode: EditorThemeTransportMode,
        reference: EditorThemeColorMath.QuantizedColor,
        onLightSurface: Bool,
        background: EditorThemeColorMath.QuantizedColor? = nil
    ) -> EditorThemeColorMath.QuantizedColor {
        let referenceHue = EditorThemeColorMath.hueDegrees(reference) ?? 200
        let referenceSaturation = EditorThemeColorMath.saturation(reference)
        let saturation = min(0.88, max(0.58, referenceSaturation))
        let themeBias = referenceHue.truncatingRemainder(dividingBy: 18) - 9

        let hue: Double
        let value: Double
        switch mode {
        case .normal:
            hue = normalHue(from: referenceHue)
            value = onLightSurface ? 0.42 : 0.96
        case .precise:
            hue = 48 + themeBias
            value = onLightSurface ? 0.48 : 0.96
        case .fast:
            hue = themeBias * 0.65
            value = onLightSurface ? 0.52 : 0.96
        }
        let resolvedSaturation = mode == .normal && !onLightSurface
            ? min(0.68, saturation)
            : saturation
        let authored = EditorThemeColorMath.color(
            hue: hue,
            saturation: resolvedSaturation,
            value: value
        )
        guard let background,
              EditorThemeColorMath.contrastRatio(of: authored, on: background) < 3 else {
            return authored
        }
        let candidates: [EditorThemeColorMath.QuantizedColor] = onLightSurface
            ? [0.32, 0.24, 0.18].map {
                EditorThemeColorMath.color(
                    hue: hue,
                    saturation: resolvedSaturation,
                    value: $0
                )
            }
            : [0.45, 0.30, 0.15].map {
                EditorThemeColorMath.color(
                    hue: hue,
                    saturation: $0,
                    value: 1
                )
            }
        return candidates.first {
            EditorThemeColorMath.contrastRatio(of: $0, on: background) >= 3
        } ?? candidates.last ?? authored
    }

    private static func normalHue(from authoredHue: Double) -> Double {
        var candidate = authoredHue
        for _ in 0..<3 {
            let redDistance = EditorThemeColorMath.hueDistanceDegrees(candidate, 0)
            let yellowDistance = EditorThemeColorMath.hueDistanceDegrees(candidate, 48)
            if redDistance >= 32, yellowDistance >= 30 {
                return candidate
            }
            candidate = (candidate + 120).truncatingRemainder(dividingBy: 360)
        }
        return 205
    }
}

/// Fixed semantic accents whose numerical decisions must remain identical for
/// all theme consumers. App targets convert these values to their UI framework;
/// they do not choose channels or alpha locally.
public enum EditorThemeSemanticColors {
    public static func globalCanvasSubtitleAccent(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(0, 64, 161)
            : color(79, 199, 255)
    }

    public static func globalCanvasClipAccent(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        globalCanvasSubtitleAccent(usesLightAppearance: usesLightAppearance)
    }

    public static func globalCanvasSilenceAccent(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(179, 26, 20)
            : color(255, 217, 26)
    }

    public static func globalCanvasViewportAccent(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(0, 0, 0, alpha: 920)
            : color(255, 255, 255, alpha: 980)
    }

    public static func globalCanvasPlayheadAccent(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(168, 0, 87)
            : color(46, 255, 214)
    }

    public static func contextHelpBadgeAccent(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(0, 0, 0, alpha: 880)
            : color(255, 255, 255, alpha: 960)
    }

    public static func globalCanvasContextHelpBadgeAccent(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        globalCanvasViewportAccent(usesLightAppearance: usesLightAppearance)
    }

    public static func contextHelpBadgeFill(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(255, 255, 255, alpha: 900)
            : color(0, 0, 0, alpha: 680)
    }

    public static func selectedSubtitleSegmentFill(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        let base = globalCanvasSubtitleAccent(
            usesLightAppearance: usesLightAppearance
        )
        return color(
            base.red,
            base.green,
            base.blue,
            alpha: usesLightAppearance ? 240 : 220
        )
    }

    public static func selectedSubtitleSegmentStroke(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        globalCanvasSubtitleAccent(usesLightAppearance: usesLightAppearance)
    }

    /// A deliberately dark navy state shared by both special transport keys.
    /// It stays blue in every theme instead of inheriting an arbitrary accent.
    public static func subtitleMoveModeControlFill(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(11, 47, 91)
            : color(8, 34, 66)
    }

    public static func subtitleMoveModeControlInk(
        usesLightAppearance _: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        color(255, 255, 255)
    }

    public static func subtitleMoveModeEditorBackground(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(226, 237, 250)
            : color(13, 27, 42)
    }

    public static func subtitleMoveModeEditorRowFill(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(36, 91, 154, alpha: 180)
            : color(61, 133, 204, alpha: 240)
    }

    public static func selectedGapFill(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(179, 26, 20, alpha: 260)
            : color(255, 97, 102, alpha: 240)
    }

    public static func selectedGapStroke(
        usesLightAppearance: Bool
    ) -> EditorThemeColorMath.QuantizedColor {
        usesLightAppearance
            ? color(179, 26, 20)
            : color(255, 97, 102, alpha: 980)
    }

    private static func color(
        _ red: Int,
        _ green: Int,
        _ blue: Int,
        alpha: Int = 1_000
    ) -> EditorThemeColorMath.QuantizedColor {
        EditorThemeColorMath.QuantizedColor(
            red: red,
            green: green,
            blue: blue,
            alpha: alpha
        )
    }
}
