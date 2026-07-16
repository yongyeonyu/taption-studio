import Foundation
import Testing
@testable import Taption

struct SpeakerVoiceMapTests {
    private func voice(_ id: String) -> TTSVoiceDescriptor {
        TTSVoiceDescriptor(id: id, kind: .system, name: id, languageBCP47: "en-US")
    }

    @Test func lookupNormalizesSpeaker() {
        let map = SpeakerVoiceMap().assigning(speaker: "1", to: "voiceA")
        #expect(map.voiceID(for: "1") == "voiceA")
        #expect(map.voiceID(for: nil) == nil)
    }

    @Test func autoAssignGivesDistinctVoicesToDistinctSpeakers() {
        let map = SpeakerVoiceAssigner.autoAssign(
            speakers: ["1", "2", "1", "3"],
            voices: [voice("a"), voice("b"), voice("c")]
        )
        let v1 = map.voiceID(for: "1")
        let v2 = map.voiceID(for: "2")
        let v3 = map.voiceID(for: "3")
        #expect(v1 != nil && v2 != nil && v3 != nil)
        #expect(Set([v1, v2, v3]).count == 3) // all distinct
    }

    @Test func autoAssignPreservesExistingAssignments() {
        let existing = SpeakerVoiceMap().assigning(speaker: "1", to: "custom")
        let map = SpeakerVoiceAssigner.autoAssign(
            speakers: ["1", "2"],
            voices: [voice("a"), voice("b")],
            existing: existing
        )
        #expect(map.voiceID(for: "1") == "custom")
        #expect(map.voiceID(for: "2") != nil)
    }

    @Test func autoAssignWrapsWhenMoreSpeakersThanVoices() {
        let map = SpeakerVoiceAssigner.autoAssign(
            speakers: ["1", "2", "3"],
            voices: [voice("a"), voice("b")]
        )
        #expect(map.voiceID(for: "1") != nil)
        #expect(map.voiceID(for: "3") != nil) // wrapped, still assigned
    }
}

struct DubbingTrackPlannerTests {
    private func seg(_ index: Int, _ start: Double, _ end: Double, _ text: String, speaker: String? = nil, gap: Bool = false) -> SubtitleSegment {
        SubtitleSegment(index: index, start: start, end: end, text: text, speaker: speaker, isGap: gap)
    }

    @Test func fullCoverageSkipsGapsAndBlanks() {
        let segs = [
            seg(1, 0, 1, "hello"),
            seg(2, 1, 2, "", gap: true),
            seg(3, 2, 3, "   "),
            seg(4, 3, 4, "world")
        ]
        let jobs = DubbingTrackPlanner.jobs(
            segments: segs, coverage: .full, voiceMap: SpeakerVoiceMap(),
            defaultVoiceID: "dv", languageBCP47: "en-US"
        )
        #expect(jobs.map(\.spokenText) == ["hello", "world"])
        #expect(jobs.allSatisfy { $0.voiceID == "dv" })
        #expect(jobs[0].targetDuration == 1.0)
    }

    @Test func fillGapsOnlySynthesizesUnrecordedRows() {
        let s1 = seg(1, 0, 1, "recorded")
        let s2 = seg(2, 1, 2, "not recorded")
        let jobs = DubbingTrackPlanner.jobs(
            segments: [s1, s2], coverage: .fillGaps(recordedSegmentIDs: [s1.id]),
            voiceMap: SpeakerVoiceMap(), defaultVoiceID: nil, languageBCP47: nil
        )
        #expect(jobs.count == 1)
        #expect(jobs[0].segmentID == s2.id)
    }

    @Test func speakerVoiceMapOverridesDefaultVoice() {
        let s = seg(1, 0, 1, "hi", speaker: "2")
        let map = SpeakerVoiceMap().assigning(speaker: "2", to: "speakerVoice")
        let jobs = DubbingTrackPlanner.jobs(
            segments: [s], coverage: .full, voiceMap: map,
            defaultVoiceID: "dv", languageBCP47: nil
        )
        #expect(jobs[0].voiceID == "speakerVoice")
    }

    @Test func translationsOverrideSpokenText() {
        let s = seg(1, 0, 1, "hello")
        let jobs = DubbingTrackPlanner.jobs(
            segments: [s], coverage: .full, voiceMap: SpeakerVoiceMap(),
            defaultVoiceID: nil, languageBCP47: "ko-KR", translations: [s.id: "안녕하세요"]
        )
        #expect(jobs[0].spokenText == "안녕하세요")
        #expect(jobs[0].languageBCP47 == "ko-KR")
    }
}

struct DubbingTrackBuilderTests {
    private func seg(_ index: Int, _ start: Double, _ end: Double, _ text: String) -> SubtitleSegment {
        SubtitleSegment(index: index, start: start, end: end, text: text)
    }

    @Test func buildsOneDubbedSegmentPerJobWithMeasuredDuration() async {
        let fake = FakeTTSSynthesizer(secondsPerCharacterAtDefaultRate: 0.1)
        let segs = [seg(1, 0, 5, "hello"), seg(2, 5, 10, "world!")]
        let jobs = DubbingTrackPlanner.jobs(
            segments: segs, coverage: .full, voiceMap: SpeakerVoiceMap(),
            defaultVoiceID: "v", languageBCP47: "en-US"
        )
        let builder = DubbingTrackBuilder(synthesizer: fake, applyProsody: false)
        let result = await builder.build(jobs: jobs, pronunciationLanguage: nil)
        #expect(result.segments.count == 2)
        #expect(result.measuredDurations.count == 2)
        #expect(result.segments.allSatisfy { $0.measuredDuration > 0 })
    }

    @Test func flagsOverflowForRowTooLongToFit() async {
        let fake = FakeTTSSynthesizer(secondsPerCharacterAtDefaultRate: 0.1)
        // 40 chars into a 0.5s slot cannot fit even at max rate.
        let s = seg(1, 0, 0.5, String(repeating: "a", count: 40))
        let jobs = DubbingTrackPlanner.jobs(
            segments: [s], coverage: .full, voiceMap: SpeakerVoiceMap(),
            defaultVoiceID: "v", languageBCP47: "en-US"
        )
        let builder = DubbingTrackBuilder(
            synthesizer: fake,
            rateFitter: TTSRateFitter(estimator: TTSDurationEstimator(latinCharactersPerSecond: 10, cjkCharactersPerSecond: 5)),
            applyProsody: false
        )
        let result = await builder.build(jobs: jobs, pronunciationLanguage: nil)
        #expect(result.overflowSegmentIDs == [s.id])
        #expect(result.segments.first?.overflowsLimit == true)
    }

    @Test func appliesPronunciationRespellingToSpokenText() async {
        let fake = FakeTTSSynthesizer()
        let s = seg(1, 0, 5, "SQL")
        let jobs = DubbingTrackPlanner.jobs(
            segments: [s], coverage: .full, voiceMap: SpeakerVoiceMap(),
            defaultVoiceID: "v", languageBCP47: "en-US"
        )
        let dict = PronunciationDictionary(rules: [PronunciationRule(term: "SQL", respelling: "sequel")])
        let builder = DubbingTrackBuilder(synthesizer: fake, pronunciation: dict, applyProsody: false)
        _ = await builder.build(jobs: jobs, pronunciationLanguage: nil)
        let synthesized = await fake.synthesized
        #expect(synthesized.first?.text == "sequel")
    }
}
