import Foundation
import Testing
@testable import Taption

/// S2 (timing accuracy) + S3 (split / merge) post-processing stage.
///
/// Every case here is a pure function of its inputs: no clock, no I/O, no
/// engine. Determinism is asserted explicitly because the S3-L3 personalization
/// layer will diff two runs of this stage against each other.
struct SubtitleTimingPolicyTests {
    private let jobID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    private let windowID = UUID(uuidString: "66666666-7777-8888-9999-000000000000")!

    private func packet(
        _ start: TimeInterval,
        _ end: TimeInterval,
        _ text: String,
        sequence: Int = 1,
        id: UUID = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
    ) -> RecognitionDraftSubtitlePacket {
        RecognitionDraftSubtitlePacket(
            id: id,
            jobID: jobID,
            windowID: windowID,
            start: start,
            end: end,
            text: text,
            isStable: true,
            sequence: sequence
        )
    }

    private func context(
        policy: SubtitleTimingPolicy = .shippingDefault,
        languageTag: String? = "en-US",
        words: [SubtitleWordTiming] = [],
        speechRanges: [RecognitionTimeRange] = [],
        fps: Double? = nil
    ) -> SubtitleTimingRefinementContext {
        SubtitleTimingRefinementContext(
            policy: policy,
            languageTag: languageTag,
            wordBoundaries: SubtitleWordBoundaryTable(wordTimings: words, policy: policy),
            speechEdges: SubtitleSpeechEdgeTable(speechRanges: speechRanges),
            framesPerSecond: fps,
            jobID: jobID,
            windowID: windowID,
            windowRange: RecognitionTimeRange(start: 0, end: 60)
        )
    }

    // MARK: Kill switch

    @Test func killSwitchShipsEnabledAndOnlyExplicitOffValuesDisableTheStage() {
        #expect(SubtitleTimingPolicyGate.environmentKey == "AISS_SUBTITLE_TIMING_POLICY")
        #expect(SubtitleTimingPolicyGate.resolvedPolicy(nil) == .shippingDefault)
        #expect(SubtitleTimingPolicyGate.resolvedPolicy("") == .shippingDefault)
        #expect(SubtitleTimingPolicyGate.resolvedPolicy("1") == .shippingDefault)
        #expect(SubtitleTimingPolicyGate.resolvedPolicy("garbage") == .shippingDefault)
        for off in ["0", "false", "no", "off", "disabled", " OFF "] {
            #expect(SubtitleTimingPolicyGate.resolvedPolicy(off) == .disabled)
        }
        #expect(SubtitleTimingPolicy.disabled.isActive == false)
        #expect(SubtitleTimingPolicy.shippingDefault.isActive)
    }

    /// The shipping constant table. This is the owner-facing contract: changing
    /// any number here is a product decision, not an implementation detail.
    @Test func shippingConstantTableIsPinned() {
        let policy = SubtitleTimingPolicy.shippingDefault
        #expect(policy.requestsWordTimestamps)
        #expect(policy.wordBoundarySnapMaximumSeconds == 0.25)
        #expect(policy.wordBoundaryMinimumProbability == 0.35)
        #expect(policy.speechEdgeSnapMaximumSeconds == 0.20)
        #expect(policy.speechEdgeLeadInSeconds == 0.06)
        #expect(policy.speechEdgeLeadOutSeconds == 0.12)
        #expect(policy.maximumEdgeShiftSeconds == 0.35)
        #expect(policy.minimumCueSeparationSeconds == 0)
        #expect(policy.restoresMinimumDurationAfterSnap)
        #expect(policy.capsMaximumDurationAfterSnap)
        #expect(policy.repairsCPSAfterSnap)
        #expect(policy.usesLinguisticBoundaries)
        #expect(policy.sentenceBoundaryMinimumCompactChars == 8)
        #expect(policy.clauseBoundaryMinimumCompactChars == 9)
        #expect(policy.linguisticMinimumTailCompactChars == 4)
        #expect(policy.quantizesToFrameGrid)
        // Both snap windows must stay below the shortest caption L1 can emit,
        // or a snap could swallow a neighbouring caption.
        let shortestCaption = WhisperSubtitlePackagingProfile.koreanInitial.minDurationSec
        #expect(policy.wordBoundarySnapMaximumSeconds < shortestCaption)
        #expect(policy.speechEdgeSnapMaximumSeconds < shortestCaption)
    }

    @Test func disabledPolicyLeavesEveryCueByteIdentical() {
        let input = [
            packet(1.234_5, 2.876_5, "unchanged one", sequence: 1, id: UUID()),
            packet(3.111_1, 4.222_2, "unchanged two", sequence: 2, id: UUID())
        ]
        let result = SubtitleTimingRefinementPipeline.refined(
            input,
            profile: .genericInitial,
            context: .inactive
        )
        #expect(result.packets == input)
        #expect(result.metrics.policyEnabled == false)
        #expect(result.metrics.movedEdgeCount == 0)
        #expect(result.metrics.frameQuantizedEdgeCount == 0)
    }

    // MARK: S2 ① word-boundary snapping

    @Test func cueEdgesSnapOntoDecoderWordBoundaries() {
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.00, 2.00, "Hello world")],
            profile: .genericInitial,
            context: context(
                words: [
                    SubtitleWordTiming(start: 0.92, end: 1.48, probability: 0.9),
                    SubtitleWordTiming(start: 1.52, end: 2.08, probability: 0.9)
                ]
            )
        )
        #expect(result.packets.count == 1)
        #expect(abs(result.packets[0].start - 0.92) < 1e-9)
        #expect(abs(result.packets[0].end - 2.08) < 1e-9)
        #expect(result.metrics.wordBoundarySnapCount == 2)
        #expect(result.metrics.speechEdgeSnapCount == 0)
        #expect(result.metrics.movedEdgeCount == 2)
        #expect(abs(result.metrics.maximumEdgeShiftSeconds - 0.08) < 1e-9)
    }

    @Test func lowProbabilityWordTimingsAreNotSnapTargets() {
        let policy = SubtitleTimingPolicy.shippingDefault
        let table = SubtitleWordBoundaryTable(
            wordTimings: [
                SubtitleWordTiming(start: 0.92, end: 1.48, probability: 0.10),
                SubtitleWordTiming(start: 1.52, end: 2.08, probability: 0.90)
            ],
            policy: policy
        )
        #expect(table.starts == [1.52])
        #expect(table.ends == [2.08])
    }

    @Test func aWordBoundaryFartherAwayThanTheSnapWindowIsIgnored() {
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.00, 2.00, "Hello world")],
            profile: .genericInitial,
            context: context(
                words: [SubtitleWordTiming(start: 0.40, end: 2.90, probability: 0.9)]
            )
        )
        #expect(result.packets[0].start == 1.00)
        #expect(result.packets[0].end == 2.00)
        #expect(result.metrics.wordBoundarySnapCount == 0)
    }

    // MARK: S2 ② VAD speech-edge snapping

    @Test func speechEdgeSnapAddsLeadInAndLeadOutAroundTheSpeechRange() {
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.00, 2.00, "Hello world")],
            profile: .genericInitial,
            context: context(speechRanges: [RecognitionTimeRange(start: 0.95, end: 2.05)])
        )
        #expect(abs(result.packets[0].start - 0.89) < 1e-9)
        #expect(abs(result.packets[0].end - 2.17) < 1e-9)
        #expect(result.metrics.speechEdgeSnapCount == 2)
        #expect(result.metrics.wordBoundarySnapCount == 0)
    }

    @Test func wordBoundariesOutrankSpeechEdgesOnTheSameCueEdge() {
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.00, 2.00, "Hello world")],
            profile: .genericInitial,
            context: context(
                words: [SubtitleWordTiming(start: 0.92, end: 2.08, probability: 0.9)],
                speechRanges: [RecognitionTimeRange(start: 0.95, end: 2.05)]
            )
        )
        #expect(abs(result.packets[0].start - 0.92) < 1e-9)
        #expect(abs(result.packets[0].end - 2.08) < 1e-9)
        #expect(result.metrics.wordBoundarySnapCount == 2)
        #expect(result.metrics.speechEdgeSnapCount == 0)
    }

    @Test func anEdgeIsNeverMovedFartherThanTheMaximumShiftRail() {
        var policy = SubtitleTimingPolicy.shippingDefault
        policy = SubtitleTimingPolicy(
            requestsWordTimestamps: policy.requestsWordTimestamps,
            wordBoundarySnapMaximumSeconds: 0.25,
            wordBoundaryMinimumProbability: policy.wordBoundaryMinimumProbability,
            speechEdgeSnapMaximumSeconds: policy.speechEdgeSnapMaximumSeconds,
            speechEdgeLeadInSeconds: policy.speechEdgeLeadInSeconds,
            speechEdgeLeadOutSeconds: policy.speechEdgeLeadOutSeconds,
            maximumEdgeShiftSeconds: 0.05,
            minimumCueSeparationSeconds: policy.minimumCueSeparationSeconds,
            restoresMinimumDurationAfterSnap: policy.restoresMinimumDurationAfterSnap,
            capsMaximumDurationAfterSnap: policy.capsMaximumDurationAfterSnap,
            repairsCPSAfterSnap: policy.repairsCPSAfterSnap,
            usesLinguisticBoundaries: false,
            sentenceBoundaryMinimumCompactChars: policy.sentenceBoundaryMinimumCompactChars,
            clauseBoundaryMinimumCompactChars: policy.clauseBoundaryMinimumCompactChars,
            linguisticMinimumTailCompactChars: policy.linguisticMinimumTailCompactChars,
            quantizesToFrameGrid: false
        )
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.00, 2.00, "Hello world")],
            profile: .genericInitial,
            context: context(
                policy: policy,
                words: [SubtitleWordTiming(start: 0.80, end: 2.20, probability: 0.9)]
            )
        )
        #expect(result.packets[0].start == 1.00)
        #expect(result.packets[0].end == 2.00)
        #expect(result.metrics.shiftRejectedEdgeCount == 2)
        #expect(result.metrics.movedEdgeCount == 0)
    }

    @Test func snappingNeverProducesOverlappingOrInvertedCues() {
        let result = SubtitleTimingRefinementPipeline.refined(
            [
                packet(1.00, 2.00, "first", sequence: 1, id: UUID()),
                packet(2.05, 3.00, "second", sequence: 2, id: UUID())
            ],
            profile: .genericInitial,
            context: context(speechRanges: [RecognitionTimeRange(start: 0.95, end: 2.10)])
        )
        #expect(result.packets.count == 2)
        for row in result.packets {
            #expect(row.end > row.start)
        }
        #expect(result.packets[0].end <= result.packets[1].start + 1e-9)
    }

    // MARK: S2 ③ frame quantization

    @Test func everyProducedEdgeLandsOnTheContractFrameGrid() {
        let fps = 30.0
        let result = SubtitleTimingRefinementPipeline.refined(
            [
                packet(1.017_3, 2.984_1, "first", sequence: 1, id: UUID()),
                packet(3.012_9, 4.501_7, "second", sequence: 2, id: UUID())
            ],
            profile: .genericInitial,
            context: context(fps: fps)
        )
        for row in result.packets {
            for edge in [row.start, row.end] {
                let frame = FrameClockSync.frame(for: edge, fps: fps, mode: .nearest)
                #expect(FrameClockSync.time(for: frame, fps: fps) == edge)
            }
            #expect(
                FrameClockSync.frame(for: row.end, fps: fps, mode: .nearest)
                    > FrameClockSync.frame(for: row.start, fps: fps, mode: .nearest)
            )
        }
        #expect(result.metrics.frameQuantizedEdgeCount > 0)
        #expect(result.metrics.framesPerSecond == fps)
    }

    @Test func frameQuantizationIsSkippedWhenNoFrameRateIsSupplied() {
        let unquantized = SubtitleTimingRefinementPipeline.refined(
            [packet(1.017_3, 2.984_1, "first")],
            profile: .genericInitial,
            context: context(fps: nil)
        )
        #expect(unquantized.packets[0].start == 1.017_3)
        #expect(unquantized.packets[0].end == 2.984_1)
        #expect(unquantized.metrics.frameQuantizedEdgeCount == 0)
        #expect(unquantized.metrics.framesPerSecond == nil)
    }

    @Test func quantizationRespectsTheNTSCRationalRate() {
        let fps = 30_000.0 / 1_001.0
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(5.0, 6.5, "ntsc row")],
            profile: .genericInitial,
            context: context(fps: fps)
        )
        let normalized = FrameClockSync.normalizeFPS(fps)
        for edge in [result.packets[0].start, result.packets[0].end] {
            let frame = FrameClockSync.frame(for: edge, fps: normalized, mode: .nearest)
            #expect(FrameClockSync.time(for: frame, fps: normalized) == edge)
        }
    }

    // MARK: L1 guards after snapping

    @Test func snappingThatShortensACueRestoresTheMinimumDuration() {
        let profile = WhisperSubtitlePackagingProfile.genericInitial
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.00, 1.30, "hi")],
            profile: profile,
            context: context(
                words: [SubtitleWordTiming(start: 1.20, end: 1.25, probability: 0.9)]
            )
        )
        #expect(result.packets[0].end - result.packets[0].start >= profile.minDurationSec - 1e-9)
        #expect(result.metrics.minimumDurationRepairCount == 1)
    }

    @Test func snappingNeverPushesACuePastTheHardMaximumDuration() {
        let profile = WhisperSubtitlePackagingProfile.genericInitial
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.00, 4.10, "a long readable caption line")],
            profile: profile,
            context: context(
                words: [
                    SubtitleWordTiming(start: 0.90, end: 4.30, probability: 0.9)
                ]
            )
        )
        #expect(result.packets[0].end - result.packets[0].start <= profile.hardMaxDurationSec + 1e-9)
        #expect(result.metrics.maximumDurationClampCount == 1)
    }

    @Test func aCueAlreadyLongerThanTheHardMaximumIsNotShortenedByThisStage() {
        let profile = WhisperSubtitlePackagingProfile.genericInitial
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.00, 9.00, "already long")],
            profile: profile,
            context: context()
        )
        #expect(result.packets[0].end == 9.00)
        #expect(result.metrics.maximumDurationClampCount == 0)
    }

    // MARK: Metrics and probe

    @Test func metricsReportBeforeAndAfterCueCountsAndBoundaryMovement() {
        let long = String(repeating: "가나다라마바사아자차 ", count: 8)
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [packet(0, 12, long)],
            profile: .koreanInitial,
            timing: context(languageTag: "ko-KR", fps: 30)
        )
        #expect(result.metrics.policyEnabled)
        #expect(result.metrics.inputCueCount == 1)
        #expect(result.metrics.outputCueCount > 1)
        #expect(result.metrics.splitCueCount == result.metrics.outputCueCount - 1)
        #expect(result.metrics.frameQuantizedEdgeCount > 0)
        #expect(result.metrics.framesPerSecond == 30)
    }

    @Test func probeEmitsOneRecordCarryingCountsShiftsAndTheActiveConstants() throws {
        let timing = context(fps: 30)
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.017_3, 2.984_1, "first")],
            profile: .genericInitial,
            context: timing
        )
        var captured: [(String, [String: AutomationLogValue])] = []
        SubtitleTimingPolicyProbe.record(
            metrics: result.metrics,
            context: timing,
            emit: { event, fields in captured.append((event, fields)) }
        )
        #expect(captured.count == 1)
        let (event, fields) = try #require(captured.first)
        #expect(event == "subtitle_timing_policy_probe")
        for key in [
            "policy_enabled", "input_cue_count", "output_cue_count",
            "merged_away_cue_count", "split_cue_count", "linguistic_split_count",
            "word_boundary_snap_count", "speech_edge_snap_count",
            "frame_quantized_edge_count", "total_edge_shift_sec",
            "max_edge_shift_sec", "mean_moved_edge_shift_sec",
            "frame_quantization_available", "job_id", "window_id",
            "window_start_sec", "window_end_sec", "status",
            "policy_word_boundary_snap_max_sec", "policy_quantizes_to_frame_grid"
        ] {
            #expect(fields[key] != nil, "missing probe field \(key)")
        }
        #expect(fields["status"] == .string("ok"))
        #expect(fields["job_id"] == .string(jobID.uuidString))
    }

    // MARK: Determinism and edge cases

    @Test func koreanAndEnglishFixturesProduceTheSameOutputOnEveryRun() {
        let fixtures: [(String, String, WhisperSubtitlePackagingProfile)] = [
            (
                "ko-KR",
                "안녕하세요 여러분. 오늘은 자막 타이밍 정확도에 대해서 이야기하겠습니다. "
                    + "먼저 단어 경계에 맞춰 자막을 정렬하고, 그 다음에 무음 구간을 정리합니다.",
                .koreanInitial
            ),
            (
                "en-US",
                "Hello everyone. Today we are talking about subtitle timing accuracy. "
                    + "First we align the caption edges to word boundaries, and then we clean up the silence.",
                .genericInitial
            )
        ]
        for (tag, text, profile) in fixtures {
            let input = [packet(0, 14, text)]
            let timing = context(
                languageTag: tag,
                words: [
                    SubtitleWordTiming(start: 0.05, end: 1.10, probability: 0.9),
                    SubtitleWordTiming(start: 1.20, end: 2.40, probability: 0.9)
                ],
                speechRanges: [RecognitionTimeRange(start: 0.02, end: 13.9)],
                fps: 30
            )
            let first = WhisperSubtitlePackagingPolicy.packagedDrafts(
                from: input,
                profile: profile,
                timing: timing
            )
            let second = WhisperSubtitlePackagingPolicy.packagedDrafts(
                from: input,
                profile: profile,
                timing: timing
            )
            #expect(first.packets == second.packets, "non-deterministic output for \(tag)")
            #expect(first.metrics == second.metrics, "non-deterministic metrics for \(tag)")
            #expect(!first.packets.isEmpty)
        }
    }

    @Test func singleCharacterCaptionSurvivesWithAValidQuantizedDuration() {
        let profile = WhisperSubtitlePackagingProfile.koreanInitial
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [packet(1.0, 1.05, "네")],
            profile: profile,
            timing: context(languageTag: "ko-KR", fps: 30)
        )
        #expect(result.packets.count == 1)
        #expect(result.packets[0].text == "네")
        let duration = result.packets[0].end - result.packets[0].start
        #expect(duration >= FrameClockSync.time(for: 1, fps: 30))
        #expect(duration >= profile.minDurationSec - FrameClockSync.time(for: 1, fps: 30))
    }

    @Test func veryLongCaptionSplitsIntoOrderedNonOverlappingRowsInsideEveryLimit() {
        let profile = WhisperSubtitlePackagingProfile.koreanInitial
        let long = String(repeating: "가나다라마바사아자차 ", count: 40)
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [packet(0, 60, long)],
            profile: profile,
            timing: context(languageTag: "ko-KR", fps: 30)
        )
        #expect(result.packets.count > 10)
        var previousEnd = -Double.greatestFiniteMagnitude
        for row in result.packets {
            #expect(row.start >= previousEnd - 1e-9)
            #expect(row.end > row.start)
            #expect(row.end - row.start <= profile.hardMaxDurationSec + 1e-6)
            let displayed = row.text
                .split(separator: "\n")
                .map { $0.filter { !$0.isWhitespace }.count }
                .max() ?? 0
            #expect(displayed <= profile.hardMaxCompactChars)
            previousEnd = row.end
        }
    }

    @Test func silentAndEmptyCuesAreDroppedInsteadOfBecomingBlankCaptions() {
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [
                packet(0, 1, "   ", sequence: 1, id: UUID()),
                packet(2, 3, "", sequence: 2, id: UUID()),
                packet(10, 11, "real row", sequence: 3, id: UUID())
            ],
            profile: .genericInitial,
            timing: context(fps: 30)
        )
        #expect(result.packets.count == 1)
        #expect(result.packets[0].text == "real row")
    }

    @Test func overlappingInputCuesLeaveTheStageStrictlyOrdered() {
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [
                packet(1.0, 3.0, "overlapping first", sequence: 1, id: UUID()),
                packet(2.0, 4.0, "overlapping second", sequence: 2, id: UUID())
            ],
            profile: .genericInitial,
            timing: context(fps: 30)
        )
        var previousEnd = -Double.greatestFiniteMagnitude
        for row in result.packets {
            #expect(row.start >= previousEnd - 1e-9)
            previousEnd = row.end
        }
    }

    @Test func aGapOfPureSilenceBetweenTwoCuesIsNotBridgedAcrossTheSnapWindow() {
        let result = SubtitleTimingRefinementPipeline.refined(
            [
                packet(1.0, 2.0, "before silence", sequence: 1, id: UUID()),
                packet(30.0, 31.0, "after silence", sequence: 2, id: UUID())
            ],
            profile: .genericInitial,
            context: context(
                speechRanges: [
                    RecognitionTimeRange(start: 0.98, end: 2.02),
                    RecognitionTimeRange(start: 29.98, end: 31.02)
                ],
                fps: 30
            )
        )
        #expect(result.packets.count == 2)
        #expect(result.packets[1].start > 29.0)
        #expect(result.packets[0].end < 3.0)
    }

    // MARK: Decoder wiring

    @Test func wordTimestampsRequireBothThePolicyAndDecoderAlignmentHeads() {
        #expect(
            WhisperKitRecognitionRuntime.wordTimestampsEnabled(
                policy: .shippingDefault,
                decoderSupportsWordTimestamps: true
            )
        )
        #expect(
            WhisperKitRecognitionRuntime.wordTimestampsEnabled(
                policy: .shippingDefault,
                decoderSupportsWordTimestamps: false
            ) == false
        )
        #expect(
            WhisperKitRecognitionRuntime.wordTimestampsEnabled(
                policy: .disabled,
                decoderSupportsWordTimestamps: true
            ) == false
        )
    }

    @Test func decodingOptionsCarryTheWordTimestampFlagWithoutDisturbingPromptWiring() {
        let withWords = WhisperKitRecognitionRuntime.progressiveDecodingOptionAudit(
            languageCode: "ko",
            workerCount: 2,
            wordTimestamps: true
        )
        let withoutWords = WhisperKitRecognitionRuntime.progressiveDecodingOptionAudit(
            languageCode: "ko",
            workerCount: 2,
            wordTimestamps: false
        )
        #expect(withWords.wordTimestamps)
        #expect(withoutWords.wordTimestamps == false)
        #expect(withWords.withoutTimestamps == withoutWords.withoutTimestamps)
        #expect(withWords.usePrefillPrompt == withoutWords.usePrefillPrompt)
        #expect(withWords.firstTokenLogProbThreshold == withoutWords.firstTokenLogProbThreshold)
        #expect(withWords.concurrentWorkerCount == withoutWords.concurrentWorkerCount)
    }

    // MARK: Apple engine parity

    @Test func appleEngineRunsTheSameStageAndKeepsItsSourceLabels() {
        let chunks = [
            AppleSpeechTranscriptionChunk(
                startTime: 1.0,
                endTime: 2.6,
                text: "안녕하세요 여러분 오늘은 자막 타이밍에 대해 이야기합니다",
                backend: .speechTranscriber,
                localeIdentifier: "ko-KR"
            ),
            AppleSpeechTranscriptionChunk(
                startTime: 4.0,
                endTime: 5.0,
                text: "두 번째 문장입니다",
                backend: .speechTranscriber,
                localeIdentifier: "ko-KR"
            )
        ]
        let raw = SpeechAutoCaptionSegmentMapper.subtitleSegments(from: chunks)
        let refined = SpeechAutoCaptionSegmentMapper.refinedSubtitleSegments(
            from: chunks,
            framesPerSecond: 30,
            recordsProbe: false
        )
        #expect(raw.count == 2)
        #expect(refined.count >= raw.count)
        #expect(refined.allSatisfy { $0.source == "Apple Speech (ko-KR)" })
        var previousEnd = -Double.greatestFiniteMagnitude
        for row in refined {
            #expect(row.end > row.start)
            #expect(row.start >= previousEnd - 1e-9)
            let frame = FrameClockSync.frame(for: row.start, fps: 30, mode: .nearest)
            #expect(FrameClockSync.time(for: frame, fps: 30) == row.start)
            previousEnd = row.end
        }
        #expect(refined.map(\.index) == Array(1...refined.count))
    }

    @Test func appleEngineWithTheStageDisabledReturnsTheRawMapping() {
        let chunks = [
            AppleSpeechTranscriptionChunk(
                startTime: 1.0,
                endTime: 2.6,
                text: "Apple row",
                backend: .speechTranscriber,
                localeIdentifier: "en-US"
            )
        ]
        // `SubtitleSegment` mints a fresh identity per mapping, so equality is
        // asserted on everything the stage is allowed to touch.
        let disabled = SpeechAutoCaptionSegmentMapper.refinedSubtitleSegments(
            from: chunks,
            policy: .disabled,
            recordsProbe: false
        )
        let raw = SpeechAutoCaptionSegmentMapper.subtitleSegments(from: chunks)
        #expect(disabled.count == raw.count)
        for (refined, mapped) in zip(disabled, raw) {
            #expect(refined.index == mapped.index)
            #expect(refined.start == mapped.start)
            #expect(refined.end == mapped.end)
            #expect(refined.text == mapped.text)
            #expect(refined.speaker == mapped.speaker)
            #expect(refined.source == mapped.source)
        }
    }

    @Test func appleDominantLocaleIsDeterministicUnderTies() {
        let chunks = [
            AppleSpeechTranscriptionChunk(
                startTime: 0,
                endTime: 1,
                text: "a",
                backend: .speechTranscriber,
                localeIdentifier: "ko-KR"
            ),
            AppleSpeechTranscriptionChunk(
                startTime: 1,
                endTime: 2,
                text: "b",
                backend: .speechTranscriber,
                localeIdentifier: "en-US"
            )
        ]
        #expect(SpeechAutoCaptionSegmentMapper.dominantLocaleIdentifier(in: chunks) == "en-US")
        #expect(SpeechAutoCaptionSegmentMapper.dominantLocaleIdentifier(in: []) == nil)
    }
}
