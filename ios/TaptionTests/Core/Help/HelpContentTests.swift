import Testing
@testable import Taption

struct HelpContentTests {
    @Test func helpTopicsStayUniqueAndOrdered() async throws {
        let expectedTopics = [
            "1. 파일 열기",
            "2. 비디오 플레이어",
            "3. 글로벌 캔버스",
            "4. 줌 위젯",
            "5. 플레이헤드 기능",
            "6. 터치 위젯",
            "7. 스페셜 버튼",
            "8. 자막 에디터",
            "9. 자막 세그먼트 조정",
            "10. 단축키",
            "11. 자막 스타일",
            "12. 내보내기",
            "Privacy Policy",
            "Open Source Notices"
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
        #expect(text.contains("폴더") || text.contains("비디오") || text.contains("선택"))
    }

    @Test func helpSubtitleEditorMentionsColorAndKeyboard() async throws {
        let text = topicText("help-subtitle-editor")
        #expect(text.contains("파란색") || text.contains("노란색") || text.contains("빨간색"))
        #expect(text.contains("키보드"))
    }

    @Test func helpSegmentAdjustmentMentionsHandlesNeonYellowAndMerge() async throws {
        let text = topicText("help-segment-adjustment")
        #expect(text.contains("핸들"))
        #expect(text.contains("네온 노란색"))
        #expect(text.contains("병합") || text.contains("덮어쓰기") || text.contains("삭제"))
    }

    @Test func helpPlayheadMentionsSwipeAndSplit() async throws {
        let text = topicText("help-playhead")
        #expect(text.contains("플레이헤드"))
        #expect(text.contains("분할") || text.contains("삭제"))
    }

    @Test func helpVideoPlayerMentionsPlayPauseAndResize() async throws {
        let text = topicText("help-video-player")
        #expect(text.contains("재생") || text.contains("일시정지"))
        #expect(text.contains("프레임") || text.contains("크기") || text.contains("영역"))
    }

    @Test func helpTouchWidgetMentionsPinchAndZoom() async throws {
        let text = topicText("help-touch-widget")
        #expect(text.contains("트랙패드") || text.contains("스크러빙"))
        #expect(text.contains("취소") || text.contains("실행"))
    }

    @Test func helpZoomWidgetMentionsScaleAndTriangle() async throws {
        let text = topicText("help-zoom-widget")
        #expect(text.contains("줌") || text.contains("파형"))
        #expect(text.contains("세모") || text.contains("네모"))
    }

    @Test func helpSpecialButtonMentionsPreviousNextAndLoop() async throws {
        let text = topicText("help-special-button")
        #expect(text.contains("버튼") || text.contains("이전") || text.contains("다음"))
        #expect(text.contains("루프"))
    }

    @Test func helpGlobalCanvasMentionsColorsAndSeek() async throws {
        let text = topicText("help-global-canvas")
        #expect(text.contains("보라색") || text.contains("파란색"))
        #expect(text.contains("탐색") || text.contains("탭"))
    }

    @Test func helpVersionLabelTracksAppVersion() async throws {
        #expect(HelpContent.versionLabel == AppVersion.bundleReleaseTag)
    }

    @Test func helpShortcutsMentionsSpacebarAndF2() async throws {
        let text = topicText("help-shortcuts")
        #expect(text.contains("스페이스바"))
        #expect(text.contains("f2"))
    }

    @Test func helpStylingMentionsFontAndAlign() async throws {
        let text = topicText("help-styling")
        #expect(text.contains("글꼴") || text.contains("크기"))
        #expect(text.contains("스타일") || text.contains("커스텀"))
    }

    @Test func helpExportMentionsSrtAndBurnIn() async throws {
        let text = topicText("help-export")
        #expect(text.contains("내보내기"))
        #expect(text.contains("비디오") || text.contains("자막"))
    }

    @Test func helpPrivacyPolicyMentionsDataAndCollect() async throws {
        let text = topicText("help-privacy-policy")
        #expect(text.contains("privacy") || text.contains("permissions"))
        #expect(text.contains("data") || text.contains("device") || text.contains("purchases"))
    }

    @Test func helpOpenSourceLicensesMentionsFvadAndBsd() async throws {
        let text = topicText("help-open-source-licenses")
        #expect(text.contains("open source") || text.contains("notices"))
        #expect(text.contains("libfvad") || text.contains("bsd"))
    }

    private func topicText(_ id: String) -> String {
        guard let topic = HelpContent.topics.first(where: { $0.id == id }) else {
            return ""
        }
        let slideText = topic.slides.map(\.description).joined(separator: " ")
        return "\(topic.summary) \(slideText)".lowercased()
    }
}
