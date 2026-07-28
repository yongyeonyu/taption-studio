import Foundation
import Testing
@testable import Taption

struct STTWindowAccuracyProbeTests {
    private func cue(
        _ start: TimeInterval,
        _ end: TimeInterval,
        _ text: String,
        confidence: Double? = nil
    ) -> STTWindowAccuracyProbeCue {
        STTWindowAccuracyProbeCue(start: start, end: end, text: text, confidence: confidence)
    }

    private func window(
        index: Int = 0,
        start: TimeInterval = 0,
        end: TimeInterval = 180,
        overlap: TimeInterval = 0
    ) -> STTWindowAccuracyProbeWindow {
        STTWindowAccuracyProbeWindow(
            index: index,
            start: start,
            end: end,
            overlapSeconds: overlap
        )
    }

    @Test func duplicateCountsOverlappingRepeatsOfTheSameUtterance() {
        let merged = [
            cue(10, 12, "Hello there"),
            cue(11, 13, "hello there."),
            cue(60, 62, "Different line")
        ]
        let counts = STTWindowAccuracyProbeStatistics.counts(
            window: window(),
            producedCues: merged,
            mergedCues: merged
        )
        #expect(counts.mergedCueCount == 3)
        #expect(counts.duplicateCueCount == 1)
        #expect(counts.droppedCueCount == 0)
    }

    @Test func duplicateIgnoresSameTextThatDoesNotOverlapInTime() {
        let merged = [
            cue(10, 12, "Repeat"),
            cue(90, 92, "Repeat")
        ]
        let counts = STTWindowAccuracyProbeStatistics.counts(
            window: window(),
            producedCues: merged,
            mergedCues: merged
        )
        #expect(counts.duplicateCueCount == 0)
    }

    @Test func droppedCountsProducedCuesThatNeverReachedTheTimeline() {
        let produced = [
            cue(10, 12, "Kept line"),
            cue(20, 22, "Discarded line"),
            cue(30, 32, "Also discarded")
        ]
        let merged = [cue(10, 12, "Kept line")]
        let counts = STTWindowAccuracyProbeStatistics.counts(
            window: window(),
            producedCues: produced,
            mergedCues: merged
        )
        #expect(counts.producedCueCount == 3)
        #expect(counts.mergedCueCount == 1)
        #expect(counts.droppedCueCount == 2)
    }

    @Test func boundaryCountUsesTheOverlapBandAndNeverCollapsesToZeroWidth() {
        // Abutting windows report overlap 0; the band must still have width or
        // the boundary-defect indicator would be a constant zero.
        let zeroOverlap = STTWindowAccuracyProbeStatistics.boundaryTolerance(overlapSeconds: 0)
        #expect(zeroOverlap == STTWindowAccuracyProbeStatistics.minimumBoundaryToleranceSeconds)
        #expect(STTWindowAccuracyProbeStatistics.boundaryTolerance(overlapSeconds: 12) == 12)

        let merged = [
            cue(0.1, 0.4, "Leading edge"),
            cue(90, 92, "Middle"),
            cue(179.9, 181.5, "Trailing edge")
        ]
        let counts = STTWindowAccuracyProbeStatistics.counts(
            window: window(),
            producedCues: merged,
            mergedCues: merged
        )
        #expect(counts.boundaryToleranceSeconds == 0.5)
        #expect(counts.boundaryCueCount == 2)
    }

    @Test func boundaryBandWidensWithHysteresisOverlap() {
        let merged = [
            cue(170, 172, "Inside the hysteresis band"),
            cue(90, 92, "Middle")
        ]
        let narrow = STTWindowAccuracyProbeStatistics.counts(
            window: window(),
            producedCues: merged,
            mergedCues: merged
        )
        let wide = STTWindowAccuracyProbeStatistics.counts(
            window: window(overlap: 15),
            producedCues: merged,
            mergedCues: merged
        )
        #expect(narrow.boundaryCueCount == 0)
        #expect(wide.boundaryCueCount == 1)
    }

    @Test func confidenceStatisticsIgnoreCuesWithoutAConfidenceSample() {
        let merged = [
            cue(1, 2, "High", confidence: 0.9),
            cue(3, 4, "Low", confidence: 0.4),
            cue(5, 6, "Unknown")
        ]
        let counts = STTWindowAccuracyProbeStatistics.counts(
            window: window(),
            producedCues: merged,
            mergedCues: merged
        )
        #expect(counts.confidenceSampleCount == 2)
        #expect(abs(counts.meanConfidence - 0.65) < 0.0001)
        #expect(counts.lowConfidenceCueCount == 1)
    }

    @Test func confidenceIsZeroWithNoSamplesInsteadOfInvented() {
        let merged = [cue(1, 2, "No confidence attribute")]
        let counts = STTWindowAccuracyProbeStatistics.counts(
            window: window(),
            producedCues: merged,
            mergedCues: merged
        )
        #expect(counts.confidenceSampleCount == 0)
        #expect(counts.meanConfidence == 0)
        #expect(counts.lowConfidenceCueCount == 0)
    }

    @Test func measurementGridCoversTheWholeMediaWithoutGapsOrOverlap() {
        let grid = STTWindowAccuracyProbeStatistics.measurementGrid(
            mediaDuration: 400,
            bucketDuration: 180
        )
        #expect(grid.count == 3)
        #expect(grid[0].start == 0)
        #expect(grid[0].end == 180)
        #expect(grid[1].start == 180)
        #expect(grid[2].end == 400)
        #expect(grid.allSatisfy { $0.overlapSeconds == 0 })
        for (offset, bucket) in grid.enumerated() {
            #expect(bucket.index == offset)
        }
    }

    @Test func measurementGridDefaultsToTheWhisperWindowLength() {
        let grid = STTWindowAccuracyProbeStatistics.measurementGrid(mediaDuration: 200)
        #expect(grid.count == 2)
        #expect(grid[0].end == 180)
    }

    @Test func gridBucketsAttributeCuesToEveryBucketTheySpan() {
        let grid = STTWindowAccuracyProbeStatistics.measurementGrid(
            mediaDuration: 360,
            bucketDuration: 180
        )
        let cues = [cue(179, 181, "Straddles the bucket line")]
        let first = STTWindowAccuracyProbeStatistics.cues(cues, intersecting: grid[0])
        let second = STTWindowAccuracyProbeStatistics.cues(cues, intersecting: grid[1])
        #expect(first.count == 1)
        #expect(second.count == 1)
    }

    @Test func recordEmitsOneRecordPerWindowWithEveryRequiredField() {
        let collector = ProbeRecordCollector()
        let probe = STTWindowAccuracyProbe { event, fields in
            collector.append(event: event, fields: fields)
        }
        let jobID = UUID()
        probe.record(
            jobID: jobID,
            engine: .apple,
            modelID: "apple_speechtranscriber",
            windowStrategy: "apple_internal_long_form",
            windowSource: .measurementGrid,
            windowDurationSeconds: 180,
            vadWindowPolicy: "engine_internal",
            plannedWindowCount: 4,
            window: window(index: 2, start: 360, end: 540),
            producedCues: [cue(370, 372, "One"), cue(380, 382, "Two")],
            mergedCues: [cue(370, 372, "One")],
            mediaDurationSeconds: 720
        )
        let records = collector.records
        #expect(records.count == 1)
        #expect(records.first?.event == STTWindowAccuracyProbe.event)

        let fields = records.first?.fields ?? [:]
        let required = [
            "engine", "model_id", "window_strategy", "window_duration_sec",
            "vad_window_policy", "window_index", "window_start_sec",
            "window_end_sec", "overlap_sec", "merged_cue_count",
            "dropped_cue_count", "duplicate_cue_count", "boundary_cue_count",
            "hallucination_filtered_count", "mean_confidence",
            "low_confidence_cue_count", "media_duration_sec"
        ]
        for key in required {
            #expect(fields[key] != nil, "missing required probe field \(key)")
        }
        #expect(fields["engine"] == .string("apple"))
        #expect(fields["window_index"] == .int(2))
        #expect(fields["window_start_sec"] == .double(360))
        #expect(fields["media_duration_sec"] == .double(720))
        #expect(fields["merged_cue_count"] == .int(1))
        #expect(fields["dropped_cue_count"] == .int(1))
        #expect(fields["window_source"] == .string("measurement_grid"))
        #expect(fields["probe_revision"] == .int(0))
        #expect(fields["job_id"] == .string(jobID.uuidString))
        probe.finish(jobID: jobID)
    }

    @Test func republishingAWindowRaisesTheRevisionInsteadOfLosingTheRecord() {
        let collector = ProbeRecordCollector()
        let probe = STTWindowAccuracyProbe { event, fields in
            collector.append(event: event, fields: fields)
        }
        let jobID = UUID()
        for _ in 0..<2 {
            probe.record(
                jobID: jobID,
                engine: .whisper,
                modelID: "small_multilingual",
                windowStrategy: "adaptive_window",
                windowSource: .engineWindow,
                windowDurationSeconds: 180,
                vadWindowPolicy: "overlap_merge",
                plannedWindowCount: 2,
                window: window(),
                producedCues: [cue(10, 12, "Line")],
                mergedCues: [cue(10, 12, "Line")],
                mediaDurationSeconds: 360
            )
        }
        #expect(collector.records.count == 2)
        #expect(collector.records[0].fields["probe_revision"] == .int(0))
        #expect(collector.records[1].fields["probe_revision"] == .int(1))
        #expect(collector.records[1].fields["probe_reason"] == .string("window_republish"))
        probe.finish(jobID: jobID)
    }

    @Test func hallucinationPostPassAmendsOnlyTheWindowsItTouched() {
        let collector = ProbeRecordCollector()
        let probe = STTWindowAccuracyProbe { event, fields in
            collector.append(event: event, fields: fields)
        }
        let jobID = UUID()
        let firstWindowCues = [cue(10, 12, "Real speech"), cue(20, 22, "Thanks for watching")]
        let secondWindowCues = [cue(200, 202, "Still real")]
        probe.record(
            jobID: jobID,
            engine: .whisper,
            modelID: "small_multilingual",
            windowStrategy: "adaptive_window",
            windowSource: .engineWindow,
            windowDurationSeconds: 180,
            vadWindowPolicy: "overlap_merge",
            plannedWindowCount: 2,
            window: window(index: 0, start: 0, end: 180),
            producedCues: firstWindowCues,
            mergedCues: firstWindowCues,
            mediaDurationSeconds: 360
        )
        probe.record(
            jobID: jobID,
            engine: .whisper,
            modelID: "small_multilingual",
            windowStrategy: "adaptive_window",
            windowSource: .engineWindow,
            windowDurationSeconds: 180,
            vadWindowPolicy: "overlap_merge",
            plannedWindowCount: 2,
            window: window(index: 1, start: 180, end: 360),
            producedCues: secondWindowCues,
            mergedCues: secondWindowCues,
            mediaDurationSeconds: 360
        )
        let amended = probe.noteHallucinationFiltered(
            jobID: jobID,
            droppedCues: [cue(20, 22, "Thanks for watching")]
        )
        #expect(amended.count == 1)
        #expect(amended.first?.window.index == 0)
        #expect(amended.first?.counts.hallucinationFilteredCount == 1)
        #expect(amended.first?.counts.mergedCueCount == 1)
        #expect(amended.first?.revision == 1)
        #expect(collector.records.count == 3)
        probe.finish(jobID: jobID)
    }

    @Test func previousWindowEndMeasuresRealOverlapBetweenConsecutiveWindows() {
        let probe = STTWindowAccuracyProbe { _, _ in }
        let jobID = UUID()
        #expect(probe.previousWindowEnd(jobID: jobID, before: 0) == nil)
        probe.record(
            jobID: jobID,
            engine: .whisper,
            modelID: "small_multilingual",
            windowStrategy: "adaptive_window",
            windowSource: .engineWindow,
            windowDurationSeconds: 180,
            vadWindowPolicy: "overlap_merge",
            plannedWindowCount: 2,
            window: window(index: 0, start: 0, end: 185),
            producedCues: [],
            mergedCues: [],
            mediaDurationSeconds: 360
        )
        let previousEnd = probe.previousWindowEnd(jobID: jobID, before: 1)
        #expect(previousEnd == 185)
        // Whisper's planner emits abutting windows, so this is normally 0; when
        // a real overlap band exists the probe reports it.
        #expect(max(0, (previousEnd ?? 0) - 180) == 5)
        probe.finish(jobID: jobID)
        #expect(probe.previousWindowEnd(jobID: jobID, before: 1) == nil)
    }

    @Test func appleBaselineEmitsOneGridRecordPerBucketOverTheWholeMedia() {
        let collector = ProbeRecordCollector()
        let probe = STTWindowAccuracyProbe { event, fields in
            collector.append(event: event, fields: fields)
        }
        let produced = [
            AppleSpeechTranscriptionChunk(
                startTime: 5,
                endTime: 7,
                text: "First",
                backend: .speechTranscriber
            ),
            AppleSpeechTranscriptionChunk(
                startTime: 200,
                endTime: 202,
                text: "Second",
                backend: .speechTranscriber
            ),
            AppleSpeechTranscriptionChunk(
                startTime: 200,
                endTime: 202,
                text: "   ",
                backend: .speechTranscriber
            )
        ]
        let finalized = AppleSpeechTranscriberRecognitionRuntime.finalizedChunks(produced)
        AppleSpeechTranscriberRecognitionRuntime.recordWindowAccuracyProbe(
            jobID: UUID(),
            producedChunks: produced,
            finalizedChunks: finalized,
            mediaDurationSeconds: 400,
            probe: probe
        )
        #expect(collector.records.count == 3)
        #expect(collector.records.allSatisfy { $0.fields["engine"] == .string("apple") })
        #expect(
            collector.records.allSatisfy {
                $0.fields["window_source"] == .string("measurement_grid")
            }
        )
        #expect(collector.records.allSatisfy { $0.fields["media_duration_sec"] == .double(400) })
        #expect(collector.records[0].fields["merged_cue_count"] == .int(1))
        #expect(collector.records[1].fields["merged_cue_count"] == .int(1))
        // The blank chunk the finalizer removed is reported as a drop.
        #expect(collector.records[1].fields["dropped_cue_count"] == .int(1))
        #expect(collector.records[2].fields["merged_cue_count"] == .int(0))
    }
}

private final class ProbeRecordCollector: @unchecked Sendable {
    struct Record {
        let event: String
        let fields: [String: AutomationLogValue]
    }

    private let lock = NSLock()
    private var storage: [Record] = []

    func append(event: String, fields: [String: AutomationLogValue]) {
        lock.lock()
        storage.append(Record(event: event, fields: fields))
        lock.unlock()
    }

    var records: [Record] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}
