import Foundation
import Testing
@testable import Taption

#if canImport(Speech)
import Speech
#endif

/// Long-form context starvation fix.
///
/// The 2026-07-28 device probe on the owner's 1735s media recorded 213 windows,
/// 208 of them exactly 8.0s, abutting, `overlap_sec: 0`, and 386 of ~927 kept
/// cues touching a window boundary. That 8s came from the *publish* cadence
/// (`performanceProfile.firstStableWindowDuration`) being handed to the planner
/// as the decode window length, so Whisper decoded 8s slices of a 30s-receptive
/// field model with no context on either side.
///
/// These tests pin the separation of the two concepts.
struct WhisperRecognitionAggregatedDecodeTests {
    /// The exact device configuration: high tier, `large_multilingual`'s
    /// accuracy-first live window of 8s, 1735s of media.
    private static func deviceProfile() -> WhisperRecognitionPerformanceProfile {
        WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 60,
            firstStableWindowDuration: 8,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: false
        )
    }

    private static func plan(
        strategy: WhisperRecognitionWindowStrategyID,
        duration: TimeInterval = 1_735,
        windowDuration: TimeInterval = 8,
        profile: WhisperRecognitionPerformanceProfile? = nil
    ) -> WhisperRecognitionProgressivePlan {
        WhisperRecognitionProgressivePlanner.plan(
            duration: duration,
            windowDuration: windowDuration,
            performanceProfile: profile ?? deviceProfile(),
            windowStrategy: strategy,
            vadWindowPolicy: .disabled
        )
    }

    // MARK: - Decode window vs publish window

    @Test func eightSecondPublishSlicesBecomeOneHundredEightySecondDecodeWindows() {
        let aggregated = Self.plan(strategy: .aggregatedContextWindow)
        let legacy = Self.plan(strategy: .adaptiveWindow)

        // The regression the owner reported: the legacy path decodes exactly the
        // publish slice, so the decoder never sees more than 8 seconds.
        #expect(legacy.effectiveWindowDuration == 8)
        #expect(legacy.decodeWindowDuration == 8)
        #expect(legacy.decodeOverlapDuration == 0)
        #expect(legacy.usesAggregatedDecodeContext == false)
        #expect(legacy.decodeWindows.count == legacy.windows.count)
        #expect(legacy.decodeWindows.allSatisfy { $0.decodeRange == $0.publishRange })

        // The fix: identical publish cadence, 180s of decode context.
        #expect(aggregated.effectiveWindowDuration == 8)
        #expect(aggregated.decodeWindowDuration == 180)
        #expect(aggregated.decodeOverlapDuration == 3)
        #expect(aggregated.usesAggregatedDecodeContext)
        #expect(aggregated.decodeWindows.count < aggregated.windows.count)
    }

    @Test func aggregationLeavesThePublishCadenceBitIdentical() {
        let aggregated = Self.plan(strategy: .aggregatedContextWindow)
        let legacy = Self.plan(strategy: .adaptiveWindow)

        // Same number of publish windows over the same ranges: live subtitles
        // still appear on exactly the old schedule.
        #expect(aggregated.windows.map(\.timeRange) == legacy.windows.map(\.timeRange))
        #expect(aggregated.windows.map(\.sequence) == legacy.windows.map(\.sequence))
        #expect(aggregated.firstStableWindowDuration == legacy.firstStableWindowDuration)
        #expect(aggregated.publishMinimumInterval == legacy.publishMinimumInterval)
    }

    @Test func decodeWindowsOwnEveryPublishWindowExactlyOnce() {
        let plan = Self.plan(strategy: .aggregatedContextWindow)

        let ownedWindowIDs = plan.decodeWindows.flatMap { $0.publishWindows.map(\.id) }
        #expect(ownedWindowIDs == plan.windows.map(\.id))
        #expect(Set(ownedWindowIDs).count == plan.windows.count)

        // Publish ranges abut with no gap and no overlap, which is what makes
        // duplicate-free merging structural rather than a heuristic.
        var expectedStart: TimeInterval = 0
        for decodeWindow in plan.decodeWindows {
            #expect(decodeWindow.publishRange.start == expectedStart)
            expectedStart = decodeWindow.publishRange.end
        }
        #expect(expectedStart == plan.windows.last?.timeRange.end)
    }

    @Test func decodeWindowsCarryHysteresisOverlapOnBothSidesExceptTheEdges() {
        let plan = Self.plan(strategy: .aggregatedContextWindow)
        let overlap = plan.decodeOverlapDuration

        for (index, decodeWindow) in plan.decodeWindows.enumerated() {
            #expect(decodeWindow.decodeRange.start <= decodeWindow.publishRange.start)
            #expect(decodeWindow.decodeRange.end >= decodeWindow.publishRange.end)
            #expect(decodeWindow.publishRange.duration <= plan.decodeWindowDuration)
            if index == 0 {
                // Fast-first-paint window: decodes exactly what it publishes.
                #expect(decodeWindow.publishWindows.count == 1)
                #expect(decodeWindow.leadingOverlap == 0)
            } else {
                #expect(decodeWindow.leadingOverlap == overlap)
            }
        }
        // The trailing band must exceed WhisperKit's `windowClipTime` (1.0s),
        // which stops its internal seek loop that far short of the clip end.
        #expect(overlap > 1.0)
        #expect(plan.decodeWindows.dropLast().allSatisfy { $0.trailingOverlap == overlap })
        #expect(plan.decodeWindows.last?.trailingOverlap == 0)
    }

    @Test func decodeWindowTargetFollowsDeviceTierAndNeverShrinksBelowPublishWindow() {
        for (tier, expected) in [
            (DevicePerformanceTier.high, 180.0),
            (DevicePerformanceTier.medium, 120.0),
            (DevicePerformanceTier.low, 60.0)
        ] {
            let profile = WhisperRecognitionPerformanceProfile(
                deviceTier: tier,
                transcriptionWorkerCount: 2,
                stagePublishMinimumInterval: 0.35,
                firstProofClipLimit: 60,
                firstStableWindowDuration: 8,
                keepsPlaybackLaneIndependent: true,
                batchesDraftSubtitlePublishes: false
            )
            let plan = Self.plan(
                strategy: .aggregatedContextWindow,
                profile: profile
            )
            #expect(plan.decodeWindowDuration == expected)
            #expect(plan.decodeWindowDuration >= plan.effectiveWindowDuration)
        }
    }

    @Test func shortMediaNeverAggregatesBeyondItsOwnDuration() {
        let plan = Self.plan(strategy: .aggregatedContextWindow, duration: 20)
        #expect(plan.decodeWindowDuration == 20)
        #expect(plan.decodeWindows.allSatisfy { $0.decodeRange.end <= 20 })
        #expect(plan.decodeWindows.allSatisfy { $0.decodeRange.start >= 0 })
    }

    @Test func vadSilenceGapsBreakDecodeWindowsInsteadOfBeingDecoded() {
        let profile = Self.deviceProfile()
        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 600,
            windowDuration: 8,
            performanceProfile: profile,
            windowStrategy: .aggregatedContextWindow,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0, end: 40),
                // Five minutes of silence: grouping across it would hand the
                // decoder minutes of VAD-rejected audio.
                RecognitionTimeRange(start: 340, end: 380)
            ],
            vadWindowPolicy: .overlapMerge
        )

        #expect(plan.decodeWindows.count >= 2)
        for decodeWindow in plan.decodeWindows {
            // No decode window may span the silence.
            #expect(decodeWindow.decodeRange.duration <= plan.decodeWindowDuration + 2 * plan.decodeOverlapDuration)
        }
        let spansSilence = plan.decodeWindows.contains {
            $0.publishRange.start < 100 && $0.publishRange.end > 300
        }
        #expect(spansSilence == false)
    }

    @Test func decodedFalseSilenceCueHasOneOwnerAndSurvivesFinalization() throws {
        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 200, windowDuration: 8, performanceProfile: Self.deviceProfile(),
            windowStrategy: .aggregatedContextWindow,
            vadSpeechRanges: [
                .init(start: 0, end: 34.217517), .init(start: 40.8388, end: 60),
                .init(start: 64, end: 85), .init(start: 150, end: 180)
            ], vadWindowPolicy: .overlapMerge
        )
        var coordinator = WhisperRecognitionProgressiveDraftCoordinator()
        // A packet in a VAD gap used to be lost. The ordinary neighbouring
        // packet is a control: accepting context must preserve existing speech.
        for window in plan.decodeWindows {
            let packets = [(36.0, 36.4, "quiet greeting"), (61.6, 61.8, "ordinary word")]
                .filter { window.decodeRange.start <= $0.0 && $0.1 <= window.decodeRange.end }
                .map { start, end, text in
                    RecognitionDraftSubtitlePacket(
                        id: UUID(), jobID: plan.jobID, windowID: window.id,
                        start: start, end: end, text: text, speakerID: nil,
                        confidence: 0.9, isStable: false, sequence: 1
                    )
                }
            let owned = WhisperRecognitionAggregatedDecodePolicy.ownership(
                of: packets, decodeWindow: window,
                isFinalDecodeWindow: window.sequence == plan.decodeWindows.count
            )
            for packet in owned.owned { _ = coordinator.applyDraftPacket(packet) }
            for part in window.publishWindows {
                _ = coordinator.completeWindow(part, jobID: plan.jobID)
            }
        }
        let final = coordinator.finalizedSegments(sourceLabel: "fixture")
        #expect(final.map(\.text) == ["quiet greeting", "ordinary word"])
        #expect(final.map(\.start) == [36.0, 61.6])
        #expect(final.map(\.end) == [36.4, 61.8])
    }

    @Test func nonAggregatingStrategiesKeepTheOneDecodePerPublishWindowPlan() {
        for strategy in [
            WhisperRecognitionWindowStrategyID.wholeFile,
            .window180Seconds,
            .window600Seconds,
            .adaptiveWindow
        ] {
            let plan = Self.plan(strategy: strategy, windowDuration: strategy.defaultWindowDuration)
            #expect(plan.usesAggregatedDecodeContext == false)
            #expect(plan.decodeOverlapDuration == 0)
            #expect(plan.decodeWindows.count == plan.windows.count)
            for (decodeWindow, publishWindow) in zip(plan.decodeWindows, plan.windows) {
                #expect(decodeWindow.decodeRange == publishWindow.timeRange)
                #expect(decodeWindow.publishRange == publishWindow.timeRange)
                #expect(decodeWindow.publishWindows == [publishWindow])
            }
        }
    }

    @Test func strategyIdentifierRoundTripsAndKeepsTheLegacyPathSelectable() {
        // 658 device A/B: aggregation produced 3 cues against legacy's 730 on
        // the same media, so the compiled default is the per-publish-window path.
        #expect(WhisperRecognitionWindowStrategyID.defaultStrategy == .adaptiveWindow)
        #expect(WhisperRecognitionWindowStrategyID.perPublishWindowDecodeStrategy == .adaptiveWindow)
        #expect(WhisperRecognitionWindowStrategyID.aggregatedDecodeStrategy == .aggregatedContextWindow)
        #expect(
            WhisperRecognitionWindowStrategyID.normalized("aggregated-context-window")
                == .aggregatedContextWindow
        )
        #expect(WhisperRecognitionWindowStrategyID.normalized("adaptive_window") == .adaptiveWindow)
        #expect(WhisperRecognitionWindowStrategyID.aggregatedContextWindow.aggregatesDecodeContext)
        #expect(WhisperRecognitionWindowStrategyID.adaptiveWindow.aggregatesDecodeContext == false)
        // The Apple measurement grid buckets on the default strategy's window
        // length; aggregation must not move it.
        #expect(WhisperRecognitionWindowStrategyID.defaultStrategy.defaultWindowDuration == 180)
    }

    @Test func rollbackFlagRestoresThePerPublishWindowDecodePathWithoutARebuild() {
        typealias Strategy = WhisperRecognitionWindowStrategyID
        #expect(Strategy.aggregatedDecodeEnvironmentKey == "AISS_WHISPER_AGGREGATED_DECODE")

        // Every kill-switch spelling used elsewhere in the app returns the
        // exact pre-aggregation behaviour, and so does anything unrecognized:
        // the flag is fail-closed onto the proven path.
        for off in ["0", "false", "no", "off", "OFF", " 0 ", "adaptive_window", "", "maybe"] {
            #expect(Strategy.resolvedProductionStrategy(off) == .adaptiveWindow)
            #expect(Strategy.resolvedProductionStrategy(off).aggregatesDecodeContext == false)
        }
    }

    /// The 2026-07-28 (658) device A/B contract: shipping builds decode one
    /// publish window at a time, and the long-context path only runs when the
    /// operator asks for it by name.
    @Test func aggregatedDecodeIsOptInSoAnUnsetEnvironmentShipsThePerPublishWindowPath() {
        typealias Strategy = WhisperRecognitionWindowStrategyID

        // Unset ⇒ legacy.
        #expect(Strategy.resolvedProductionStrategy(nil) == .adaptiveWindow)
        #expect(Strategy.resolvedProductionStrategy(nil).aggregatesDecodeContext == false)
        #expect(Strategy.resolvedProductionStrategy(nil) == Strategy.defaultStrategy)

        // `=1` (and its aliases) ⇒ aggregated, so the A/B lane stays reachable
        // without a rebuild.
        for on in ["1", "true", "yes", "on", "ON", " 1 ", "aggregated_context_window"] {
            #expect(Strategy.resolvedProductionStrategy(on) == .aggregatedContextWindow)
            #expect(Strategy.resolvedProductionStrategy(on).aggregatesDecodeContext)
        }

        // The planner the compiled default reaches is the unaggregated one.
        let plan = Self.plan(strategy: Strategy.defaultStrategy)
        #expect(plan.usesAggregatedDecodeContext == false)
        #expect(plan.decodeWindows.count == plan.windows.count)
        #expect(plan.decodeOverlapDuration == 0)
    }

    // MARK: - Prompted decode must not abort at the first token

    /// The 658 zero-cue defect, pinned at the option that caused it.
    ///
    /// WhisperKit evaluates `firstTokenLogProbThreshold` at
    /// `tokenIndex == prefilledIndex`. With `promptTokens` set, that index holds
    /// the forced `<|startofprev|>` token, so the value tested is the model's
    /// guess at the first word of the carried transcript — routinely under the
    /// `-1.5` default. The decoder then breaks out after one forward pass, burns
    /// every temperature fallback the same way, and returns one empty segment
    /// per 30s window. On the owner's iPad that turned 730 cues into 3.
    @Test func promptedDecodeWindowsDisableTheFirstTokenStopThatSilencedThem() {
        typealias Policy = WhisperRecognitionPromptContextPolicy

        #expect(Policy.whisperKitDefaultFirstTokenLogProbThreshold == -1.5)
        #expect(Policy.firstTokenLogProbThreshold(hasPromptTokens: true) == nil)
        #expect(
            Policy.firstTokenLogProbThreshold(hasPromptTokens: false)
                == Policy.whisperKitDefaultFirstTokenLogProbThreshold
        )

        // The options the progressive runtime actually hands to the decoder.
        let prompted = WhisperKitRecognitionRuntime.progressiveDecodingOptionAudit(
            languageCode: "ko",
            workerCount: 4,
            promptTokens: [11, 22, 33]
        )
        #expect(prompted.promptTokenCount == 3)
        #expect(prompted.usePrefillPrompt)
        #expect(prompted.firstTokenLogProbThreshold == nil)

        // Unprompted windows keep WhisperKit's shipped guard: the first decode
        // window of the 658 run was the one window that still produced cues.
        let unprompted = WhisperKitRecognitionRuntime.progressiveDecodingOptionAudit(
            languageCode: "ko",
            workerCount: 4,
            promptTokens: nil
        )
        #expect(unprompted.promptTokenCount == 0)
        #expect(unprompted.firstTokenLogProbThreshold == -1.5)

        // An empty glossary/context is not a prompt.
        let empty = WhisperKitRecognitionRuntime.progressiveDecodingOptionAudit(
            languageCode: "en",
            workerCount: 2,
            promptTokens: []
        )
        #expect(empty.promptTokenCount == 0)
        #expect(empty.firstTokenLogProbThreshold == -1.5)

        // Only that one guard moves. Every other quality gate — and the
        // timestamp emission the segment seeker depends on — is untouched, so
        // hallucination filtering is not being traded away for cues.
        for audit in [prompted, unprompted, empty] {
            #expect(audit.logProbThreshold == -1.0)
            #expect(audit.compressionRatioThreshold == 2.4)
            #expect(audit.noSpeechThreshold == 0.6)
            #expect(audit.withoutTimestamps == false)
            #expect(audit.concurrentWorkerCount >= 1)
        }
    }

    /// The diagnostic fields the next device cycle needs to confirm the fix
    /// without reading framework source again.
    @Test func decodeWindowDiagnosticsSeparateAnEmptyDecoderFromDiscardedCues() {
        let starved = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.45,
            transcriptionElapsed: 1.2,
            packagingElapsed: 0,
            windowElapsed: 1.2,
            whisperEncodingRunCount: 7,
            whisperDecodingLoopCount: 42,
            whisperDecodingFallbackCount: 5,
            whisperInputAudioSeconds: 182,
            decodedSegmentCount: 7,
            emptyDecodedSegmentCount: 7,
            discardedOverlapCueCount: 0,
            decodeWindowDuration: 182
        )
        // Seven encoder runs over 182 delivered seconds proves the slice
        // reached the decoder at full length; six decoder passes per encoder run
        // with every fallback burned is the abort signature.
        #expect(starved.whisperEncodingRunCount == 7)
        #expect(starved.whisperInputAudioSeconds == 182)
        #expect(starved.whisperDecodingFallbackCount == 5)
        #expect(starved.emptyDecodedSegmentCount == starved.decodedSegmentCount)
        #expect(starved.discardedOverlapCueCount == 0)

        // Non-finite and negative framework counters are dropped, never logged raw.
        #expect(WhisperKitRecognitionRuntime.decodeCounter(nil) == nil)
        #expect(WhisperKitRecognitionRuntime.decodeCounter(.nan) == nil)
        #expect(WhisperKitRecognitionRuntime.decodeCounter(-3) == nil)
        #expect(WhisperKitRecognitionRuntime.decodeCounter(6) == 6)

        let defaults = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.04,
            transcriptionElapsed: 1.3,
            packagingElapsed: 0,
            windowElapsed: 1.4
        )
        #expect(defaults.whisperEncodingRunCount == nil)
        #expect(defaults.whisperDecodingLoopCount == nil)
        #expect(defaults.whisperInputAudioSeconds == nil)
        #expect(defaults.decodedSegmentCount == 0)
        #expect(defaults.emptyDecodedSegmentCount == 0)
        #expect(defaults.discardedOverlapCueCount == 0)
    }

    // MARK: - Overlap merge equivalence

    private static func packet(
        start: TimeInterval,
        end: TimeInterval,
        text: String
    ) -> RecognitionDraftSubtitlePacket {
        RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: UUID(),
            windowID: UUID(),
            start: start,
            end: end,
            text: text,
            isStable: false,
            sequence: 1
        )
    }

    private static func decodeWindow(
        publish: ClosedRange<TimeInterval>,
        overlap: TimeInterval,
        publishWindowLength: TimeInterval = 8
    ) -> WhisperRecognitionDecodeWindow {
        var windows: [WhisperRecognitionProgressiveWindow] = []
        var start = publish.lowerBound
        var sequence = 1
        while start < publish.upperBound {
            let end = min(publish.upperBound, start + publishWindowLength)
            windows.append(
                WhisperRecognitionProgressiveWindow(
                    id: UUID(),
                    timeRange: RecognitionTimeRange(start: start, end: end),
                    sequence: sequence
                )
            )
            sequence += 1
            start = end
        }
        return WhisperRecognitionDecodeWindow(
            id: UUID(),
            sequence: 1,
            decodeRange: RecognitionTimeRange(
                start: max(0, publish.lowerBound - overlap),
                end: publish.upperBound + overlap
            ),
            publishRange: RecognitionTimeRange(
                start: publish.lowerBound,
                end: publish.upperBound
            ),
            publishWindows: windows
        )
    }

    @Test func overlapCuesAreDiscardedSoNeighbouringDecodeWindowsCannotDuplicate() {
        let overlap: TimeInterval = 3
        let first = Self.decodeWindow(publish: 0...180, overlap: overlap)
        let second = Self.decodeWindow(publish: 180...360, overlap: overlap)

        // The same sentence sits on the seam and is decoded by both windows.
        let seamCue = (start: 178.0, end: 181.0, text: "sentence across the seam")
        let firstOwnership = WhisperRecognitionAggregatedDecodePolicy.ownership(
            of: [
                Self.packet(start: 100, end: 104, text: "inside first"),
                Self.packet(start: seamCue.start, end: seamCue.end, text: seamCue.text),
                Self.packet(start: 181.5, end: 182.5, text: "lead-out only")
            ],
            decodeWindow: first,
            isFinalDecodeWindow: false
        )
        let secondOwnership = WhisperRecognitionAggregatedDecodePolicy.ownership(
            of: [
                Self.packet(start: 177.5, end: 178.5, text: "lead-in only"),
                Self.packet(start: seamCue.start, end: seamCue.end, text: seamCue.text),
                Self.packet(start: 200, end: 204, text: "inside second")
            ],
            decodeWindow: second,
            isFinalDecodeWindow: true
        )

        // The seam cue's midpoint (179.5) is inside the first window, so exactly
        // one of the two windows keeps it.
        #expect(firstOwnership.owned.map(\.text) == ["inside first", seamCue.text])
        #expect(secondOwnership.owned.map(\.text) == ["inside second"])
        #expect(firstOwnership.discardedOverlapCueCount == 1)
        #expect(secondOwnership.discardedOverlapCueCount == 2)

        let allOwned = firstOwnership.owned.map(\.text) + secondOwnership.owned.map(\.text)
        #expect(Set(allOwned).count == allOwned.count)
    }

    @Test func theFinalDecodeWindowKeepsACueEndingExactlyOnItsClosingEdge() {
        let window = Self.decodeWindow(publish: 0...16, overlap: 3)
        let closing = Self.packet(start: 14, end: 18, text: "last words")

        let interior = WhisperRecognitionAggregatedDecodePolicy.ownership(
            of: [closing],
            decodeWindow: window,
            isFinalDecodeWindow: false
        )
        let final = WhisperRecognitionAggregatedDecodePolicy.ownership(
            of: [closing],
            decodeWindow: window,
            isFinalDecodeWindow: true
        )
        #expect(interior.owned.isEmpty)
        #expect(final.owned.count == 1)
        #expect(final.decodedThrough == 18)
    }

    @Test func publishWindowsCompleteOnlyOnceTheDecoderHasPassedThem() {
        let window = Self.decodeWindow(publish: 0...24, overlap: 3)
        let ids = window.publishWindows.map(\.id)
        #expect(window.publishWindows.count == 3)

        let none = WhisperRecognitionAggregatedDecodePolicy.completablePublishWindows(
            in: window,
            decodedThrough: 5,
            completedWindowIDs: []
        )
        #expect(none.isEmpty)

        let two = WhisperRecognitionAggregatedDecodePolicy.completablePublishWindows(
            in: window,
            decodedThrough: 17,
            completedWindowIDs: []
        )
        #expect(two.map(\.id) == [ids[0], ids[1]])

        let remaining = WhisperRecognitionAggregatedDecodePolicy.completablePublishWindows(
            in: window,
            decodedThrough: 24,
            completedWindowIDs: [ids[0], ids[1]]
        )
        #expect(remaining.map(\.id) == [ids[2]])
    }

    // MARK: - Previous-window prompt conditioning

    private static func row(
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        confidence: Double? = 0.9,
        state: WhisperRecognitionDraftState = .stableDraft
    ) -> WhisperRecognitionDraftRow {
        WhisperRecognitionDraftRow(
            id: UUID(),
            start: start,
            end: end,
            text: text,
            confidence: confidence,
            state: state,
            sourceWindowID: nil
        )
    }

    @Test func promptContextCarriesOnlyTheTailAndStaysInsideTheLanguageBudget() {
        let rows = [
            Self.row(start: 0, end: 4, text: "opening sentence that is old news"),
            Self.row(start: 4, end: 8, text: "middle sentence"),
            Self.row(start: 8, end: 12, text: "final sentence before the seam")
        ]
        let context = WhisperRecognitionPromptContextPolicy.contextText(
            rows: rows,
            through: 12,
            language: "en",
            vadSpeechRanges: [RecognitionTimeRange(start: 0, end: 12)]
        )
        #expect(context?.hasSuffix("final sentence before the seam") == true)
        let budget = WhisperRecognitionPromptContextPolicy.contextCharacterBudget(forLanguage: "en")
        #expect((context?.count ?? 0) <= budget)
        // The runtime derives the language from the resolved locale identifier,
        // so a two-letter CJK code must hit the tighter budget — `ko-KR` reaching
        // the Latin budget would silently double the Korean prompt cost.
        #expect(WhisperRecognitionPromptContextPolicy.contextCharacterBudget(forLanguage: "ko-KR") < budget)
        #expect(WhisperRecognitionPromptContextPolicy.contextCharacterBudget(forLanguage: "ko") < budget)
        #expect(WhisperRecognitionPromptContextPolicy.contextCharacterBudget(forLanguage: "kor") < budget)
        #expect(WhisperRecognitionPromptContextPolicy.contextCharacterBudget(forLanguage: "ja") < budget)
    }

    @Test func promptContextNeverIncludesTextTheNextWindowWillDecodeItself() {
        let rows = [
            Self.row(start: 0, end: 4, text: "owned by this window"),
            Self.row(start: 178, end: 182, text: "straddles the seam")
        ]
        let context = WhisperRecognitionPromptContextPolicy.contextText(
            rows: rows,
            through: 180,
            language: "en",
            vadSpeechRanges: [RecognitionTimeRange(start: 0, end: 200)]
        )
        #expect(context == "owned by this window")
    }

    @Test func promptContextRejectsHallucinatedAndLowConfidenceTails() {
        let speech = [RecognitionTimeRange(start: 0, end: 10)]

        // R2: a row over silence never becomes model input.
        let hallucinated = WhisperRecognitionPromptContextPolicy.contextText(
            rows: [Self.row(start: 40, end: 44, text: "Thanks for watching.")],
            through: 60,
            language: "en",
            vadSpeechRanges: speech
        )
        #expect(hallucinated == nil)

        // R5 threshold: an unreliable tail is not worth conditioning on.
        let unsure = WhisperRecognitionPromptContextPolicy.contextText(
            rows: [Self.row(start: 0, end: 4, text: "maybe this", confidence: 0.2)],
            through: 10,
            language: "en",
            vadSpeechRanges: speech
        )
        #expect(unsure == nil)

        // A repetition loop would teach the next window to keep looping.
        let looping = WhisperRecognitionPromptContextPolicy.contextText(
            rows: [
                Self.row(start: 0, end: 2, text: "네 네 네 네"),
                Self.row(start: 2, end: 4, text: "네 네 네 네")
            ],
            through: 10,
            language: "ko",
            vadSpeechRanges: speech
        )
        #expect(looping == nil)
        #expect(WhisperRecognitionPromptContextPolicy.isDegenerateRepetition("a a a a a"))
        #expect(WhisperRecognitionPromptContextPolicy.isDegenerateRepetition("one two three four") == false)
    }

    @Test func promptContextFailsClosedWithoutSpeechEvidenceButKeepsConfidentRows() {
        // The R2 filter is fail-open with no VAD evidence, so the confidence
        // gate is the only thing left and it must still apply.
        let confident = WhisperRecognitionPromptContextPolicy.contextText(
            rows: [Self.row(start: 0, end: 4, text: "clear speech", confidence: 0.95)],
            through: 10,
            language: "en",
            vadSpeechRanges: []
        )
        #expect(confident == "clear speech")

        let empty = WhisperRecognitionPromptContextPolicy.contextText(
            rows: [],
            through: 10,
            language: "en",
            vadSpeechRanges: []
        )
        #expect(empty == nil)
    }

    @Test func combinedPromptStaysInsideWhisperKitsTokenBudgetAndKeepsTheGlossary() {
        // WhisperKit trims with `promptTokens.suffix((maxTokenContext / 2) - 1)`
        // where `maxTokenContext == 448 / 2`, so anything longer is silently cut.
        #expect(WhisperRecognitionPromptContextPolicy.maximumPromptTokenCount == 111)

        let glossary = Array(1...30)
        let context = Array(100...400)
        let combined = WhisperRecognitionPromptContextPolicy.combinedPromptTokens(
            contextTokens: context,
            vocabularyTokens: glossary
        )
        #expect(combined.count <= WhisperRecognitionPromptContextPolicy.maximumPromptTokenCount)
        // The glossary is the user's explicit instruction: it survives intact and
        // sits at the end, where WhisperKit's suffix trim cannot reach it.
        #expect(combined.suffix(glossary.count) == ArraySlice(glossary))
        // The context keeps its own tail (the words closest to the seam).
        #expect(combined.first != context.first)
        #expect(combined.dropLast(glossary.count).last == context.last)

        // A glossary alone behaves exactly as it did before this change.
        #expect(
            WhisperRecognitionPromptContextPolicy.combinedPromptTokens(
                contextTokens: [],
                vocabularyTokens: glossary
            ) == glossary
        )
        // An over-long glossary never lets context crowd it out.
        let hugeGlossary = Array(1...500)
        let crowded = WhisperRecognitionPromptContextPolicy.combinedPromptTokens(
            contextTokens: context,
            vocabularyTokens: hugeGlossary
        )
        #expect(crowded.count == WhisperRecognitionPromptContextPolicy.maximumPromptTokenCount)
        #expect(crowded == Array(hugeGlossary.suffix(WhisperRecognitionPromptContextPolicy.maximumPromptTokenCount)))
    }

    // MARK: - Probe separation

    @Test func probeRecordsDecodeAndPublishWindowLengthsSeparately() {
        let probe = STTWindowAccuracyProbe(emit: { _, _ in })
        let sample = probe.record(
            jobID: UUID(),
            engine: .whisper,
            modelID: "large_multilingual",
            windowStrategy: WhisperRecognitionWindowStrategyID.aggregatedContextWindow.rawValue,
            windowSource: .engineWindow,
            windowDurationSeconds: 8,
            vadWindowPolicy: "overlap_merge",
            plannedWindowCount: 217,
            window: STTWindowAccuracyProbeWindow(index: 3, start: 24, end: 32, overlapSeconds: 0),
            producedCues: [],
            mergedCues: [],
            mediaDurationSeconds: 1_735,
            decodeContext: STTWindowAccuracyProbeDecodeContext(
                decodeWindowSeconds: 186,
                decodeOverlapSeconds: 3,
                decodeWindowIndex: 1,
                promptContextCharacterCount: 96,
                promptTokenCount: 74
            )
        )

        let fields = sample.automationFields
        #expect(fields["publish_window_sec"] == .double(8))
        #expect(fields["decode_window_sec"] == .double(186))
        #expect(fields["decode_overlap_sec"] == .double(3))
        #expect(fields["decode_window_index"] == .int(1))
        #expect(fields["prompt_context_char_count"] == .int(96))
        #expect(fields["prompt_token_count"] == .int(74))
    }

    @Test func probeDecodeContextDefaultsDescribeTheUnaggregatedPath() {
        let context = STTWindowAccuracyProbeDecodeContext.unaggregated
        #expect(context.decodeWindowSeconds == 0)
        #expect(context.decodeOverlapSeconds == 0)
        #expect(context.promptContextCharacterCount == 0)
        // Negative and non-finite inputs are clamped, never logged raw.
        let clamped = STTWindowAccuracyProbeDecodeContext(
            decodeWindowSeconds: -5,
            decodeOverlapSeconds: .nan,
            decodeWindowIndex: -2,
            promptContextCharacterCount: -1,
            promptTokenCount: -1
        )
        #expect(clamped.decodeWindowSeconds == 0)
        #expect(clamped.decodeOverlapSeconds == 0)
        #expect(clamped.decodeWindowIndex == 0)
        #expect(clamped.promptContextCharacterCount == 0)
        #expect(clamped.promptTokenCount == 0)
    }

    @Test func runtimeMetricsExposeDecodeContextForTheAutomationLog() {
        let metrics = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.05,
            transcriptionElapsed: 34,
            packagingElapsed: 0.01,
            windowElapsed: 34.1,
            batchWindowCount: 22,
            decodeWindowDuration: 186,
            decodeOverlapDuration: 3,
            decodeWindowSequence: 2,
            promptContextCharacterCount: 96,
            promptTokenCount: 74
        )
        #expect(metrics.decodeWindowDuration == 186)
        #expect(metrics.decodeOverlapDuration == 3)
        #expect(metrics.decodeWindowSequence == 2)
        #expect(metrics.promptContextCharacterCount == 96)
        #expect(metrics.promptTokenCount == 74)

        // Defaults keep every existing call site describing the 1:1 path.
        let legacy = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.05,
            transcriptionElapsed: 1.5,
            packagingElapsed: 0.01,
            windowElapsed: 1.8
        )
        #expect(legacy.decodeWindowDuration == 0)
        #expect(legacy.promptContextCharacterCount == 0)
    }

    // MARK: - Apple confidence attribute

    #if canImport(Speech)
    @available(iOS 26.0, *)
    @Test func appleTranscriberRequestsConfidenceWithoutChangingTranscriptionOptions() throws {
        let base = SpeechTranscriber.Preset.timeIndexedTranscriptionWithAlternatives
        let resolved = AppleSpeechTranscriberRecognitionRuntime.recognitionPreset

        // Only the attribute set moves. `transcriptionOptions` ("options
        // relating to the text of the transcription") and `reportingOptions`
        // ("...the transcriber's result delivery") are copied verbatim, so the
        // recognized text cannot change.
        #expect(resolved.transcriptionOptions == base.transcriptionOptions)
        #expect(resolved.reportingOptions == base.reportingOptions)
        #expect(resolved.attributeOptions.contains(.transcriptionConfidence))
        #expect(resolved.attributeOptions.isSuperset(of: base.attributeOptions))
    }
    #endif
}
