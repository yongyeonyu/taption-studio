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
        #expect(!scrollBody.contains("speakerSlotSelector"))
        #expect(!scrollBody.contains("speakerPreviewOutputOptionsMenu"))
        #expect(source.contains("speakerPreviewOutputOptionsMenu"))
        #expect(source.contains("subtitleStyleSRTColorTagsTitle"))
        #expect(source.contains("value: draftSubtitleSaveFormat == .speakerColorTags"))
        #expect(source.contains("draft.usesSpeakerColorTags = isEnabled"))
        #expect(source.contains("draft.iconAlignmentMode = .longestLine"))
        #expect(source.contains("avatarTokensByLine:"))
        #expect(source.contains("SpeakerAvatarFrameResolver.previewPresentation("))
        #expect(source.contains(".fileExporter("))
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

    @Test func expressionPickerShowsAllTwentyFiveTilesWithoutScrollingAndUsesTheme() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SpeakerAvatarQuickPickerView.swift"),
            encoding: .utf8
        )

        #expect(source.contains("private let columns = Array("))
        #expect(source.contains("count: SpeakerAvatarPackManifest.gridDimension"))
        #expect(source.contains("if expressionOnly {"))
        #expect(source.contains("tileGrid"))
        #expect(source.contains("ScrollView"))
        #expect(source.contains("minHeight: expressionOnly ? 700 : 360"))
        #expect(source.contains("@Environment(\\.editorInterfaceSettings)"))
        #expect(source.contains("editorInterfaceSettings.palette"))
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
