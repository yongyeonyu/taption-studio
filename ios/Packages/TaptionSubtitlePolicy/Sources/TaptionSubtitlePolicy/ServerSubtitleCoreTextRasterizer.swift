import CoreGraphics
import CoreText
import Foundation

/// macOS CoreText rasterizer for the server boundary.
///
/// The returned image is a transparent, premultiplied RGBA overlay. It uses
/// the same `SubtitleRenderPlan` geometry as the browser preview and output
/// adapters; only glyph measurement and drawing live here.
public enum ServerSubtitleCoreTextRasterizer {
    public static func rasterize(
        text: String,
        style: ServerSubtitleStyleDTO,
        width: Int,
        height: Int,
        surface: SubtitleRenderSurface = .subtitleVideo
    ) -> CGImage? {
        let normalized = style.normalized
        let plan = ServerSubtitleRenderAdapter.plan(
            style: normalized,
            width: width,
            height: height,
            surface: surface
        )
        let canvasWidth = plan.canvas.width
        let canvasHeight = plan.canvas.height
        let font = makeFont(
            family: normalized.fontFamily,
            size: plan.fontSize,
            isBold: normalized.isBold
        )
        let maxTextWidth = max(1, CGFloat(canvasWidth) * 0.92)
        let lines = makeLines(
            text: text,
            font: font,
            maxWidth: maxTextWidth,
            color: color(from: normalized.textColorHex, alpha: 1)
        )
        let metrics = measure(lines: lines, font: font, lineSpacing: plan.lineSpacing)
        let fitWidth: CGFloat? = normalized.backgroundWidthMode == .fit
            ? max(24, min(CGFloat(canvasWidth), CGFloat(canvasWidth) * CGFloat(normalized.backgroundFitPercent) / 100))
            : nil
        let contentFrame = plan.contentFrame(
            measuredInkSize: metrics.size,
            fitBackgroundWidth: fitWidth
        )
        let backgroundFrame = plan.backgroundFrame(for: contentFrame, fitWidth: fitWidth)
        guard let context = CGContext(
            data: nil,
            width: canvasWidth,
            height: canvasHeight,
            bitsPerComponent: 8,
            bytesPerRow: canvasWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        if let backgroundFrame {
            context.saveGState()
            context.setFillColor(
                color(
                    from: normalized.backgroundColorHex,
                    alpha: CGFloat(normalized.backgroundOpacityPercent) / 100
                )
            )
            let radius = plan.backgroundCornerRadius
            context.addPath(
                CGPath(
                    roundedRect: backgroundFrame,
                    cornerWidth: radius,
                    cornerHeight: radius,
                    transform: nil
                )
            )
            context.fillPath()
            context.restoreGState()
        }

        let textColor = color(from: normalized.textColorHex, alpha: 1)
        let borderColor = color(from: normalized.borderColorHex, alpha: 1)
        let shadowColor = color(from: normalized.shadowColorHex, alpha: 0.78)
        var baseline = contentFrame.maxY - metrics.descent
        let lineHeight = metrics.lineHeight
        for line in lines {
            context.saveGState()
            if normalized.isShadowEnabled {
                context.setShadow(
                    offset: CGSize(
                        width: plan.shadowOffset.width,
                        height: -plan.shadowOffset.height
                    ),
                    blur: max(0, plan.borderWidth),
                    color: shadowColor
                )
            }
            context.setTextDrawingMode(.fillStroke)
            context.setLineWidth(plan.borderWidth)
            context.setStrokeColor(borderColor)
            context.setFillColor(textColor)
            context.textPosition = CGPoint(x: contentFrame.minX, y: baseline)
            CTLineDraw(line, context)
            context.restoreGState()
            baseline -= lineHeight
        }
        return context.makeImage()
    }

    private struct LineMetrics {
        let size: CGSize
        let descent: CGFloat
        let lineHeight: CGFloat
    }

    private static func makeFont(family: String, size: CGFloat, isBold: Bool) -> CTFont {
        let requested = isBold ? "(family)-Bold" : family
        return CTFontCreateWithName(requested as CFString, size, nil)
    }

    private static func makeLines(
        text: String,
        font: CTFont,
        maxWidth: CGFloat,
        color: CGColor
    ) -> [CTLine] {
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        return text.split(separator: "\n", omittingEmptySubsequences: false).flatMap { rawLine in
            let attributed = NSAttributedString(string: String(rawLine), attributes: attributes)
            let typesetter = CTTypesetterCreateWithAttributedString(attributed)
            if attributed.length == 0 {
                return [CTLineCreateWithAttributedString(attributed)]
            }
            var result: [CTLine] = []
            var location = 0
            while location < attributed.length {
                let suggested = CTTypesetterSuggestLineBreak(
                    typesetter,
                    location,
                    maxWidth
                )
                let count = max(1, min(suggested, attributed.length - location))
                result.append(
                    CTTypesetterCreateLine(
                        typesetter,
                        CFRange(location: location, length: count)
                    )
                )
                location += count
            }
            return result
        }
    }

    private static func measure(
        lines: [CTLine],
        font: CTFont,
        lineSpacing: CGFloat
    ) -> LineMetrics {
        let ascent = CTFontGetAscent(font)
        let descent = CTFontGetDescent(font)
        let lineHeight = max(1, ceil(ascent + descent + lineSpacing))
        let width = lines.reduce(CGFloat.zero) { current, line in
            max(current, ceil(CTLineGetTypographicBounds(line, nil, nil, nil)))
        }
        return LineMetrics(
            size: CGSize(
                width: width,
                height: max(lineHeight, lineHeight * CGFloat(max(1, lines.count)))
            ),
            descent: descent,
            lineHeight: lineHeight
        )
    }

    private static func color(from hex: String, alpha: CGFloat) -> CGColor {
        let raw = hex.dropFirst()
        let value = UInt64(raw, radix: 16) ?? 0xFFFFFF
        let red = CGFloat((value >> 16) & 0xFF) / 255
        let green = CGFloat((value >> 8) & 0xFF) / 255
        let blue = CGFloat(value & 0xFF) / 255
        return CGColor(
            red: red,
            green: green,
            blue: blue,
            alpha: min(1, max(0, alpha))
        )
    }
}
