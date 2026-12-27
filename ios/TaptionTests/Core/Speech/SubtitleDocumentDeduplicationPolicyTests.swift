import Foundation
import Testing
@testable import Taption

struct SubtitleDocumentDeduplicationPolicyTests {
    private func row(
        id: UUID = UUID(),
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        speaker: String? = nil,
        confidence: Double? = 0.85,
        state: WhisperRecognitionDraftState = .stableDraft,
        windowID: UUID? = UUID()
    ) -> WhisperRecognitionDraftRow {
        WhisperRecognitionDraftRow(
            id: id,
            start: start,
            end: end,
            text: text,
            speakerID: speaker,
            confidence: confidence,
            state: state,
            sourceWindowID: windowID
        )
    }

    @Test func publicationRejectsFragmentsAndEchoesWithoutDeletingEditsOrAnotherSpeaker() {
        let captions = [
            SubtitleSegment(index: 1, start: 0, end: 0.5, text: "출발합니다"),
            SubtitleSegment(index: 2, start: 0.5, end: 0.5 + 1.0 / 30, text: "출발"),
            SubtitleSegment(index: 3, start: 0.6, end: 2.3, text: "출발 합니다!"),
            SubtitleSegment(index: 4, start: 2.3, end: 3, text: "출발합니다"),
            SubtitleSegment(index: 5, start: 3, end: 4, text: "출발합니다", speaker: "B"),
            SubtitleSegment(index: 6, start: 4, end: 4.1, text: "직접 입력"),
            SubtitleSegment(index: 7, start: 5, end: 5.49, text: "미달")
        ]
        let rows = SubtitleDocumentDeduplicationPolicy.publishableCaptions(
            captions, fps: 30, editedIDs: [captions[5].id])
        #expect(rows.map(\.index) == [1, 5, 6])
        #expect(rows.first?.end == 0.5)
        let oneFrame = row(start: 0, end: 1.0 / 30, text: "출발합니다", confidence: 1)
        let usable = row(start: 0.1, end: 1.1, text: "출발합니다")
        let clean = SubtitleDocumentDeduplicationPolicy.deduplicated([oneFrame, usable])
        #expect(clean.rows.map(\.id) == [usable.id])
    }

    @Test func repeatedWindowsFormOneRunButAnActualPauseStartsAnother() {
        let rows = [0.0, 2, 4, 8].map { row(start: $0, end: $0 + 2, text: "반복 문장입니다") }
        let result = SubtitleDocumentDeduplicationPolicy.deduplicated(rows)
        #expect(result.rows.map(\.start) == [0, 8])
    }

    @Test func halfSecondMinimumUsesWholeFramesAtSourceFPS() {
        let fps = 24_000.0 / 1_001.0
        let rows = [
            SubtitleSegment(index: 1, start: 0, end: 11 / fps, text: "짧음"),
            SubtitleSegment(index: 2, start: 11 / fps, end: 23 / fps, text: "정상")
        ]
        let output = SubtitleDocumentDeduplicationPolicy.publishableCaptions(rows, fps: fps, editedIDs: [])
        #expect(output.map(\.index) == [2])
    }

    @Test func trimsShortWholeWordEchoAcrossWindowsButKeepsDifferentSpeakers() {
        let a = row(start: 0, end: 2, text: "바로 지금", speaker: "A")
        let b = row(start: 2, end: 4, text: "지금 출발", speaker: "A")
        let other = row(start: 2, end: 4, text: "지금 출발", speaker: "B")
        #expect(SubtitleDocumentDeduplicationPolicy.deduplicated([a, b]).rows.last?.text == "출발")
        #expect(SubtitleDocumentDeduplicationPolicy.deduplicated([a, other]).rows == [a, other])
    }

    @Test func doesNotTrimInsideEnglishWords() {
        let a = row(start: 0, end: 2, text: "use overdrive")
        let b = row(start: 2, end: 4, text: "drive away")
        #expect(SubtitleDocumentDeduplicationPolicy.deduplicated([a, b]).rows == [a, b])
    }

    @Test func trimsRepeatedBoundaryDespiteDifferentSpacingAndKeepsNewText() {
        let a = row(start: 0, end: 2, text: "이 차의 주행 성능")
        let b = row(start: 2, end: 4, text: "주행성능, 좋습니다!")
        let result = SubtitleDocumentDeduplicationPolicy.deduplicated([a, b])
        #expect(result.rows.map(\.text) == [a.text, "좋습니다!"])
        #expect(result.rows.last?.id == b.id)
        #expect(result.rows.last?.start == b.start)
        #expect(result.rows.last?.end == b.end)
    }

    @Test func preservesSimilarSentencesAndBothEditedDuplicates() {
        let a = row(start: 0, end: 2, text: "오늘은 차가 좋습니다")
        let b = row(start: 2, end: 4, text: "오늘은 차가 다릅니다")
        let c = row(start: 4, end: 6, text: "확인", state: .userEdited)
        let d = row(start: 6, end: 8, text: "확인", state: .userEdited)
        #expect(SubtitleDocumentDeduplicationPolicy.deduplicated([a,b,c,d]).rows == [a,b,c,d])
    }

    @Test func deduplicatesExactMatchesAcrossDifferentWindowsAndCutBoundaries() {
        let first = row(start: 8.0, end: 10.0, text: "안녕하세요 소설가유모씨입니다.", confidence: 0.72, windowID: UUID())
        let duplicate = row(start: 10.2, end: 12.1, text: "안녕하세요 소설가유모씨입니다", confidence: 0.91, windowID: UUID())
        let next = row(start: 12.3, end: 14.0, text: "오늘 BMW 740을 보겠습니다", confidence: 0.88, windowID: UUID())

        let result = SubtitleDocumentDeduplicationPolicy.deduplicated(
            [first, duplicate, next],
            cutBoundaryTimes: [10.1]
        )
        #expect(result.rows.count == 2)
        #expect(result.metrics.exactDuplicateRemovedCount == 1)
        #expect(result.rows[0].id == duplicate.id, "higher confidence row wins exact duplicate")
        #expect(result.rows[1].id == next.id)
    }

    @Test func deduplicatesContainmentDuplicateFromPaddedSTT2Insertion() {
        let stt1 = row(start: 10.0, end: 14.0, text: "오늘은 정말 멋진 차량을 시승해 보겠습니다", confidence: 0.82)
        let stt2TailEcho = row(start: 13.6, end: 15.0, text: "멋진 차량을 시승해 보겠습니다", confidence: 0.90)

        let result = SubtitleDocumentDeduplicationPolicy.deduplicated([stt1, stt2TailEcho])
        #expect(result.rows.count == 1)
        #expect(result.rows[0].id == stt1.id)
        #expect(result.metrics.containmentDuplicateRemovedCount == 1)
    }

    @Test func trimsTailHeadPartialOverlapAcrossWindowSeam() {
        let prev = row(start: 20.0, end: 23.0, text: "이 기능은 정말 편리하게 사용할 수")
        let curr = row(start: 22.8, end: 26.0, text: "편리하게 사용할 수 있도록 설계되었습니다")
        let words = [
            SubtitleWordTiming(text: " 편리하게", start: 22.8, end: 23.2, probability: 0.9),
            SubtitleWordTiming(text: " 사용할", start: 23.2, end: 23.5, probability: 0.9),
            SubtitleWordTiming(text: " 수", start: 23.5, end: 23.7, probability: 0.9),
            SubtitleWordTiming(text: " 있도록", start: 23.7, end: 24.1, probability: 0.9),
            SubtitleWordTiming(text: " 설계되었습니다", start: 24.1, end: 26.0, probability: 0.9)
        ]

        let result = SubtitleDocumentDeduplicationPolicy.deduplicated(
            [prev, curr],
            wordTimings: words
        )
        #expect(result.rows.count == 2)
        #expect(result.rows[0].text == "이 기능은 정말 편리하게 사용할 수")
        #expect(result.rows[1].text == "있도록 설계되었습니다")
        #expect(result.rows[1].start >= 23.69)
        #expect(result.metrics.tailHeadTrimmedCount == 1)
    }

    @Test func preservesUserEditedRowsDuringDeduplication() {
        let edited = row(start: 1.0, end: 3.0, text: "안녕하세요", confidence: 0.50, state: .userEdited)
        let dup = row(start: 3.1, end: 5.0, text: "안녕하세요", confidence: 0.99, state: .stableDraft)

        let result = SubtitleDocumentDeduplicationPolicy.deduplicated([edited, dup])
        #expect(result.rows.count == 1)
        #expect(result.rows[0].id == edited.id)
    }

    @Test func splitsStraddlingRowAtCutBoundaryUsingWordTimingsWithoutCloningText() {
        let straddler = row(start: 8.0, end: 12.0, text: "안녕하세요 소설가유모씨입니다")
        let words = [
            SubtitleWordTiming(text: " 안녕하세요", start: 8.1, end: 9.7, probability: 0.95),
            SubtitleWordTiming(text: " 소설가유모씨입니다", start: 10.2, end: 11.8, probability: 0.95)
        ]

        let result = SubtitleDocumentDeduplicationPolicy.deduplicated(
            [straddler],
            wordTimings: words,
            cutBoundaryTimes: [10.0]
        )
        #expect(result.rows.count == 2)
        #expect(result.metrics.cutStraddleSplitCount == 1)
        #expect(result.rows[0].text == "안녕하세요")
        #expect(result.rows[0].end == 10.0)
        #expect(result.rows[1].text == "소설가유모씨입니다")
        #expect(result.rows[1].start == 10.0)
    }

    @Test func splitsOrSnapsStraddlingRowWithoutWordTimingsNeverCloning() {
        let straddler = row(start: 8.0, end: 12.0, text: "하나 둘 셋 넷 다섯 여섯")
        let result = SubtitleDocumentDeduplicationPolicy.deduplicated(
            [straddler],
            wordTimings: [],
            cutBoundaryTimes: [10.0]
        )
        #expect(result.rows.count == 2)
        #expect(result.rows[0].text != result.rows[1].text)
        #expect(result.rows[0].text + " " + result.rows[1].text == straddler.text)
        #expect(result.rows[0].end == 10.0)
        #expect(result.rows[1].start == 10.0)

        let shortTail = row(start: 8.0, end: 10.3, text: "짧은 꼬리")
        let snapped = SubtitleDocumentDeduplicationPolicy.deduplicated(
            [shortTail],
            wordTimings: [],
            cutBoundaryTimes: [10.0]
        )
        #expect(snapped.rows.count == 1)
        #expect(snapped.rows[0].end == 10.0)
        #expect(snapped.metrics.cutStraddleSnappedCount == 1)
    }

    @Test func selectiveSTT2PlannerClampsPaddingAtCutBoundaryAndAssemblyRejectsDuplicates() {
        let stt1 = row(start: 8.0, end: 9.8, text: "앞 클립의 마지막 문장", confidence: 0.90)
        let vad = [RecognitionTimeRange(start: 10.2, end: 12.0)]
        let plan = WhisperRecognitionSelectiveSTT2Planner.plan(
            stt1Rows: [stt1],
            vadRanges: vad,
            mediaDuration: 20.0,
            cutBoundaryTimes: [10.0]
        )
        #expect(!plan.ranges.isEmpty)
        for range in plan.ranges {
            #expect(range.start >= 10.0, "recheckPadding must not spill before cut boundary 10.0")
        }

        let echoCandidate = row(start: 10.1, end: 11.4, text: "앞 클립의 마지막 문장", confidence: 0.95)
        let assembly = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
            stt1Rows: [stt1],
            stt2Rows: [echoCandidate],
            recheckPlan: plan,
            mode: .selective
        )
        #expect(assembly.insertedRowCount == 0)
        #expect(assembly.finalRows.count == 1)
    }

    @Test func emptyGapRecoverySplitsWindowsAtCutsAndRejectsDuplicateCandidates() {
        let fps = 30.0
        let windows = WhisperRecognitionEmptyGapPolicy.windows(
            enabled: true,
            rows: [],
            protectedRanges: [],
            duration: 20.0,
            fps: fps,
            cutBoundaryTimes: [10.0]
        )
        #expect(windows.count == 2)
        #expect(windows[0].endFrame == 300)
        #expect(windows[1].startFrame == 300)

        let existing = row(start: 8.0, end: 9.9, text: "이미 인식된 문장입니다", confidence: 0.92)
        let dup = row(start: 10.1, end: 11.8, text: "이미 인식된 문장입니다", confidence: 0.95)
        let fresh = row(start: 13.0, end: 15.0, text: "새로 복구된 발화입니다", confidence: 0.95)
        let accepted = WhisperRecognitionEmptyGapPolicy.candidates(
            [dup, fresh],
            in: windows[1],
            occupied: [existing],
            protectedRanges: []
        )
        #expect(accepted.map(\.id) == [fresh.id])
    }

    @Test func longFormSTTSegmentPlannerSplitsAtCutsAndVADSilence() {
        let short = LongFormSTTSegmentPlanner.segments(
            duration: 120,
            vadSpeechRanges: [],
            cutBoundaryTimes: [],
            maximumSegmentDuration: 240
        )
        #expect(short == [RecognitionTimeRange(start: 0, end: 120)])

        let longWithSilence = LongFormSTTSegmentPlanner.segments(
            duration: 600,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0, end: 198),
                RecognitionTimeRange(start: 202, end: 418),
                RecognitionTimeRange(start: 422, end: 600)
            ],
            cutBoundaryTimes: [],
            maximumSegmentDuration: 240
        )
        #expect(longWithSilence.count == 3)
        #expect(abs(longWithSilence[0].end - 200) < 0.01)
        #expect(abs(longWithSilence[1].end - 420) < 0.01)
        #expect(longWithSilence.last?.end == 600)
    }

    @Test func sttSyncDriftAuditDetectsSystematicOffsetAndClearsAlignedRows() {
        var vad: [RecognitionTimeRange] = []
        for i in 0..<6 {
            let start = TimeInterval(i * 10 + 1)
            let end = TimeInterval(i * 10 + 4)
            vad.append(RecognitionTimeRange(start: start, end: end))
        }
        let aligned = vad.map { range in
            row(start: range.start + 0.03, end: range.end, text: "정상")
        }
        let drifted = vad.map { range in
            row(start: range.start + 0.45, end: range.end + 0.45, text: "지연")
        }

        let alignedReport = STTSyncDriftAudit.audit(rows: aligned, vadSpeechRanges: vad)
        #expect(alignedReport.comparedRowCount == 6)
        #expect(!alignedReport.driftDetected)

        let driftedReport = STTSyncDriftAudit.audit(rows: drifted, vadSpeechRanges: vad)
        #expect(driftedReport.comparedRowCount == 6)
        #expect(driftedReport.driftDetected)
        #expect(abs(driftedReport.medianStartOffsetSeconds - 0.45) < 0.001)
    }
}
