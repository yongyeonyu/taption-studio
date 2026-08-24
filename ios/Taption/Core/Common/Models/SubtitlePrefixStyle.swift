import CoreGraphics
import Foundation

/// Per-speaker styling for the prefix span only (owner, build 38: "화자의
/// 접두어 부분만 별도로 글꼴 적용 … 접두어 스타일은 배경, 글꼴 등 현재 수정
/// 가능한 내용 모두 적용").
///
/// The prefix is drawn as its own span in front of the caption body, so this
/// mirrors every span-scoped control the subtitle style editor already exposes —
/// font family/size/weight, text color, border, shadow and a background box.
/// Block-scoped controls (alignment, line spacing, text height, background width
/// mode) stay with `SubtitleStyleSettings`: they position the whole caption and
/// have no meaning for one span.
///
/// Defaults reproduce today's drawing exactly. Until a user changes something,
/// `usesCustomFont`/`usesCustomTextColor` are off (the prefix inherits the body
/// font and the speaker color), and border/shadow/background are off, which is
/// what `StyledSubtitleTextView` rendered before this type existed.
nonisolated struct SubtitlePrefixStyle: Equatable, Codable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case usesCustomFont
        case fontFamily
        case fontSize
        case isBold
        case usesCustomTextColor
        case textColorHex
        case borderWidth
        case borderColorHex
        case isShadowEnabled
        case shadowColorHex
        case shadowOffsetX
        case shadowOffsetY
        case isBackgroundEnabled
        case backgroundColorHex
        case backgroundOpacityPercent
        case backgroundCornerRadius
        case backgroundMargin
        case spacingAdjustmentPercent
    }

    var usesCustomFont: Bool
    var fontFamily: String
    var fontSize: Int
    var isBold: Bool
    var usesCustomTextColor: Bool
    var textColorHex: String
    var borderWidth: Int
    var borderColorHex: String
    var isShadowEnabled: Bool
    var shadowColorHex: String
    var shadowOffsetX: Int
    var shadowOffsetY: Int
    var isBackgroundEnabled: Bool
    var backgroundColorHex: String
    var backgroundOpacityPercent: Int
    var backgroundCornerRadius: Int
    var backgroundMargin: Int
    var spacingAdjustmentPercent: Int

    init(
        usesCustomFont: Bool = false,
        fontFamily: String = SubtitleStyleFontCatalog.defaultFontFamily,
        fontSize: Int = 42,
        isBold: Bool = true,
        usesCustomTextColor: Bool = false,
        textColorHex: String = "#FFFFFF",
        borderWidth: Int = 0,
        borderColorHex: String = "#000000",
        isShadowEnabled: Bool = false,
        shadowColorHex: String = "#000000",
        shadowOffsetX: Int = 3,
        shadowOffsetY: Int = 3,
        isBackgroundEnabled: Bool = false,
        backgroundColorHex: String = "#000000",
        backgroundOpacityPercent: Int = 50,
        backgroundCornerRadius: Int = 10,
        backgroundMargin: Int = 10,
        spacingAdjustmentPercent: Int = 0
    ) {
        self.usesCustomFont = usesCustomFont
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.isBold = isBold
        self.usesCustomTextColor = usesCustomTextColor
        self.textColorHex = textColorHex
        self.borderWidth = borderWidth
        self.borderColorHex = borderColorHex
        self.isShadowEnabled = isShadowEnabled
        self.shadowColorHex = shadowColorHex
        self.shadowOffsetX = shadowOffsetX
        self.shadowOffsetY = shadowOffsetY
        self.isBackgroundEnabled = isBackgroundEnabled
        self.backgroundColorHex = backgroundColorHex
        self.backgroundOpacityPercent = backgroundOpacityPercent
        self.backgroundCornerRadius = backgroundCornerRadius
        self.backgroundMargin = backgroundMargin
        self.spacingAdjustmentPercent = spacingAdjustmentPercent
    }

    /// The prefix drawn exactly as the caption body draws it today.
    nonisolated static let inherited = SubtitlePrefixStyle()

    nonisolated static let supportedFontSizeRange = SubtitleStyleSettings.fontSizeControl.range
    nonisolated static let supportedBorderWidthRange = SubtitleStyleSettings.borderWidthControl.range
    nonisolated static let supportedShadowOffsetRange = SubtitleStyleSettings.shadowOffsetControl.range
    nonisolated static let supportedBackgroundOpacityRange = SubtitleStyleSettings.backgroundOpacityControl.range
    nonisolated static let supportedBackgroundCornerRadiusRange = SubtitleStyleSettings.backgroundCornerRadiusControl.range
    nonisolated static let supportedBackgroundMarginRange = SubtitleStyleSettings.backgroundMarginControl.range
    nonisolated static let spacingAdjustmentControl = SubtitleStyleIntegerControlDescriptor(
        range: -100...100,
        step: 5
    )

    nonisolated var normalized: SubtitlePrefixStyle {
        var copy = self
        copy.fontFamily = SubtitleStyleFontCatalog.normalizedFamily(fontFamily)
        copy.fontSize = SubtitleStyleSettings.fontSizeControl.clamped(fontSize)
        copy.borderWidth = SubtitleStyleSettings.borderWidthControl.clamped(borderWidth)
        copy.shadowOffsetX = SubtitleStyleSettings.shadowOffsetControl.clamped(shadowOffsetX)
        copy.shadowOffsetY = SubtitleStyleSettings.shadowOffsetControl.clamped(shadowOffsetY)
        copy.backgroundOpacityPercent = SubtitleStyleSettings.backgroundOpacityControl.clamped(
            backgroundOpacityPercent
        )
        copy.backgroundCornerRadius = SubtitleStyleSettings.backgroundCornerRadiusControl.clamped(
            backgroundCornerRadius
        )
        copy.backgroundMargin = SubtitleStyleSettings.backgroundMarginControl.clamped(
            backgroundMargin
        )
        copy.spacingAdjustmentPercent = Self.spacingAdjustmentControl.clamped(
            spacingAdjustmentPercent
        )
        copy.textColorHex = SubtitleStyleSettings.normalizedHex(textColorHex, fallback: "#FFFFFF")
        copy.borderColorHex = SubtitleStyleSettings.normalizedHex(borderColorHex, fallback: "#000000")
        copy.shadowColorHex = SubtitleStyleSettings.normalizedHex(shadowColorHex, fallback: "#000000")
        copy.backgroundColorHex = SubtitleStyleSettings.normalizedHex(
            backgroundColorHex,
            fallback: "#000000"
        )
        return copy
    }

    /// True while the prefix still draws like the caption body, which is what the
    /// speaker row's style button reports back to the user.
    nonisolated var isInherited: Bool {
        normalized == Self.inherited.normalized
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            usesCustomFont: try container.decodeIfPresent(Bool.self, forKey: .usesCustomFont) ?? false,
            fontFamily: try container.decodeIfPresent(String.self, forKey: .fontFamily)
                ?? SubtitleStyleFontCatalog.defaultFontFamily,
            fontSize: try container.decodeIfPresent(Int.self, forKey: .fontSize) ?? 42,
            isBold: try container.decodeIfPresent(Bool.self, forKey: .isBold) ?? true,
            usesCustomTextColor: try container.decodeIfPresent(Bool.self, forKey: .usesCustomTextColor) ?? false,
            textColorHex: try container.decodeIfPresent(String.self, forKey: .textColorHex) ?? "#FFFFFF",
            borderWidth: try container.decodeIfPresent(Int.self, forKey: .borderWidth) ?? 0,
            borderColorHex: try container.decodeIfPresent(String.self, forKey: .borderColorHex) ?? "#000000",
            isShadowEnabled: try container.decodeIfPresent(Bool.self, forKey: .isShadowEnabled) ?? false,
            shadowColorHex: try container.decodeIfPresent(String.self, forKey: .shadowColorHex) ?? "#000000",
            shadowOffsetX: try container.decodeIfPresent(Int.self, forKey: .shadowOffsetX) ?? 3,
            shadowOffsetY: try container.decodeIfPresent(Int.self, forKey: .shadowOffsetY) ?? 3,
            isBackgroundEnabled: try container.decodeIfPresent(Bool.self, forKey: .isBackgroundEnabled) ?? false,
            backgroundColorHex: try container.decodeIfPresent(String.self, forKey: .backgroundColorHex) ?? "#000000",
            backgroundOpacityPercent: try container.decodeIfPresent(Int.self, forKey: .backgroundOpacityPercent) ?? 50,
            backgroundCornerRadius: try container.decodeIfPresent(Int.self, forKey: .backgroundCornerRadius) ?? 10,
            backgroundMargin: try container.decodeIfPresent(Int.self, forKey: .backgroundMargin) ?? 10,
            spacingAdjustmentPercent: try container.decodeIfPresent(
                Int.self,
                forKey: .spacingAdjustmentPercent
            ) ?? 0
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(usesCustomFont, forKey: .usesCustomFont)
        try container.encode(fontFamily, forKey: .fontFamily)
        try container.encode(fontSize, forKey: .fontSize)
        try container.encode(isBold, forKey: .isBold)
        try container.encode(usesCustomTextColor, forKey: .usesCustomTextColor)
        try container.encode(textColorHex, forKey: .textColorHex)
        try container.encode(borderWidth, forKey: .borderWidth)
        try container.encode(borderColorHex, forKey: .borderColorHex)
        try container.encode(isShadowEnabled, forKey: .isShadowEnabled)
        try container.encode(shadowColorHex, forKey: .shadowColorHex)
        try container.encode(shadowOffsetX, forKey: .shadowOffsetX)
        try container.encode(shadowOffsetY, forKey: .shadowOffsetY)
        try container.encode(isBackgroundEnabled, forKey: .isBackgroundEnabled)
        try container.encode(backgroundColorHex, forKey: .backgroundColorHex)
        try container.encode(backgroundOpacityPercent, forKey: .backgroundOpacityPercent)
        try container.encode(backgroundCornerRadius, forKey: .backgroundCornerRadius)
        try container.encode(backgroundMargin, forKey: .backgroundMargin)
        try container.encode(spacingAdjustmentPercent, forKey: .spacingAdjustmentPercent)
    }
}

/// The prefix span's drawing values after inheritance is applied. UI-free so the
/// overlay, the style preview and tests all read one resolution.
nonisolated struct ResolvedSubtitlePrefixStyle: Equatable, Sendable {
    /// Whether the user actually chose a font/color for the span.
    ///
    /// The resolved values already fall back to the caption font and the speaker
    /// color, which is what the SwiftUI overlay draws. The CoreText renderer
    /// (video overlay raster and burned export) has always drawn an inherited
    /// prefix in the caption's own text color, so it consults these flags and
    /// overrides nothing until the user asks for it — no legacy export frame
    /// changes by a single pixel.
    let hasCustomFont: Bool
    let appliesResolvedFont: Bool
    let hasCustomTextColor: Bool
    let fontFamily: String
    let fontSize: Int
    let isBold: Bool
    let textColorHex: String
    let borderWidth: Int
    let borderColorHex: String
    let isShadowEnabled: Bool
    let shadowColorHex: String
    let shadowOffsetX: Int
    let shadowOffsetY: Int
    let isBackgroundEnabled: Bool
    let backgroundColorHex: String
    let backgroundOpacityPercent: Int
    let backgroundCornerRadius: Int
    let backgroundMargin: Int
    let spacingAdjustmentPercent: Int
}

nonisolated enum SubtitlePrefixStylePresentation {
    nonisolated static let defaultFontScale = 0.8
    nonisolated static let prefixBodyGapScale: CGFloat = 1.5

    nonisolated static func gapScale(adjustmentPercent: Int) -> CGFloat {
        let clamped = SubtitlePrefixStyle.spacingAdjustmentControl.clamped(
            adjustmentPercent
        )
        return prefixBodyGapScale * (1 + CGFloat(clamped) / 100)
    }

    nonisolated static func defaultFontSize(captionFontSize: Int) -> Int {
        SubtitleStyleSettings.fontSizeControl.clamped(
            Int((Double(captionFontSize) * defaultFontScale).rounded())
        )
    }

    /// Resolves the span values for one speaker.
    ///
    /// An untouched style resolves to the body font and the speaker color, i.e.
    /// exactly what the overlay drew before per-prefix styling existed. A
    /// background box replaces the trailing space that used to separate prefix
    /// from body, so the gap is never drawn twice.
    nonisolated static func resolve(
        settings: SubtitleStyleSettings,
        speakerID: String?
    ) -> ResolvedSubtitlePrefixStyle {
        let normalizedSettings = settings.normalized
        let style = prefixStyle(settings: normalizedSettings, speakerID: speakerID)
        let speakerColorHex = normalizedSettings.speakerColorHex(forSpeakerID: speakerID)
            ?? SpeakerPresentation.slot(for: speakerID).colorHex
        return ResolvedSubtitlePrefixStyle(
            hasCustomFont: style.usesCustomFont,
            appliesResolvedFont: true,
            hasCustomTextColor: style.usesCustomTextColor,
            fontFamily: style.usesCustomFont ? style.fontFamily : normalizedSettings.fontFamily,
            fontSize: style.usesCustomFont
                ? style.fontSize
                : defaultFontSize(captionFontSize: normalizedSettings.fontSize),
            isBold: style.usesCustomFont ? style.isBold : normalizedSettings.isBold,
            textColorHex: style.usesCustomTextColor ? style.textColorHex : speakerColorHex,
            borderWidth: style.borderWidth,
            borderColorHex: style.borderColorHex,
            isShadowEnabled: style.isShadowEnabled,
            shadowColorHex: style.shadowColorHex,
            shadowOffsetX: style.shadowOffsetX,
            shadowOffsetY: style.shadowOffsetY,
            isBackgroundEnabled: style.isBackgroundEnabled,
            backgroundColorHex: style.backgroundColorHex,
            backgroundOpacityPercent: style.backgroundOpacityPercent,
            backgroundCornerRadius: style.backgroundCornerRadius,
            backgroundMargin: style.backgroundMargin,
            spacingAdjustmentPercent: style.spacingAdjustmentPercent
        )
    }

    /// The stored style for a speaker id, or the inherited style for a speaker
    /// that has no presentation slot (an imported or unmapped id).
    nonisolated static func prefixStyle(
        settings: SubtitleStyleSettings,
        speakerID: String?
    ) -> SubtitlePrefixStyle {
        guard let index = SubtitleStyleSettings.slotIndex(forSpeakerID: speakerID) else {
            return .inherited
        }
        return settings.speakerPrefixStyle(for: index).normalized
    }

    /// A prefix that carries its own background box supplies its own gap through
    /// padding, so the legacy trailing space must not be appended as well.
    nonisolated static func trailingGapText(
        for style: ResolvedSubtitlePrefixStyle
    ) -> String {
        style.isBackgroundEnabled ? "" : " "
    }
}
