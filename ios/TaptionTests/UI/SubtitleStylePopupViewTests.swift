import Testing
@testable import Taption

struct SubtitleStylePopupViewTests {
    @Test(arguments: [false, true], [EditorInterfaceSettings.SubtitleSaveFormat.plain, .speakerColorTags])
    func userDefaultRoundTripUsesDisplayedFormatWithoutChangingDraft(
        legacyStyleTags: Bool, displayedFormat: EditorInterfaceSettings.SubtitleSaveFormat
    ) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SubtitleStyleUserSettingsStore(baseDirectoryURL: root)
        var draft = SubtitleStyleSettings.desktopDefault
        draft.usesSpeakerColorTags = legacyStyleTags
        draft.textColorHex = "#FF0000"
        let before = draft
        let saved = SubtitleStylePopupView.userDefaultSettings(draft: draft, subtitleSaveFormat: displayedFormat)
        try store.save(saved)
        let loaded = store.load()
        #expect(loaded.usesSpeakerColorTags == (displayedFormat == .speakerColorTags))
        #expect(loaded.textColorHex == "#FF0000")
        #expect(draft == before)
    }

    @Test func speakerTabAppearsWhenSpeakerSettingsAreVisible() {
        let tabIDs = SubtitleStylePopupView.availableTabIDs(showsSpeakerSettings: true)

        #expect(tabIDs.contains("speaker"))
        #expect(tabIDs == ["text", "background", "speaker", "system"])
    }

    @Test func tabContentIsTypeErasedAtPopupBoundary() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SubtitleStylePanelView.swift"),
            encoding: .utf8
        )
        #expect(source.contains("var tabContent: AnyView"))
        #expect(source.contains("return AnyView(effectControls)"))
        #expect(source.contains("return AnyView(speakerControls)"))
    }

    @Test func speakerTabsAndOutputOptionsStayFixedAboveTheScrollingRegion() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SubtitleStylePanelView.swift"),
            encoding: .utf8
        )
        let speaker = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SubtitleStylePanelView+Speaker.swift"),
            encoding: .utf8
        )
        let preview = try #require(source.range(of: "                preview\n"))
        let slots = try #require(
            source.range(
                of: "                if showsFixedSpeakerSlots {",
                range: preview.upperBound..<source.endIndex
            )
        )
        let scrollStart = try #require(source.range(of: "func tabContentContainer("))
        let scrollEnd = try #require(
            source.range(of: "func colorSelector(", range: scrollStart.upperBound..<source.endIndex)
        )
        let scrollBody = source[scrollStart.lowerBound..<scrollEnd.lowerBound]
        let scrollCall = try #require(
            source.range(
                of: "                tabContentContainer(",
                range: slots.upperBound..<source.endIndex
            )
        )
        #expect(preview.lowerBound < slots.lowerBound)
        #expect(slots.lowerBound < scrollCall.lowerBound)
        #expect(source.contains("speakerEnabledToggle"))
        #expect(source.contains("speakerEnabledToggleRowHeight"))
        #expect(!scrollBody.contains("speakerSlotSelector"))
        #expect(!scrollBody.contains("speakerPreviewOutputOptions"))
        #expect(source.contains("speakerPreviewOutputOptions"))
        #expect(source.contains("button.subtitle_style.icon_alignment"))
        #expect(source.contains("button.subtitle_style.srt_color_tags"))
        #expect(source.contains("button.subtitle_style.background_fit"))
        #expect(source.contains("draft.backgroundWidthMode == .manual"))
        #expect(source.contains("usesAutomaticFit ? .fit : .manual"))
        #expect(source.contains(".accessibilityHint(uiText(AppUIStrings.subtitleStylePreviewToggleAccessibilityHint))"))
        #expect(source.contains(".accessibilityAddTraits(isActive ? [.isSelected] : [])"))
        #expect(source.contains(".frame(height: TaptionControlMetrics.minimumTouchTargetHeight)"))
        #expect(source.components(separatedBy: ".disabled(!draft.isSpeakerEnabled)").count >= 3)
        #expect(source.contains(".zIndex(2)"))
        #expect(source.contains(".foregroundStyle(editorInterfaceSettings.palette.primaryText)"))
        #expect(source.contains(".background(editorInterfaceSettings.palette.subtleControlFill)"))
        #expect(source.contains("border: editorInterfaceSettings.palette.subtleControlStroke"))
        #expect(source.contains("subtitleStyleSRTColorTagsTitle"))
        #expect(source.contains("isActive: draftSubtitleSaveFormat == .speakerColorTags"))
        #expect(source.contains("draft.usesSpeakerColorTags = isEnabled"))
        #expect(source.contains("draft.iconAlignmentMode = draft.iconAlignmentMode == .off"))
        #expect(source.contains("? .longestLine"))
        #expect(source.contains("avatarTokensByLine:"))
        #expect(source.contains("SpeakerAvatarFrameResolver.previewPresentation("))
        #expect(source.contains(".onChange(of: shouldAnimateSpeakerPreview)"))
        #expect(source.contains("previewAnimationStartDate = Date()"))
        #expect(!speaker.contains(".fileExporter("))
        #expect(!source.contains(".fileExporter("))
        #expect(source.contains("forExporting: [fileURL]"))
        #expect(source.contains(".sheet(item: $activeAvatarReferenceTemplateExportRequest)"))
        #expect(source.contains("mode: .exporting(fileURL: request.fileURL)"))
        #expect(speaker.contains("pngData.write(to: exportURL, options: .atomic)"))
        #expect(speaker.contains("SubtitleStyleFileExportRequest(fileURL: exportURL)"))
        #expect(speaker.contains("FileManager.default.removeItem(at: request.fileURL)"))
        #expect(source.contains("TouchWidgetPopupPlacementPolicy("))
        #expect(source.contains("viewport: placement.availableRect.size"))
        #expect(source.contains(".offset(y: -placement.sanitizedKeyboardHeight / 2)"))
    }

    @Test func speakerRecognitionAndLearningToggleRemainInAutoCaption() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let popup = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView.swift"
            ),
            encoding: .utf8
        )
        let speaker = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift"
            ),
            encoding: .utf8
        )
        let autoCaption = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/WaveformVADRunPopupView.swift"
            ),
            encoding: .utf8
        )
        #expect(popup.contains("isSpeakerLearningEnabled"))
        #expect(!speaker.contains("speakerVoiceLearningSection"))
        #expect(autoCaption.contains("toggle.auto_caption_menu.speaker_recognition"))
        #expect(autoCaption.contains("toggle.settings.speaker_learning_enabled"))
        #expect(!autoCaption.contains("button.settings.speaker_learning.reset"))
        #expect(speaker.contains("button.subtitle_style.speaker_learning.forget"))
        #expect(speaker.contains("onForgetLearnedSpeakerVoices"))
        #expect(speaker.contains("isSpeakerLearningEnabled"))
        #expect(speaker.contains(".foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)"))
        #expect(!speaker.contains(".disabled(!isSpeakerRecognitionEnabled)"))
        let disabledSpeakerStyle = try #require(
            speaker.range(of: ".disabled(!draft.isSpeakerEnabled)")
        )
        let learningManagement = try #require(
            speaker.range(
                of: "                    speakerLearningManagement\n",
                range: disabledSpeakerStyle.upperBound..<speaker.endIndex
            )
        )
        #expect(disabledSpeakerStyle.lowerBound < learningManagement.lowerBound)
    }

    @Test func speakerAvatarModeButtonsExposeSelectionAndMinimumTouchHeight() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SpeakerAvatarQuickPickerView.swift"),
            encoding: .utf8
        )

        #expect(source.contains(".frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)"))
        #expect(source.contains(".accessibilityAddTraits(isSelected ? .isSelected : [])"))
    }

    @Test func speakerCardUsesTheFourApprovedSectionsAndColorOwnedBackground() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SubtitleStylePanelView+Speaker.swift"),
            encoding: .utf8
        )

        for title in [
            "subtitleStyleSpeakerInfoSectionTitle",
            "subtitleStyleSpeakerAvatarSectionTitle",
            "subtitleStyleSpeakerPlaybackSectionTitle",
            "subtitleStyleSpeakerAppearanceSectionTitle"
        ] {
            #expect(source.contains(title))
        }
        #expect(source.contains("speakerAvatarBorderStyleButton(for: index)"))
        #expect(source.contains("includeTransparent: true"))
        #expect(!source.contains("speakerAvatarBorderRow(for:"))
        #expect(!source.contains("speakerAvatarBorderButton("))
    }

    @Test func avatarBorderShapeAndStylePopupUseTheApprovedAdaptiveContract()
    throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift"
                ),
            encoding: .utf8
        )
        let shapeNone = try #require(
            source.range(
                of: "subtitleStyleSpeakerAvatarBorderShapeNoneTitle"
            )
        )
        let circle = try #require(
            source.range(
                of: "subtitleStyleSpeakerAvatarCircleTitle",
                range: shapeNone.upperBound..<source.endIndex
            )
        )
        let square = try #require(
            source.range(
                of: "subtitleStyleSpeakerAvatarOriginalTitle",
                range: circle.upperBound..<source.endIndex
            )
        )
        #expect(shapeNone.lowerBound < circle.lowerBound)
        #expect(circle.lowerBound < square.lowerBound)

        let overlayStart = try #require(
            source.range(of: "func speakerAvatarBorderStyleOverlay(")
        )
        let overlayEnd = try #require(
            source.range(
                of: "func avatarBorderLineStylePreview(",
                range: overlayStart.upperBound..<source.endIndex
            )
        )
        let overlay = source[
            overlayStart.lowerBound..<overlayEnd.lowerBound
        ]
        let title = try #require(
            overlay.range(
                of: "subtitleStyleSpeakerAvatarBorderStyleTitle"
            )
        )
        let scroll = try #require(overlay.range(of: "ScrollView(.vertical)"))
        let preview = try #require(
            overlay.range(of: "avatarBorderLineStylePreview(")
        )
        let lineChoices = try #require(
            overlay.range(
                of: "SpeakerAvatarBorderLineStyle.allCases",
                range: preview.upperBound..<overlay.endIndex
            )
        )
        let done = try #require(
            overlay.range(
                of: "button.subtitle_style.avatar_border_style.done"
            )
        )
        #expect(title.lowerBound < scroll.lowerBound)
        #expect(preview.lowerBound < lineChoices.lowerBound)
        #expect(scroll.lowerBound < done.lowerBound)
        #expect(overlay.contains("GeometryReader { proxy in"))
        #expect(overlay.contains("LazyVGrid("))
        #expect(overlay.contains(".adaptive("))
        #expect(overlay.contains("proxy.safeAreaInsets"))
        #expect(overlay.contains("activeAvatarBorderStyleSpeakerIndex = nil"))
        #expect(!overlay.contains("controlRow(title:"))
        #expect(!overlay.contains(
            "width: horizontalSizeClass == .compact ? 360 : 520"
        ))
        #expect(source.contains(
            "button.subtitle_style.avatar_border_line.\\(lineStyle.rawValue)"
        ))
        #expect(source.contains(".accessibilityAddTraits(isSelected ? .isSelected : [])"))
    }

    @Test func avatarBorderStylePopupBoundsFitSupportedContainers() {
        let fixtures: [(
            width: CGFloat,
            height: CGFloat,
            leading: CGFloat,
            trailing: CGFloat,
            top: CGFloat,
            bottom: CGFloat
        )] = [
            (390, 844, 0, 0, 59, 34),
            (844, 390, 59, 59, 0, 21),
            (1_024, 1_366, 0, 0, 24, 20),
            (320, 568, 0, 0, 20, 0)
        ]

        for fixture in fixtures {
            let panelWidth = SpeakerAvatarBorderStylePopupLayout.panelWidth(
                containerWidth: fixture.width,
                safeAreaLeading: fixture.leading,
                safeAreaTrailing: fixture.trailing
            )
            let panelHeight = SpeakerAvatarBorderStylePopupLayout.panelHeight(
                containerHeight: fixture.height,
                safeAreaTop: fixture.top,
                safeAreaBottom: fixture.bottom
            )
            #expect(
                panelWidth
                    + SpeakerAvatarBorderStylePopupLayout.horizontalMargin * 2
                    <= fixture.width - fixture.leading - fixture.trailing
            )
            #expect(
                panelHeight
                    + SpeakerAvatarBorderStylePopupLayout.verticalMargin * 2
                    <= fixture.height - fixture.top - fixture.bottom
            )
        }
    }

    @Test func avatarBorderShapeCopyIsAuthoredInEnglishAndKorean() {
        #expect(
            AppUILocalization(language: .english).text(
                AppUIStrings.subtitleStyleSpeakerAvatarCropTitle
            ) == "Border Shape"
        )
        #expect(
            AppUILocalization(language: .korean).text(
                AppUIStrings.subtitleStyleSpeakerAvatarCropTitle
            ) == "테두리 모양"
        )
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "subtitleStyleSpeakerAvatarBorderShapeNoneTitle",
                language: .english
            ) == "None"
        )
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "subtitleStyleSpeakerAvatarBorderShapeNoneTitle",
                language: .korean
            ) == "없음"
        )
    }

    @Test func borderShapeNoneHasDedicatedPreviewEditorAndExportRenderingPaths()
    throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let badge = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Common/SpeakerAvatarViews.swift"
            ),
            encoding: .utf8
        )
        let editor = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
            ),
            encoding: .utf8
        )
        let export = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/Core/Release/Export/SubtitleVideoExportRenderer.swift"
            ),
            encoding: .utf8
        )

        for source in [badge, editor, export] {
            #expect(source.contains("case .none:"))
        }
        #expect(badge.contains("cropMode != .none && showsBorder"))
        #expect(editor.contains("if cropMode != .none, let backgroundColor"))
        #expect(export.contains(
            "guard cropMode != .none, normalizedBorderStyle.isVisible"
        ))
    }

    @Test func speakerTabStaysHiddenWhenSpeakerSettingsAreHidden() {
        let tabIDs = SubtitleStylePopupView.availableTabIDs(showsSpeakerSettings: false)

        #expect(!tabIDs.contains("speaker"))
        #expect(tabIDs == ["text", "background", "system"])
    }

    @Test func backgroundAndEffectTabsDisableTheirOwnedControlsWhenOff() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let background = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView+Background.swift"
            ),
            encoding: .utf8
        )
        let effect = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView+Effect.swift"
            ),
            encoding: .utf8
        )

        #expect(!background.contains("backgroundWidthModeSelector"))
        #expect(background.contains(".disabled(!draft.isBackgroundEnabled)"))
        #expect(background.contains("draft.isBackgroundEnabled ? 1 : 0.4"))
        #expect(effect.contains("CompactPopupSegmentedControl("))
        #expect(effect.contains("case .text:"))
        #expect(effect.contains("textControls"))
        #expect(effect.contains("case .border:"))
        #expect(effect.contains("case .shadow:"))
        #expect(effect.contains(".disabled(!draft.isShadowEnabled)"))
        #expect(effect.contains("draft.isShadowEnabled ? 1 : 0.4"))
    }

    @Test func speakerPresentationToggleDisablesAppearanceControlsWithoutChangingSlotIdentity() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let speaker = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift"
            ),
            encoding: .utf8
        )

        #expect(speaker.contains("isOn: $draft.isSpeakerEnabled"))
        #expect(speaker.contains(".disabled(!draft.isSpeakerEnabled)"))
        #expect(speaker.contains("draft.isSpeakerEnabled ? 1 : 0.4"))
        #expect(speaker.contains("ForEach(Array(SpeakerPresentation.slots.enumerated())"))
    }

    @Test func srtColorTagChoiceParticipatesInPopupSaveTransaction() {
        let settings = SubtitleStyleSettings.desktopDefault

        #expect(!SubtitleStylePopupView.hasPendingChanges(
            settings: settings,
            draft: settings,
            subtitleSaveFormat: .plain,
            draftSubtitleSaveFormat: .plain
        ))
        #expect(SubtitleStylePopupView.hasPendingChanges(
            settings: settings,
            draft: settings,
            subtitleSaveFormat: .plain,
            draftSubtitleSaveFormat: .speakerColorTags
        ))

        var legacyStyle = settings
        legacyStyle.usesSpeakerColorTags = true
        #expect(!SubtitleStylePopupView.hasPendingChanges(
            settings: legacyStyle,
            draft: legacyStyle,
            subtitleSaveFormat: .plain,
            draftSubtitleSaveFormat: .plain
        ))
        #expect(!SubtitleStylePopupView.hasPendingChanges(
            settings: settings,
            draft: settings,
            subtitleSaveFormat: .speakerColorTags,
            draftSubtitleSaveFormat: .speakerColorTags
        ))
    }

    @Test func bothPopupSavePathsCommitTheEditorOwnedSRTFormat() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SubtitleStylePanelView.swift"),
            encoding: .utf8
        )

        #expect(
            source.components(
                separatedBy: "onSetSubtitleSaveFormat(draftSubtitleSaveFormat)"
            ).count - 1 == 2
        )
    }

    // Owner (07-25): the "Icon Alignment" row belongs to the speaker menu only.
    @Test func iconAlignmentRowShowsOnlyOnSpeakerTab() {
        #expect(
            SubtitleStylePopupView.showsIconAlignmentRow(
                featureVisible: true,
                selectedTab: .speaker
            )
        )
        for tab in StyleTab.allCases where tab != .speaker {
            #expect(
                !SubtitleStylePopupView.showsIconAlignmentRow(
                    featureVisible: true,
                    selectedTab: tab
                )
            )
        }
    }

    @Test func iconAlignmentRowStaysHiddenWhenFeatureIsNotVisible() {
        #expect(
            !SubtitleStylePopupView.showsIconAlignmentRow(
                featureVisible: false,
                selectedTab: .speaker
            )
        )
    }

    @Test func speakerCardKeepsMoreAvatarsButCharacterPackImportLivesOnlyInLibrary() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift"
            ),
            encoding: .utf8
        )
        let cardStart = try #require(source.range(of: "func speakerSlotCard(for index: Int)"))
        let cardEnd = try #require(
            source.range(of: "func speakerPrefixStyleButton(", range: cardStart.upperBound..<source.endIndex)
        )
        let card = source[cardStart.lowerBound..<cardEnd.lowerBound]
        let libraryStart = try #require(source.range(of: "func speakerAvatarLibraryOverlay("))
        let libraryEnd = try #require(
            source.range(of: "func builtInSpeakerAvatarTokens(", range: libraryStart.upperBound..<source.endIndex)
        )
        let library = source[libraryStart.lowerBound..<libraryEnd.lowerBound]

        #expect(card.contains("speakerSlotHeader(slotName: slotName, color: slotColor)"))
        #expect(card.contains("speakerSlotInfoSection(for: index, slot: slot)"))
        #expect(card.contains("speakerSlotAvatarSection(for: index)"))
        #expect(card.contains("speakerSlotPlaybackSection(for: index)"))
        #expect(card.contains("speakerSlotAppearanceSection(for: index, slot: slot)"))
        #expect(card.contains("speakerSlotImportStatus"))
        #expect(source.contains("subtitleStyleSpeakerAvatarMoreTitle"))
        #expect(!card.contains("subtitleStyleSpeakerAvatarImportTitle"))
        #expect(!card.contains("requestAvatarPackImport"))
        #expect(library.contains("subtitleStyleSpeakerAvatarImportTitle"))
        #expect(library.contains("requestAvatarPackImport(speakerIndex: speakerIndex)"))
        #expect(source.contains("func requestAvatarPackImport(speakerIndex: Int)"))
    }

    @Test func previewDirectTogglesShareCompactWidthWithoutOpeningMenus() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SubtitleStylePanelView.swift"),
            encoding: .utf8
        )

        #expect(source.contains("private var speakerPreviewOutputOptions: some View"))
        #expect(source.contains("GeometryReader { geometry in"))
        // UXD015H P13: the gap moved from the off-grid 6 to the 8-pt compact
        // spacing token; the stack and the width arithmetic must keep sharing it.
        #expect(source.contains("HStack(alignment: .top, spacing: TaptionDesignMetrics.compactSpacing)"))
        #expect(source.contains("let buttonCount = showsIconAlignmentButton ? 3 : 2"))
        #expect(source.contains("CGFloat(buttonCount - 1) * TaptionDesignMetrics.compactSpacing"))
        #expect(source.components(separatedBy: ".frame(width: buttonWidth)").count == 4)
        #expect(source.contains("alignment: .topLeading"))
        #expect(source.contains(".environment(\\.layoutDirection, .leftToRight)"))
        #expect(source.contains(".environment(\\.layoutDirection, layoutDirection)"))
        #expect(source.contains(".frame(height: TaptionControlMetrics.minimumTouchTargetHeight)"))
        #expect(source.contains(".minimumScaleFactor(0.65)"))
        #expect(!source.contains(".frame(height: 30)"))
        #expect(!source.contains("private var speakerPreviewOutputOptionsMenu"))
        #expect(!source.contains("private func previewOptionMenu"))
    }

    @Test func textBorderAndShadowShareOneInnerNavigationOwner() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let panel = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView.swift"
            ),
            encoding: .utf8
        )
        let effect = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView+Effect.swift"
            ),
            encoding: .utf8
        )

        #expect(panel.contains("case text\n    case background\n    case speaker"))
        #expect(!panel.contains("case effect"))
        #expect(panel.contains("raw == \"effect\" ? .text : StyleTab(rawValue: raw)"))
        #expect(panel.contains("_selectedEffectTab = State(initialValue: .border)"))
        #expect(effect.contains("items: SubtitleStyleEffectTab.allCases"))
        #expect(effect.contains("case .text:"))
        #expect(effect.contains("case .border:"))
        #expect(effect.contains("case .shadow:"))
    }

    @Test func primaryPopupTitlesAndTabsUseTheSameStackOwner() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let subtitleStyle = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView.swift"
            ),
            encoding: .utf8
        )
        let settings = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
            ),
            encoding: .utf8
        )
        let autoCaption = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/WaveformVADRunPopupView.swift"
            ),
            encoding: .utf8
        )

        #expect(subtitleStyle.contains("VStack(\n                alignment: .leading,\n                spacing: layout.stackSpacing"))
        #expect(settings.contains("VStack(alignment: .leading, spacing: popupLayout.stackSpacing)"))
        #expect(autoCaption.contains("VStack(alignment: .leading, spacing: layout.stackSpacing)"))
        #expect(subtitleStyle.contains("header\n                styleTabs"))
        #expect(settings.contains("header\n\n                    CompactPopupSegmentedControl("))
        #expect(autoCaption.contains("header\n                    tabBar"))
        #expect(autoCaption.contains("private var header: some View"))
        #expect(!autoCaption.contains("private var headerDetail"))
    }

    @Test func allPopupTabsConsumeTheBorderlessSharedControl() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let shared = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Common/SharedEditorPopupViews.swift"
            ),
            encoding: .utf8
        )
        let subtitleStyle = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleStylePanelView.swift"
            ),
            encoding: .utf8
        )
        let settings = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
            ),
            encoding: .utf8
        )
        let autoCaption = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/WaveformVADRunPopupView.swift"
            ),
            encoding: .utf8
        )

        #expect(shared.contains("struct CompactPopupSegmentedControl"))
        #expect(shared.contains(".background(usesAccentUnderline ? Color.clear : editorInterfaceSettings.palette.subtleControlFill)"))
        #expect(shared.contains("if usesAccentUnderline && isSelected"))
        #expect(!shared.contains("subtleControlStroke"))
        #expect(subtitleStyle.contains("CompactPopupSegmentedControl("))
        #expect(settings.contains("CompactPopupSegmentedControl("))
        #expect(autoCaption.contains("CompactPopupSegmentedControl("))
    }
}
