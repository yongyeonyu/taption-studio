import SwiftUI
import TaptionSubtitlePolicy
import UIKit
import UniformTypeIdentifiers

struct StyledSubtitleTextView: View {
    let text: String
    let settings: SubtitleStyleSettings
    var compact = false
    var speaker: String? = nil
    var speakerLineAssignments: [String?]? = nil
    var isPremiumActive: Bool = false
    var backgroundFitReferenceWidth: CGFloat? = nil
    var presentationContainerWidth: CGFloat? = nil
    var presentationContainerHeight: CGFloat? = nil
    /// Width of the active scene's fullscreen video content. The editor
    /// player scales its authored fullscreen points by
    /// `displayedWidth / presentationReferenceWidth`; fullscreen and the
    /// style preview pass their own width as the reference and therefore stay
    /// at the authored value.
    var presentationReferenceWidth: CGFloat? = nil
    /// The style preview represents a full-width fullscreen canvas even though
    /// its checkerboard is physically smaller on screen.
    var presentationUsesFullscreenReference = false
    var avatarTokensByLine: [String?]? = nil

    @State private var measuredLineWidths: [Int: CGFloat] = [:]

    private var usesFitBackgroundWidth: Bool {
        settings.normalized.isBackgroundEnabled && settings.normalized.backgroundWidthMode == .fit
    }

    private var isPreformattedArt: Bool {
        FeaturePhoneArtPolicy.isArt(text)
    }

    private var effectiveAlignment: SubtitleStyleAlignment {
        usesFitBackgroundWidth ? .center : settings.normalized.alignment
    }

    private var metricsContainerWidth: CGFloat? {
        return presentationContainerWidth
    }

    private var metricsContainerHeight: CGFloat? {
        return presentationContainerHeight
    }

    private var metricsReferenceWidth: CGFloat {
        if let presentationReferenceWidth, presentationReferenceWidth > 0 {
            return presentationReferenceWidth
        }
        return presentationUsesFullscreenReference
            ? SubtitleOverlayPresentationMetrics.referenceVideoWidth
            : presentationContainerWidth ?? SubtitleOverlayPresentationMetrics.referenceVideoWidth
    }

    /// The immutable package plan used by every measured presentation surface.
    /// Compact, non-presentational previews intentionally keep their historical
    /// fallback sizing because they do not have a video canvas yet.
    private var canonicalRenderPlan: SubtitleRenderPlan? {
        guard let presentationContainerWidth,
              presentationContainerWidth.isFinite,
              presentationContainerWidth > 0 else {
            return nil
        }
        return SubtitleOverlayPresentationMetrics.renderPlan(
            settings: settings.normalized,
            containerWidth: presentationContainerWidth,
            containerHeight: presentationContainerHeight ?? SubtitleOverlayPresentationMetrics.referenceVideoHeight,
            referenceWidth: metricsReferenceWidth,
            surface: presentationUsesFullscreenReference ? .stylePreview : .player,
            includesSpeakerDecoration: true
        )
    }

    private func speakerColor(for speakerID: String?) -> Color {
        let hex = settings.normalized.speakerColorHex(forSpeakerID: speakerID)
            ?? SpeakerPresentation.slot(for: speakerID).colorHex
        return SpeakerPalette.color(hex: hex)
    }

    var body: some View {
        let normalized = settings.normalized
        let resolvedText = text.isEmpty ? "Subtitle preview" : text
        let decoratedLines = SpeakerDecoratedTextLayout.lines(
            text: resolvedText,
            speakerLineAssignments: speakerLineAssignments,
            fallbackSpeaker: speaker,
            settings: normalized,
            isPremiumActive: isPremiumActive,
            avatarTokensByLine: avatarTokensByLine
        )
        let horizontalPadding = normalized.isBackgroundEnabled ? backgroundHorizontalPadding(for: normalized) : 0
        let verticalPadding = normalized.isBackgroundEnabled ? backgroundVerticalPadding(for: normalized) : 0
        let fitBackgroundWidth = fitBackgroundWidth(for: normalized)
        let lineFrameWidth = longestLineFrameWidth(for: decoratedLines, settings: normalized)
        subtitleContent(
            settings: normalized,
            decoratedLines: decoratedLines,
            lineFrameWidth: lineFrameWidth
        )
        .multilineTextAlignment(textAlignment(for: isPreformattedArt ? .left : effectiveAlignment))
        .padding(.horizontal, fitBackgroundWidth == nil ? horizontalPadding : 0)
        .padding(.vertical, verticalPadding)
        .background {
            if normalized.isBackgroundEnabled {
                RoundedRectangle(cornerRadius: backgroundCornerRadius(for: normalized), style: .continuous)
                    .fill(
                        SpeakerPalette.color(hex: normalized.backgroundColorHex)
                            .opacity(Double(normalized.backgroundOpacityPercent) / 100.0)
                    )
                    .frame(width: fitBackgroundWidth)
            }
        }
        .frame(
            maxWidth: .infinity,
            alignment: fitBackgroundWidth == nil ? frameAlignment(for: effectiveAlignment) : .center
        )
        .offset(y: -resolvedVerticalOffset(for: normalized))
        .accessibilityIdentifier("preview.subtitle_style")
    }

    @ViewBuilder
    private func subtitleContent(
        settings: SubtitleStyleSettings,
        decoratedLines: [SpeakerDecoratedTextLine],
        lineFrameWidth: CGFloat?
    ) -> some View {
        VStack(
            alignment: frameHorizontalAlignment(for: isPreformattedArt ? .left : effectiveAlignment),
            spacing: resolvedLineSpacing(for: settings)
        ) {
            ForEach(decoratedLines, id: \.index) { line in
                subtitleLine(
                    line,
                    settings: settings
                )
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: SubtitleLineWidthPreferenceKey.self,
                            value: [line.index: proxy.size.width]
                        )
                    }
                )
                .frame(
                    width: isPreformattedArt ? nil : lineFrameWidth,
                    alignment: SubtitleLongestLineAlignmentPolicy.pinsLineToLeadingEdge(
                        iconAlignmentMode: settings.iconAlignmentMode,
                        lineHasIcon: line.avatarToken?.isEmpty == false
                    )
                        ? .leading
                        : frameAlignment(for: effectiveAlignment)
                )
            }
        }
        .onPreferenceChange(SubtitleLineWidthPreferenceKey.self) { nextWidths in
            measuredLineWidths = nextWidths
        }
    }

    private func subtitleFont(for settings: SubtitleStyleSettings) -> Font {
        if isPreformattedArt {
            return .custom(FeaturePhoneArtFont.resolvedName, size: overlayFontSize(baseFontSize: settings.fontSize))
        }
        return font(family: settings.fontFamily, baseSize: settings.fontSize, isBold: settings.isBold)
    }

    private func font(family: String, baseSize: Int, isBold: Bool) -> Font {
        let size = overlayFontSize(baseFontSize: baseSize)
        let weight: Font.Weight = isBold ? .bold : .regular
        if family == "System" {
            return .system(size: size, weight: weight)
        }
        return .custom(
            SubtitleStyleFontCatalog.presentationFontName(
                for: family,
                isBold: isBold
            ),
            size: size
        ).weight(weight)
    }

    private func overlayFontSize(for settings: SubtitleStyleSettings) -> CGFloat {
        overlayFontSize(baseFontSize: settings.fontSize)
    }

    private func overlayFontSize(baseFontSize: Int) -> CGFloat {
        if let canonicalRenderPlan {
            // The plan is built from the view's normalized settings. The
            // argument is retained for compact/prefix fallback callers.
            return baseFontSize == settings.normalized.fontSize
                ? canonicalRenderPlan.fontSize
                : SubtitleOverlayPresentationMetrics.fontSize(
                    baseFontSize: baseFontSize,
                    containerWidth: metricsContainerWidth ?? presentationContainerWidth ?? 0,
                    containerHeight: metricsContainerHeight,
                    referenceWidth: metricsReferenceWidth
                )
        }
        let scale = compact ? 0.28 : 0.34
        return max(compact ? 12 : 14, min(compact ? 26 : 34, CGFloat(baseFontSize) * scale))
    }

    /// The prefix span. With an untouched style this resolves to the caption
    /// font, the speaker color and the legacy trailing space, i.e. byte-for-byte
    /// the drawing this view produced before per-speaker prefix styling existed.
    @ViewBuilder
    private func prefixSpan(
        _ prefixText: String,
        style: ResolvedSubtitlePrefixStyle
    ) -> some View {
        let padding = prefixBackgroundPadding(for: style)
        let borderWidth = resolvedBorderWidth(style.borderWidth)
        let shadowX = resolvedShadowOffset(style.shadowOffsetX)
        let shadowY = resolvedShadowOffset(style.shadowOffsetY)
        Text(prefixText + SubtitlePrefixStylePresentation.trailingGapText(for: style))
            .font(font(family: style.fontFamily, baseSize: style.fontSize, isBold: style.isBold))
            .foregroundStyle(SpeakerPalette.color(hex: style.textColorHex))
            .fixedSize(horizontal: true, vertical: false)
            .subtitleTextOutline(
                color: SpeakerPalette.color(hex: style.borderColorHex),
                width: borderWidth
            )
            .shadow(
                color: style.isShadowEnabled
                    ? SpeakerPalette.color(hex: style.shadowColorHex).opacity(0.78)
                    : .clear,
                radius: 0,
                x: shadowX,
                y: shadowY
            )
            .padding(.horizontal, padding.horizontal)
            .padding(.vertical, padding.vertical)
            .background {
                if style.isBackgroundEnabled {
                    RoundedRectangle(
                        cornerRadius: prefixBackgroundCornerRadius(for: style),
                        style: .continuous
                    )
                    .fill(
                        SpeakerPalette.color(hex: style.backgroundColorHex)
                            .opacity(Double(style.backgroundOpacityPercent) / 100.0)
                    )
                }
            }
            .padding(.trailing, prefixBodyGapAdjustment(style: style))
    }

    private func prefixBodyGapAdjustment(style: ResolvedSubtitlePrefixStyle) -> CGFloat {
        let baseSpacing = resolvedInlineSpacing()
        let trailingSpaceWidth: CGFloat
        if style.isBackgroundEnabled {
            trailingSpaceWidth = 0
        } else {
            let size = overlayFontSize(baseFontSize: style.fontSize)
            let uiFont = UIFont(name: style.fontFamily, size: size)
                ?? UIFont.systemFont(ofSize: size, weight: style.isBold ? .bold : .regular)
            trailingSpaceWidth = (" " as NSString).size(withAttributes: [.font: uiFont]).width
        }
        let currentGap = baseSpacing + trailingSpaceWidth
        let targetGap = currentGap * SubtitlePrefixStylePresentation.gapScale(
            adjustmentPercent: style.spacingAdjustmentPercent
        )
        return SubtitleOverlayPresentationMetrics.roundedPixel(targetGap - currentGap)
    }

    private func prefixBackgroundPadding(
        for style: ResolvedSubtitlePrefixStyle
    ) -> (horizontal: CGFloat, vertical: CGFloat) {
        guard style.isBackgroundEnabled else { return (0, 0) }
        let scaled = scaledBackgroundMargin(style.backgroundMargin)
        return (
            SubtitleOverlayPresentationMetrics.roundedPixel(scaled * 0.42),
            SubtitleOverlayPresentationMetrics.roundedPixel(scaled * 0.2)
        )
    }

    private func prefixBackgroundCornerRadius(for style: ResolvedSubtitlePrefixStyle) -> CGFloat {
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.roundedPixel(
                SubtitleOverlayPresentationMetrics.backgroundCornerRadius(
                baseCornerRadius: style.backgroundCornerRadius,
                    containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                    containerHeight: metricsContainerHeight,
                    referenceWidth: metricsReferenceWidth
                ) * 0.6
            )
        }
        return max(
            0,
            min(compact ? 14 : 20, CGFloat(style.backgroundCornerRadius) * (compact ? 0.18 : 0.24))
        )
    }

    private func scaledBackgroundMargin(_ baseMargin: Int) -> CGFloat {
        if let canonicalRenderPlan, baseMargin == settings.normalized.backgroundMargin {
            return canonicalRenderPlan.backgroundMargin
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.backgroundMargin(
                baseMargin: baseMargin,
                containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                containerHeight: metricsContainerHeight,
                referenceWidth: metricsReferenceWidth
            )
        }
        return min(28, CGFloat(baseMargin) * 0.7)
    }

    private func avatarSize(for settings: SubtitleStyleSettings) -> CGFloat {
        if let canonicalRenderPlan, settings.fontSize == self.settings.normalized.fontSize {
            return canonicalRenderPlan.avatarSize
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.avatarSize(
                baseFontSize: settings.fontSize,
                containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                containerHeight: metricsContainerHeight,
                referenceWidth: metricsReferenceWidth
            )
        }
        return max(compact ? 14 : 18, overlayFontSize(for: settings) * (compact ? 0.92 : 1.04))
    }

    private func resolvedAvatarGap(for settings: SubtitleStyleSettings) -> CGFloat {
        let base = avatarSize(for: settings) * 0.22
        guard presentationContainerWidth != nil else { return compact ? 6 : 8 }
        return SubtitleOverlayPresentationMetrics.roundedPixel(base)
    }

    private func backgroundHorizontalPadding(for settings: SubtitleStyleSettings) -> CGFloat {
        if let canonicalRenderPlan, settings.backgroundMargin == self.settings.normalized.backgroundMargin {
            return SubtitleOverlayPresentationMetrics.roundedPixel(
                canonicalRenderPlan.backgroundMargin * 0.7
            ) + manualBackgroundAdditionalInset(for: settings)
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.roundedPixel(
                SubtitleOverlayPresentationMetrics.backgroundMargin(
                baseMargin: settings.backgroundMargin,
                    containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                    containerHeight: metricsContainerHeight,
                    referenceWidth: metricsReferenceWidth
                ) * 0.7
            ) + manualBackgroundAdditionalInset(for: settings)
        }
        return max(8, min(28, CGFloat(settings.backgroundMargin) * 0.7))
            + manualBackgroundAdditionalInset(for: settings)
    }

    private func backgroundVerticalPadding(for settings: SubtitleStyleSettings) -> CGFloat {
        let authoredHeight = scaledBackgroundHeight(settings.backgroundHeight)
        if let canonicalRenderPlan, settings.backgroundMargin == self.settings.normalized.backgroundMargin {
            return SubtitleOverlayPresentationMetrics.roundedPixel(
                canonicalRenderPlan.backgroundMargin * 0.5
            ) + SubtitleOverlayPresentationMetrics.roundedPixel(authoredHeight / 2)
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.roundedPixel(
                SubtitleOverlayPresentationMetrics.backgroundMargin(
                baseMargin: settings.backgroundMargin,
                containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                containerHeight: metricsContainerHeight,
                referenceWidth: metricsReferenceWidth
                ) * 0.5
            ) + SubtitleOverlayPresentationMetrics.roundedPixel(authoredHeight / 2)
        }
        return max(5, min(18, CGFloat(settings.backgroundMargin) * 0.36))
            + SubtitleOverlayPresentationMetrics.roundedPixel(authoredHeight / 2)
    }

    private func scaledBackgroundHeight(_ baseHeight: Int) -> CGFloat {
        guard baseHeight > 0 else { return 0 }
        if let canonicalRenderPlan, baseHeight == settings.normalized.backgroundHeight {
            return canonicalRenderPlan.backgroundHeight
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.backgroundHeight(
                baseHeight: baseHeight,
                containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                containerHeight: metricsContainerHeight,
                referenceWidth: metricsReferenceWidth
            )
        }
        return CGFloat(baseHeight) * 0.36
    }

    private func backgroundCornerRadius(for settings: SubtitleStyleSettings) -> CGFloat {
        if let canonicalRenderPlan, settings.backgroundCornerRadius == self.settings.normalized.backgroundCornerRadius {
            return SubtitleOverlayPresentationMetrics.roundedPixel(canonicalRenderPlan.backgroundCornerRadius)
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.roundedPixel(
                SubtitleOverlayPresentationMetrics.backgroundCornerRadius(
                baseCornerRadius: settings.backgroundCornerRadius,
                    containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                    containerHeight: metricsContainerHeight,
                    referenceWidth: metricsReferenceWidth
                )
            )
        }
        return max(0, min(compact ? 20 : 30, CGFloat(settings.backgroundCornerRadius) * (compact ? 0.22 : 0.32)))
    }

    private func manualBackgroundAdditionalInset(for settings: SubtitleStyleSettings) -> CGFloat {
        guard
            settings.isBackgroundEnabled,
            settings.backgroundWidthMode == .manual,
            settings.backgroundWidth > 0
        else {
            return 0
        }
        if let canonicalRenderPlan, settings.backgroundWidth == self.settings.normalized.backgroundWidth {
            return SubtitleOverlayPresentationMetrics.roundedPixel(canonicalRenderPlan.backgroundExtraWidth / 2)
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            let totalAdditionalWidth = SubtitleOverlayPresentationMetrics.manualBackgroundExtraWidth(
                baseWidth: settings.backgroundWidth,
                containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                containerHeight: metricsContainerHeight,
                referenceWidth: metricsReferenceWidth
            )
            return SubtitleOverlayPresentationMetrics.roundedPixel(totalAdditionalWidth / 2)
        }
        let totalAdditionalWidthScale: CGFloat = compact ? 0.62 : 0.78
        let totalAdditionalWidth = min(
            compact ? 220 : 360,
            CGFloat(settings.backgroundWidth) * totalAdditionalWidthScale
        )
        return max(0, totalAdditionalWidth / 2)
    }

    private func resolvedLineSpacing(for settings: SubtitleStyleSettings) -> CGFloat {
        if let canonicalRenderPlan, settings.lineSpacing == self.settings.normalized.lineSpacing {
            return canonicalRenderPlan.lineSpacing
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.lineSpacing(
                baseLineSpacing: settings.lineSpacing,
                containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                containerHeight: metricsContainerHeight,
                referenceWidth: metricsReferenceWidth
            )
        }
        return CGFloat(settings.lineSpacing) * (compact ? 0.08 : 0.14)
    }

    private func resolvedBorderWidth(_ baseWidth: Int) -> Int {
        if let canonicalRenderPlan, baseWidth == settings.normalized.borderWidth {
            return Int(canonicalRenderPlan.borderWidth.rounded())
        }
        guard presentationContainerWidth != nil else { return baseWidth }
        return Int(SubtitleOverlayPresentationMetrics.borderWidth(
            baseBorderWidth: baseWidth,
            containerWidth: metricsContainerWidth ?? presentationContainerWidth ?? 0,
            containerHeight: metricsContainerHeight,
            referenceWidth: metricsReferenceWidth
        ))
    }

    private func resolvedShadowOffset(_ baseOffset: Int) -> CGFloat {
        guard presentationContainerWidth != nil else { return CGFloat(baseOffset) * 0.28 }
        return SubtitleOverlayPresentationMetrics.shadowOffset(
            baseOffset: baseOffset,
            containerWidth: metricsContainerWidth ?? presentationContainerWidth ?? 0,
            containerHeight: metricsContainerHeight,
            referenceWidth: metricsReferenceWidth
        )
    }

    private func resolvedInlineSpacing() -> CGFloat {
        let baseSpacing: CGFloat = 8
        if let canonicalRenderPlan {
            return SubtitleOverlayPresentationMetrics.roundedPixel(baseSpacing * canonicalRenderPlan.scale)
        }
        guard presentationContainerWidth != nil else { return compact ? 6 : baseSpacing }
        return SubtitleOverlayPresentationMetrics.roundedPixel(
            baseSpacing * SubtitleOverlayPresentationMetrics.presentationScale(
                containerWidth: metricsContainerWidth ?? presentationContainerWidth ?? 0,
                containerHeight: metricsContainerHeight,
                referenceWidth: metricsReferenceWidth
            )
        )
    }

    private func resolvedVerticalOffset(for settings: SubtitleStyleSettings) -> CGFloat {
        if let canonicalRenderPlan, settings.verticalOffset == self.settings.normalized.verticalOffset {
            return canonicalRenderPlan.verticalOffset
        }
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return SubtitleOverlayPresentationMetrics.verticalOffset(
                baseOffset: settings.verticalOffset,
                containerWidth: metricsContainerWidth ?? presentationContainerWidth,
                containerHeight: metricsContainerHeight ?? presentationContainerHeight ?? presentationContainerWidth,
                referenceWidth: metricsReferenceWidth
            )
        }
        return CGFloat(settings.verticalOffset) * (compact ? 0.08 : 0.12) * 5.0
    }

    private func fitBackgroundWidth(for settings: SubtitleStyleSettings) -> CGFloat? {
        guard
            settings.isBackgroundEnabled,
            settings.backgroundWidthMode == .fit,
            let backgroundFitReferenceWidth,
            backgroundFitReferenceWidth > 0,
            let fitFraction = settings.backgroundFitFraction
        else {
            return nil
        }
        return max(24, backgroundFitReferenceWidth * fitFraction)
    }

    private func longestLineFrameWidth(
        for lines: [SpeakerDecoratedTextLine],
        settings: SubtitleStyleSettings
    ) -> CGFloat? {
        guard SubtitleLongestLineAlignmentPolicy.usesLongestLineFrame(
            lineCount: lines.count,
            iconAlignmentMode: settings.iconAlignmentMode
        ) else {
            return nil
        }

        let measuredWidth = lines.compactMap { measuredLineWidths[$0.index] }.max() ?? 0
        let estimatedWidth = lines
            .map { estimatedLineWidth(for: $0, settings: settings) }
            .max() ?? 0
        let contentWidth = max(24, measuredWidth, estimatedWidth)
        let maximumWidth = maxLineFrameWidth()
        return min(maximumWidth, contentWidth)
    }

    private func estimatedLineWidth(
        for line: SpeakerDecoratedTextLine,
        settings: SubtitleStyleSettings
    ) -> CGFloat {
        let fontSize = overlayFontSize(for: settings)
        let textCharacterCount = max(1, line.text.count + (line.prefixText?.count ?? 0))
        let textWidth = CGFloat(textCharacterCount) * fontSize * 0.56
        let avatarWidth = line.avatarToken == nil ? 0 : avatarSize(for: settings) + resolvedAvatarGap(for: settings)
        let prefixGap = line.prefixText == nil ? 0 : fontSize * 0.34
        return ceil(textWidth + avatarWidth + prefixGap)
    }

    private func maxLineFrameWidth() -> CGFloat {
        if let presentationContainerWidth, presentationContainerWidth > 0 {
            return max(24, presentationContainerWidth)
        }
        return compact ? 320 : 520
    }

    @ViewBuilder
    private func subtitleLine(
        _ line: SpeakerDecoratedTextLine,
        settings: SubtitleStyleSettings
    ) -> some View {
        HStack(alignment: .center, spacing: resolvedInlineSpacing()) {
            if let avatarToken = line.avatarToken {
                SpeakerAvatarBadgeView(
                    token: avatarToken,
                    accentColor: speakerColor(for: line.speakerID),
                    size: avatarSize(for: settings),
                    cropMode: line.avatarCropMode ?? .circle,
                    showsBorder: line.avatarShowsBorder ?? true,
                    backgroundColor: line.avatarBackgroundColorHex.map { SpeakerPalette.color(hex: $0) },
                    borderColor: line.avatarBorderColorHex.map { SpeakerPalette.color(hex: $0) },
                    borderStyle: line.avatarBorderStyle ?? .default,
                    squareCornerRadius: min(
                        avatarSize(for: settings) / 2,
                        backgroundCornerRadius(for: settings)
                    )
                )
            }

            if let prefixText = line.prefixText, !prefixText.isEmpty {
                prefixSpan(
                    prefixText,
                    style: SubtitlePrefixStylePresentation.resolve(
                        settings: settings,
                        speakerID: line.speakerID
                    )
                )
            }

            Text(line.text.isEmpty ? " " : line.text)
                .font(subtitleFont(for: settings))
                .foregroundStyle(SpeakerPalette.color(hex: line.textColorHex))
                .fixedSize(horizontal: true, vertical: false)
                .subtitleTextOutline(
                    color: SpeakerPalette.color(hex: settings.borderColorHex),
                    width: resolvedBorderWidth(settings.borderWidth)
                )
                .subtitleTextShadow(
                    settings: settings,
                    containerWidth: metricsContainerWidth,
                    containerHeight: metricsContainerHeight,
                    referenceWidth: metricsReferenceWidth
                )
        }
    }

    private func textAlignment(for alignment: SubtitleStyleAlignment) -> TextAlignment {
        switch alignment {
        case .center:
            return .center
        case .left:
            return .leading
        case .right:
            return .trailing
        }
    }

    private func frameAlignment(for alignment: SubtitleStyleAlignment) -> Alignment {
        switch alignment {
        case .center:
            return .center
        case .left:
            return .leading
        case .right:
            return .trailing
        }
    }

    private func frameHorizontalAlignment(for alignment: SubtitleStyleAlignment) -> HorizontalAlignment {
        switch alignment {
        case .center:
            return .center
        case .left:
            return .leading
        case .right:
            return .trailing
        }
    }
}

struct SubtitleLineWidthPreferenceKey: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]

    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

extension View {
    func subtitleTextOutline(color: Color, width: Int) -> some View {
        modifier(SubtitleTextOutlineModifier(color: color, width: width))
    }

    func subtitleTextShadow(
        settings: SubtitleStyleSettings,
        containerWidth: CGFloat? = nil,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = SubtitleOverlayPresentationMetrics.referenceVideoWidth
    ) -> some View {
        modifier(SubtitleTextShadowModifier(
            settings: settings,
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ))
    }
}

struct SubtitleTextOutlineModifier: ViewModifier {
    let color: Color
    let width: Int

    func body(content: Content) -> some View {
        let offset = CGFloat(max(0, width)) * 0.45
        content
            .shadow(color: width > 0 ? color.opacity(0.72) : .clear, radius: 0, x: offset, y: 0)
            .shadow(color: width > 0 ? color.opacity(0.72) : .clear, radius: 0, x: -offset, y: 0)
            .shadow(color: width > 0 ? color.opacity(0.72) : .clear, radius: 0, x: 0, y: offset)
            .shadow(color: width > 0 ? color.opacity(0.72) : .clear, radius: 0, x: 0, y: -offset)
    }
}

struct SubtitleTextShadowModifier: ViewModifier {
    let settings: SubtitleStyleSettings
    let containerWidth: CGFloat?
    let containerHeight: CGFloat?
    let referenceWidth: CGFloat

    func body(content: Content) -> some View {
        let shadowX = containerWidth.map {
            SubtitleOverlayPresentationMetrics.shadowOffset(
                baseOffset: settings.shadowOffsetX,
                containerWidth: $0,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            )
        } ?? CGFloat(settings.shadowOffsetX) * 0.28
        let shadowY = containerWidth.map {
            SubtitleOverlayPresentationMetrics.shadowOffset(
                baseOffset: settings.shadowOffsetY,
                containerWidth: $0,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            )
        } ?? CGFloat(settings.shadowOffsetY) * 0.28
        return content.shadow(
            color: settings.isShadowEnabled ? SpeakerPalette.color(hex: settings.shadowColorHex).opacity(0.78) : .clear,
            radius: 0,
            x: shadowX,
            y: shadowY
        )
    }
}
