import Foundation
import Testing
@testable import Taption

struct WhisperRecognitionEmptyGapRecoveryTests {
    private func row(_ start: Double, _ end: Double, _ text: String = "Speech", confidence: Double? = 0.95) -> WhisperRecognitionDraftRow {
        .init(id: UUID(), start: start, end: end, text: text, confidence: confidence,
              state: .stableDraft, sourceWindowID: UUID())
    }

    @Test func disabledSTT2PlansNoExtraAudio() {
        #expect(WhisperRecognitionEmptyGapPolicy.windows(enabled: false, rows: [], protectedRanges: [],
                                                        duration: 1800, fps: 59.94).isEmpty)
    }

    @Test func coversLeadingInternalAndTrailingGapsWithoutVADEvidence() {
        let rows = [row(37, 40), row(45, 48)]
        let plan = WhisperRecognitionEmptyGapPolicy.windows(enabled: true, rows: rows, protectedRanges: [],
                                                            duration: 50, fps: 30)
        #expect(plan.map(\.startFrame) == [0, 900, 1200, 1440])
        #expect(plan.map(\.endFrame) == [900, 1110, 1350, 1500])
        // The original reported 34–37 s omission must be inside the plan even
        // though no VAD speech range covers it.
        #expect(plan.contains { $0.startFrame <= 1020 && $0.endFrame >= 1110 })
    }

    @Test func longEmptyVideoHasBoundedWindowsWithoutTruncatingTheTail() {
        let plan = WhisperRecognitionEmptyGapPolicy.windows(enabled: true, rows: [], protectedRanges: [],
                                                            duration: 1800, fps: 30)
        #expect(plan.count == 60)
        #expect(plan.first?.startFrame == 0 && plan.last?.endFrame == 54000)
        #expect(plan.allSatisfy { $0.endFrame - $0.startFrame == 900 })
        #expect(zip(plan, plan.dropFirst()).allSatisfy { $0.endFrame == $1.startFrame })
    }

    @Test func frameGridProtectsOverlappingCaptionsAndManualSilence() {
        let rows = [row(1, 2), row(1.5, 3), row(4, 4.5, " ")]
        let plan = WhisperRecognitionEmptyGapPolicy.windows(enabled: true, rows: rows,
            protectedRanges: [.init(start: 4, end: 5)], duration: 6, fps: 30_000.0 / 1001)
        #expect(plan.map(\.startFrame) == [0, 90, 150])
        #expect(plan.map(\.endFrame) == [29, 119, 179])
    }

    @Test func fullCoverageAndUnknownSourceFPSDoNotInventWork() {
        #expect(WhisperRecognitionEmptyGapPolicy.windows(enabled: true, rows: [row(0, 5)],
            protectedRanges: [], duration: 5, fps: 30).isEmpty)
        for invalid in [0.0, -1, .nan, .infinity] {
            #expect(WhisperRecognitionEmptyGapPolicy.windows(enabled: true, rows: [],
                protectedRanges: [], duration: 5, fps: invalid).isEmpty)
        }
    }

    @Test func candidatesCannotOverwriteOriginalsOrConcurrentEditsOrDuplicateEachOther() {
        let existing = row(2, 3, "Original")
        let valid = row(5, 6, "Recovered")
        let result = WhisperRecognitionEmptyGapPolicy.candidates(
            [row(2, 3, "Overwrite"), row(4, 5, "Edit conflict"), valid, row(5, 6, "Duplicate")],
            in: .init(startFrame: 0, endFrame: 300, fps: 30), occupied: [existing],
            protectedRanges: [.init(start: 4, end: 5)]
        )
        #expect(result.count == 1)
        #expect(result[0].start == 5 && result[0].end == 6)
        #expect(existing.text == "Original")
    }

    @Test func candidatesAreClippedToTheEmptyFrameRangeAndWeakSpeechIsRejected() {
        let result = WhisperRecognitionEmptyGapPolicy.candidates(
            [row(0, 100, "Bounded"), row(3, 4, "Weak", confidence: 0.2), row(3, 4, "Unknown", confidence: nil)],
            in: .init(startFrame: 60, endFrame: 90, fps: 30), occupied: [], protectedRanges: []
        )
        #expect(result.count == 1 && result[0].start == 2 && result[0].end == 3)
    }

    @Test func independentSTT2TextAgreementIsRequiredEvenForConfidentCandidates() {
        let primary = row(34, 37, "안녕하세요, 소설가 유모 씨입니다.")
        let supported = row(34, 37, "안녕하세요 소설가 유모씨입니다")
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: [supported]) == [primary])
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: []).isEmpty)
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: [row(34, 37, "감사합니다")]).isEmpty)
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: [row(40, 43, primary.text)]).isEmpty)
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: [row(34, 37, primary.text, confidence: 0.1)]).isEmpty)
    }

    @Test func STT2MaySplitTheSamePhraseWithoutChangingRecoveredIdentity() {
        let primary = row(0, 4, "Hello world")
        let output = WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary],
            secondary: [row(0, 2, "Hello"), row(2, 4, "world.")])
        #expect(output == [primary])
    }

    @Test func alignedSecondaryWordsCanExcludeOnlyProvenNeighbouringContext() {
        let primary = row(1, 3, "Hello world")
        let secondary = row(0, 4, "Before hello world after")
        let words: [SubtitleWordTiming] = [
            .init(text: "Before", start: 0, end: 0.5, probability: 0.9),
            .init(text: " hello", start: 1, end: 1.8, probability: 0.9),
            .init(text: " world", start: 2, end: 2.8, probability: 0.9),
            .init(text: " after", start: 3.5, end: 4, probability: 0.9)
        ]
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: [secondary],
            secondaryWordTimings: words) == [primary])
        // Text containment without word evidence must remain insufficient.
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: [secondary]).isEmpty)
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: [secondary],
            secondaryWordTimings: Array(words[1...2])).isEmpty)
        let weak = words.map { SubtitleWordTiming(text: $0.text, start: $0.start, end: $0.end, probability: 0.1) }
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: [secondary],
            secondaryWordTimings: weak).isEmpty)
        let misplaced = words.map { SubtitleWordTiming(text: $0.text, start: $0.start + 10, end: $0.end + 10, probability: 0.9) }
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [primary], secondary: [secondary],
            secondaryWordTimings: misplaced).isEmpty)
        #expect(WhisperRecognitionEmptyGapPolicy.confirmed(primary: [row(1, 3, "Hello there")], secondary: [secondary],
            secondaryWordTimings: words).isEmpty)
    }

    @Test func recoveryProgressHasAuthoredKoreanAndMeasuredWindowCounts() {
        let localization = AppUILocalization(language: .korean)
        let values = ["{completed}": "2", "{total}": "5"]
        #expect(localization.text(AppUIStrings.autoCaptionEmptyGapRecognitionTemplate, replacements: values)
                == "빈 자막 구간 추가 인식 중 · 2/5")
        #expect(localization.text(AppUIStrings.autoCaptionEmptyGapVerificationTemplate, replacements: values)
                == "STT2로 추가 자막 검증 중 · 2/5")
    }
}
