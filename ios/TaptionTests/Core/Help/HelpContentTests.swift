import Testing
@testable import Taption

struct HelpContentTests {
    @Test func helpTopicsStayUniqueAndOrdered() async throws {
        let expectedTopics = [
            "1. 이동과 길이 조절",
            "2. 자막 나누기",
            "3. 자막 합치기",
            "4. 음성 입력",
            "5. 트랙패드 조작",
            "6. 스페셜 버튼",
            "7. 스타일과 출력"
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

    @Test func helpTimingMentionsPlayheadAndArrow() async throws {
        let text = topicText("help-timing")
        #expect(text.contains("플레이헤드"))
        #expect(text.contains("화살표"))
    }

    @Test func helpSplitMentionsSplitAndPlayhead() async throws {
        let text = topicText("help-split")
        #expect(text.contains("Split"))
        #expect(text.contains("플레이헤드"))
    }

    @Test func helpMergeMentionsMergeOrOverwrite() async throws {
        let text = topicText("help-merge")
        #expect(text.contains("Merge") || text.contains("Overwrite"))
    }

    @Test func helpTrackpadMentionsTwoFingerSliceGesture() async throws {
        let text = topicText("help-trackpad")
        #expect(text.contains("두 손가락"))
        #expect(text.contains("아래로"))
        #expect(text.contains("분할"))
    }

    @Test func helpVersionLabelTracksAppVersion() async throws {
        #expect(HelpContent.versionLabel == AppVersion.bundleReleaseTag)
    }

    private func topicText(_ id: String) -> String {
        guard let topic = HelpContent.topics.first(where: { $0.id == id }) else {
            return ""
        }
        let slideText = topic.slides.map(\.description).joined(separator: " ")
        return "\(topic.summary) \(slideText)"
    }
}
