import Testing
@testable import Taption

struct SubtitleStylePopupViewTests {
    @Test func speakerTabAppearsWhenSpeakerSettingsAreVisible() {
        let tabIDs = SubtitleStylePopupView.availableTabIDs(showsSpeakerSettings: true)

        #expect(tabIDs.contains("speaker"))
        #expect(tabIDs == ["text", "background", "speaker"])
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
        #expect(source.contains(".fileExporter("))
        #expect(
            source.contains(
                "@State var avatarReferenceTemplateDocument = SpeakerAvatarReferenceTemplateDocument("
            )
        )
        #expect(source.contains("@State var pendingAvatarReferenceTemplateExportID: UUID?"))
        #expect(source.contains(".onChange(of: pendingAvatarReferenceTemplateExportID)"))
        #expect(speaker.contains("pendingAvatarReferenceTemplateExportID = UUID()"))
        #expect(!source.contains("SpeakerAvatarReferenceTemplateDocument?"))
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

    @Test func speakerTabStaysHiddenWhenSpeakerSettingsAreHidden() {
        let tabIDs = SubtitleStylePopupView.availableTabIDs(showsSpeakerSettings: false)

        #expect(!tabIDs.contains("speaker"))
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
        #expect(source.contains("HStack(alignment: .top, spacing: 6)"))
        #expect(source.contains("let buttonCount = showsIconAlignmentButton ? 3 : 2"))
        #expect(source.contains("CGFloat(buttonCount - 1) * 6"))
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
        #expect(shared.contains(".background(editorInterfaceSettings.palette.subtleControlFill)"))
        #expect(!shared.contains("subtleControlStroke"))
        #expect(subtitleStyle.contains("CompactPopupSegmentedControl("))
        #expect(settings.contains("CompactPopupSegmentedControl("))
        #expect(autoCaption.contains("CompactPopupSegmentedControl("))
    }
}
