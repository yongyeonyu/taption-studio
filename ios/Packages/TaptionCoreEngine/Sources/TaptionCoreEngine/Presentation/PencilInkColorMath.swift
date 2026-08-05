import Foundation

/// Quantized sRGB color arithmetic for the complementary-ink rule.
///
/// Everything here is a number: quantization, chroma, HSV hue/saturation, the
/// HSV inverse, alpha compositing, WCAG 2.1 relative luminance and contrast.
/// Resolving a palette token to channels, and choosing which role becomes the
/// ink, need the app's color type and palette and stay there.
///
/// Quantizing is what makes "the same color" a measurement rather than a
/// display-type identity comparison, and it is what makes the reported hex pair
/// exactly reproducible.
public enum PencilInkColorMath {
    /// `red`/`green`/`blue` are `0...255`; `alpha` is `0...1000` (per mille).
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

    /// Clamps to `0...1` and scales, so an out-of-gamut channel cannot escape
    /// the quantized domain.
    public static func quantize(_ value: Double, scale: Double) -> Int {
        Int((min(max(value, 0), 1) * scale).rounded())
    }

    /// Largest single-channel difference, in 8-bit levels. Deliberately the
    /// crude measure rather than a perceptual distance: it is exactly
    /// reproducible from the reported hex pair.
    public static func channelDistance(
        _ lhs: QuantizedColor,
        _ rhs: QuantizedColor
    ) -> Int {
        max(
            abs(lhs.red - rhs.red),
            max(abs(lhs.green - rhs.green), abs(lhs.blue - rhs.blue))
        )
    }

    /// `max - min`, normalized. Zero for any grey.
    public static func chroma(_ color: QuantizedColor) -> Double {
        let high = max(color.red, max(color.green, color.blue))
        let low = min(color.red, min(color.green, color.blue))
        return Double(high - low) / 255
    }

    /// HSV saturation. Zero for black as well as for grey.
    public static func saturation(_ color: QuantizedColor) -> Double {
        let high = max(color.red, max(color.green, color.blue))
        guard high > 0 else { return 0 }
        let low = min(color.red, min(color.green, color.blue))
        return Double(high - low) / Double(high)
    }

    /// Hue in degrees, or `nil` for a grey — which genuinely has none.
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

    /// Shortest arc between two hues, `0...180`.
    public static func hueDistanceDegrees(_ lhs: Double, _ rhs: Double) -> Double {
        let raw = abs(lhs - rhs).truncatingRemainder(dividingBy: 360)
        return min(raw, 360 - raw)
    }

    /// HSV -> quantized sRGB, the inverse of `hueDegrees`/`saturation`.
    public static func color(
        hue: Double,
        saturation: Double,
        value: Double
    ) -> QuantizedColor {
        let normalizedHue = ((hue.truncatingRemainder(dividingBy: 360)) + 360)
            .truncatingRemainder(dividingBy: 360)
        let sector = normalizedHue / 60
        let chroma = value * saturation
        let second = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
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

    /// WCAG 2.1 contrast, rounded to two decimals so a pinned table is exact.
    /// A translucent foreground is composited over the background first.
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
