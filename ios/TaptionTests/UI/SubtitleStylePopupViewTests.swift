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

    @Test func speakerOutputOptionsStayInsideTheScrollingRegion() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SubtitleStylePanelView.swift"),
            encoding: .utf8
        )
        let scrollStart = try #require(source.range(of: "func tabContentContainer("))
        let scrollEnd = try #require(
            source.range(of: "func colorSelector(", range: scrollStart.upperBound..<source.endIndex)
        )
        let scrollBody = source[scrollStart.lowerBound..<scrollEnd.lowerBound]
        #expect(scrollBody.contains("speakerOutputOptionsMenu"))
        #expect(source.contains("subtitleStyleSRTColorTagsTitle"))
        #expect(source.contains("onSetSubtitleSaveFormat(draftSubtitleSaveFormat)"))
        #expect(!source.contains("onSetSubtitleSaveFormat(format)"))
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
