import Testing
@testable import Taption

struct HelpContentTests {
    @Test func helpTopicsStayUniqueAndOrdered() async throws {
        let expectedTopics = [
            "1. Open Files",
            "2. Subtitle Editor",
            "3. Adjust Segments",
            "4. Playhead Features",
            "5. Video Player",
            "6. Touch Widget",
            "7. Zoom Widget",
            "8. Special Buttons",
            "9. Global Canvas"
        ]

        #expect(HelpContent.topicTitles == expectedTopics)
        #expect(Set(HelpContent.topicTitles).count == HelpContent.topicTitles.count)
    }

    @Test func everyHelpTopicHasAtLeastOneSlide() async throws {
        for topic in HelpContent.topics {
            #expect(!topic.summary.isEmpty)
            #expect(!topic.slides.isEmpty)
            #expect(topic.slides.allSatisfy { !$0.description.isEmpty })
        }
    }

    @Test func helpFileOpenMentionsFolderAndSelect() async throws {
        let text = topicText("help-file-open")
        #expect(text.contains("folder") || text.contains("manually"))
    }

    @Test func helpSubtitleEditorMentionsColorAndKeyboard() async throws {
        let text = topicText("help-subtitle-editor")
        #expect(text.contains("blue") || text.contains("yellow") || text.contains("red"))
        #expect(text.contains("keyboard"))
    }

    @Test func helpSegmentAdjustmentMentionsHandlesNeonYellowAndMerge() async throws {
        let text = topicText("help-segment-adjustment")
        #expect(text.contains("handles"))
        #expect(text.contains("neon yellow"))
        #expect(text.contains("merge") || text.contains("overwrite") || text.contains("delete"))
    }

    @Test func helpPlayheadMentionsSwipeAndSplit() async throws {
        let text = topicText("help-playhead")
        #expect(text.contains("playhead"))
        #expect(text.contains("split") || text.contains("delete"))
    }

    @Test func helpVideoPlayerMentionsPlayPauseAndResize() async throws {
        let text = topicText("help-video-player")
        #expect(text.contains("play") || text.contains("pause"))
        #expect(text.contains("resize"))
    }

    @Test func helpTouchWidgetMentionsPinchAndZoom() async throws {
        let text = topicText("help-touch-widget")
        #expect(text.contains("pinch") || text.contains("zoom"))
        #expect(text.contains("undo") || text.contains("redo"))
    }

    @Test func helpZoomWidgetMentionsScaleAndTriangle() async throws {
        let text = topicText("help-zoom-widget")
        #expect(text.contains("zoom") || text.contains("scale"))
        #expect(text.contains("triangle") || text.contains("square"))
    }

    @Test func helpSpecialButtonMentionsPreviousNextAndLoop() async throws {
        let text = topicText("help-special-button")
        #expect(text.contains("previous") || text.contains("next"))
        #expect(text.contains("loop"))
    }

    @Test func helpGlobalCanvasMentionsColorsAndSeek() async throws {
        let text = topicText("help-global-canvas")
        #expect(text.contains("purple") || text.contains("blue"))
        #expect(text.contains("navigate") || text.contains("seek"))
    }

    @Test func helpVersionLabelTracksAppVersion() async throws {
        #expect(HelpContent.versionLabel == AppVersion.bundleReleaseTag)
    }

    private func topicText(_ id: String) -> String {
        guard let topic = HelpContent.topics.first(where: { $0.id == id }) else {
            return ""
        }
        let slideText = topic.slides.map(\.description).joined(separator: " ")
        return "\(topic.summary) \(slideText)".lowercased()
    }
}
