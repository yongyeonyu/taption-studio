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
        #expect(style.spacingAdjustmentPercent == 0)
        #expect(style.isInherited)
    }

    @Test func everySpeakerSlotStartsWithTheFactoryPrefixStyle() {
        let settings = SubtitleStyleSettings.desktopDefault
        for index in SpeakerPresentation.slots.indices {
            let prefix = settings.speakerPrefixStyle(for: index)
            #expect(prefix.usesCustomFont)
            #expect(prefix.fontFamily == "Apple SD Gothic Neo")
            #expect(prefix.fontSize == 30)
            #expect(prefix.isBold)
            #expect(!prefix.usesCustomTextColor)
            #expect(prefix.borderWidth == 0)
            #expect(!prefix.isShadowEnabled)
            #expect(!prefix.isBackgroundEnabled)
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
            backgroundMargin: -8,
            spacingAdjustmentPercent: 93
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
        #expect(style.spacingAdjustmentPercent == 95)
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
                    backgroundMargin: 8 + index,
                    spacingAdjustmentPercent: index * 5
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
            #expect(style.spacingAdjustmentPercent == index * 5)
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
        #expect(style.spacingAdjustmentPercent == 0)
    }

    // MARK: - Span resolution (what the overlay draws)

    @Test func inheritedPrefixResolvesToEightyPercentBodyFontAndSpeakerColor() {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.fontFamily = "Courier New"
        settings.fontSize = 64
        settings.isBold = false
        settings.setSpeakerPrefix("Alice:", for: 1)
        settings.setSpeakerPrefixStyle(.inherited, for: 1)

        let resolved = SubtitlePrefixStylePresentation.resolve(
            settings: settings,
            speakerID: SpeakerPresentation.slots[1].id
        )

        #expect(resolved.fontFamily == "Courier New")
        #expect(resolved.fontSize == 51)
        #expect(resolved.isBold == false)
        #expect(resolved.appliesResolvedFont)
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
        settings.setSpeakerPrefixStyle(.inherited, for: 0)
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

    @Test func inheritedPrefixCarriesTheDefaultResolvedStyleToTheRenderer() {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.setSpeakerPrefix("Alice:", for: 0)
        settings.setSpeakerPrefixStyle(.inherited, for: 0)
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
        #expect(style?.appliesResolvedFont == true)
        #expect(style?.fontSize == 32)
        #expect(style?.hasCustomTextColor == false)
        #expect(style?.textColorHex == settings.speakerColorHex(for: 0))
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

    // MARK: - Expanded speaker-tab scroll budget
    //
    // Owner (build 39): "화자 선택시 하단 잘림" survived the bottom-inset repair.
    // With the speaker tab selected the panel column also carries the
    // icon-alignment row, and the scroll region used to keep the height it had
    // without that row, so the column overflowed the fixed panel frame and
    // `.clipped()` cut the footer and the tail of the scroll viewport itself.

    /// Every geometry: the column must fit the panel exactly, and the visible
    /// viewport must still show a full row once the bottom inset is subtracted —
    /// that is what "scroll to the end and the last row is fully there" means.
    @Test func expandedSpeakerTabFitsThePanelInBothOrientations() {
        let row = TaptionControlMetrics.minimumTouchTargetHeight
        let cases: [(name: String, viewport: CGSize, isCompact: Bool)] = [
            ("iPad portrait", CGSize(width: 834, height: 1_194), false),
            ("iPad landscape", CGSize(width: 1_194, height: 834), false),
            ("iPhone Max portrait", CGSize(width: 440, height: 956), true),
            ("iPhone portrait", CGSize(width: 393, height: 852), true),
            ("iPhone landscape", CGSize(width: 852, height: 393), true)
        ]

        for testCase in cases {
            let preferred = CGSize(
                width: testCase.isCompact ? 390 : 620,
                height: testCase.isCompact ? 638 : 724
            )
            let panel = PopupViewportPolicy.panelSize(
                preferred: preferred,
                viewport: testCase.viewport
            )
            let isViewportConstrained =
                panel.width < preferred.width || panel.height < preferred.height
            let reserved = SubtitleStylePopupView.tabContentReservedHeight(
                isViewportConstrained: isViewportConstrained,
                isCompact: testCase.isCompact,
                showsFixedSpeakerSlots: true
            )
            let scroll = PopupViewportPolicy.scrollViewportHeight(
                panelHeight: panel.height,
                reservedHeight: reserved
            )
            let inset = PopupViewportPolicy.scrollContentBottomInset(
                overlaidFooterHeight: isViewportConstrained
                    ? SubtitleStylePopupView.footerBandHeight
                    : 0,
                baseMargin: isViewportConstrained
                    ? PopupViewportPolicy.primaryEditorConstrainedPanelInset
                    : 12
            )

            #expect(
                reserved + scroll <= panel.height,
                Comment(rawValue: "\(testCase.name): column overflows the panel and gets clipped")
            )
            #expect(
                scroll - inset >= row,
                Comment(rawValue: "\(testCase.name): end of scroll cannot show a full last row")
            )
        }
    }

    /// S1-S4 and the presentation toggle are fixed below the preview, while
    /// output options are overlaid in the preview.
    @Test func fixedSpeakerTabsAndToggleConsumeMeasuredPanelRows() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView.swift")
        let budget = try #require(source.range(of: "static func tabContentReservedHeight("))
        let container = try #require(source.range(of: "func tabContentContainer(", range: budget.upperBound..<source.endIndex))
        let budgetBody = source[budget.lowerBound..<container.lowerBound]
        #expect(budgetBody.contains("showsFixedSpeakerSlots"))
        #expect(budgetBody.contains("speakerSlotSelectorRowHeight"))
        #expect(budgetBody.contains("speakerEnabledToggleRowHeight"))
        #expect(!budgetBody.contains("showsIconAlignmentRow"))
        #expect(!source[container.lowerBound...].contains("speakerOutputOptionsMenu"))
        #expect(source.contains("speakerPreviewOutputOptions"))
    }

    /// Exact budgets, so a silent change to the header, tab bar, preview or
    /// footer metrics has to be re-measured here instead of shipping as a clip.
    @Test func expandedSpeakerTabReservesTheMeasuredPanelFurniture() {
        // Regular width, inline footer: 28 padding + 22 header + 50 tabs
        // + 126 preview + 44 speaker tabs + 44 speaker toggle + 44 footer
        // + 7 shared gaps of 8.
        #expect(
            SubtitleStylePopupView.tabContentReservedHeight(
                isViewportConstrained: false,
                isCompact: false,
                showsFixedSpeakerSlots: true
            ) == 414
        )
        // Compact width, inline footer: 28 padding + 22 + 50 + 92 preview
        // + 44 speaker tabs + 44 speaker toggle + 44 footer + 7 shared gaps of 8.
        #expect(
            SubtitleStylePopupView.tabContentReservedHeight(
                isViewportConstrained: false,
                isCompact: true,
                showsFixedSpeakerSlots: true
            ) == 380
        )
        // Viewport-constrained: the footer is an overlay, so it is reserved by
        // the content inset instead and must not be counted twice here.
        // 16 padding + 22 + 50 + 52 preview + 44 speaker tabs
        // + 44 speaker toggle + 6 shared constrained gaps of 4.
        #expect(
            SubtitleStylePopupView.tabContentReservedHeight(
                isViewportConstrained: true,
                isCompact: true,
                showsFixedSpeakerSlots: true
            ) == 252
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

    @Test func speakerSlotCardBoundsSectionMetadataBehindTypeErasure() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView+Speaker.swift")
        let card = try #require(source.range(of: "func speakerSlotCard(for index: Int)"))
        let cardEnd = try #require(
            source.range(
                of: "func speakerPrefixStyleButton(",
                range: card.upperBound..<source.endIndex
            )
        )
        let cardBody = source[card.lowerBound..<cardEnd.lowerBound]

        for section in [
            "speakerSlotHeader(",
            "speakerSlotInfoSection(",
            "speakerSlotAvatarSection(",
            "speakerSlotPlaybackSection(",
            "speakerSlotAppearanceSection(",
            "speakerSlotImportStatus"
        ] {
            #expect(cardBody.contains(section), "Speaker card is missing \(section)")
        }
        #expect(source.contains("private func speakerSlotHeader("))
        #expect(source.contains("private func speakerSlotInfoSection("))
        #expect(source.contains("private func speakerSlotAvatarSection("))
        #expect(source.contains("private func speakerSlotPlaybackSection("))
        #expect(source.contains("private func speakerSlotAppearanceSection("))
        #expect(source.contains("private var speakerSlotImportStatus"))
        #expect(cardBody.contains("func speakerSlotCard(for index: Int) -> AnyView"))
        #expect(cardBody.contains("return AnyView("))
        #expect(cardBody.contains(".accessibilityElement(children: .contain)"))
        for section in [
            "AnyView(speakerSlotHeader(",
            "AnyView(speakerSlotInfoSection(",
            "AnyView(speakerSlotAvatarSection(",
            "AnyView(speakerSlotPlaybackSection(",
            "AnyView(speakerSlotAppearanceSection(",
            "AnyView(speakerSlotImportStatus)"
        ] {
            #expect(cardBody.contains(section), "Speaker card does not bound \(section)")
        }
    }

    @Test func overlayDrawsThePrefixThroughTheResolvedSpanStyle() throws {
        let source = try Self.sourceFile("Taption/UI/Release/StyledSubtitleTextView.swift")

        #expect(source.contains("SubtitlePrefixStylePresentation.resolve("))
        #expect(source.contains("prefixSpan("))
        #expect(source.contains("HStack(alignment: .center, spacing: resolvedInlineSpacing())"))
        #expect(!source.contains(".alignmentGuide(.firstTextBaseline)"))
        #expect(source.contains("SubtitleLongestLineAlignmentPolicy.pinsLineToLeadingEdge("))
        // The body span uses the resolved per-line color so enabled SRT speaker
        // tags affect preview and export without changing the prefix span.
        #expect(source.contains("SpeakerPalette.color(hex: line.textColorHex)"))
    }

    @Test func prefixStyleEditorMirrorsTheSpanScopedStyleControls() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView+PrefixStyle.swift")

        #expect(source.contains("subtitleStyleSpeakerPrefixStylePreviewText"))
        #expect(source.contains("previewSettings.setSpeakerPrefix(previewText"))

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
            "subtitleStyleBackgroundMarginTitle",
            "subtitleStyleSpeakerPrefixSpacingTitle"
        ] {
            #expect(source.contains(control), "Prefix style editor is missing \(control)")
        }
        // Block-scoped controls stay out of a span editor.
        #expect(source.contains("subtitleStyleAlignmentTitle") == false)
        #expect(source.contains("subtitleStyleLineSpacingTitle") == false)
        #expect(source.contains("subtitleStyleVerticalPositionTitle") == false)
        #expect(source.contains("subtitleStyleBackgroundWidthModeTitle") == false)
    }

    @Test func prefixStylePopupUsesSubtitleStyleTypographyRoles() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView+PrefixStyle.swift")

        #expect(source.contains("size: TaptionTypographyMetrics.screenTitleFontSize"))
        #expect(source.contains("size: TaptionTypographyMetrics.metadataFontSize"))
        let speakerName = try #require(source.range(
            of: "Text(displaySpeakerName(for: speakerIndex, slot: slot))"
        ))
        let speakerNameRole = source[speakerName.lowerBound...].prefix(while: { $0 != "}" })
        #expect(speakerNameRole.contains("size: TaptionTypographyMetrics.bodyFontSize"))
        #expect(speakerNameRole.contains("weight: .semibold"))
    }

    @Test func prefixStylePopupBoundsEveryScrollSectionBehindTypeErasure() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView+PrefixStyle.swift")
        let scrollStart = try #require(source.range(
            of: "ScrollView(.vertical, showsIndicators: false)"
        ))
        let footerStart = try #require(source.range(
            of: "HStack(spacing: 12)",
            range: scrollStart.upperBound..<source.endIndex
        ))
        let scrollBody = source[scrollStart.lowerBound..<footerStart.lowerBound]

        #expect(scrollBody.components(separatedBy: "AnyView(").count - 1 == 5)
        for section in [
            "sliderRow(",
            "prefixStyleFontSection(",
            "prefixStyleColorSection(",
            "prefixStyleEffectSection(",
            "prefixStyleBackgroundSection("
        ] {
            #expect(scrollBody.contains(section), "Missing bounded prefix section \(section)")
        }
        #expect(source.contains(".accessibilityElement(children: .contain)"))
        #expect(source.contains(".accessibilityIdentifier(\"popup.subtitle_style.prefix_style\")"))
    }

    @Test func prefixSpacingKeepsCurrentGapAtZeroAndScalesAcrossTheFullRange() throws {
        #expect(SubtitlePrefixStylePresentation.prefixBodyGapScale == 1.5)
        #expect(SubtitlePrefixStylePresentation.gapScale(adjustmentPercent: -100) == 0)
        #expect(SubtitlePrefixStylePresentation.gapScale(adjustmentPercent: 0) == 1.5)
        #expect(SubtitlePrefixStylePresentation.gapScale(adjustmentPercent: 100) == 3)
        let preview = try Self.sourceFile("Taption/UI/Release/StyledSubtitleTextView.swift")
        let export = try Self.sourceFile("Taption/Core/Release/Export/SubtitleVideoExportRenderer.swift")
        #expect(preview.contains("SubtitlePrefixStylePresentation.gapScale("))
        #expect(export.contains("SubtitlePrefixStylePresentation.gapScale("))
        #expect(export.contains("separatorKern"))
    }

    @Test func speakerTabEditsOneSlotAndTheScrollContentKeepsABottomInset() throws {
        let speaker = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView+Speaker.swift")
        #expect(speaker.contains("speakerSlotCard(for: selectedSpeakerIndex)"))
        #expect(speaker.contains("speakerSlotSelector"))

        let panel = try Self.sourceFile("Taption/UI/Release/SubtitleStylePanelView.swift")
        #expect(panel.contains("PopupViewportPolicy.scrollContentBottomInset("))
        #expect(panel.contains(".padding(.bottom, bottomInset)"))
        #expect(panel.contains("speakerPrefixStyleOverlay(for: activePrefixStyleSpeakerIndex)"))
        // The scroll height comes from the panel budget, never from a constant
        // that ignores the speaker tab's extra row.
        #expect(panel.contains("PopupViewportPolicy.scrollViewportHeight("))
        #expect(panel.contains("reservedHeight: Self.tabContentReservedHeight("))
        #expect(panel.contains("showsFixedSpeakerSlots: showsFixedSpeakerSlots"))
        // The stack reads the same padding/spacing/preview numbers the budget
        // subtracts, so the two cannot drift apart.
        #expect(panel.contains("spacing: layout.stackSpacing"))
        #expect(panel.contains("Self.panelPadding("))
        #expect(panel.contains("height: Self.previewHeight("))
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
