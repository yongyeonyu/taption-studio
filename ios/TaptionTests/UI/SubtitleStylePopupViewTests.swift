import Testing
@testable import Taption

struct SubtitleStylePopupViewTests {
    @Test func speakerTabAppearsWhenSpeakerSettingsAreVisible() {
        let tabIDs = SubtitleStylePopupView.availableTabIDs(showsSpeakerSettings: true)

        #expect(tabIDs.contains("speaker"))
        #expect(tabIDs == ["text", "effect", "background", "speaker", "export"])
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
        #expect(source.contains("return AnyView(textControls)"))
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
        #expect(!scrollBody.contains("speakerPreviewOutputOptionsMenu"))
        #expect(source.contains("speakerPreviewOutputOptionsMenu"))
        #expect(source.contains(".zIndex(2)"))
        #expect(source.contains(".foregroundStyle(editorInterfaceSettings.palette.primaryText)"))
        #expect(source.contains(".background(editorInterfaceSettings.palette.subtleControlFill)"))
        #expect(source.contains("border: editorInterfaceSettings.palette.subtleControlStroke"))
        #expect(source.contains("subtitleStyleSRTColorTagsTitle"))
        #expect(source.contains("value: draftSubtitleSaveFormat == .speakerColorTags"))
        #expect(source.contains("draft.usesSpeakerColorTags = isEnabled"))
        #expect(source.contains("draft.iconAlignmentMode = .longestLine"))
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
        #expect(!source.contains("SpeakerAvatarReferenceTemplateDocument?"))
        #expect(source.contains("TouchWidgetPopupPlacementPolicy("))
        #expect(source.contains("viewport: placement.availableRect.size"))
        #expect(source.contains(".offset(y: -placement.sanitizedKeyboardHeight / 2)"))
    }

    @Test func speakerRecognitionAndLearningExistOnlyInAutoCaption() throws {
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
        #expect(!popup.contains("isSpeakerLearningEnabled"))
        #expect(!speaker.contains("speakerVoiceLearningSection"))
        #expect(autoCaption.contains("toggle.auto_caption_menu.speaker_recognition"))
        #expect(autoCaption.contains("toggle.settings.speaker_learning_enabled"))
        #expect(autoCaption.contains("button.settings.speaker_learning.reset"))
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

        #expect(background.contains("backgroundWidthModeSelector"))
        #expect(
            background.contains(
                "subtitleStyleBackgroundWidthModeManualTitle),\n                mode: .manual"
            )
        )
        #expect(
            background.contains(
                "subtitleStyleBackgroundWidthModeFitTitle),\n                mode: .fit"
            )
        )
        #expect(background.contains(".disabled(!draft.isBackgroundEnabled)"))
        #expect(background.contains("draft.isBackgroundEnabled ? 1 : 0.4"))
        #expect(effect.contains("CompactPopupSegmentedControl("))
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
}
