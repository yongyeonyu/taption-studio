import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner (build 38): "화자의 접두어 부분만 별도로 글꼴 적용하게 접두어 옆에
/// 스타일 버튼 추가", "접두어 스타일은 배경, 글꼴 등 현재 수정 가능한 내용 모두
/// 적용."
///
/// These pin the model, its defaulting, the span resolution the overlay draws
/// from, and the surfaces that must expose the feature for every speaker slot.
struct SubtitlePrefixStyleTests {
    // MARK: - Model

    @Test func defaultPrefixStyleInheritsTheCaptionBody() {
        let style = SubtitlePrefixStyle.inherited

        #expect(style.usesCustomFont == false)
        #expect(style.usesCustomTextColor == false)
        #expect(style.borderWidth == 0)
        #expect(style.isShadowEnabled == false)
        #expect(style.isBackgroundEnabled == false)
        #expect(style.isInherited)
    }

    @Test func everySpeakerSlotStartsInherited() {
        let settings = SubtitleStyleSettings.desktopDefault
        for index in SpeakerPresentation.slots.indices {
            #expect(settings.speakerPrefixStyle(for: index) == .inherited)
        }
    }

    @Test func normalizedClampsEverySpanValueAndColor() {
        let style = SubtitlePrefixStyle(
            usesCustomFont: true,
            fontFamily: "  ",
            fontSize: 900,
            isBold: false,
            usesCustomTextColor: true,
            textColorHex: "39ff14",
            borderWidth: -4,
            borderColorHex: "not-a-color",
            isShadowEnabled: true,
            shadowColorHex: "#abc",
            shadowOffsetX: -90,
            shadowOffsetY: 90,
            isBackgroundEnabled: true,
            backgroundColorHex: "#00b7ff",
            backgroundOpacityPercent: 400,
            backgroundCornerRadius: 900,
            backgroundMargin: -8
        ).normalized

        #expect(style.fontFamily == SubtitleStyleFontCatalog.defaultFontFamily)
        #expect(style.fontSize == 100)
        #expect(style.borderWidth == 0)
        #expect(style.borderColorHex == "#000000")
        #expect(style.shadowOffsetX == -20)
        #expect(style.shadowOffsetY == 20)
        #expect(style.backgroundOpacityPercent == 100)
        #expect(style.backgroundCornerRadius == 80)
        #expect(style.backgroundMargin == 0)
        // Colors go through the same normalizer the caption body uses.
        #expect(style.textColorHex == "#39FF14")
        #expect(style.shadowColorHex == "#AABBCC")
        #expect(style.backgroundColorHex == "#00B7FF")
    }

    @Test func styleSettingsRoundTripEveryPrefixStyleField() throws {
        var settings = SubtitleStyleSettings.desktopDefault
        for index in SpeakerPresentation.slots.indices {
            settings.setSpeakerPrefixStyle(
                SubtitlePrefixStyle(
                    usesCustomFont: true,
                    fontFamily: "Courier New",
                    fontSize: 30 + index,
                    isBold: index.isMultiple(of: 2),
                    usesCustomTextColor: true,
                    textColorHex: "#11223\(index)",
                    borderWidth: 2 + index,
                    borderColorHex: "#000011",
                    isShadowEnabled: true,
                    shadowColorHex: "#222222",
                    shadowOffsetX: index,
                    shadowOffsetY: -index,
                    isBackgroundEnabled: true,
                    backgroundColorHex: "#33445\(index)",
                    backgroundOpacityPercent: 40 + index,
                    backgroundCornerRadius: 6 + index,
                    backgroundMargin: 8 + index
                ),
                for: index
            )
        }

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(SubtitleStyleSettings.self, from: data)

        #expect(decoded == settings)
        for index in SpeakerPresentation.slots.indices {
            let style = decoded.speakerPrefixStyle(for: index)
            #expect(style.fontSize == 30 + index)
            #expect(style.isBold == index.isMultiple(of: 2))
            #expect(style.textColorHex == "#11223\(index)")
            #expect(style.backgroundOpacityPercent == 40 + index)
            #expect(style.isInherited == false)
        }
        #expect(decoded.speakerS4PrefixStyle.backgroundMargin == 11)
    }

    /// App-level style settings written before this feature must still open, with
    /// every slot on the inherited style rather than failing to decode.
    @Test func legacySettingsWithoutPrefixStylesDecodeToInherited() throws {
        let legacy = """
        {
          "fontFamily": "Courier New",
          "speakerS1Prefix": "A",
          "speakerS4Prefix": "D"
        }
        """
        let decoded = try JSONDecoder().decode(
            SubtitleStyleSettings.self,
            from: Data(legacy.utf8)
        )

        #expect(decoded.speakerS1Prefix == "A")
        #expect(decoded.speakerS4Prefix == "D")
        for index in SpeakerPresentation.slots.indices {
            #expect(decoded.speakerPrefixStyle(for: index) == .inherited)
        }
    }

    /// A partial prefix-style payload keeps the fields it carries and defaults
    /// the rest, mirroring how every other member of this model decodes.
    @Test func partialPrefixStylePayloadDefaultsMissingFields() throws {
        let payload = """
        {
          "speakerS2PrefixStyle": { "isBackgroundEnabled": true, "backgroundColorHex": "#FF3B30" }
        }
        """
        let decoded = try JSONDecoder().decode(
            SubtitleStyleSettings.self,
            from: Data(payload.utf8)
        )
        let style = decoded.speakerS2PrefixStyle

        #expect(style.isBackgroundEnabled)
        #expect(style.backgroundColorHex == "#FF3B30")
        #expect(style.backgroundOpacityPercent == 50)
        #expect(style.usesCustomFont == false)
        #expect(style.borderWidth == 0)
    }

    // MARK: - Span resolution (what the overlay draws)

    @Test func inheritedPrefixResolvesToBodyFontAndSpeakerColor() {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.fontFamily = "Courier New"
        settings.fontSize = 64
        settings.isBold = false
        settings.setSpeakerPrefix("Alice:", for: 1)

        let resolved = SubtitlePrefixStylePresentation.resolve(
            settings: settings,
            speakerID: SpeakerPresentation.slots[1].id
        )

        #expect(resolved.fontFamily == "Courier New")
        #expect(resolved.fontSize == 64)
        #expect(resolved.isBold == false)
        #expect(resolved.textColorHex == settings.speakerColorHex(for: 1))
        #expect(resolved.isBackgroundEnabled == false)
        #expect(resolved.borderWidth == 0)
        // The legacy trailing space is what separated prefix from body.
        #expect(SubtitlePrefixStylePresentation.trailingGapText(for: resolved) == " ")
    }

    @Test func customPrefixStyleOverridesOnlyTheSpanItOwns() {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.fontFamily = "Apple SD Gothic Neo"
        settings.fontSize = 42
        settings.textColorHex = "#FFFFFF"
        settings.setSpeakerPrefixStyle(
            SubtitlePrefixStyle(
                usesCustomFont: true,
                fontFamily: "Courier New",
                fontSize: 28,
                isBold: false,
                usesCustomTextColor: true,
                textColorHex: "#39FF14",
                isBackgroundEnabled: true,
                backgroundColorHex: "#FF3B30",
                backgroundOpacityPercent: 80
            ),
            for: 0
        )

        let resolved = SubtitlePrefixStylePresentation.resolve(
            settings: settings,
            speakerID: SpeakerPresentation.slots[0].id
        )

        #expect(resolved.fontFamily == "Courier New")
        #expect(resolved.fontSize == 28)
        #expect(resolved.isBold == false)
        #expect(resolved.textColorHex == "#39FF14")
        #expect(resolved.isBackgroundEnabled)
        #expect(resolved.backgroundColorHex == "#FF3B30")
        #expect(resolved.backgroundOpacityPercent == 80)
        // A background box supplies its own gap, so the legacy space is dropped.
        #expect(SubtitlePrefixStylePresentation.trailingGapText(for: resolved) == "")
        // The caption body is untouched.
        #expect(settings.fontFamily == "Apple SD Gothic Neo")
        #expect(settings.fontSize == 42)
        #expect(settings.textColorHex == "#FFFFFF")
    }

    @Test func everySlotResolvesItsOwnPrefixSpan() {
        var settings = SubtitleStyleSettings.desktopDefault
        let colors = ["#111111", "#222222", "#333333", "#444444"]
        for index in SpeakerPresentation.slots.indices {
            settings.setSpeakerPrefixStyle(
                SubtitlePrefixStyle(
                    usesCustomTextColor: true,
                    textColorHex: colors[index]
                ),
                for: index
            )
        }

        for (index, slot) in SpeakerPresentation.slots.enumerated() {
            let resolved = SubtitlePrefixStylePresentation.resolve(
                settings: settings,
                speakerID: slot.id
            )
            #expect(resolved.textColorHex == colors[index])
        }
    }

    @Test func unmappedSpeakerFallsBackToTheInheritedSpan() {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.setSpeakerPrefixStyle(
            SubtitlePrefixStyle(usesCustomTextColor: true, textColorHex: "#39FF14"),
            for: 0
        )

        let style = SubtitlePrefixStylePresentation.prefixStyle(
            settings: settings,
            speakerID: "imported-speaker"
        )

        #expect(style == .inherited)
    }

    // MARK: - CoreText renderer (video overlay raster + burned export)

    /// The video overlay is rasterized by the export renderer, so the styled span
    /// has to reach it or the panel preview and the video would disagree.
    @Test func renderedCueCarriesTheStyledPrefixSpanForTheRasterizer() {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.setSpeakerPrefix("Alice:", for: 0)
        settings.setSpeakerPrefixStyle(
            SubtitlePrefixStyle(
                usesCustomFont: true,
                fontFamily: "Courier New",
                fontSize: 30,
                usesCustomTextColor: true,
                textColorHex: "#FFCC00",
                isBackgroundEnabled: true,
                backgroundColorHex: "#FF3B30"
            ),
            for: 0
        )
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "Line one",
            speaker: SpeakerPresentation.slots[0].id
        )

        let cue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)

        #expect(cue.text == "Alice: Line one")
        let line = try? #require(cue.lines.first)
        #expect(line?.prefixText == "Alice:")
        #expect(line?.prefixStyle?.hasCustomFont == true)
        #expect(line?.prefixStyle?.fontFamily == "Courier New")
        #expect(line?.prefixStyle?.textColorHex == "#FFCC00")
        #expect(line?.prefixStyle?.isBackgroundEnabled == true)
        #expect(cue.renderSignature.contains("Alice:"))
    }

    /// An untouched prefix reports no customization, which is what keeps every
    /// legacy exported frame byte-identical.
    @Test func inheritedPrefixReportsNoCustomizationToTheRenderer() {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.setSpeakerPrefix("Alice:", for: 0)
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "Line one",
            speaker: SpeakerPresentation.slots[0].id
        )

        let cue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)
        let style = cue.lines.first?.prefixStyle

        #expect(cue.text == "Alice: Line one")
        #expect(style?.hasCustomFont == false)
        #expect(style?.hasCustomTextColor == false)
        #expect(style?.isBackgroundEnabled == false)
    }

    // MARK: - Icon alignment (owner: the control showed no visible difference)

    @Test func iconAlignmentPinsOnlyIconRowsToTheLeadingEdge() {
        #expect(
            SubtitleLongestLineAlignmentPolicy.pinsLineToLeadingEdge(
                iconAlignmentMode: .longestLine,
                lineHasIcon: true
            )
        )
        #expect(
            SubtitleLongestLineAlignmentPolicy.pinsLineToLeadingEdge(
                iconAlignmentMode: .longestLine,
                lineHasIcon: false
            ) == false
        )
        #expect(
            SubtitleLongestLineAlignmentPolicy.pinsLineToLeadingEdge(
                iconAlignmentMode: .off,
                lineHasIcon: true
            ) == false
        )
    }

    /// The sample the style preview renders has to make alignment visible, which
    /// a pair of equal-length lines never could.
    @Test func stylePreviewSampleGivesSpeakerTwoALongerLine() {
        #expect(
            AppUIStrings.subtitleStylePreviewSpeaker2Sample.count
                > AppUIStrings.subtitleStylePreviewSpeaker1Sample.count + 15
        )
    }

    // MARK: - Popup budget (owner: "자막 스타일에 하단 메뉴가 잘림. 마진 추가")

    @Test func scrollContentReservesTheOverlaidFooterBand() {
        #expect(
            PopupViewportPolicy.scrollContentBottomInset(overlaidFooterHeight: 0) == 12
        )
        #expect(
            PopupViewportPolicy.scrollContentBottomInset(overlaidFooterHeight: 60) == 72
        )
        #expect(
            PopupViewportPolicy.scrollContentBottomInset(
                overlaidFooterHeight: -10,
                baseMargin: -4
            ) == 0
        )
    }

    // MARK: - Source tripwires

    @Test func speakerRowCarriesAPrefixStyleButtonForEverySlot() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView+Speaker.swift")

        // The button sits in the same row as the prefix field.
        #expect(source.contains("speakerPrefixStyleButton(for: index, slot: slot)"))
        #expect(source.contains("button.subtitle_style.speaker.prefix_style.\\(slot.id)"))
        #expect(source.contains("activePrefixStyleSpeakerIndex = index"))
        // Slots stay derived, so no slot can silently lose the feature.
        #expect(source.contains("ForEach(Array(SpeakerPresentation.slots.enumerated())"))
        #expect(source.contains("ForEach(0..<3") == false)
        #expect(source.contains("ForEach(0..<4") == false)
    }

    @Test func overlayDrawsThePrefixThroughTheResolvedSpanStyle() throws {
        let source = try Self.sourceFile("Taption/UI/Release/StyledSubtitleTextView.swift")

        #expect(source.contains("SubtitlePrefixStylePresentation.resolve("))
        #expect(source.contains("prefixSpan("))
        #expect(source.contains("SubtitleLongestLineAlignmentPolicy.pinsLineToLeadingEdge("))
        // The body span keeps reading the caption-level settings.
        #expect(source.contains("SpeakerPalette.color(hex: settings.textColorHex)"))
    }

    @Test func prefixStyleEditorMirrorsTheSpanScopedStyleControls() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView+PrefixStyle.swift")

        for control in [
            "subtitleStyleFontTitle",
            "subtitleStyleFontSizeTitle",
            "subtitleStyleBoldTitle",
            "subtitleStyleTextColorTitle",
            "subtitleStyleBorderWidthTitle",
            "subtitleStyleBorderColorTitle",
            "subtitleStyleShadowTitle",
            "subtitleStyleShadowXTitle",
            "subtitleStyleShadowYTitle",
            "subtitleStyleShadowColorTitle",
            "subtitleStyleBackgroundTitle",
            "subtitleStyleBackgroundColorTitle",
            "subtitleStyleBackgroundOpacityTitle",
            "subtitleStyleBackgroundRadiusTitle",
            "subtitleStyleBackgroundMarginTitle"
        ] {
            #expect(source.contains(control), "Prefix style editor is missing \(control)")
        }
        // Block-scoped controls stay out of a span editor.
        #expect(source.contains("subtitleStyleAlignmentTitle") == false)
        #expect(source.contains("subtitleStyleLineSpacingTitle") == false)
        #expect(source.contains("subtitleStyleVerticalPositionTitle") == false)
        #expect(source.contains("subtitleStyleBackgroundWidthModeTitle") == false)
    }

    @Test func speakerTabEditsOneSlotAndTheScrollContentKeepsABottomInset() throws {
        let speaker = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView+Speaker.swift")
        #expect(speaker.contains("speakerSlotCard(for: selectedSpeakerIndex)"))
        #expect(speaker.contains("speakerSlotSelector"))

        let panel = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView.swift")
        #expect(panel.contains("PopupViewportPolicy.scrollContentBottomInset("))
        #expect(panel.contains(".padding(.bottom, bottomInset)"))
        #expect(panel.contains("speakerPrefixStyleOverlay(for: activePrefixStyleSpeakerIndex)"))
    }

    private static func sourceFile(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
