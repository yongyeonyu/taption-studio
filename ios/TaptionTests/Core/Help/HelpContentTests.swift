import Testing
@testable import Taption

@MainActor
struct HelpContentTests {
    private let legalTopicIDs: Set<String> = [
        "help-privacy-policy",
        "help-open-source-licenses"
    ]

    // The 16 granular feature topics (+2 legal = 18) were consolidated into
    // 6 merged categories (+2 legal = 8) so the topic list displays compactly.
    @Test func helpTopicsStayUniqueAndOrdered() async throws {
        let expectedTopics = [
            "1. 시작하기: 열고 재생하기",
            "2. 타임라인 이동과 확대",
            "3. 자막 편집과 단축키",
            "4. 클립과 컷 편집",
            "5. 음성 인식과 영상 분석",
            "6. 스타일과 내보내기",
            "Privacy Policy",
            "Open Source Notices"
        ]

        #expect(HelpContent.topicTitles == expectedTopics)
        #expect(Set(HelpContent.topicTitles).count == HelpContent.topicTitles.count)
    }

    // Owner directive "주제 분류를 좀 합쳐서 작게 표시": the merged category list must be
    // smaller than the previous 18-topic layout.
    @Test func helpTopicsAreConsolidatedIntoFewerCategories() async throws {
        let previousTopicCount = 18
        #expect(HelpContent.topics.count == 8)
        #expect(HelpContent.topics.count < previousTopicCount)

        let featureTopicCount = HelpContent.topics
            .filter { !legalTopicIDs.contains($0.id) }
            .count
        #expect(featureTopicCount == 6)
    }

    @Test func everyHelpTopicHasAtLeastOneSlide() async throws {
        for topic in HelpContent.topics {
            #expect(!topic.title.isEmpty)
            #expect(!topic.summary.isEmpty)
            #expect(!topic.slides.isEmpty)
            #expect(topic.slides.allSatisfy { !$0.description.isEmpty })
        }
    }

    // Every topic must carry both Korean (authoring base) and English text so no
    // string is left half-localized after the reorganization.
    @Test func everyHelpTopicHasBothKoreanAndEnglishText() async throws {
        let koreanTopics = HelpLanguage.korean.immediateLocalizedTopics(from: HelpContent.topics)
        let englishTopics = HelpLanguage.english.immediateLocalizedTopics(from: HelpContent.topics)

        #expect(koreanTopics.count == HelpContent.topics.count)
        #expect(koreanTopics.count == englishTopics.count)

        for (korean, english) in zip(koreanTopics, englishTopics) {
            #expect(korean.id == english.id)

            #expect(!korean.title.isEmpty)
            #expect(!korean.summary.isEmpty)
            #expect(korean.slides.allSatisfy { !$0.description.isEmpty })

            #expect(!english.title.isEmpty)
            #expect(!english.summary.isEmpty)
            #expect(english.slides.allSatisfy { !$0.description.isEmpty })

            #expect(korean.slides.count == english.slides.count)

            // Feature topics are authored separately in each language, so the
            // English strings must not fall back to the Korean base text.
            if !legalTopicIDs.contains(korean.id) {
                #expect(korean.title != english.title)
                for (koreanSlide, englishSlide) in zip(korean.slides, english.slides) {
                    #expect(koreanSlide.description != englishSlide.description)
                }
            }
        }
    }

    @Test func helpGettingStartedMentionsOpenPairingAndPlayback() async throws {
        let text = topicText("help-getting-started")
        #expect(text.contains("파일") || text.contains("앨범") || text.contains("프로젝트"))
        #expect(text.contains("파형"))
        #expect(text.contains("재생") || text.contains("일시정지"))
    }

    @Test func helpTimelineNavigationMentionsCanvasZoomAndTouch() async throws {
        let text = topicText("help-timeline-navigation")
        #expect(text.contains("보라색") || text.contains("파란색"))
        #expect(text.contains("세모") || text.contains("네모"))
        #expect(text.contains("루프") || text.contains("이전") || text.contains("다음"))
    }

    @Test func helpSubtitleEditingMentionsColorsHandlesAndShortcuts() async throws {
        let text = topicText("help-subtitle-editing")
        #expect(text.contains("파란색") || text.contains("노란색") || text.contains("빨간색"))
        #expect(text.contains("핸들"))
        #expect(text.contains("병합") || text.contains("덮어쓰기"))
        #expect(text.contains("플레이헤드"))
        #expect(text.contains("분할") || text.contains("삭제"))
        #expect(text.contains("스페이스바"))
        #expect(text.contains("f2"))
        #expect(text.contains("실행 취소") || text.contains("다시 실행"))
    }

    @Test func helpClipCutEditingMentionsClipsBoundariesAndSnap() async throws {
        let text = topicText("help-clip-cut-editing")
        #expect(text.contains("클립"))
        #expect(text.contains("컷 경계") || text.contains("삼각 핀"))
        #expect(text.contains("자석") || text.contains("자동 스냅"))
    }

    @Test func helpSpeechAnalysisMentionsSttVadAndPrecision() async throws {
        let text = topicText("help-speech-analysis")
        #expect(text.contains("자동 자막") || text.contains("모델"))
        #expect(text.contains("vad") || text.contains("컷분석"))
        #expect(text.contains("정밀도"))
        #expect(text.contains("백그라운드"))
    }

    @Test func helpStyleExportMentionsFontSrtAndFcpxml() async throws {
        let text = topicText("help-style-export")
        #expect(text.contains("글꼴") || text.contains("정렬") || text.contains("배경"))
        #expect(text.contains("srt") || text.contains("저장"))
        #expect(text.contains("fcpxml"))
        #expect(text.contains("내보내기"))
    }

    @Test func helpVersionLabelTracksAppVersion() async throws {
        #expect(HelpContent.versionLabel == AppVersion.bundleReleaseTag)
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
