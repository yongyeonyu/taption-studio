import CoreGraphics
import Foundation

/// The surfaces which render the same authored subtitle style.
///
/// The enum is intentionally UI-framework free. SwiftUI, CoreText and
/// AVFoundation adapters can choose their own rasterizer while consuming the
/// same `SubtitleRenderPlan`.
public enum SubtitleRenderSurface: String, Codable, CaseIterable, Sendable {
    case stylePreview
    case player
    case fullscreen
    case subtitleVideo
    case burnedVideo
}

public enum SubtitleRenderAlignment: String, Codable, Sendable {
    case left
    case center
    case right
}

public enum SubtitleRenderBackgroundWidthMode: String, Codable, Sendable {
    case manual
    case fit
}

/// Framework-independent input for every subtitle renderer.
///
/// These values are authored on the 3840px reference canvas. The app's style
/// model can be converted into this value once, then all visible and exported
/// surfaces use `SubtitleRenderPlan` instead of repeating scale arithmetic.
public struct SubtitleRenderStyle: Equatable, Codable, Sendable {
    public var fontSize: Int
    public var lineSpacing: Int
    public var borderWidth: Int
    public var shadowOffsetX: Int
    public var shadowOffsetY: Int
    public var verticalOffset: Int
    public var alignment: SubtitleRenderAlignment
    public var backgroundEnabled: Bool
    public var backgroundMargin: Int
    public var backgroundHeight: Int
    public var backgroundCornerRadius: Int
    public var backgroundExtraWidth: Int
    public var backgroundWidthMode: SubtitleRenderBackgroundWidthMode
    /// Only exported speaker/avatar decorations should set this to true.
    public var exportedSpeakerDecoration: Bool
    public var avatarSize: Int
    /// Extra clear pixels above CoreText ink. This is deliberately part of
    /// the shared style contract so burned output cannot crop the top glyph
    /// row while previews remain visually identical.
    public var topRasterMargin: Int

    public init(
        fontSize: Int,
        lineSpacing: Int = 0,
        borderWidth: Int = 0,
        shadowOffsetX: Int = 0,
        shadowOffsetY: Int = 0,
        verticalOffset: Int = 0,
        alignment: SubtitleRenderAlignment = .center,
        backgroundEnabled: Bool = false,
        backgroundMargin: Int = 0,
        backgroundHeight: Int = 0,
        backgroundCornerRadius: Int = 0,
        backgroundExtraWidth: Int = 0,
        backgroundWidthMode: SubtitleRenderBackgroundWidthMode = .manual,
        exportedSpeakerDecoration: Bool = false,
        avatarSize: Int = 0,
        topRasterMargin: Int = 32
    ) {
        self.fontSize = fontSize
        self.lineSpacing = lineSpacing
        self.borderWidth = borderWidth
        self.shadowOffsetX = shadowOffsetX
        self.shadowOffsetY = shadowOffsetY
        self.verticalOffset = verticalOffset
        self.alignment = alignment
        self.backgroundEnabled = backgroundEnabled
        self.backgroundMargin = backgroundMargin
        self.backgroundHeight = backgroundHeight
        self.backgroundCornerRadius = backgroundCornerRadius
        self.backgroundExtraWidth = backgroundExtraWidth
        self.backgroundWidthMode = backgroundWidthMode
        self.exportedSpeakerDecoration = exportedSpeakerDecoration
        self.avatarSize = avatarSize
        self.topRasterMargin = topRasterMargin
    }

    public var normalized: SubtitleRenderStyle {
        var copy = self
        copy.fontSize = max(1, fontSize)
        copy.lineSpacing = max(0, lineSpacing)
        copy.borderWidth = max(0, borderWidth)
        copy.backgroundMargin = max(0, backgroundMargin)
        copy.backgroundHeight = max(0, backgroundHeight)
        copy.backgroundCornerRadius = max(0, backgroundCornerRadius)
        copy.backgroundExtraWidth = max(0, backgroundExtraWidth)
        copy.avatarSize = max(0, avatarSize)
        copy.topRasterMargin = max(8, topRasterMargin)
        return copy
    }
}

public struct SubtitleRenderCanvas: Equatable, Codable, Sendable {
    public var width: Int
    public var height: Int
    public var referenceWidth: Int
    public var referenceHeight: Int

    public init(
        width: Int,
        height: Int,
        referenceWidth: Int = 3840,
        referenceHeight: Int = 2160
    ) {
        self.width = width
        self.height = height
        self.referenceWidth = referenceWidth
        self.referenceHeight = referenceHeight
    }

    public var normalized: SubtitleRenderCanvas {
        SubtitleRenderCanvas(
            width: max(2, width),
            height: max(2, height),
            referenceWidth: max(2, referenceWidth),
            referenceHeight: max(2, referenceHeight)
        )
    }
}

/// Framework-free geometry shared by every app and output adapter.
public enum SubtitlePresentationGeometry {
    public static let referenceVideoWidth: CGFloat = 3840
    public static let referenceVideoHeight: CGFloat = 2160

    public static func roundedPixel(
        _ value: CGFloat,
        minimum: CGFloat? = nil
    ) -> CGFloat {
        guard value.isFinite else { return minimum ?? 0 }
        let rounded = value.rounded()
        return minimum.map { max($0, rounded) } ?? rounded
    }

    public static func widthScale(
        for containerWidth: CGFloat,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        guard containerWidth.isFinite,
              containerWidth > 0,
              referenceWidth.isFinite,
              referenceWidth > 0 else { return 1 }
        return containerWidth / referenceWidth
    }

    public static func heightScale(for containerHeight: CGFloat) -> CGFloat {
        guard containerHeight.isFinite, containerHeight > 0 else { return 1 }
        return containerHeight / referenceVideoHeight
    }

    public static func aspectFitRect(
        contentSize: CGSize,
        in bounds: CGRect
    ) -> CGRect {
        guard bounds.width.isFinite,
              bounds.height.isFinite,
              bounds.width > 0,
              bounds.height > 0 else {
            return .zero
        }
        guard contentSize.width.isFinite,
              contentSize.height.isFinite,
              contentSize.width > 0,
              contentSize.height > 0 else {
            return bounds
        }
        let scale = min(
            bounds.width / contentSize.width,
            bounds.height / contentSize.height
        )
        let fittedSize = CGSize(
            width: contentSize.width * scale,
            height: contentSize.height * scale
        )
        return CGRect(
            x: bounds.midX - fittedSize.width / 2,
            y: bounds.midY - fittedSize.height / 2,
            width: fittedSize.width,
            height: fittedSize.height
        )
    }

    public static func outerHorizontalInset(
        containerWidth: CGFloat,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        roundedPixel(
            26 * widthScale(
                for: containerWidth,
                referenceWidth: referenceWidth
            ),
            minimum: 1
        )
    }

    public static func textHorizontalMargin(containerWidth: CGFloat) -> CGFloat {
        max(0, (0.04 * containerWidth).rounded())
    }

    public static func bottomAlignedTextOriginY(
        renderHeight: CGFloat,
        textHeight: CGFloat,
        backgroundMargin: CGFloat,
        verticalOffset: CGFloat
    ) -> CGFloat {
        let marginY = max(4, roundedPixel(backgroundMargin / 2))
        return renderHeight - textHeight - marginY - verticalOffset
    }

    public static func safeDimension(_ value: CGFloat) -> Int {
        guard value.isFinite else { return 2 }
        let rounded = max(2, value.rounded())
        guard rounded < CGFloat(Int.max) else { return Int.max - 1 }
        return Int(rounded)
    }

    public static func safeEvenDimension(_ value: Int) -> Int {
        evenDimension(max(2, value))
    }

    public static func evenDimension(_ value: Int) -> Int {
        let safeValue = max(2, min(value, Int.max - 1))
        return safeValue.isMultiple(of: 2) ? safeValue : safeValue + 1
    }

    public static func resolvedReferenceVideoHeight(
        renderWidth: Int,
        sourceVideoWidth: Int?,
        sourceVideoHeight: Int?
    ) -> Int {
        let sourceWidth = sourceVideoWidth ?? 0
        let sourceHeight = sourceVideoHeight ?? 0
        let derivedHeight = sourceWidth > 0 && sourceHeight > 0
            ? Double(renderWidth) * Double(sourceHeight) / Double(sourceWidth)
            : Double(renderWidth) * 9 / 16
        return evenDimension(safeRoundedInt(derivedHeight))
    }

    private static func safeRoundedInt(_ value: Double) -> Int {
        guard value.isFinite else { return Int.max - 1 }
        let rounded = value.rounded()
        guard rounded < Double(Int.max) else { return Int.max - 1 }
        return max(2, Int(rounded))
    }
}

/// Canonical full-canvas and alpha-strip dimensions for subtitle rendering.
public struct PackagedSubtitleOverlayLayoutPlan: Equatable, Sendable {
    public let renderWidth: Int
    public let referenceVideoHeight: Int
    public let renderHeight: Int

    public init(
        renderWidth: Int,
        referenceVideoHeight: Int,
        renderHeight: Int
    ) {
        self.renderWidth = renderWidth
        self.referenceVideoHeight = referenceVideoHeight
        self.renderHeight = renderHeight
    }

    public var renderSize: CGSize {
        CGSize(width: renderWidth, height: renderHeight)
    }

    public static func make(
        style: SubtitleRenderStyle,
        renderWidth: Int,
        sourceVideoWidth: Int?,
        sourceVideoHeight: Int?,
        presentationReferenceWidth: CGFloat = SubtitlePresentationGeometry.referenceVideoWidth
    ) -> Self {
        let safeWidth = SubtitlePresentationGeometry.safeEvenDimension(renderWidth)
        let referenceHeight = SubtitlePresentationGeometry.resolvedReferenceVideoHeight(
            renderWidth: safeWidth,
            sourceVideoWidth: sourceVideoWidth,
            sourceVideoHeight: sourceVideoHeight
        )
        let renderPlan = SubtitleRenderPlan(
            style: style,
            canvas: SubtitleRenderCanvas(
                width: safeWidth,
                height: referenceHeight,
                referenceWidth: SubtitlePresentationGeometry.safeDimension(
                    presentationReferenceWidth
                ),
                referenceHeight: SubtitlePresentationGeometry.safeDimension(
                    SubtitlePresentationGeometry.referenceVideoHeight
                )
            ),
            surface: .subtitleVideo
        )
        let stripHeight = SubtitlePresentationGeometry.evenDimension(
            renderPlan.rasterHeight(
                for: renderPlan.fontSize * 3.5,
                lineCount: 2
            )
        )
        return Self(
            renderWidth: safeWidth,
            referenceVideoHeight: referenceHeight,
            renderHeight: min(referenceHeight, stripHeight)
        )
    }

    public static func fallback(
        renderWidth: Int,
        renderHeight: Int
    ) -> Self {
        let safeWidth = SubtitlePresentationGeometry.safeEvenDimension(renderWidth)
        let safeHeight = SubtitlePresentationGeometry.safeEvenDimension(renderHeight)
        let referenceHeight = SubtitlePresentationGeometry.resolvedReferenceVideoHeight(
            renderWidth: safeWidth,
            sourceVideoWidth: nil,
            sourceVideoHeight: nil
        )
        return Self(
            renderWidth: safeWidth,
            referenceVideoHeight: max(safeHeight, referenceHeight),
            renderHeight: safeHeight
        )
    }

    public static func fullCanvas(
        renderWidth: Int,
        renderHeight: Int
    ) -> Self {
        let safeWidth = SubtitlePresentationGeometry.safeEvenDimension(renderWidth)
        let safeHeight = SubtitlePresentationGeometry.safeEvenDimension(renderHeight)
        return Self(
            renderWidth: safeWidth,
            referenceVideoHeight: safeHeight,
            renderHeight: safeHeight
        )
    }
}

/// One immutable geometry calculation shared by preview, player and export.
public struct SubtitleRenderPlan: Equatable, Sendable {
    /// Subtitle vertical-position values are authored on Taption's historical
    /// 720-line control canvas. The destination video height projects that
    /// single value to every preview and export surface.
    public static let verticalPositionReferenceHeight: CGFloat = 720

    public let surface: SubtitleRenderSurface
    public let canvas: SubtitleRenderCanvas
    public let alignment: SubtitleRenderAlignment
    public let scale: CGFloat
    public let fontSize: CGFloat
    public let lineSpacing: CGFloat
    public let borderWidth: CGFloat
    public let shadowOffset: CGSize
    public let verticalOffset: CGFloat
    public let backgroundEnabled: Bool
    public let backgroundMargin: CGFloat
    public let backgroundHeight: CGFloat
    public let backgroundCornerRadius: CGFloat
    public let backgroundExtraWidth: CGFloat
    public let avatarSize: CGFloat
    public let topRasterMargin: CGFloat
    public let bottomRasterMargin: CGFloat

    public init(
        style: SubtitleRenderStyle,
        canvas: SubtitleRenderCanvas,
        surface: SubtitleRenderSurface
    ) {
        let style = style.normalized
        let canvas = canvas.normalized
        self.surface = surface
        self.canvas = canvas
        self.alignment = style.alignment
        self.scale = SubtitlePresentationGeometry.widthScale(
            for: CGFloat(canvas.width),
            referenceWidth: CGFloat(canvas.referenceWidth)
        )
        self.fontSize = Self.scaled(style.fontSize, scale: scale, minimum: 1)
        self.lineSpacing = Self.scaled(style.lineSpacing, scale: scale)
        self.borderWidth = Self.scaled(style.borderWidth, scale: scale)
        self.shadowOffset = CGSize(
            width: Self.scaled(style.shadowOffsetX, scale: scale, preserveSign: true),
            height: Self.scaled(style.shadowOffsetY, scale: scale, preserveSign: true)
        )
        self.verticalOffset = Self.scaled(
            style.verticalOffset,
            scale: CGFloat(canvas.height) / Self.verticalPositionReferenceHeight,
            preserveSign: true
        )
        self.backgroundEnabled = style.backgroundEnabled
        self.backgroundMargin = Self.scaled(style.backgroundMargin, scale: scale)
        self.backgroundHeight = style.backgroundEnabled
            ? Self.scaled(style.backgroundHeight, scale: scale)
            : 0
        self.backgroundCornerRadius = style.backgroundEnabled
            ? Self.scaled(style.backgroundCornerRadius, scale: scale)
            : 0
        self.backgroundExtraWidth = style.backgroundEnabled && style.backgroundWidthMode == .manual
            ? Self.scaled(style.backgroundExtraWidth, scale: scale)
            : 0
        self.avatarSize = style.exportedSpeakerDecoration
            ? Self.scaled(style.avatarSize, scale: scale, minimum: 1)
            : 0
        // The top safety is never smaller than 16 physical pixels. This is
        // the package-level fix for outlined Korean glyphs being clipped in
        // burned subtitle video output.
        self.topRasterMargin = max(16, Self.scaled(style.topRasterMargin, scale: scale))
        self.bottomRasterMargin = max(12, Self.scaled(26, scale: scale))
    }

    /// Compute a content frame from measured glyph ink. Text measurement is
    /// renderer-owned; the resulting frame is not.
    public func contentFrame(
        measuredInkSize: CGSize,
        hasAvatar: Bool = false,
        fitBackgroundWidth: CGFloat? = nil
    ) -> CGRect {
        let measuredWidth = Self.finiteNonNegative(measuredInkSize.width)
        let measuredHeight = Self.finiteNonNegative(measuredInkSize.height)
        let width = min(Self.maxGeometryValue, measuredWidth + (hasAvatar ? avatarSize : 0))
        let height = min(Self.maxGeometryValue, measuredHeight)
        let x: CGFloat
        if let fitBackgroundWidth,
           fitBackgroundWidth.isFinite,
           fitBackgroundWidth > 0 {
            x = (CGFloat(canvas.width) - width) / 2
        } else {
            switch alignment {
            case .left: x = horizontalMargin
            case .right: x = CGFloat(canvas.width) - width - horizontalMargin
            case .center: x = (CGFloat(canvas.width) - width) / 2
            }
        }
        let y = CGFloat(canvas.height) - height - bottomRasterMargin - verticalOffset
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// The same content geometry expressed in the bottom-aligned alpha strip
    /// used by subtitle-only and burned-video adapters. Keeping this separate
    /// from `contentFrame` prevents a strip's smaller height from changing
    /// the authored video-coordinate placement.
    public func rasterContentFrame(
        measuredInkSize: CGSize,
        lineCount: Int = 1,
        hasAvatar: Bool = false
    ) -> CGRect {
        let fullFrame = contentFrame(measuredInkSize: measuredInkSize, hasAvatar: hasAvatar)
        let rasterHeight = CGFloat(rasterHeight(for: measuredInkSize.height, lineCount: lineCount))
        return CGRect(
            x: fullFrame.minX,
            y: rasterHeight - fullFrame.height - bottomRasterMargin - max(0, verticalOffset),
            width: fullFrame.width,
            height: fullFrame.height
        )
    }

    /// Expand the measured content with the exact background geometry used by
    /// both live and exported surfaces. Fit mode follows the content width;
    /// manual mode adds the authored width on both sides.
    public func backgroundFrame(for contentFrame: CGRect, fitWidth: CGFloat? = nil) -> CGRect? {
        guard backgroundEnabled else { return nil }
        guard contentFrame.origin.x.isFinite,
              contentFrame.origin.y.isFinite,
              contentFrame.size.width.isFinite,
              contentFrame.size.height.isFinite else {
            return nil
        }
        let width: CGFloat
        if let fitWidth, fitWidth.isFinite, fitWidth > 0 {
            width = fitWidth
        } else {
            width = contentFrame.width + backgroundExtraWidth * 2
        }
        let height = max(contentFrame.height, contentFrame.height + backgroundHeight)
        let rect = CGRect(
            x: contentFrame.midX - width / 2 - backgroundMargin,
            y: contentFrame.minY - backgroundMargin - backgroundHeight / 2,
            width: width + backgroundMargin * 2,
            height: height + backgroundMargin * 2
        )
        return rect.integral
    }

    /// Minimum alpha-raster height for a measured line. This keeps both top
    /// and bottom safety margins in the subtitle-only strip.
    public func rasterHeight(for measuredInkHeight: CGFloat, lineCount: Int = 1) -> Int {
        let lineCountDelta = lineCount > 1 ? lineCount - 1 : 0
        let lineSpacingTotal = min(
            Self.maxGeometryValue,
            CGFloat(lineCountDelta) * lineSpacing
        )
        let contentHeight = min(
            Self.maxGeometryValue,
            max(1, Self.finiteNonNegative(measuredInkHeight) + lineSpacingTotal)
        )
        let background = backgroundHeight + backgroundMargin * 2
        let result = ceil(
            contentHeight
                + topRasterMargin
                + max(0, verticalOffset)
                + bottomRasterMargin
                + background
        )
        return Self.even(Self.safeRoundedInt(result, minimum: 64))
    }

    private var horizontalMargin: CGFloat {
        max(1, (CGFloat(canvas.width) * 0.04).rounded())
    }

    private static func scaled(
        _ value: Int,
        scale: CGFloat,
        minimum: CGFloat = 0,
        preserveSign: Bool = false
    ) -> CGFloat {
        let rawResult = CGFloat(value) * scale
        let magnitude = rawResult.isFinite
            ? min(abs(rawResult), maxGeometryValue)
            : maxGeometryValue
        let result = magnitude.rounded() * (rawResult.sign == .minus ? -1 : 1)
        if preserveSign { return result }
        return max(minimum, result)
    }

    private static func even(_ value: Int) -> Int {
        let safeValue = max(0, value)
        if safeValue >= Int.max - 1 { return Int.max - 1 }
        return safeValue.isMultiple(of: 2) ? safeValue : safeValue + 1
    }

    private static let maxGeometryValue = CGFloat(Int.max - 1)

    private static func finiteNonNegative(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return 0 }
        return min(max(0, value), maxGeometryValue)
    }

    private static func safeRoundedInt(_ value: CGFloat, minimum: Int) -> Int {
        guard value.isFinite else { return Int.max - 1 }
        let rounded = value.rounded(.up)
        guard rounded < CGFloat(Int.max) else { return Int.max - 1 }
        return max(minimum, Int(rounded))
    }
}
