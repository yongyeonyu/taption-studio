import CoreGraphics
import Foundation

/// Stable, non-avatar style payload for the macOS/server boundary.
///
/// The app's `SubtitleStyleSettings` contains iOS-only speaker/avatar state and
/// is therefore not suitable for a server API.  This value keeps only the
/// authored subtitle appearance and uses the same ranges as the Studio panel.
public struct ServerSubtitleStyleDTO: Codable, Equatable, Sendable {
    public var fontFamily: String
    public var fontSize: Int
    public var alignment: SubtitleRenderAlignment
    public var usesSpeakerColorTags: Bool
    public var lineSpacing: Int
    public var verticalOffset: Int
    public var isBold: Bool
    public var textColorHex: String
    public var borderColorHex: String
    public var borderWidth: Int
    public var isShadowEnabled: Bool
    public var shadowColorHex: String
    public var shadowOffsetX: Int
    public var shadowOffsetY: Int
    public var isBackgroundEnabled: Bool
    public var backgroundColorHex: String
    public var backgroundOpacityPercent: Int
    public var backgroundCornerRadius: Int
    public var backgroundMargin: Int
    public var backgroundHeight: Int
    public var backgroundWidth: Int
    public var backgroundWidthMode: SubtitleRenderBackgroundWidthMode
    public var backgroundFitPercent: Int

    public init(
        fontFamily: String = "Apple SD Gothic Neo",
        fontSize: Int = 42,
        alignment: SubtitleRenderAlignment = .center,
        usesSpeakerColorTags: Bool = false,
        lineSpacing: Int = 10,
        verticalOffset: Int = 0,
        isBold: Bool = true,
        textColorHex: String = "#FFFFFF",
        borderColorHex: String = "#000000",
        borderWidth: Int = 1,
        isShadowEnabled: Bool = false,
        shadowColorHex: String = "#000000",
        shadowOffsetX: Int = 3,
        shadowOffsetY: Int = 3,
        isBackgroundEnabled: Bool = true,
        backgroundColorHex: String = "#000000",
        backgroundOpacityPercent: Int = 50,
        backgroundCornerRadius: Int = 10,
        backgroundMargin: Int = 10,
        backgroundHeight: Int = 0,
        backgroundWidth: Int = 0,
        backgroundWidthMode: SubtitleRenderBackgroundWidthMode = .manual,
        backgroundFitPercent: Int = 50
    ) {
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.alignment = alignment
        self.usesSpeakerColorTags = usesSpeakerColorTags
        self.lineSpacing = lineSpacing
        self.verticalOffset = verticalOffset
        self.isBold = isBold
        self.textColorHex = textColorHex
        self.borderColorHex = borderColorHex
        self.borderWidth = borderWidth
        self.isShadowEnabled = isShadowEnabled
        self.shadowColorHex = shadowColorHex
        self.shadowOffsetX = shadowOffsetX
        self.shadowOffsetY = shadowOffsetY
        self.isBackgroundEnabled = isBackgroundEnabled
        self.backgroundColorHex = backgroundColorHex
        self.backgroundOpacityPercent = backgroundOpacityPercent
        self.backgroundCornerRadius = backgroundCornerRadius
        self.backgroundMargin = backgroundMargin
        self.backgroundHeight = backgroundHeight
        self.backgroundWidth = backgroundWidth
        self.backgroundWidthMode = backgroundWidthMode
        self.backgroundFitPercent = backgroundFitPercent
    }

    public var normalized: Self {
        var copy = self
        copy.fontFamily = fontFamily.trimmingCharacters(in: .whitespacesAndNewlines)
        if copy.fontFamily.isEmpty { copy.fontFamily = "Apple SD Gothic Neo" }
        copy.fontSize = min(100, max(10, fontSize))
        copy.lineSpacing = min(50, max(0, lineSpacing))
        copy.verticalOffset = min(720, max(-720, verticalOffset))
        copy.borderWidth = min(20, max(0, borderWidth))
        copy.shadowOffsetX = min(20, max(-20, shadowOffsetX))
        copy.shadowOffsetY = min(20, max(-20, shadowOffsetY))
        copy.backgroundOpacityPercent = min(100, max(0, backgroundOpacityPercent))
        copy.backgroundCornerRadius = min(80, max(0, backgroundCornerRadius))
        copy.backgroundMargin = min(100, max(0, backgroundMargin))
        copy.backgroundHeight = min(320, max(0, backgroundHeight))
        copy.backgroundWidth = min(320, max(0, backgroundWidth))
        copy.backgroundFitPercent = [50, 60, 70, 80, 90, 100].contains(backgroundFitPercent)
            ? backgroundFitPercent : 50
        copy.textColorHex = Self.hex(textColorHex, fallback: "#FFFFFF")
        copy.borderColorHex = Self.hex(borderColorHex, fallback: "#000000")
        copy.shadowColorHex = Self.hex(shadowColorHex, fallback: "#000000")
        copy.backgroundColorHex = Self.hex(backgroundColorHex, fallback: "#000000")
        return copy
    }

    public func renderStyle(topRasterMargin: Int = 32) -> SubtitleRenderStyle {
        let style = normalized
        return SubtitleRenderStyle(
            fontSize: style.fontSize,
            lineSpacing: style.lineSpacing,
            borderWidth: style.borderWidth,
            shadowOffsetX: style.isShadowEnabled ? style.shadowOffsetX : 0,
            shadowOffsetY: style.isShadowEnabled ? style.shadowOffsetY : 0,
            verticalOffset: style.verticalOffset,
            alignment: style.alignment,
            backgroundEnabled: style.isBackgroundEnabled,
            backgroundMargin: style.backgroundMargin,
            backgroundHeight: style.backgroundHeight,
            backgroundCornerRadius: style.backgroundCornerRadius,
            backgroundExtraWidth: style.backgroundWidth,
            backgroundWidthMode: style.backgroundWidthMode,
            topRasterMargin: topRasterMargin
        )
    }

    private static func hex(_ value: String, fallback: String) -> String {
        var raw = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard raw.first == "#" else { raw = "#" + raw; return hex(raw, fallback: fallback) }
        raw.removeFirst()
        if raw.count == 3 { raw = raw.map { "\($0)\($0)" }.joined() }
        guard raw.count == 6, Int(raw, radix: 16) != nil else { return fallback }
        return "#" + raw
    }
}

public struct ServerSubtitleCueDTO: Codable, Equatable, Sendable {
    public let id: String
    public let startSeconds: Double
    public let endSeconds: Double
    public let text: String
    public let startFrame: Int?
    public let endFrameExclusive: Int?

    public init(
        id: String,
        startSeconds: Double,
        endSeconds: Double,
        text: String,
        startFrame: Int? = nil,
        endFrameExclusive: Int? = nil
    ) {
        self.id = id
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
        self.text = text
        self.startFrame = startFrame
        self.endFrameExclusive = endFrameExclusive
    }
}
