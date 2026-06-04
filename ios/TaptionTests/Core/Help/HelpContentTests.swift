import Testing
@testable import Taption

struct HelpContentTests {
    @Test func helpTopicsCoverRoadmapPolicySnapshot() async throws {
        let expectedTopics = [
            "1. Basic Timing & Navigation",
            "2. Split Subtitles",
            "3. Merge Subtitles",
            "4. Voice & Script",
            "5. Style & Export"
        ]

        #expect(HelpContent.topicTitles == expectedTopics)
        #expect(Set(HelpContent.topicTitles).count == HelpContent.topicTitles.count)
    }

    @Test func helpTopicsExposeDesktopLikeSections() async throws {
        for topic in HelpContent.topics {
            #expect(!topic.summary.isEmpty)
            #expect(topic.sections.map(\.title) == ["How To Use", "Examples", "Notes"])
            #expect(topic.sections.allSatisfy { !$0.items.isEmpty })
        }
    }

    @Test func helpTimingMentionsWaveformAndTrackpad() async throws {
        let text = topicText("help-timing")
        #expect(text.contains("waveform"))
        #expect(text.contains("trackpad"))
        #expect(text.contains("arrow"))
        #expect(text.contains("diamond"))
    }

    @Test func helpSplitMentionsPlayheadHandleAndSplitPopup() async throws {
        let text = topicText("help-split")
        #expect(text.contains("playhead"))
        #expect(text.contains("Split Subtitle"))
        #expect(text.contains("cursor"))
    }

    @Test func helpMergeMentionsLongPressAndArrowOverlap() async throws {
        let text = topicText("help-merge")
        #expect(text.contains("overlap"))
        #expect(text.contains("long-press"))
        #expect(text.contains("Merge"))
        #expect(text.contains("Overwrite"))
    }

    @Test func helpVoiceMentionsScriptAndLiveVAD() async throws {
        let text = topicText("help-voice")
        #expect(text.contains("Voice STT"))
        #expect(text.contains("Script"))
        #expect(text.contains("Live VAD"))
    }

    @Test func helpStyleMentionsCaptionAndExport() async throws {
        let text = topicText("help-style")
        #expect(text.contains("Caption"))
        #expect(text.contains("Save"))
        #expect(text.contains("Save As"))
        #expect(text.contains("burnt-in"))
    }

    @Test func helpVersionLabelTracksAppVersion() async throws {
        #expect(HelpContent.versionLabel == AppVersion.releaseTag)
        #expect(HelpContent.versionLabel == "v\(AppVersion.current)")
    }

    private func topicText(_ id: String) -> String {
        guard let topic = HelpContent.topics.first(where: { $0.id == id }) else {
            return ""
        }
        let sectionText = topic.sections.flatMap(\.items).joined(separator: " ")
        return "\(topic.summary) \(sectionText)"
    }
}
