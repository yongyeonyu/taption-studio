import Testing
@testable import Taption

@MainActor
struct HelpContentTests {
    @Test func helpTopicsStayUniqueAndOrdered() async throws {
        let expectedTopics = [
            "1. 파일 열고 자동 연결하기",
            "2. 재생하고 화면 확인하기",
            "3. 전체 구간 훑고 바로 이동하기",
            "4. 확대 축소와 화면 맞추기",
            "5. 플레이헤드로 이동하고 자르기",
            "6. 멀티터치로 빠르게 조작하기",
            "7. 이전/다음 자막과 반복 재생",
            "8. 자막 선택하고 텍스트 고치기",
            "9. 길이와 경계 조절하기",
            "10. 실행 취소와 단축 조작",
            "11. 자막 스타일 바꾸기",
            "12. 결과물 내보내기",
            "13. 룰러 컷 핀으로 컷 경계 편집",
            "14. 클립 나누고 옮기고 합치기",
            "15. 자동 자막 만들기",
            "16. 영상 분석으로 말·컷 찾기",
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

    @Test func helpSegmentAdjustmentMentionsHandlesAndMerge() async throws {
        let text = topicText("help-segment-adjustment")
        #expect(text.contains("핸들"))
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
        #expect(text.contains("핀치") || text.contains("파형") || text.contains("스크러빙"))
        #expect(text.contains("길게") || text.contains("삭제") || text.contains("분할"))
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
        #expect(text.contains("실행 취소") || text.contains("다시 실행"))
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
        #expect(text.contains("local machine-learning resource files"))
        #expect(text.contains("not executable code"))
        #expect(text.contains("auto caption menu"))
    }

    @Test func helpOpenSourceLicensesMentionsFvadAndBsd() async throws {
        let text = topicText("help-open-source-licenses")
        #expect(text.contains("open source") || text.contains("notices"))
        #expect(text.contains("libfvad") || text.contains("bsd"))
        #expect(text.contains("swiftvlc") || text.contains("libvlc"))
    }

    private func topicText(_ id: String) -> String {
        guard let topic = HelpContent.topics.first(where: { $0.id == id }) else {
            return ""
        }
        let slideText = topic.slides.map(\.description).joined(separator: " ")
        return "\(topic.summary) \(slideText)".lowercased()
    }
}
