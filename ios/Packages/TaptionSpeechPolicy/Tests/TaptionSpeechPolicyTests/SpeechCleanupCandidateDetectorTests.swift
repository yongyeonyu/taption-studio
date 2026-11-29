import Foundation
import Testing
@testable import TaptionSpeechPolicy

struct SpeechCleanupCandidateDetectorTests {
    private let config = SpeechCleanupConfiguration(framesPerSecond: 30)

    private func range(_ start: Int, _ end: Int) -> SpeechCleanupFrameRange {
        SpeechCleanupFrameRange(start: start, end: end)
    }

    @Test func fillerOnlyCueIsProposedButContentCueIsNot() {
        let filler = SpeechCleanupCue(id: UUID(), range: range(0, 30), text: "음... 어어")
        let content = SpeechCleanupCue(id: UUID(), range: range(30, 90), text: "음 오늘은 편집 얘기")
        let found = SpeechCleanupCandidateDetector.detect(
            cues: [filler, content],
            speechRegions: [range(0, 90)],
            totalFrames: 90,
            configuration: config
        )
        let fillerCues = found.filter { $0.kind == .fillerCue }
        #expect(fillerCues.map(\.cueID) == [filler.id])
        #expect(fillerCues.first?.range == range(0, 30))
    }

    @Test func discourseMarkerIsCueLevelOnlyAndHesitationIsWordLevel() {
        let cue = SpeechCleanupCue(
            id: UUID(),
            range: range(0, 90),
            text: "그 사람 음 진짜 막 좋아",
            words: [
                SpeechCleanupWord(text: "그", range: range(0, 10)),
                SpeechCleanupWord(text: "사람", range: range(10, 25)),
                SpeechCleanupWord(text: "음", range: range(25, 35)),
                SpeechCleanupWord(text: "진짜", range: range(35, 50)),
                SpeechCleanupWord(text: "막", range: range(50, 60)),
                SpeechCleanupWord(text: "좋아", range: range(60, 90))
            ]
        )
        let found = SpeechCleanupCandidateDetector.detect(
            cues: [cue], speechRegions: [range(0, 90)], totalFrames: 90, configuration: config
        )
        let words = found.filter { $0.kind == .fillerWord }
        // Only the hesitation "음"; "그" (demonstrative) and "막" stay.
        #expect(words.map(\.matchedText) == ["음"])
        #expect(words.first?.range == range(25, 35))
    }

    @Test func longSilenceIsPaddedAndNeverCutsCaptionedWords() {
        // VAD heard nothing between 60 and 300, but a caption sits at 150..180.
        let caption = SpeechCleanupCue(id: UUID(), range: range(150, 180), text: "VAD가 놓친 말")
        let found = SpeechCleanupCandidateDetector.detect(
            cues: [caption],
            speechRegions: [range(0, 60), range(300, 360)],
            totalFrames: 360,
            configuration: config
        )
        let silences = found.filter { $0.kind == .longSilence }.map(\.range)
        // 1.2 s at 30 fps = 36 frames; 0.2 s padding = 6 frames each side.
        #expect(silences == [range(66, 144), range(186, 294)])
        #expect(!silences.contains { $0.overlap(with: caption.range) > 0 })
    }

    @Test func shortGapIsNotASilenceCandidate() {
        let found = SpeechCleanupCandidateDetector.detect(
            cues: [],
            speechRegions: [range(0, 60), range(90, 150)],
            totalFrames: 150,
            configuration: config
        )
        #expect(found.filter { $0.kind == .longSilence }.isEmpty)
    }

    @Test func lockedFillerCueIsNeitherProposedNorCut() {
        let locked = SpeechCleanupCue(id: UUID(), range: range(60, 120), text: "음", isLocked: true)
        let found = SpeechCleanupCandidateDetector.detect(
            cues: [locked],
            speechRegions: [range(0, 30), range(200, 230)],
            totalFrames: 230,
            configuration: config
        )
        #expect(!found.contains { $0.cueID == locked.id })
        let plan = SpeechCleanupCandidateDetector.cutPlan(for: found)
        #expect(!plan.contains { $0.overlap(with: locked.range) > 0 })
    }

    @Test func sparseSpeechIsMarkedButExcludedFromOneTapCut() {
        // 20 s at 30 fps; a short word every 50 frames, so no gap reaches the
        // 5 s silence threshold but coverage stays at 20 % (< 25 %).
        var regions: [SpeechCleanupFrameRange] = []
        var start = 0
        while start < 600 {
            regions.append(range(start, start + 10))
            start += 50
        }
        let lenient = SpeechCleanupConfiguration(framesPerSecond: 30, longSilenceSeconds: 5)
        let found = SpeechCleanupCandidateDetector.detect(
            cues: [], speechRegions: regions, totalFrames: 600, configuration: lenient
        )
        #expect(found.contains { $0.kind == .sparseSpeech })
        #expect(SpeechCleanupCandidateDetector.cutPlan(for: found).isEmpty)
    }

    @Test func scrubSelectsCandidatesByThirtyPercentOverlap() {
        let a = SpeechCleanupCandidate(kind: .longSilence, range: range(0, 100), cueID: nil, matchedText: nil, score: 1)
        let b = SpeechCleanupCandidate(kind: .longSilence, range: range(200, 300), cueID: nil, matchedText: nil, score: 1)
        let picked = SpeechCleanupCandidateDetector.candidates([a, b], coveredBy: range(60, 220))
        // a overlaps 40 %, b only 20 %.
        #expect(picked == [a])
    }

    @Test func cutPlanMergesOverlapsAndRespectsLockedRanges() {
        let c1 = SpeechCleanupCandidate(kind: .longSilence, range: range(10, 50), cueID: nil, matchedText: nil, score: 1)
        let c2 = SpeechCleanupCandidate(kind: .fillerCue, range: range(40, 80), cueID: UUID(), matchedText: "음", score: 0.9)
        let plan = SpeechCleanupCandidateDetector.cutPlan(for: [c1, c2], excluding: [range(60, 65)])
        #expect(plan == [range(10, 60), range(65, 80)])
    }
}
