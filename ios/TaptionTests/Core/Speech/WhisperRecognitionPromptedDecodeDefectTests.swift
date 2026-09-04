import Foundation
import TaptionSpeechRuntimeKit
import Testing
@testable import Taption

/// The 660 zero-text defect and the guards that close it.
///
/// Build 658 shipped aggregated decoding with `<|startofprev|>` context
/// conditioning. Two device cycles on the same 28-minute media produced 3 cues
/// against the legacy path's 730, and the second cycle — after the
/// `firstTokenLogProbThreshold` fix removed the first abort — showed the real
/// mechanism: **65 decoded segments across 15 decode windows, exactly one per
/// 30s acoustic window, of which 61 had empty text, and every empty one
/// belonged to a prompted window.** The single unprompted decode window in the
/// same run decoded 4 segments with none empty.
///
/// Root cause is in the framework: `TimestampRulesFilter.sampleBegin(for:)`
/// looks for `<|transcribe|>` only inside `tokens.prefix(3)` and returns `nil`
/// — disabling the whole filter — when it is not there. A prompt pushes that
/// token past index 2 for *any* prompt length, so nothing suppresses
/// `<|endoftext|>` and nothing forces the leading timestamp.
///
/// These tests pin the arithmetic that predicate depends on, the replacement
/// filter's configuration, the fail-open retry and the per-decode-window
/// record, none of which need WhisperKit linked into the test target.
struct WhisperRecognitionPromptedDecodeDefectTests {
    private typealias Policy = WhisperRecognitionPromptContextPolicy

    private nonisolated final class EventRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [(String, [String: AutomationLogValue])] = []

        func append(_ event: String, fields: [String: AutomationLogValue]) {
            lock.lock()
            storage.append((event, fields))
            lock.unlock()
        }

        var events: [(String, [String: AutomationLogValue])] {
            lock.lock()
            defer { lock.unlock() }
            return storage
        }
    }

    // MARK: - T1 prefill layout / framework tripwire

    /// If a WhisperKit upgrade widens the `prefix(3)` probe, this test starts
    /// failing and tells us the replacement filter can be retired.
    @Test func promptedPrefillPushesTheTaskTokenOutOfWhisperKitsThreeTokenProbe() {
        // Unprompted multilingual prefill: [SOT, lang, transcribe, <|0.00|>].
        #expect(Policy.unpromptedPrefillTokenCount(isMultilingual: true) == 4)
        #expect(Policy.unpromptedPrefillTokenCount(isMultilingual: false) == 2)
        #expect(Policy.taskTokenIndex(promptTokenCount: 0, isMultilingual: true) == 2)
        #expect(Policy.taskTokenIndex(promptTokenCount: 0, isMultilingual: false) == nil)
        #expect(
            Policy.timestampRulesFilterSelfDisables(promptTokenCount: 0, isMultilingual: true)
                == false
        )

        // A prompt prepends [<|startofprev|>] + prompt, so even one token is
        // enough to move `<|transcribe|>` to index 3 — outside `prefix(3)`.
        for promptTokenCount in [1, 2, 3, 37, 111] {
            let index = Policy.taskTokenIndex(
                promptTokenCount: promptTokenCount,
                isMultilingual: true
            )
            #expect(index == 1 + promptTokenCount + 2)
            #expect((index ?? 0) > 2)
            #expect(
                Policy.timestampRulesFilterSelfDisables(
                    promptTokenCount: promptTokenCount,
                    isMultilingual: true
                )
            )
        }

        // The 660 run carried 37 prompt tokens.
        #expect(Policy.prefillTokenCount(promptTokenCount: 37, isMultilingual: true) == 42)
        #expect(Policy.taskTokenIndex(promptTokenCount: 37, isMultilingual: true) == 40)

        // Monolingual models have no task token, so the probe cannot mislead
        // them and no replacement filter is needed.
        #expect(
            Policy.timestampRulesFilterSelfDisables(promptTokenCount: 37, isMultilingual: false)
                == false
        )
    }

    /// The replacement filter has to reproduce the built-in's `sampleBegin`
    /// exactly, or it would suppress the wrong positions.
    @Test func replacementTimestampFilterUsesThePrefillLengthAsSampleBegin() {
        // Built-in on an unprompted multilingual decode computes
        // `max(taskTokenIndex + 1, sampleBegin) == max(3, 4) == 4`.
        #expect(Policy.timestampRulesSampleBegin(promptTokenCount: 0, isMultilingual: true) == 4)
        #expect(Policy.timestampRulesSampleBegin(promptTokenCount: 37, isMultilingual: true) == 42)
        #expect(Policy.timestampRulesSampleBegin(promptTokenCount: 1, isMultilingual: true) == 6)
        #expect(Policy.timestampRulesSampleBegin(promptTokenCount: 0, isMultilingual: false) == 2)

        // It is always the full prefill length, which is what makes the value
        // correct for both branches.
        for promptTokenCount in [0, 1, 37] {
            for isMultilingual in [true, false] {
                #expect(
                    Policy.timestampRulesSampleBegin(
                        promptTokenCount: promptTokenCount,
                        isMultilingual: isMultilingual
                    ) == Policy.prefillTokenCount(
                        promptTokenCount: promptTokenCount,
                        isMultilingual: isMultilingual
                    )
                )
            }
        }
    }

    /// The R1 glossary reaches the same prompt slot, so a shipping feature is
    /// affected even with aggregation off.
    @Test func aOneTokenGlossaryPromptAlreadyDisablesTheBuiltInFilter() {
        #expect(Policy.timestampRulesFilterSelfDisables(promptTokenCount: 1, isMultilingual: true))
        #expect(Policy.timestampRulesSampleBegin(promptTokenCount: 1, isMultilingual: true) == 6)
        // And the first-token guard from 658 is still disabled for it.
        #expect(Policy.firstTokenLogProbThreshold(hasPromptTokens: true) == nil)
    }

    // MARK: - T2 fail-open retry policy

    @Test func allEmptyPromptedDecodeRetriesOnceWithoutThePrompt() {
        typealias Aggregated = WhisperRecognitionAggregatedDecodePolicy

        // The 660 signature: every segment the window produced was empty.
        #expect(
            Aggregated.shouldRetryWithoutPrompt(
                decodedSegmentCount: 6,
                emptyDecodedSegmentCount: 6,
                hasPromptTokens: true
            )
        )

        // One usable segment means the decoder is working — no second decode.
        #expect(
            Aggregated.shouldRetryWithoutPrompt(
                decodedSegmentCount: 6,
                emptyDecodedSegmentCount: 5,
                hasPromptTokens: true
            ) == false
        )

        // Zero segments is silence or a skipped window, a different failure.
        #expect(
            Aggregated.shouldRetryWithoutPrompt(
                decodedSegmentCount: 0,
                emptyDecodedSegmentCount: 0,
                hasPromptTokens: true
            ) == false
        )

        // Without a prompt the defect cannot apply, so an empty window is real.
        #expect(
            Aggregated.shouldRetryWithoutPrompt(
                decodedSegmentCount: 6,
                emptyDecodedSegmentCount: 6,
                hasPromptTokens: false
            ) == false
        )
    }

    /// `<|startofprev|>` conditioning is now its own opt-in, separate from the
    /// acoustic aggregation it shipped with.
    @Test func promptContextIsOptInAndFailsClosedOnAnythingElse() {
        typealias Strategy = WhisperRecognitionWindowStrategyID
        #expect(Strategy.promptContextEnvironmentKey == "AISS_WHISPER_PROMPT_CONTEXT")
        #expect(Strategy.resolvedCarriesPromptContext(nil) == false)
        for off in ["0", "false", "no", "off", "", " ", "maybe", "aggregated_context_window"] {
            #expect(Strategy.resolvedCarriesPromptContext(off) == false)
        }
        for on in ["1", "true", "yes", "on", "ON", " 1 "] {
            #expect(Strategy.resolvedCarriesPromptContext(on))
        }
        // Independent of the aggregation switch: turning aggregation on must
        // not turn prompt conditioning on with it.
        #expect(Strategy.resolvedProductionStrategy("1") == .aggregatedContextWindow)
        #expect(Strategy.resolvedCarriesPromptContext("1"))
        #expect(Strategy.resolvedCarriesPromptContext(nil) == false)
    }

    // MARK: - T3 publisher regression (WhisperKit-free DTO seam)

    private static func plan(
        decodeWindowCount: Int = 1,
        publishWindowsPerDecodeWindow: Int = 22,
        publishWindowLength: TimeInterval = 8
    ) -> WhisperRecognitionProgressivePlan {
        let duration = TimeInterval(decodeWindowCount * publishWindowsPerDecodeWindow)
            * publishWindowLength
        return WhisperRecognitionProgressivePlanner.plan(
            duration: duration,
            windowDuration: publishWindowLength,
            performanceProfile: WhisperRecognitionPerformanceProfile(
                deviceTier: .high,
                transcriptionWorkerCount: 4,
                stagePublishMinimumInterval: 0.25,
                firstProofClipLimit: 60,
                firstStableWindowDuration: publishWindowLength,
                keepsPlaybackLaneIndependent: true,
                batchesDraftSubtitlePublishes: false
            ),
            windowStrategy: .aggregatedContextWindow,
            vadWindowPolicy: .disabled
        )
    }

    private static func makePublisher(
        plan: WhisperRecognitionProgressivePlan
    ) -> (
        publisher: WhisperRecognitionAggregatedDecodePublisher,
        stream: AsyncThrowingStream<WhisperRecognitionProgressiveSnapshotPacket, Error>,
        continuation: AsyncThrowingStream<
            WhisperRecognitionProgressiveSnapshotPacket, Error
        >.Continuation
    ) {
        let (stream, continuation) = AsyncThrowingStream<
            WhisperRecognitionProgressiveSnapshotPacket, Error
        >.makeStream()
        let publisher = WhisperRecognitionAggregatedDecodePublisher(
            jobID: UUID(),
            plan: plan,
            packagingProfile: .forLanguageTag("en-US"),
            localeIdentifier: "en-US",
            mediaDuration: plan.windows.last?.timeRange.end ?? 0,
            clipAudioCacheElapsed: 0,
            vadElapsed: 0,
            audioPreprocessingMetrics: nil,
            continuation: continuation
        )
        return (publisher, stream, continuation)
    }

    /// One empty-text lump segment per 30s acoustic window is exactly what the
    /// 660 device run recorded. It must publish no rows, and it must produce
    /// exactly one decode-window record that says so.
    @Test func emptyTextSegmentsPublishNoRowsAndAreReportedOnce() async {
        let plan = Self.plan()
        guard let decodeWindow = plan.decodeWindows.first else {
            Issue.record("planner produced no decode window")
            return
        }
        let (publisher, stream, continuation) = Self.makePublisher(plan: plan)
        publisher.beginDecodeWindow(
            decodeWindow,
            isFinalDecodeWindow: true,
            startedAt: 0,
            extractionElapsed: 0.45,
            governorState: .idle,
            governorDecision: WhisperRecognitionResourceGovernorDecision(
                profile: .balancedFirstProof,
                policyID: "standard",
                isThrottled: false
            ),
            promptContextCharacterCount: 62,
            promptTokenCount: 37
        )

        // Six 30s windows, each returning one segment with no text and no word
        // tokens — the `SegmentSeeker` lump-segment shape.
        var empties: [WhisperRecognitionDecodedSegment] = []
        for index in 0..<6 {
            empties.append(
                WhisperRecognitionDecodedSegment(
                    start: TimeInterval(index) * 30,
                    end: TimeInterval(index + 1) * 30,
                    text: "",
                    wordTokenCount: 0
                )
            )
        }
        publisher.ingestDiscoveredSegments(empties)

        let sample = publisher.finishDecodeWindow(
            segments: empties,
            timings: WhisperRecognitionDecodeTimings(
                encodingRunCount: 7,
                decodingLoopCount: 21,
                decodingFallbackCount: 0,
                inputAudioSeconds: 182
            ),
            transcriptionElapsed: 1.2,
            timestampRulesFilterActive: false,
            promptRetryUsed: false
        )

        #expect(sample.decodedSegmentCount == 6)
        #expect(sample.emptyDecodedSegmentCount == 6)
        #expect(sample.nonEmptyDecodedSegmentCount == 0)
        #expect(sample.publishedRowCount == 0)
        #expect(sample.firstSegmentWordTokenCount == 0)
        #expect(sample.promptTokenCount == 37)
        // Three decoder passes per acoustic window is the abort signature.
        #expect(sample.decoderLoopsPerEncoderWindow == 3)

        // Not one row reached the timeline, on any published snapshot.
        continuation.finish()
        var packetCount = 0
        var maximumRowCount = 0
        do {
            for try await packet in stream {
                packetCount += 1
                maximumRowCount = max(maximumRowCount, packet.snapshot.rows.count)
            }
        } catch {
            Issue.record("publisher stream failed: \(error)")
        }
        #expect(packetCount == decodeWindow.publishWindows.count)
        #expect(maximumRowCount == 0)
    }

    /// The healthy path still publishes, and the same record proves it.
    @Test func decodedTextPublishesRowsAndTheRecordShowsANonEmptyWindow() async {
        let plan = Self.plan()
        guard let decodeWindow = plan.decodeWindows.first else {
            Issue.record("planner produced no decode window")
            return
        }
        let (publisher, _, _) = Self.makePublisher(plan: plan)
        publisher.beginDecodeWindow(
            decodeWindow,
            isFinalDecodeWindow: true,
            startedAt: 0,
            extractionElapsed: 0.05,
            governorState: .idle,
            governorDecision: WhisperRecognitionResourceGovernorDecision(
                profile: .balancedFirstProof,
                policyID: "standard",
                isThrottled: false
            ),
            promptContextCharacterCount: 0,
            promptTokenCount: 0
        )

        let spoken = [
            WhisperRecognitionDecodedSegment(
                start: 0,
                end: 4,
                text: "the first sentence",
                averageLogProbability: -0.2,
                noSpeechProbability: 0.05,
                wordTokenCount: 3
            ),
            WhisperRecognitionDecodedSegment(
                start: 4,
                end: 9,
                text: "and the second one",
                averageLogProbability: -0.25,
                noSpeechProbability: 0.05,
                wordTokenCount: 4
            )
        ]
        publisher.ingestDiscoveredSegments(spoken)
        let sample = publisher.finishDecodeWindow(
            segments: spoken,
            timings: WhisperRecognitionDecodeTimings(
                encodingRunCount: 1,
                decodingLoopCount: 87,
                decodingFallbackCount: 0,
                inputAudioSeconds: 11
            ),
            transcriptionElapsed: 1.58
        )

        #expect(sample.decodedSegmentCount == 2)
        #expect(sample.emptyDecodedSegmentCount == 0)
        #expect(sample.nonEmptyDecodedSegmentCount == 2)
        #expect(sample.publishedRowCount >= 2)
        #expect(sample.firstSegmentWordTokenCount == 3)
        // 87 forward passes for one acoustic window is a real decode.
        #expect((sample.decoderLoopsPerEncoderWindow ?? 0) > 20)
    }

    /// The retry has to leave the publisher able to accept the second pass:
    /// nothing may stay completed, and `decodedThrough` must go back.
    @Test func rewindLetsARetriedDecodeWindowPublishTheRowsTheFirstPassLost() async {
        let plan = Self.plan()
        guard let decodeWindow = plan.decodeWindows.first else {
            Issue.record("planner produced no decode window")
            return
        }
        let (publisher, _, _) = Self.makePublisher(plan: plan)
        publisher.beginDecodeWindow(
            decodeWindow,
            isFinalDecodeWindow: true,
            startedAt: 0,
            extractionElapsed: 0.45,
            governorState: .idle,
            governorDecision: WhisperRecognitionResourceGovernorDecision(
                profile: .balancedFirstProof,
                policyID: "standard",
                isThrottled: false
            ),
            promptContextCharacterCount: 62,
            promptTokenCount: 37
        )

        let empties = (0..<6).map { index in
            WhisperRecognitionDecodedSegment(
                start: TimeInterval(index) * 30,
                end: TimeInterval(index + 1) * 30,
                text: ""
            )
        }
        publisher.ingestDiscoveredSegments(empties)

        #expect(
            WhisperRecognitionAggregatedDecodePolicy.shouldRetryWithoutPrompt(
                decodedSegmentCount: empties.count,
                emptyDecodedSegmentCount: empties.filter { !$0.hasText }.count,
                hasPromptTokens: true
            )
        )
        publisher.rewindDecodeWindowForPromptRetry()

        let retried = [
            WhisperRecognitionDecodedSegment(
                start: 1,
                end: 5,
                text: "recovered by the unprompted retry",
                averageLogProbability: -0.2,
                noSpeechProbability: 0.05,
                wordTokenCount: 5
            )
        ]
        publisher.ingestDiscoveredSegments(retried)
        let sample = publisher.finishDecodeWindow(
            segments: retried,
            timings: nil,
            transcriptionElapsed: 2.6,
            timestampRulesFilterActive: false,
            promptRetryUsed: true
        )

        // The rewind cleared the first pass's accounting entirely.
        #expect(sample.decodedSegmentCount == 1)
        #expect(sample.emptyDecodedSegmentCount == 0)
        #expect(sample.publishedRowCount >= 1)
        #expect(sample.promptRetryUsed)
        #expect(sample.firstSegmentWordTokenCount == 5)
    }

    // MARK: - T4 decode-window record / slice arithmetic

    @Test func decodeWindowRecordCarriesEveryFieldTheNextDeviceRunJudgesOn() {
        let starved = WhisperAggregatedDecodeWindowSample(
            decodeWindowSequence: 2,
            decodeWindowStart: 5,
            decodeWindowEnd: 187,
            publishWindowCount: 22,
            promptTokenCount: 37,
            promptContextCharacterCount: 62,
            timestampRulesFilterActive: false,
            promptRetryUsed: false,
            decodedSegmentCount: 6,
            emptyDecodedSegmentCount: 6,
            discardedOverlapCueCount: 0,
            firstSegmentWordTokenCount: 0,
            publishedRowCount: 0,
            transcriptionElapsed: 1.2,
            whisperEncodingRunCount: 7,
            whisperDecodingLoopCount: 21,
            whisperDecodingFallbackCount: 0,
            whisperInputAudioSeconds: 181
        )
        let fields = starved.automationFields
        #expect(fields["decode_window_sequence"] == .int(2))
        #expect(fields["decode_window_sec"] == .double(182))
        #expect(fields["publish_window_count"] == .int(22))
        #expect(fields["prompt_token_count"] == .int(37))
        #expect(fields["timestamp_rules_filter_active"] == .bool(false))
        #expect(fields["prompt_retry_used"] == .bool(false))
        #expect(fields["decoded_segment_count"] == .int(6))
        #expect(fields["empty_decoded_segment_count"] == .int(6))
        #expect(fields["nonempty_decoded_segment_count"] == .int(0))
        #expect(fields["first_segment_word_token_count"] == .int(0))
        #expect(fields["published_row_count"] == .int(0))
        #expect(fields["whisper_encoding_run_count"] == .int(7))
        #expect(fields["whisper_decoding_loop_count"] == .int(21))
        #expect(fields["whisper_decoding_fallback_count"] == .int(0))
        #expect(fields["whisper_input_audio_sec"] == .double(181))
        // T4: the slice the decoder received against the slice we planned. The
        // 660 run lost a 30s acoustic window on two decode windows to a ~1s
        // shortfall, because WhisperKit stops `windowClipTime` short of the end.
        #expect(fields["whisper_input_audio_shortfall_sec"] == .double(1))
        #expect(fields["decoder_loops_per_encoder_window"] == .double(3))
        #expect(fields["status"] == .string("ok"))

        // Optional framework counters are omitted rather than logged as zero.
        let noTimings = WhisperAggregatedDecodeWindowSample(
            decodeWindowSequence: 1,
            decodeWindowStart: 0,
            decodeWindowEnd: 11,
            publishWindowCount: 1,
            promptTokenCount: 0,
            promptContextCharacterCount: 0,
            timestampRulesFilterActive: false,
            promptRetryUsed: false,
            decodedSegmentCount: 4,
            emptyDecodedSegmentCount: 0,
            discardedOverlapCueCount: 1,
            firstSegmentWordTokenCount: 6,
            publishedRowCount: 3,
            transcriptionElapsed: 1.58
        )
        #expect(noTimings.decoderLoopsPerEncoderWindow == nil)
        let sparse = noTimings.automationFields
        #expect(sparse["whisper_encoding_run_count"] == nil)
        #expect(sparse["whisper_input_audio_sec"] == nil)
        #expect(sparse["decoder_loops_per_encoder_window"] == nil)
        // The one unprompted decode window of the 660 run, as recorded.
        #expect(sparse["nonempty_decoded_segment_count"] == .int(4))
        #expect(sparse["discarded_overlap_cue_count"] == .int(1))
        #expect(sparse["published_row_count"] == .int(3))
    }

    @Test func decodeWindowRecordIsEmittedOncePerDecodeWindow() {
        let recorder = EventRecorder()
        let probe = WhisperAggregatedDecodeWindowProbe { event, fields in
            recorder.append(event, fields: fields)
        }
        let jobID = UUID()
        for sequence in 1...3 {
            probe.record(
                jobID: jobID,
                modelID: "large_multilingual",
                windowStrategy: WhisperRecognitionWindowStrategyID
                    .aggregatedContextWindow.rawValue,
                sample: WhisperAggregatedDecodeWindowSample(
                    decodeWindowSequence: sequence,
                    decodeWindowStart: TimeInterval(sequence) * 182,
                    decodeWindowEnd: TimeInterval(sequence + 1) * 182,
                    publishWindowCount: 22,
                    promptTokenCount: 0,
                    promptContextCharacterCount: 0,
                    timestampRulesFilterActive: false,
                    promptRetryUsed: false,
                    decodedSegmentCount: 6,
                    emptyDecodedSegmentCount: 0,
                    discardedOverlapCueCount: 0,
                    firstSegmentWordTokenCount: 9,
                    publishedRowCount: 12,
                    transcriptionElapsed: 24
                )
            )
        }
        let events = recorder.events
        #expect(events.count == 3)
        #expect(events.allSatisfy { $0.0 == "whisper_aggregated_decode_window_completed" })
        #expect(
            events.compactMap { $0.1["decode_window_sequence"] }
                == [.int(1), .int(2), .int(3)]
        )
        #expect(events.allSatisfy { $0.1["job_id"] == .string(jobID.uuidString) })
        #expect(events.allSatisfy { $0.1["model_id"] == .string("large_multilingual") })
    }

    /// T4: the extractor request for each decode window has to ask for exactly
    /// the planned slice. A shortfall here is what silently costs the tail
    /// acoustic window inside WhisperKit's seek loop.
    @Test func everyDecodeWindowRequestsExactlyItsPlannedAudioSlice() {
        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 1_692,
            windowDuration: 8,
            performanceProfile: WhisperRecognitionPerformanceProfile(
                deviceTier: .high,
                transcriptionWorkerCount: 4,
                stagePublishMinimumInterval: 0.25,
                firstProofClipLimit: 60,
                firstStableWindowDuration: 8,
                keepsPlaybackLaneIndependent: true,
                batchesDraftSubtitlePublishes: false
            ),
            windowStrategy: .aggregatedContextWindow,
            vadWindowPolicy: .disabled
        )
        #expect(plan.decodeWindows.isEmpty == false)
        var previousPublishEnd: TimeInterval = 0
        for decodeWindow in plan.decodeWindows {
            let request = WhisperRecognitionAudioExtractionRequest(
                sourceMediaURL: URL(fileURLWithPath: "/dev/null"),
                outputDirectory: URL(fileURLWithPath: "/tmp"),
                maximumDuration: decodeWindow.decodeRange.duration,
                startTime: decodeWindow.decodeRange.start,
                preprocessingMode: .filterOff
            )
            #expect(request.startTime == decodeWindow.decodeRange.start)
            #expect(request.maximumDuration == decodeWindow.decodeRange.duration)
            // The slice always covers the publish range plus the hysteresis
            // bands, never less.
            #expect(request.startTime <= decodeWindow.publishRange.start)
            #expect(
                request.startTime + (request.maximumDuration ?? 0)
                    >= decodeWindow.publishRange.end
            )
            // Publish ranges abut, so no media is requested twice for publishing.
            #expect(decodeWindow.publishRange.start == previousPublishEnd)
            previousPublishEnd = decodeWindow.publishRange.end
        }
        #expect(previousPublishEnd == plan.windows.last?.timeRange.end)
    }
}
