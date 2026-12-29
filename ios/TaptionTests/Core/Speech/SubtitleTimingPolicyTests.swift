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
        id: UUID = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
        speaker: String? = nil,
        window: UUID? = nil
    ) -> RecognitionDraftSubtitlePacket {
        RecognitionDraftSubtitlePacket(
            id: id,
            jobID: jobID,
            windowID: window ?? windowID,
            start: start,
            end: end,
            text: text,
            speakerID: speaker,
            isStable: true,
            sequence: sequence
        )
    }

    private func context(
        policy: SubtitleTimingPolicy = .shippingDefault,
        languageTag: String? = "en-US",
        dlProfile: SubtitleDLTimingProfile? = nil,
        words: [SubtitleWordTiming] = [],
        speechRanges: [RecognitionTimeRange] = [],
        fps: Double? = nil,
        windowRange: RecognitionTimeRange = RecognitionTimeRange(start: 0, end: 60)
    ) -> SubtitleTimingRefinementContext {
        SubtitleTimingRefinementContext(
            policy: policy,
            languageTag: languageTag,
            dlTimingProfile: dlProfile,
            wordBoundaries: SubtitleWordBoundaryTable(wordTimings: words, policy: policy),
            speechEdges: SubtitleSpeechEdgeTable(speechRanges: speechRanges),
            framesPerSecond: fps,
            jobID: jobID,
            windowID: windowID,
            windowRange: windowRange
        )
    }

    private func dlProfile(
        minDuration: TimeInterval = 0.3,
        hardMaximumDuration: TimeInterval = 3.2,
        maxCPS: Double = 10
    ) -> SubtitleDLTimingProfile {
        SubtitleDLTimingProfile(
            profileID: "kor_dl",
            policyVersion: "test",
            sourceSHA256: String(repeating: "a", count: 64),
            hardMaxDurationMinSec: min(2.8, hardMaximumDuration),
            hardMaxDurationSec: hardMaximumDuration,
            minDurationSec: minDuration,
            maxCPS: maxCPS,
            wordGapBreakSec: 0.65,
            maximumGapBridgeSec: 5.0,
            gapBridgeDirection: .extendPreviousEnd,
            allowsSubtitleStartAdjustment: true,
            allowsSubtitleEndAdjustment: true,
            allowsSubtitleSpacingAdjustment: true,
            immutableCutAlignedEdges: true
        )
    }

    private func boundaryDLProvenance(
        strategyID: String = "fixture.boundary_dl",
        artifactSHA256: String = String(repeating: "b", count: 64),
        codeLicense: String = "MIT",
        modelLicense: String = "MIT"
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: "subtitle_boundary_dl",
            strategyID: strategyID,
            strategyVersion: "1",
            generatedByCommitSHA: "fixture",
            timingDomain: "canonical_integer_frames",
            sourceFPS: 30,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "subtitle_boundary_model",
                    engineID: "fixture.local_coreml",
                    engineVersion: "1",
                    modelID: "fixture-boundary",
                    modelVersion: "1",
                    artifactSHA256: artifactSHA256,
                    codeLicense: codeLicense,
                    modelLicense: modelLicense,
                    source: "app_bundle"
                )
            ],
            parameters: [
                SpeechAnalysisParameter(key: "offline", value: "true")
            ]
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
        // The identical-text merge lives entirely under the same switch.
        #expect(SubtitleTimingPolicy.disabled.mergesIdenticalAdjacentText == false)
        #expect(SubtitleTimingPolicy.disabled.identicalTextMergeMaximumGapSeconds == 0)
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
        #expect(policy.mergesIdenticalAdjacentText)
        #expect(policy.identicalTextMergeMaximumGapSeconds == 1.0)
        #expect(policy.identicalTextMergeFoldsCase)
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

    @Test func activeTimingStageUsesTheDLPayloadInsteadOfTheLoRAPackagingLimit() {
        let learned = dlProfile(minDuration: 0.8, hardMaximumDuration: 3.2, maxCPS: 20)
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(1.0, 1.1, "네")],
            profile: .genericInitial,
            context: context(languageTag: "ko-KR", dlProfile: learned)
        )

        #expect(abs((result.packets[0].end - result.packets[0].start) - 0.8) < 1e-9)
        #expect(result.metrics.minimumDurationRepairCount == 1)
        #expect(result.metrics.dlTimingProfileID == "kor_dl")
        #expect(result.metrics.dlTimingPolicyVersion == "test")
    }

    @Test func englishWithoutALearnedDLProfileKeepsDecoderSpeechCoverage() {
        let input = [
            packet(0.0, 0.8, "Welcome to Taption", sequence: 1, id: UUID()),
            packet(2.0, 2.8, "English captions", sequence: 2, id: UUID())
        ]

        for usesLoRA in [false, true] {
            let profile = WhisperSubtitlePackagingProfile.autoCaptionProfile(
                forLanguageTag: "en-US",
                usesLoRA: usesLoRA
            )
            #expect(profile == .genericInitial)
            #expect(SubtitleDLTimingProfile.forLanguageTag("en-US") == nil)
            for usesDL in [false, true] {
                let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
                    from: input,
                    profile: profile,
                    extendsForReadability: false,
                    bridgesShortGapsBeforeFinalization: false,
                    timing: usesDL
                        ? context(languageTag: "en-US", dlProfile: nil, fps: 30)
                        : .inactive
                )
                let frameRanges = result.packets.map {
                    [
                        FrameClockSync.frame(for: $0.start, fps: 30, mode: .nearest),
                        FrameClockSync.frame(for: $0.end, fps: 30, mode: .nearest)
                    ]
                }
                #expect(frameRanges == [[0, 24], [60, 84]])
                #expect(result.metrics.cpsRepairCount == 0)
            }
        }
    }

    @Test func learnedPoliciesAreEffectiveOnlyForLanguagesWithShippedArtifacts() {
        for languageTag in ["en-US", "ja-JP", "zh-Hans", "xx-ZZ"] {
            for requestedLoRA in [false, true] {
                for requestedDL in [false, true] {
                    let resolution = LearnedSubtitlePolicyResolution.resolve(
                        languageTag: languageTag,
                        requestedLoRA: requestedLoRA,
                        requestedDL: requestedDL
                    )
                    #expect(resolution.resolvedLanguage == "generic")
                    #expect(!resolution.effectiveLoRA)
                    #expect(!resolution.effectiveDL)
                    #expect(resolution.packagingProfile == .genericInitial)
                    #expect(resolution.dlTimingProfile == nil)
                    #expect(resolution.loraProfileID == nil)
                    #expect(resolution.dlProfileID == nil)
                    #expect(
                        resolution.loraStatus
                            == (requestedLoRA ? "no_learned_profile" : "not_requested")
                    )
                    #expect(
                        resolution.dlStatus
                            == (requestedDL ? "no_learned_profile" : "not_requested")
                    )
                }
            }
        }

        for languageTag in ["ko", "ko-KR", "kor", "korean"] {
            for requestedLoRA in [false, true] {
                for requestedDL in [false, true] {
                    let resolution = LearnedSubtitlePolicyResolution.resolve(
                        languageTag: languageTag,
                        requestedLoRA: requestedLoRA,
                        requestedDL: requestedDL
                    )
                    #expect(resolution.resolvedLanguage == "kor")
                    #expect(resolution.effectiveLoRA == requestedLoRA)
                    #expect(resolution.effectiveDL == requestedDL)
                    #expect(resolution.loraProfileID == "kor_lora")
                    #expect(resolution.dlProfileID == "kor_dl")
                    #expect(
                        resolution.loraStatus
                            == (requestedLoRA ? "applied" : "not_requested")
                    )
                    #expect(
                        resolution.dlStatus
                            == (requestedDL ? "applied" : "not_requested")
                    )
                    #expect(
                        resolution.packagingProfile
                            == (requestedLoRA ? .forLanguageTag(languageTag) : .genericInitial)
                    )
                    #expect((resolution.dlTimingProfile != nil) == requestedDL)
                }
            }
        }
    }

    @Test func automaticDetectedLanguageOverridesDeviceHintBeforeLearnedGates() {
        let resolution = LearnedSubtitlePolicyResolution.resolve(
            requestedLanguageTag: nil,
            deviceLanguageHint: "ko-KR",
            detectedLanguageTag: "en-US",
            languageIsPinned: false,
            requestedLoRA: true,
            requestedDL: true
        )

        #expect(resolution.hintLanguageTag == "ko-KR")
        #expect(resolution.detectedLanguageTag == "en-US")
        #expect(resolution.effectiveLanguageTag == "en-US")
        #expect(resolution.languageResolutionSource == "detected")
        #expect(resolution.resolvedLanguage == "generic")
        #expect(!resolution.effectiveLoRA)
        #expect(!resolution.effectiveDL)
        #expect(resolution.loraProfileID == nil)
        #expect(resolution.dlProfileID == nil)
    }

    @Test func automaticWithoutDetectionKeepsLearnedArtifactsFailClosed() {
        let resolution = LearnedSubtitlePolicyResolution.resolve(
            requestedLanguageTag: nil,
            deviceLanguageHint: "ko-KR",
            detectedLanguageTag: nil,
            languageIsPinned: false,
            requestedLoRA: true,
            requestedDL: true
        )

        #expect(resolution.effectiveLanguageTag == "und")
        #expect(resolution.languageResolutionSource == "detection_pending")
        #expect(!resolution.effectiveLoRA)
        #expect(!resolution.effectiveDL)
        #expect(resolution.loraStatus == "pending_language_detection")
        #expect(resolution.dlStatus == "pending_language_detection")
    }

    @Test func automaticUnsupportedDetectedLanguageDoesNotFallBackToKoreanArtifacts() {
        let resolution = LearnedSubtitlePolicyResolution.resolve(
            requestedLanguageTag: nil,
            deviceLanguageHint: "ko-KR",
            detectedLanguageTag: "sv",
            languageIsPinned: false,
            requestedLoRA: true,
            requestedDL: true
        )

        #expect(resolution.detectedLanguageTag == "sv")
        #expect(resolution.effectiveLanguageTag == "sv")
        #expect(resolution.languageResolutionSource == "detected")
        #expect(!resolution.effectiveLoRA)
        #expect(!resolution.effectiveDL)
        #expect(resolution.loraProfileID == nil)
        #expect(resolution.dlProfileID == nil)
    }

    @Test func explicitLanguagePinRemainsEffectiveBeforeLearnedGates() {
        let resolution = LearnedSubtitlePolicyResolution.resolve(
            requestedLanguageTag: "ko-KR",
            deviceLanguageHint: "en-US",
            detectedLanguageTag: "en-US",
            languageIsPinned: true,
            requestedLoRA: true,
            requestedDL: true
        )

        #expect(resolution.effectiveLanguageTag == "ko-KR")
        #expect(resolution.languageResolutionSource == "requested")
        #expect(resolution.resolvedLanguage == "kor")
        #expect(resolution.effectiveLoRA)
        #expect(resolution.effectiveDL)
        #expect(resolution.loraProfileID == "kor_lora")
        #expect(resolution.dlProfileID == "kor_dl")
    }

    @Test func directEnglishTranscriptionOutputSkipsLearnedReadabilityAndDL() {
        let output = WhisperRecognitionTranscriptionOutput(
            sourceLabel: "Whisper Device Proof",
            draftPackets: [packet(0, 0.8, "Welcome to Taption")],
            resolvedLocaleIdentifier: "en-US",
            realTimeFactor: nil
        )

        let segments = output.finalizedSegments(usesLoRA: true, usesDL: true)

        #expect(segments.count == 1)
        #expect(segments[0].start == 0)
        #expect(segments[0].end == 0.8)
        #expect(segments[0].text == "Welcome to Taption")
    }

    @Test func deviceProofPolicyFieldsMatchPersistedSubtitlePolicyProvenance() {
        let resolution = LearnedSubtitlePolicyResolution.resolve(
            languageTag: "en-US",
            requestedLoRA: true,
            requestedDL: true
        )
        let fields = WhisperDeviceProofPolicyFields.automationFields(
            resolution,
            usesWordVADRefinement: true
        )
        let provenance = SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
            resolution,
            usesWordVADRefinement: true
        )
        let parameters = Dictionary(
            uniqueKeysWithValues: provenance.parameters.map { ($0.key, $0.value) }
        )

        #expect(fields["auto_caption_lora_requested"] == .bool(resolution.requestedLoRA))
        #expect(fields["auto_caption_lora_effective"] == .bool(resolution.effectiveLoRA))
        #expect(fields["auto_caption_lora_status"] == .string(resolution.loraStatus))
        #expect(fields["auto_caption_lora_profile_id"] == .string(resolution.loraProfileID ?? ""))
        #expect(fields["auto_caption_dl_requested"] == .bool(resolution.requestedDL))
        #expect(fields["auto_caption_dl_effective"] == .bool(resolution.effectiveDL))
        #expect(fields["auto_caption_dl_status"] == .string(resolution.dlStatus))
        #expect(fields["auto_caption_dl_profile_id"] == .string(resolution.dlProfileID ?? ""))
        #expect(fields["auto_caption_policy_requested_language"] == .string(resolution.requestedLanguageTag))
        #expect(fields["auto_caption_policy_resolved_language"] == .string(resolution.resolvedLanguage))
        #expect(fields["auto_caption_word_vad_refinement"] == .bool(true))
        #expect(parameters["lora_requested"] == String(resolution.requestedLoRA))
        #expect(parameters["lora_effective"] == String(resolution.effectiveLoRA))
        #expect(parameters["lora_status"] == resolution.loraStatus)
        #expect(parameters["lora_profile_id"] == (resolution.loraProfileID ?? ""))
        #expect(parameters["dl_requested"] == String(resolution.requestedDL))
        #expect(parameters["dl_effective"] == String(resolution.effectiveDL))
        #expect(parameters["dl_status"] == resolution.dlStatus)
        #expect(parameters["dl_profile_id"] == (resolution.dlProfileID ?? ""))
        #expect(parameters["requested_language"] == resolution.requestedLanguageTag)
        #expect(parameters["resolved_language"] == resolution.resolvedLanguage)
        #expect(parameters["uses_word_vad_refinement"] == "true")
    }

    @Test func progressivePackagingCannotExtendPastTheMediaWindow() {
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [packet(7.1, 8.733_3, "Welcome to Taption")],
            profile: .genericInitial,
            bridgesShortGapsBeforeFinalization: false,
            timing: context(
                fps: 30,
                windowRange: RecognitionTimeRange(start: 0, end: 7.866_7)
            )
        )

        #expect(!result.packets.isEmpty)
        #expect(result.packets.allSatisfy { $0.start >= 0 && $0.end <= 7.866_7 })
        #expect(result.packets.last?.end == FrameClockSync.time(for: 236, fps: 30))
        #expect(result.metrics.windowBoundaryClampCount > 0)
    }

    @Test func progressivePackagingDropsCueWhollyOutsideTheMediaWindow() {
        let result = SubtitleTimingRefinementPipeline.refined(
            [packet(8.2, 9.0, "outside")],
            profile: .genericInitial,
            context: context(
                fps: 30,
                windowRange: RecognitionTimeRange(start: 0, end: 7.866_7)
            )
        )

        #expect(result.packets.isEmpty)
        #expect(result.metrics.outputCueCount == 0)
        #expect(result.metrics.windowBoundaryClampCount == 1)
    }

    @Test func bundledKoreanDLPayloadResolvesFromThePinnedArtifact() throws {
        let learned = try #require(SubtitleDLTimingProfile.forLanguageTag("ko-KR"))
        #expect(learned.profileID == "kor_dl")
        #expect(learned.policyVersion == "01.02.00")
        #expect(learned.hardMaxDurationMinSec == 2.8)
        #expect(learned.hardMaxDurationSec == 3.2)
        #expect(learned.minDurationSec == 0.3)
        #expect(learned.maxCPS == 10)
        #expect(learned.wordGapBreakSec == 0.65)
        #expect(learned.maximumGapBridgeSec == 5.0)
        #expect(learned.gapBridgeDirection == .extendPreviousEnd)
        #expect(learned.allowsSubtitleStartAdjustment)
        #expect(learned.allowsSubtitleEndAdjustment)
        #expect(learned.allowsSubtitleSpacingAdjustment)
        #expect(learned.immutableCutAlignedEdges)
        #expect(SubtitleDLTimingProfile.forLanguageTag("en-US") == nil)
    }

    @Test func finalDLPayloadAdjustsStartTimeWhileKeepingExactCutEdgesImmutable() {
        let learned = dlProfile()
        let result = SubtitleDLFinalTimingPipeline.finalized(
            [
                SubtitleSegment(index: 1, start: 2.9, end: 3.0, text: "1234567890"),
                SubtitleSegment(index: 2, start: 3.0, end: 3.1, text: "12345")
            ],
            profile: learned,
            framesPerSecond: 30,
            exactCutFrames: [90],
            totalFrames: 300
        )

        #expect(result.segments[0].start == 2.0)
        #expect(result.segments[0].end == 3.0)
        #expect(result.segments[1].start == 3.0)
        #expect(result.segments[1].end == 3.5)
        #expect(result.metrics.profileApplied)
        #expect(result.metrics.profileID == "kor_dl")
        #expect(result.metrics.startAdjustmentCount == 1)
        #expect(result.metrics.endAdjustmentCount == 1)
        #expect(result.metrics.exactCutProtectedStartCount == 1)
        #expect(result.metrics.exactCutProtectedEndCount == 1)
    }

    @Test func finalDLPayloadNeverCrossesAnExactCutWhenReadabilityNeedsMoreTime() {
        let result = SubtitleDLFinalTimingPipeline.finalized(
            [SubtitleSegment(index: 1, start: 1.0, end: 1.1, text: "12345678901234567890")],
            profile: dlProfile(),
            framesPerSecond: 30,
            exactCutFrames: [30, 45],
            totalFrames: 300
        )

        #expect(result.segments[0].start == 1.0)
        #expect(result.segments[0].end == 1.5)
        #expect(result.metrics.blockedAdjustmentCount == 1)
    }

    @Test func finalDLPayloadOffLeavesPublishedTimingUnchanged() {
        let input = [SubtitleSegment(index: 1, start: 1.017, end: 1.113, text: "unchanged")]
        let result = SubtitleDLFinalTimingPipeline.finalized(
            input,
            profile: nil,
            framesPerSecond: 30,
            exactCutFrames: [],
            totalFrames: 300
        )

        #expect(result.segments == input)
        #expect(!result.metrics.profileApplied)
        #expect(result.metrics.startAdjustmentCount == 0)
        #expect(result.metrics.endAdjustmentCount == 0)
    }

    @Test func finalDLPayloadUsesPairedVADBoundariesToBridgeShortSilence() {
        let result = SubtitleDLFinalTimingPipeline.finalized(
            [
                SubtitleSegment(index: 1, start: 0.2, end: 1.1, text: "앞 자막"),
                SubtitleSegment(index: 2, start: 1.4, end: 2.4, text: "뒤 자막")
            ],
            profile: dlProfile(),
            framesPerSecond: 30,
            exactCutFrames: [],
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.5, end: 2.4)
            ],
            totalFrames: 300
        )

        #expect(result.segments[0].end == 1.4)
        #expect(result.segments[1].start == 1.4)
        #expect(result.metrics.vadSpeechRangeCount == 2)
        #expect(result.metrics.vadSilenceGapCount == 1)
        #expect(result.metrics.vadSilenceGapAdjustmentCount == 1)
        #expect(result.metrics.vadSilenceGapAdjustedFrames == 9)
    }

    @Test func finalDLPayloadPreservesLongVADSilence() {
        let input = [
            SubtitleSegment(index: 1, start: 0.2, end: 1.1, text: "앞 자막"),
            SubtitleSegment(index: 2, start: 1.9, end: 2.9, text: "뒤 자막")
        ]
        let result = SubtitleDLFinalTimingPipeline.finalized(
            input,
            profile: dlProfile(),
            framesPerSecond: 30,
            exactCutFrames: [],
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 2.0, end: 2.9)
            ],
            totalFrames: 300
        )

        #expect(result.segments == input)
        #expect(result.metrics.vadSilenceGapCount == 1)
        #expect(result.metrics.vadSilenceGapAdjustmentCount == 0)
    }

    @Test func finalDLPayloadLeavesShortVADSilenceForTheExactCutMagnet() {
        let input = [
            SubtitleSegment(index: 1, start: 0.2, end: 1.1, text: "컷 전"),
            SubtitleSegment(index: 2, start: 1.4, end: 2.4, text: "컷 후")
        ]
        let result = SubtitleDLFinalTimingPipeline.finalized(
            input,
            profile: dlProfile(),
            framesPerSecond: 30,
            exactCutFrames: [36],
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.5, end: 2.4)
            ],
            totalFrames: 300
        )

        #expect(result.segments == input)
        #expect(result.metrics.vadSilenceGapAdjustmentCount == 0)
    }

    // MARK: Final Auto Caption boundary owner

    @Test func finalBoundaryUsesIntegerMidpointWhenNoVerifiedDLValueExists() throws {
        let leftID = UUID()
        let rightID = UUID()
        let input = [
            SubtitleSegment(
                id: leftID, index: 1, start: 0.2, end: 1.0,
                text: "앞 자막", speaker: "speaker-a"
            ),
            SubtitleSegment(
                id: rightID, index: 2, start: 1.4, end: 2.4,
                text: "뒤 자막", speaker: "speaker-b"
            )
        ]

        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            input,
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 0.8),
                RecognitionTimeRange(start: 1.4, end: 2.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 33)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 33)
        #expect(result.segments.map(\.id) == input.map(\.id))
        #expect(result.segments.map(\.text) == input.map(\.text))
        #expect(result.segments.map(\.speaker) == input.map(\.speaker))
        #expect(result.metrics.boundaryCandidateGapCount == 1)
        #expect(result.metrics.boundaryDLAlignedGapCount == 0)
        #expect(result.metrics.boundaryDLFallbackGapCount == 1)
        #expect(result.metrics.ratioFallbackGapCount == 0)
        #expect(result.metrics.midpointFallbackGapCount == 1)
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.source == .midpointFallback)
        #expect(decision.boundaryDLStatus == .notRun)
        #expect(decision.leftEndFrameBeforeResolution == 24)
        #expect(decision.rightStartFrameBeforeResolution == 42)
        #expect(decision.resolvedBoundaryFrame == 33)
    }

    @Test func finalCutRemovesBoundarySilenceAndAttachesBothCaptionsAtTheCut() throws {
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "앞")
        let silence = SubtitleSegment(
            index: 2, start: 1, end: 2, text: "", isGap: true,
            source: "WhisperKit Progressive Silence"
        )
        let right = SubtitleSegment(index: 3, start: 2, end: 3, text: "뒤")
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [left, silence, right],
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 59.94,
            exactCutFrames: [90],
            cutSnapThresholdFrames: 0,
            vadSpeechRanges: [],
            vadAnalysisStatus: "complete",
            totalFrames: 240
        )

        let finalLeft = try #require(result.segments.first(where: { $0.id == left.id }))
        let finalRight = try #require(result.segments.first(where: { $0.id == right.id }))
        let cut = FrameClockSync.frame(for: 90.0 / 59.94, fps: 59.94, mode: .nearest)
        #expect(!result.segments.contains(where: { $0.id == silence.id }))
        #expect(FrameClockSync.segmentFrameRange(for: finalLeft, fps: 59.94).upperBound == cut)
        #expect(FrameClockSync.segmentFrameRange(for: finalRight, fps: 59.94).lowerBound == cut)
        #expect(result.segments.map(\.id) == [left.id, right.id])
    }

    @Test func finalCutMagnetUsesTheFullThreeSecondWindowAtRealDeviceFPS() throws {
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "앞")
        let right = SubtitleSegment(index: 2, start: 3.9, end: 4.9, text: "뒤")
        let cut = FrameClockSync.frame(for: 2.5, fps: 59.94, mode: .nearest)
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [left, right],
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 59.94,
            exactCutFrames: [cut],
            cutSnapThresholdFrames: 0,
            vadSpeechRanges: [],
            vadAnalysisStatus: "unavailable",
            totalFrames: 600
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 59.94).upperBound == cut)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 59.94).lowerBound == cut)
        #expect(result.metrics.exactCutFinalizedEdgeCount == 2)
    }

    @Test func finalCutTakesPrecedenceOverResolvedVADSeamWithinThreeSeconds() throws {
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "앞")
        let right = SubtitleSegment(index: 2, start: 3, end: 4, text: "뒤")
        let cut = 60
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [left, right],
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [cut],
            cutSnapThresholdFrames: 0,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0, end: 1),
                RecognitionTimeRange(start: 3, end: 4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 180
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == cut)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == cut)
        #expect(result.metrics.exactCutFinalizedEdgeCount == 0)
        #expect(try #require(result.boundaryDecisions.first).source == .exactCut)
    }

    @Test func finalCutDoesNotCrossProtectedUserEditedSegment() throws {
        let leftID = UUID()
        let protectedID = UUID()
        let rightID = UUID()
        let left = SubtitleSegment(
            id: leftID, index: 1, start: 0, end: 1, text: "생성 앞"
        )
        let protected = SubtitleSegment(
            id: protectedID, index: 2,
            start: FrameClockSync.time(for: 40, fps: 30),
            end: FrameClockSync.time(for: 50, fps: 30),
            text: "사용자 편집", speaker: "editor"
        )
        let right = SubtitleSegment(
            id: rightID, index: 3,
            start: FrameClockSync.time(for: 60, fps: 30),
            end: FrameClockSync.time(for: 120, fps: 30),
            text: "생성 뒤"
        )
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [left, right],
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [45],
            cutSnapThresholdFrames: 90,
            vadSpeechRanges: [],
            vadAnalysisStatus: "unavailable",
            totalFrames: 180,
            protectedSegments: [protected]
        )

        let finalLeft = try #require(result.segments.first(where: { $0.id == leftID }))
        let finalRight = try #require(result.segments.first(where: { $0.id == rightID }))
        #expect(result.segments.map(\.id) == [leftID, rightID])
        #expect(result.segments.map(\.text) == ["생성 앞", "생성 뒤"])
        #expect(FrameClockSync.segmentFrameRange(for: finalLeft, fps: 30) == 0...30)
        #expect(FrameClockSync.segmentFrameRange(for: finalRight, fps: 30) == 60...120)
        #expect(result.metrics.exactCutFinalizedEdgeCount == 0)
    }

    @Test func finalCutMayEndGeneratedCaptionAtProtectedStartButNeverPullsNextCaptionThroughIt() throws {
        let left = SubtitleSegment(index: 1, start: 0, end: FrameClockSync.time(for: 39, fps: 30), text: "앞")
        let protected = SubtitleSegment(
            index: 2,
            start: FrameClockSync.time(for: 40, fps: 30),
            end: FrameClockSync.time(for: 50, fps: 30),
            text: "보호된 구간",
            isGap: true,
            source: "user-edit"
        )
        let right = SubtitleSegment(index: 3, start: FrameClockSync.time(for: 60, fps: 30), end: FrameClockSync.time(for: 120, fps: 30), text: "뒤")
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [left, right],
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [40],
            cutSnapThresholdFrames: 30,
            vadSpeechRanges: [],
            vadAnalysisStatus: "unavailable",
            totalFrames: 180,
            protectedSegments: [protected]
        )

        let finalLeft = try #require(result.segments.first(where: { $0.id == left.id }))
        let finalRight = try #require(result.segments.first(where: { $0.id == right.id }))
        #expect(FrameClockSync.segmentFrameRange(for: finalLeft, fps: 30).upperBound == 40)
        #expect(FrameClockSync.segmentFrameRange(for: finalRight, fps: 30).lowerBound >= 50)
        #expect(result.segments.map(\.text) == ["앞", "뒤"])
    }

    @Test func finalPipelineHandlesActualIPadCutFrameCasesAt5994FPS() throws {
        let fps = 60_000.0 / 1_001.0
        let cases: [(Int, Int, Int)] = [
            (2_139, 2_243, 2_243),
            (2_679, 2_721, 2_695),
            (26_602, 26_697, 26_620),
            (28_540, 28_743, 28_584),
            (31_859, 32_171, 32_012)
        ]

        for (offset, values) in cases.enumerated() {
            let (leftEnd, rightStart, cut) = values
            let leftID = UUID()
            let silenceID = UUID()
            let rightID = UUID()
            let left = SubtitleSegment(
                id: leftID, index: offset * 3 + 1,
                start: FrameClockSync.time(for: max(0, leftEnd - 120), fps: fps),
                end: FrameClockSync.time(for: leftEnd, fps: fps),
                text: "ipad-left-\(offset)"
            )
            let silence = SubtitleSegment(
                id: silenceID, index: offset * 3 + 2,
                start: FrameClockSync.time(for: leftEnd, fps: fps),
                end: FrameClockSync.time(for: rightStart, fps: fps),
                text: "", isGap: true,
                source: "WhisperKit Progressive Silence"
            )
            let right = SubtitleSegment(
                id: rightID, index: offset * 3 + 3,
                start: FrameClockSync.time(for: rightStart, fps: fps),
                end: FrameClockSync.time(for: rightStart + 120, fps: fps),
                text: "ipad-right-\(offset)"
            )
            let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
                [left, silence, right],
                profile: nil,
                boundaryDLDecisions: [],
                framesPerSecond: fps,
                exactCutFrames: [cut],
                cutSnapThresholdFrames: 0,
                vadSpeechRanges: [],
                vadAnalysisStatus: "unavailable",
                totalFrames: rightStart + 240
            )

            let finalLeft = try #require(result.segments.first(where: { $0.id == leftID }))
            let finalRight = try #require(result.segments.first(where: { $0.id == rightID }))
            #expect(!result.segments.contains(where: { $0.id == silenceID }))
            #expect(result.segments.map(\.id) == [leftID, rightID])
            #expect(result.segments.map(\.text) == [left.text, right.text])
            #expect(FrameClockSync.segmentFrameRange(for: finalLeft, fps: fps).upperBound == cut)
            #expect(FrameClockSync.segmentFrameRange(for: finalRight, fps: fps).lowerBound == cut)
        }
    }

    @Test func finalPipelinePreservesExistingVADAlignedEdgesWhenThereIsNoCut() throws {
        let input = [
            SubtitleSegment(index: 1, start: 0, end: 1.4, text: "앞"),
            SubtitleSegment(index: 2, start: 1.4, end: 2.8, text: "뒤")
        ]
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            input,
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 0,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0, end: 1.2),
                RecognitionTimeRange(start: 1.4, end: 2.8)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 120
        )

        #expect(result.segments.map(\.id) == input.map(\.id))
        #expect(result.segments.map(\.text) == input.map(\.text))
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 39)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 39)
        #expect(result.metrics.exactCutFinalizedEdgeCount == 0)
    }

    @Test func finalPipelineIgnoresOutOfRangeCutsAndPreservesRepeatedTextIdentity() {
        let firstID = UUID()
        let secondID = UUID()
        let input = [
            SubtitleSegment(id: firstID, index: 1, start: 0, end: 1, text: "반복"),
            SubtitleSegment(id: secondID, index: 2, start: 2, end: 3, text: "반복")
        ]
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            input,
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [-1, 999],
            cutSnapThresholdFrames: 0,
            vadSpeechRanges: [],
            vadAnalysisStatus: "unavailable",
            totalFrames: 90
        )

        #expect(result.segments.map(\.id) == [firstID, secondID])
        #expect(result.segments.map(\.text) == ["반복", "반복"])
    }

    @Test func finalPipelineIsIdempotentWhenNoNewBoundaryEvidenceExists() {
        let input = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "앞"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "뒤")
        ]
        let first = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            input,
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 59.94,
            exactCutFrames: [],
            cutSnapThresholdFrames: 0,
            vadSpeechRanges: [],
            vadAnalysisStatus: "unavailable",
            totalFrames: 240
        )
        let second = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            first.segments,
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 59.94,
            exactCutFrames: [],
            cutSnapThresholdFrames: 0,
            vadSpeechRanges: [],
            vadAnalysisStatus: "unavailable",
            totalFrames: 240
        )

        #expect(second.segments == first.segments)
        #expect(second.metrics.exactCutFinalizedEdgeCount == 0)
    }

    @Test func boundaryFallbackUsesSharedCutGapAlignmentWindowBeyondTwoSeconds() throws {
        let leftID = UUID()
        let rightID = UUID()
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(id: leftID, index: 1, start: 0.2, end: 1.0, text: "앞"),
                SubtitleSegment(id: rightID, index: 2, start: 3.4, end: 4.4, text: "뒤")
            ],
            profile: dlProfile(),
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 3.4, end: 4.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 66)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 66)
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.source == .midpointFallback)
        #expect(decision.leftEndFrameBeforeResolution == 30)
        #expect(decision.rightStartFrameBeforeResolution == 102)
        #expect(decision.resolvedBoundaryFrame == 66)
        #expect(result.metrics.boundaryDLFallbackGapCount == 1)
        #expect(result.metrics.midpointFallbackGapCount == 1)
    }

    @Test func boundaryDLUsesSharedCutGapAlignmentWindowBeyondTwoSeconds() throws {
        let leftID = UUID()
        let rightID = UUID()
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(id: leftID, index: 1, start: 0.2, end: 1.0, text: "앞"),
                SubtitleSegment(id: rightID, index: 2, start: 3.4, end: 4.4, text: "뒤")
            ],
            profile: dlProfile(),
            boundaryDLDecisions: [
                SubtitleBoundaryDLDecision(
                    leftSegmentID: leftID,
                    rightSegmentID: rightID,
                    status: .value,
                    boundaryFrame: 75,
                    confidence: 0.91,
                    provenance: boundaryDLProvenance()
                )
            ],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 3.4, end: 4.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 75)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 75)
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.source == .boundaryDL)
        #expect(decision.resolvedBoundaryFrame == 75)
        #expect(result.metrics.boundaryDLAlignedGapCount == 1)
        #expect(result.metrics.midpointFallbackGapCount == 0)
    }

    @Test func invalidLearnedProfileCannotDisableTheMidpointFallback() throws {
        let invalidProfile = SubtitleDLTimingProfile(
            profileID: "invalid",
            policyVersion: "test",
            sourceSHA256: String(repeating: "a", count: 64),
            hardMaxDurationMinSec: 2.8,
            hardMaxDurationSec: 3.2,
            minDurationSec: 0.3,
            maxCPS: 10,
            wordGapBreakSec: .nan,
            maximumGapBridgeSec: 5,
            gapBridgeDirection: .extendPreviousEnd,
            allowsSubtitleStartAdjustment: true,
            allowsSubtitleEndAdjustment: true,
            allowsSubtitleSpacingAdjustment: true,
            immutableCutAlignedEdges: true
        )
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(index: 1, start: 0.2, end: 1.0, text: "앞"),
                SubtitleSegment(index: 2, start: 1.4, end: 2.4, text: "뒤")
            ],
            profile: invalidProfile,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.4, end: 2.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(try #require(result.boundaryDecisions.first).resolvedBoundaryFrame == 36)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 36)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 36)
        #expect(result.metrics.profileApplied == false)
    }

    @Test func collapsedCueBoundaryIsReopenedFromAuthoritativeVADSilence() throws {
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(index: 1, start: 0.2, end: 1.0, text: "앞"),
                SubtitleSegment(index: 2, start: 1.0, end: 2.4, text: "뒤")
            ],
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.5, end: 2.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 37)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 37)
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.leftEndFrameBeforeResolution == 30)
        #expect(decision.rightStartFrameBeforeResolution == 45)
        #expect(decision.resolvedBoundaryFrame == 37)
        #expect(decision.boundaryDLStatus == .notRun)
        #expect(result.metrics.boundaryDLRuntimeStatus == "not_run")
        #expect(result.metrics.boundaryDLInputDecisionCount == 0)
        #expect(result.metrics.boundaryDecisionCount == 1)
        #expect(result.metrics.boundaryEvidence == "30/45/37/7/midpoint_50_50/not_run")
    }

    @Test func equallyNearSilencesPreferEarlierGapAfterMergingOverlappingSpeech() throws {
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(index: 1, start: 0, end: 2, text: "앞"),
                SubtitleSegment(index: 2, start: 2, end: 4, text: "뒤")
            ],
            profile: nil, boundaryDLDecisions: [], framesPerSecond: 30,
            exactCutFrames: [], cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 2.4, end: 4),
                RecognitionTimeRange(start: 1.8, end: 2.2),
                RecognitionTimeRange(start: 0.5, end: 1.6),
                RecognitionTimeRange(start: 0, end: 1)
            ],
            vadAnalysisStatus: "complete", totalFrames: 120
        )
        #expect(result.metrics.vadSpeechRangeCount == 3)
        #expect(result.metrics.vadSilenceGapCount == 2)
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.leftEndFrameBeforeResolution == 48)
        #expect(decision.rightStartFrameBeforeResolution == 54)
        #expect(decision.resolvedBoundaryFrame == 51)
    }

    @Test func packagedCueBoundaryAssociatesWithNearbyAuthoritativeVADSilence() throws {
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(index: 1, start: 0.2, end: 1.7, text: "앞"),
                SubtitleSegment(index: 2, start: 1.7, end: 2.8, text: "뒤")
            ],
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.1),
                RecognitionTimeRange(start: 1.4, end: 2.8)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 37)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 37)
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.leftEndFrameBeforeResolution == 33)
        #expect(decision.rightStartFrameBeforeResolution == 42)
        #expect(decision.resolvedBoundaryFrame == 37)
        #expect(result.metrics.boundaryEvidence == "33/42/37/4/midpoint_50_50/not_run")
    }

    @Test func distantAuthoritativeVADSilenceCannotMovePackagedCueBoundary() {
        let input = [
            SubtitleSegment(index: 1, start: 0.2, end: 2.4, text: "앞"),
            SubtitleSegment(index: 2, start: 2.4, end: 3.4, text: "뒤")
        ]
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            input,
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.1),
                RecognitionTimeRange(start: 1.4, end: 3.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(result.segments == input)
        #expect(result.boundaryDecisions.isEmpty)
        #expect(result.metrics.boundaryCandidateGapCount == 0)
    }

    @Test func nonAuthoritativeVADStatusCannotResolveFinalBoundary() {
        let input = [
            SubtitleSegment(index: 1, start: 0.2, end: 1.0, text: "앞"),
            SubtitleSegment(index: 2, start: 1.4, end: 2.4, text: "뒤")
        ]
        for status in ["unavailable", "failed", "cancelled", "empty"] {
            let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
                input,
                profile: nil,
                boundaryDLDecisions: [],
                framesPerSecond: 30,
                exactCutFrames: [],
                cutSnapThresholdFrames: 6,
                vadSpeechRanges: [
                    RecognitionTimeRange(start: 0.2, end: 1.0),
                    RecognitionTimeRange(start: 1.4, end: 2.4)
                ],
                vadAnalysisStatus: status,
                totalFrames: 300
            )
            #expect(result.segments == input)
            #expect(result.boundaryDecisions.isEmpty)
            #expect(result.metrics.boundaryCandidateGapCount == 0)
        }
    }

    @Test func finalBoundaryUsesVerifiedLocalDLFrameInsteadOfMidpointFallback() throws {
        let leftID = UUID()
        let rightID = UUID()
        let provenance = boundaryDLProvenance()
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(id: leftID, index: 1, start: 0.2, end: 1.0, text: "앞"),
                SubtitleSegment(id: rightID, index: 2, start: 1.4, end: 2.4, text: "뒤")
            ],
            profile: nil,
            boundaryDLDecisions: [
                SubtitleBoundaryDLDecision(
                    leftSegmentID: leftID,
                    rightSegmentID: rightID,
                    status: .value,
                    boundaryFrame: 39,
                    confidence: 0.91,
                    provenance: provenance
                )
            ],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.4, end: 2.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 39)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 39)
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.source == .boundaryDL)
        #expect(decision.boundaryDLStatus == .value)
        #expect(decision.boundaryDLStrategyID == provenance.strategyID)
        #expect(decision.confidence == 0.91)
        #expect(result.metrics.boundaryDLAlignedGapCount == 1)
        #expect(result.metrics.ratioFallbackGapCount == 0)
        #expect(result.metrics.midpointFallbackGapCount == 0)
    }

    @Test func finalBoundaryRunsTheBundledPromotedNetworkBeforeFallback() throws {
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(index: 1, start: 0.2, end: 1.0, text: "왼쪽 문장"),
                SubtitleSegment(index: 2, start: 1.5, end: 2.4, text: "오른쪽 문장")
            ],
            profile: nil,
            boundaryDLDecisions: [],
            runsBundledBoundaryModel: true,
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.5, end: 2.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(
            FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound
                == 40
        )
        #expect(
            FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound
                == 40
        )
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.source == .boundaryDL)
        #expect(decision.boundaryDLStatus == .value)
        #expect(decision.resolvedBoundaryFrame == 40)
        #expect(decision.boundaryDLStrategyID == "taption.subtitle_boundary.mlp_v1")
        #expect(result.metrics.boundaryDLRuntimeStatus == "value")
        #expect(result.metrics.boundaryDLInputDecisionCount == 1)
        #expect(result.metrics.boundaryDLAlignedGapCount == 1)
        #expect(result.metrics.boundaryDLFallbackGapCount == 0)
        #expect(result.metrics.boundaryDLActualNeuralInferenceCount == 1)
        #expect(result.metrics.boundaryDLModelID == "taption.subtitle_boundary_mlp")
        #expect(result.metrics.boundaryDLModelVersion == "1.0.0")
        #expect(
            result.metrics.boundaryDLArtifactSHA256
                == "b168aaabe6e8f15edaca170ddf9f76f13460e5421ff0d048bde4f361f34c31e7"
        )
        let provenance = try #require(result.boundaryProvenances.first)
        #expect(provenance.purpose == "subtitle_boundary_dl")
        #expect(provenance.strategyID == "taption.subtitle_boundary.mlp_v1")
        #expect(
            provenance.components.first?.artifactSHA256
                == "b168aaabe6e8f15edaca170ddf9f76f13460e5421ff0d048bde4f361f34c31e7"
        )
        #expect(
            provenance.parameters.first(where: { $0.key == "actual_neural_inference" })?.value
                == "true"
        )
    }

    @Test func restrictedOrUnapprovedBoundaryLicensesFailClosedToMidpoint() throws {
        let leftID = UUID()
        let rightID = UUID()
        for (codeLicense, modelLicense) in [
            ("AGPL-3.0", "MIT"),
            ("MIT", "GPL-3.0"),
            ("MIT", "CC-BY-NC-4.0"),
            ("custom-commercial-approval-pending", "MIT")
        ] {
            let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
                [
                    SubtitleSegment(id: leftID, index: 1, start: 0.2, end: 1.0, text: "앞"),
                    SubtitleSegment(id: rightID, index: 2, start: 1.4, end: 2.4, text: "뒤")
                ],
                profile: nil,
                boundaryDLDecisions: [
                    SubtitleBoundaryDLDecision(
                        leftSegmentID: leftID,
                        rightSegmentID: rightID,
                        status: .value,
                        boundaryFrame: 39,
                        confidence: 0.99,
                        provenance: boundaryDLProvenance(
                            codeLicense: codeLicense,
                            modelLicense: modelLicense
                        )
                    )
                ],
                framesPerSecond: 30,
                exactCutFrames: [],
                cutSnapThresholdFrames: 6,
                vadSpeechRanges: [
                    RecognitionTimeRange(start: 0.2, end: 1.0),
                    RecognitionTimeRange(start: 1.4, end: 2.4)
                ],
                vadAnalysisStatus: "complete",
                totalFrames: 300
            )

            #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 36)
            #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 36)
            let decision = try #require(result.boundaryDecisions.first)
            #expect(decision.source == .midpointFallback)
            #expect(decision.boundaryDLStatus == .invalid)
        }
    }

    @Test func unverifiedBoundaryArtifactFailsClosedToMidpoint() throws {
        let leftID = UUID()
        let rightID = UUID()
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(id: leftID, index: 1, start: 0.2, end: 1.0, text: "앞"),
                SubtitleSegment(id: rightID, index: 2, start: 1.4, end: 2.4, text: "뒤")
            ],
            profile: nil,
            boundaryDLDecisions: [
                SubtitleBoundaryDLDecision(
                    leftSegmentID: leftID,
                    rightSegmentID: rightID,
                    status: .value,
                    boundaryFrame: 39,
                    confidence: 0.99,
                    provenance: boundaryDLProvenance(artifactSHA256: "unverified")
                )
            ],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.4, end: 2.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 36)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 36)
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.source == .midpointFallback)
        #expect(decision.boundaryDLStatus == .invalid)
    }

    @Test func exactCutFinalizerOverridesDLAndIsTheLastTimingMutation() throws {
        let leftID = UUID()
        let rightID = UUID()
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(id: leftID, index: 1, start: 0.2, end: 1.0, text: "컷 전"),
                SubtitleSegment(id: rightID, index: 2, start: 1.6, end: 2.4, text: "컷 후")
            ],
            profile: nil,
            boundaryDLDecisions: [
                SubtitleBoundaryDLDecision(
                    leftSegmentID: leftID,
                    rightSegmentID: rightID,
                    status: .value,
                    boundaryFrame: 36,
                    confidence: 0.95,
                    provenance: boundaryDLProvenance()
                )
            ],
            framesPerSecond: 30,
            exactCutFrames: [46],
            cutSnapThresholdFrames: 1,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.6, end: 2.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        // The cut is well outside the ordinary one-frame magnet threshold but
        // remains inside this eligible short gap, so final cut sovereignty wins.
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 46)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 46)
        let decision = try #require(result.boundaryDecisions.first)
        #expect(decision.source == .exactCut)
        #expect(decision.resolvedBoundaryFrame == 46)
        #expect(decision.boundaryDLStatus == .value)
        #expect(decision.flags.contains("exact_cut_final_override"))
        #expect(result.metrics.exactCutOverrideGapCount == 1)
    }

    @Test func oddFrameGapMidpointIsDeterministicAndSilenceBeyondSharedWindowRemainsVisible() throws {
        let short = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(index: 1, start: 0.2, end: 1.0, text: "앞"),
                SubtitleSegment(index: 2, start: 41.0 / 30.0, end: 2.4, text: "뒤")
            ],
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 41.0 / 30.0, end: 2.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )
        #expect(FrameClockSync.segmentFrameRange(for: short.segments[0], fps: 30).upperBound == 35)
        #expect(FrameClockSync.segmentFrameRange(for: short.segments[1], fps: 30).lowerBound == 35)
        #expect(try #require(short.boundaryDecisions.first).resolvedBoundaryFrame == 35)

        let longInput = [
            SubtitleSegment(index: 1, start: 0.2, end: 1.0, text: "앞"),
            SubtitleSegment(index: 2, start: 4.2, end: 5.2, text: "뒤")
        ]
        let long = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            longInput,
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 4.2, end: 5.2)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )
        #expect(long.segments == longInput)
        #expect(long.boundaryDecisions.isEmpty)
    }

    @Test func finalCutWinsOverOneFrameVADGapAtTheExactCut() throws {
        let input = [
            SubtitleSegment(index: 1, start: 0.2, end: 1.0, text: "앞"),
            SubtitleSegment(index: 2, start: 31.0 / 30.0, end: 2.0, text: "뒤")
        ]
        let result = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            input,
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [30],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 31.0 / 30.0, end: 2.0)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )

        #expect(FrameClockSync.segmentFrameRange(for: result.segments[0], fps: 30).upperBound == 30)
        #expect(FrameClockSync.segmentFrameRange(for: result.segments[1], fps: 30).lowerBound == 30)
        #expect(try #require(result.boundaryDecisions.first).source == .exactCut)
        #expect(result.metrics.boundaryCandidateGapCount == 1)
    }

    @Test func finalBoundaryDecisionAndProvenanceRoundTripWithSpeechTimeline() throws {
        let leftID = UUID()
        let rightID = UUID()
        let timing = SubtitleAutoCaptionFinalTimingPipeline.finalized(
            [
                SubtitleSegment(id: leftID, index: 1, start: 0.2, end: 1.0, text: "앞"),
                SubtitleSegment(id: rightID, index: 2, start: 1.4, end: 2.4, text: "뒤")
            ],
            profile: nil,
            boundaryDLDecisions: [],
            framesPerSecond: 30,
            exactCutFrames: [],
            cutSnapThresholdFrames: 6,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.4, end: 2.4)
            ],
            vadAnalysisStatus: "complete",
            totalFrames: 300
        )
        let analysis = try #require(SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: jobID,
            wordTimings: [],
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.4, end: 2.4)
            ],
            vadStatus: "complete",
            subtitleCues: timing.segments,
            canonicalFPS: 30,
            totalCanonicalFrames: 300,
            sourceFrameMaps: [],
            provenances: timing.boundaryProvenances + [
                AudioSpeechRegionExtractor.provenance(
                    sensitivitySettings: .default,
                    noiseSuppressionEnabled: false,
                    sourceFPS: 30
                )
            ],
            boundaryDecisions: timing.boundaryDecisions
        ))

        #expect(analysis.boundaryDecisions == timing.boundaryDecisions)
        let encoded = try JSONEncoder().encode(analysis)
        #expect(try JSONDecoder().decode(SpeechTimelineAnalysis.self, from: encoded) == analysis)

        var legacyJSON = try #require(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        legacyJSON.removeValue(forKey: "boundaryDecisions")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyJSON)
        #expect(try JSONDecoder().decode(
            SpeechTimelineAnalysis.self,
            from: legacyData
        ).boundaryDecisions == nil)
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

    @Test func decoderWordEvidencePreservesExactTextTokensAndTimelineOffset() {
        let source = SubtitleWordTiming(
            text: " 한",
            tokenIDs: [101, 202],
            provenanceStrategyID: "fixture_word_strategy",
            start: 0.25,
            end: 0.75,
            probability: 0.84
        )
        let mapped = WhisperKitRecognitionRuntime.subtitleWordTimings(
            fromDecodedSegments: [
                WhisperRecognitionDecodedSegment(
                    start: 0,
                    end: 1,
                    text: " 한",
                    wordTimings: [source],
                    wordTokenCount: 2
                )
            ],
            timeOffset: 3
        )

        #expect(mapped.count == 1)
        #expect(mapped[0].text == " 한")
        #expect(mapped[0].tokenIDs == [101, 202])
        #expect(mapped[0].provenanceStrategyID == "fixture_word_strategy")
        #expect(mapped[0].start == 3.25)
        #expect(mapped[0].end == 3.75)
        #expect(mapped[0].probability == 0.84)
    }

    @Test func timingContextAttributesWordsToTheirProducingStrategy() {
        let provenance = SpeechAnalysisProvenance(
            purpose: "word_boundary",
            strategyID: "fixture_whisper_attention",
            strategyVersion: "1",
            generatedByCommitSHA: "fixture-sha",
            components: [],
            parameters: []
        )
        let attributed = SubtitleTimingRefinementContext(
            policy: .shippingDefault,
            languageTag: "ko-KR",
            wordBoundaryProvenance: provenance
        ).withWordTimings(
            [SubtitleWordTiming(start: 1, end: 2, probability: 0.8)],
            elapsed: 0.1,
            alignmentRuns: 1,
            supported: true
        )

        #expect(attributed.wordTimings.first?.provenanceStrategyID == provenance.strategyID)
    }

    @Test func speechTimelineSourceFrameMapUsesRetimeSpanInsteadOfFPSRatio() {
        let fast = SpeechTimelineSourceFrameMap(
            clipID: "fast",
            sourceID: "source-fast",
            canonicalFrameRate: SpeechTimelineFrameRate(fps: 30),
            canonicalFrameRange: SpeechTimelineFrameRange(start: 90, end: 120),
            sourceFrameRate: SpeechTimelineFrameRate(fps: 30),
            sourceFrameRange: SpeechTimelineFrameRange(start: 1_000, end: 1_060)
        )
        #expect(fast.sourceFrame(forCanonicalFrame: 80) == 1_000)
        #expect(fast.sourceFrame(forCanonicalFrame: 90) == 1_000)
        #expect(fast.sourceFrame(forCanonicalFrame: 105) == 1_030)
        #expect(fast.sourceFrame(forCanonicalFrame: 120) == 1_060)
        #expect(fast.sourceFrame(forCanonicalFrame: 130) == 1_060)

        let slow = SpeechTimelineSourceFrameMap(
            clipID: "slow",
            sourceID: "source-slow",
            canonicalFrameRate: SpeechTimelineFrameRate(fps: 30),
            canonicalFrameRange: SpeechTimelineFrameRange(start: 0, end: 60),
            sourceFrameRate: SpeechTimelineFrameRate(fps: 30),
            sourceFrameRange: SpeechTimelineFrameRange(start: 200, end: 230)
        )
        #expect(slow.sourceFrame(forCanonicalFrame: 0) == 200)
        #expect(slow.sourceFrame(forCanonicalFrame: 30) == 215)
        #expect(slow.sourceFrame(forCanonicalFrame: 60) == 230)
    }

    @Test func speechTimelineBuildsWordsUnicodeGraphemesSilenceAndSourceFrames() throws {
        let decomposedHan = " \u{1112}\u{1161}\u{11AB}"
        let wordProvenance = SpeechAnalysisProvenance(
            purpose: "word_boundary",
            strategyID: "fixture_whisper_attention",
            strategyVersion: "1",
            generatedByCommitSHA: "fixture-sha",
            sourceFPS: 30,
            components: [],
            parameters: []
        )
        let vadProvenance = SpeechAnalysisProvenance(
            purpose: "vad_silence_boundaries",
            strategyID: "fixture_libfvad",
            strategyVersion: "1",
            generatedByCommitSHA: "fixture-sha",
            sourceFPS: 30,
            components: [],
            parameters: []
        )
        let competingWordProvenance = SpeechAnalysisProvenance(
            purpose: "word_boundary",
            strategyID: "competing_stt2_segment_boundary",
            strategyVersion: "1",
            generatedByCommitSHA: "fixture-sha",
            sourceFPS: 30,
            components: [],
            parameters: [
                SpeechAnalysisParameter(key: "word_boundary_available", value: "false")
            ]
        )
        let analysis = try #require(SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: jobID,
            wordTimings: [
                SubtitleWordTiming(
                    text: decomposedHan,
                    tokenIDs: [11],
                    provenanceStrategyID: wordProvenance.strategyID,
                    start: 1,
                    end: 1.5,
                    probability: 0.9
                ),
                SubtitleWordTiming(
                    text: "글!",
                    tokenIDs: [12, 13],
                    provenanceStrategyID: wordProvenance.strategyID,
                    start: 2,
                    end: 3,
                    probability: 0.8
                )
            ],
            vadSpeechRanges: [
                RecognitionTimeRange(start: 1, end: 1.5),
                RecognitionTimeRange(start: 2, end: 3)
            ],
            vadStatus: "complete",
            subtitleCues: [
                SubtitleSegment(index: 1, start: 1, end: 3, text: "한글!")
            ],
            canonicalFPS: 30,
            totalCanonicalFrames: 300,
            sourceFrameMaps: [
                SpeechTimelineSourceFrameMap(
                    clipID: "clip-1",
                    sourceID: "source-1",
                    canonicalFrameRate: SpeechTimelineFrameRate(fps: 30),
                    canonicalFrameRange: SpeechTimelineFrameRange(start: 0, end: 300),
                    sourceFrameRate: SpeechTimelineFrameRate(fps: 60),
                    sourceFrameRange: SpeechTimelineFrameRange(start: 120, end: 720)
                )
            ],
            provenances: [competingWordProvenance, wordProvenance, vadProvenance]
        ))

        #expect(analysis.schema == SpeechTimelineAnalysis.currentSchema)
        #expect(analysis.wordCount == 2)
        #expect(analysis.graphemeCount == 3)
        #expect(analysis.silenceCount == 3)
        #expect(analysis.unknownCount == 0)
        #expect(analysis.subtitleCues.map(\.text) == ["한글!"])
        #expect(analysis.recognizedWordText == decomposedHan + "글!")
        #expect(analysis.provenanceTable.map(\.provenance.purpose) == [
            "grapheme_boundary", "vad_silence_boundaries", "word_boundary", "word_boundary"
        ])

        let words = analysis.units.filter { $0.kind == .word }
        #expect(words[0].text == decomposedHan)
        #expect(words[0].tokenIDs == [11])
        #expect(words[0].canonicalFrameRange == SpeechTimelineFrameRange(start: 30, end: 45))
        #expect(words[0].sourceFrameSpans.first?.sourceFrameRange == SpeechTimelineFrameRange(start: 180, end: 210))
        #expect(words.allSatisfy { $0.timingQuality == .alignedAcoustic })
        #expect(words.allSatisfy { word in
            analysis.provenanceTable.first { $0.id == word.provenanceID }?
                .provenance.strategyID == wordProvenance.strategyID
        })

        let graphemes = analysis.units.filter { $0.kind == .grapheme }
        #expect(graphemes[0].text == String(decomposedHan.dropFirst()))
        #expect(graphemes.allSatisfy { $0.timingQuality == .estimatedProportional })
        #expect(graphemes.allSatisfy { $0.flags.contains("not_acoustically_recognized") })
        #expect(graphemes.allSatisfy { grapheme in
            analysis.provenanceTable.first { $0.id == grapheme.provenanceID }?
                .provenance.parameters.contains {
                    $0.key == "parent_word_strategy_id"
                        && $0.value == wordProvenance.strategyID
                } == true
        })

        let silences = analysis.units.filter { $0.kind == .silence }
        #expect(silences.map(\.canonicalFrameRange) == [
            SpeechTimelineFrameRange(start: 0, end: 30),
            SpeechTimelineFrameRange(start: 45, end: 60),
            SpeechTimelineFrameRange(start: 90, end: 300)
        ])

        let encoded = try JSONEncoder().encode(analysis)
        #expect(try JSONDecoder().decode(SpeechTimelineAnalysis.self, from: encoded) == analysis)
    }

    @Test func speechTimelineDistinguishesPureSilenceFromUnanalysedAudio() throws {
        let pureSilence = try #require(SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: jobID,
            wordTimings: [],
            vadSpeechRanges: [],
            vadStatus: "empty",
            subtitleCues: [],
            canonicalFPS: 30,
            totalCanonicalFrames: 90,
            sourceFrameMaps: [],
            provenances: []
        ))
        let unavailable = try #require(SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: jobID,
            wordTimings: [],
            vadSpeechRanges: [],
            vadStatus: "unavailable",
            subtitleCues: [],
            canonicalFPS: 30,
            totalCanonicalFrames: 90,
            sourceFrameMaps: [],
            provenances: []
        ))

        #expect(pureSilence.silenceCount == 1)
        #expect(pureSilence.unknownCount == 0)
        #expect(pureSilence.units[0].canonicalFrameRange == SpeechTimelineFrameRange(start: 0, end: 90))
        #expect(pureSilence.units[0].flags.contains("whole_media_silence"))
        #expect(unavailable.silenceCount == 0)
        #expect(unavailable.unknownCount == 1)
        #expect(unavailable.units[0].flags.contains("not_classified_as_silence"))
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

    @Test func deterministicWordBoundaryFixtureReportsMAEWithoutChangingText() {
        let expectedStart = 0.92
        let expectedEnd = 2.08
        // Keep this fixture below the CPS repair threshold so it measures only
        // decoder-boundary snapping rather than the independent readability rail.
        let original = packet(1.00, 2.00, "Text stays")
        let result = SubtitleTimingRefinementPipeline.refined(
            [original],
            profile: .genericInitial,
            context: context(
                words: [
                    SubtitleWordTiming(
                        start: expectedStart,
                        end: expectedEnd,
                        probability: 0.9
                    )
                ],
                fps: 25
            )
        )
        let refined = result.packets[0]
        let baselineMAE = (
            abs(original.start - expectedStart) + abs(original.end - expectedEnd)
        ) / 2
        let refinedMAE = (
            abs(refined.start - expectedStart) + abs(refined.end - expectedEnd)
        ) / 2

        #expect(refined.text == original.text)
        #expect(refinedMAE < baselineMAE)
        #expect(refinedMAE < 1e-9)
        print(
            "BENCHMARK word_boundary_synthetic fps=25 "
                + "baseline_mae_sec=\(baselineMAE) refined_mae_sec=\(refinedMAE) "
                + "baseline_mae_frames=\(baselineMAE * 25) "
                + "refined_mae_frames=\(refinedMAE * 25) text_unchanged=true"
        )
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
            quantizesToFrameGrid: false,
            mergesIdenticalAdjacentText: policy.mergesIdenticalAdjacentText,
            identicalTextMergeMaximumGapSeconds: policy.identicalTextMergeMaximumGapSeconds,
            identicalTextMergeFoldsCase: policy.identicalTextMergeFoldsCase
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

    // MARK: S3 ④ adjacent identical-text merge

    /// A shipping policy with only the identical-text merge constants changed,
    /// so each case below moves exactly one number.
    private func mergePolicy(
        merges: Bool = true,
        gapSeconds: TimeInterval = 1.0,
        foldsCase: Bool = true
    ) -> SubtitleTimingPolicy {
        let base = SubtitleTimingPolicy.shippingDefault
        return SubtitleTimingPolicy(
            requestsWordTimestamps: base.requestsWordTimestamps,
            wordBoundarySnapMaximumSeconds: base.wordBoundarySnapMaximumSeconds,
            wordBoundaryMinimumProbability: base.wordBoundaryMinimumProbability,
            speechEdgeSnapMaximumSeconds: base.speechEdgeSnapMaximumSeconds,
            speechEdgeLeadInSeconds: base.speechEdgeLeadInSeconds,
            speechEdgeLeadOutSeconds: base.speechEdgeLeadOutSeconds,
            maximumEdgeShiftSeconds: base.maximumEdgeShiftSeconds,
            minimumCueSeparationSeconds: base.minimumCueSeparationSeconds,
            restoresMinimumDurationAfterSnap: base.restoresMinimumDurationAfterSnap,
            capsMaximumDurationAfterSnap: base.capsMaximumDurationAfterSnap,
            repairsCPSAfterSnap: base.repairsCPSAfterSnap,
            usesLinguisticBoundaries: base.usesLinguisticBoundaries,
            sentenceBoundaryMinimumCompactChars: base.sentenceBoundaryMinimumCompactChars,
            clauseBoundaryMinimumCompactChars: base.clauseBoundaryMinimumCompactChars,
            linguisticMinimumTailCompactChars: base.linguisticMinimumTailCompactChars,
            quantizesToFrameGrid: base.quantizesToFrameGrid,
            mergesIdenticalAdjacentText: merges,
            identicalTextMergeMaximumGapSeconds: gapSeconds,
            identicalTextMergeFoldsCase: foldsCase
        )
    }

    /// Direct S3 ④ call — exactly the one `packagedDrafts` makes on raw cues.
    private func merged(
        _ packets: [RecognitionDraftSubtitlePacket],
        profile: WhisperSubtitlePackagingProfile = .genericInitial,
        policy: SubtitleTimingPolicy = .shippingDefault,
        languageTag: String? = "en-US",
        exactCutTimes: [TimeInterval] = []
    ) -> (packets: [RecognitionDraftSubtitlePacket], metrics: SubtitleTimingRefinementMetrics) {
        var metrics = SubtitleTimingRefinementMetrics()
        let result = SubtitleTimingRefinementPipeline.mergedIdenticalAdjacentText(
            packets,
            profile: profile,
            policy: policy,
            languageTag: languageTag,
            exactCutTimes: exactCutTimes,
            metrics: &metrics
        )
        return (result, metrics)
    }

    /// The owner-reported defect: the decoder emits the same sentence twice in
    /// a row. One cue survives, spanning the first start and the second end,
    /// and it keeps the first cue's identity, text and speaker.
    @Test func twoIdenticalAdjacentCaptionsBecomeOneCueSpanningBothEdges() {
        let firstID = UUID(uuidString: "0000000A-0000-0000-0000-000000000001")!
        let secondID = UUID(uuidString: "0000000A-0000-0000-0000-000000000002")!
        let result = merged([
            packet(1.0, 2.0, "Hello world", sequence: 1, id: firstID, speaker: "S1"),
            packet(2.4, 3.4, "Hello world", sequence: 2, id: secondID, speaker: "S1")
        ])
        #expect(result.packets.count == 1)
        #expect(result.packets[0].id == firstID)
        #expect(result.packets[0].sequence == 1)
        #expect(result.packets[0].text == "Hello world")
        #expect(result.packets[0].speakerID == "S1")
        #expect(abs(result.packets[0].start - 1.0) < 1e-9)
        #expect(abs(result.packets[0].end - 3.4) < 1e-9)
        #expect(result.metrics.identicalTextAdjacentMergeCount == 1)
    }

    /// An overlapping repeat — what a failed window-overlap hand-off leaves —
    /// is the same rule, from the other side of the gap.
    @Test func anOverlappingIdenticalRepeatIsCollapsedToo() {
        let result = merged([
            packet(1.0, 2.6, "Hello world", sequence: 1, id: UUID()),
            packet(2.2, 3.4, "Hello world", sequence: 2, id: UUID())
        ])
        #expect(result.packets.count == 1)
        #expect(abs(result.packets[0].end - 3.4) < 1e-9)
        #expect(result.metrics.identicalTextAdjacentMergeCount == 1)
    }

    /// Repeated speech that is genuinely far apart is not a decoder loop, so it
    /// stays two captions.
    @Test func anIdenticalCaptionBeyondTheMergeGapStaysASeparateCue() {
        let result = merged([
            packet(1.0, 2.0, "Hello world", sequence: 1, id: UUID()),
            packet(3.5, 4.5, "Hello world", sequence: 2, id: UUID())
        ])
        #expect(result.packets.count == 2)
        #expect(result.metrics.identicalTextAdjacentMergeCount == 0)
        #expect(abs(result.packets[1].start - 3.5) < 1e-9)
    }

    /// Over-merge rail: text that differs at all is never merged, however close
    /// the two cues sit.
    @Test func differentTextIsNeverMergedNoMatterHowCloseTheTwoCuesAre() {
        let result = merged([
            packet(1.0, 2.0, "Hello world", sequence: 1, id: UUID()),
            packet(2.0, 3.0, "Hello there", sequence: 2, id: UUID()),
            // A partial repeat (shared head) is deliberately out of scope.
            packet(3.0, 4.0, "Hello world again", sequence: 3, id: UUID())
        ])
        #expect(result.packets.count == 3)
        #expect(result.metrics.identicalTextAdjacentMergeCount == 0)
    }

    @Test func threeIdenticalCaptionsInARowCollapseIntoASingleCue() {
        let result = merged([
            packet(1.0, 1.6, "Hello world", sequence: 1, id: UUID()),
            packet(1.8, 2.4, "Hello world", sequence: 2, id: UUID()),
            packet(2.6, 3.2, "Hello world", sequence: 3, id: UUID())
        ])
        #expect(result.packets.count == 1)
        #expect(abs(result.packets[0].start - 1.0) < 1e-9)
        #expect(abs(result.packets[0].end - 3.2) < 1e-9)
        #expect(result.metrics.identicalTextAdjacentMergeCount == 2)
    }

    /// Normalization is spacing plus locale-aware case folding, and nothing
    /// else. The surviving cue keeps its raw text byte for byte.
    @Test func koreanAndEnglishRepeatsNormalizeSpacingAndCaseBeforeComparing() {
        let korean = merged(
            [
                packet(1.0, 2.0, "  안녕하세요   여러분  ", sequence: 1, id: UUID()),
                packet(2.2, 3.2, "안녕하세요 여러분", sequence: 2, id: UUID())
            ],
            languageTag: "ko-KR"
        )
        #expect(korean.packets.count == 1)
        #expect(korean.packets[0].text == "  안녕하세요   여러분  ")
        #expect(korean.metrics.identicalTextAdjacentMergeCount == 1)

        let english = merged([
            packet(1.0, 2.0, "Hello World", sequence: 1, id: UUID()),
            packet(2.2, 3.2, "hello\nworld", sequence: 2, id: UUID())
        ])
        #expect(english.packets.count == 1)
        #expect(english.packets[0].text == "Hello World")
        #expect(english.metrics.identicalTextAdjacentMergeCount == 1)

        // Punctuation stays significant: this pair is two different sentences.
        let punctuated = merged([
            packet(1.0, 2.0, "Hello world", sequence: 1, id: UUID()),
            packet(2.2, 3.2, "Hello world?", sequence: 2, id: UUID())
        ])
        #expect(punctuated.packets.count == 2)
        #expect(punctuated.metrics.identicalTextAdjacentMergeCount == 0)

        // With case folding off, the same English pair stays two cues.
        let unfolded = merged(
            [
                packet(1.0, 2.0, "Hello World", sequence: 1, id: UUID()),
                packet(2.2, 3.2, "hello world", sequence: 2, id: UUID())
            ],
            policy: mergePolicy(foldsCase: false)
        )
        #expect(unfolded.packets.count == 2)
        #expect(unfolded.metrics.identicalTextAdjacentMergeCount == 0)
    }

    @Test func aMergedIdenticalPairIsClampedBackToTheL1HardMaximumDuration() {
        let profile = WhisperSubtitlePackagingProfile.genericInitial
        let result = merged(
            [
                packet(1.0, 3.0, "Hi there", sequence: 1, id: UUID()),
                packet(3.2, 5.5, "Hi there", sequence: 2, id: UUID())
            ],
            profile: profile
        )
        #expect(result.packets.count == 1)
        #expect(result.metrics.identicalTextAdjacentMergeCount == 1)
        #expect(
            result.packets[0].end - result.packets[0].start
                <= profile.hardMaxDurationSec + 1e-9
        )
        #expect(abs(result.packets[0].end - (1.0 + profile.hardMaxDurationSec)) < 1e-9)
        #expect(result.metrics.maximumDurationClampCount == 1)
    }

    /// A caption must never span an exact clip cut, so the cut blocks the
    /// merge exactly as it blocks the L1 short-gap merge.
    @Test func anIdenticalPairSeparatedByAnExactCutIsNotMerged() {
        let pair = [
            packet(1.0, 2.0, "Hello world", sequence: 1, id: UUID()),
            packet(2.4, 3.4, "Hello world", sequence: 2, id: UUID())
        ]
        let withCut = merged(pair, exactCutTimes: [2.2])
        #expect(withCut.packets.count == 2)
        #expect(withCut.metrics.identicalTextAdjacentMergeCount == 0)

        // The same pair with the cut elsewhere still merges.
        let withDistantCut = merged(pair, exactCutTimes: [7.5])
        #expect(withDistantCut.packets.count == 1)
        #expect(withDistantCut.metrics.identicalTextAdjacentMergeCount == 1)
    }

    @Test func identicalTextIsNeverMergedAcrossSpeakersOrRecognitionScopes() {
        let speakers = merged(
            [
                packet(1.0, 2.0, "같은 문장", sequence: 1, id: UUID(), speaker: "S1"),
                packet(2.2, 3.2, "같은 문장", sequence: 2, id: UUID(), speaker: "S2")
            ],
            languageTag: "ko-KR"
        )
        #expect(speakers.packets.count == 2)
        #expect(speakers.metrics.identicalTextAdjacentMergeCount == 0)

        let windows = merged(
            [
                packet(1.0, 2.0, "같은 문장", sequence: 1, id: UUID()),
                packet(
                    2.2,
                    3.2,
                    "같은 문장",
                    sequence: 2,
                    id: UUID(),
                    window: UUID(uuidString: "12345678-1234-1234-1234-123456789012")!
                )
            ],
            languageTag: "ko-KR"
        )
        #expect(windows.packets.count == 2)
        #expect(windows.metrics.identicalTextAdjacentMergeCount == 0)
    }

    @Test func theIdenticalTextMergeIsDeterministicAndGatedByItsOwnConstant() {
        let input = [
            packet(1.0, 2.0, "Hello world", sequence: 1, id: UUID()),
            packet(2.4, 3.4, "Hello world", sequence: 2, id: UUID()),
            packet(9.0, 10.0, "다른 문장", sequence: 3, id: UUID())
        ]
        let first = merged(input, languageTag: "ko-KR")
        let second = merged(input, languageTag: "ko-KR")
        #expect(first.packets == second.packets)
        #expect(first.metrics == second.metrics)
        #expect(first.packets.count == 2)

        // The rule constant gates the merge on its own.
        let ruleOff = merged(input, policy: mergePolicy(merges: false), languageTag: "ko-KR")
        #expect(ruleOff.packets == input)
        #expect(ruleOff.metrics.identicalTextAdjacentMergeCount == 0)

        // The stage kill switch removes it with everything else.
        let stageOff = merged(input, policy: .disabled, languageTag: "ko-KR")
        #expect(stageOff.packets == input)
        #expect(stageOff.metrics.identicalTextAdjacentMergeCount == 0)
    }

    /// End to end through the real publish call: the L1 short-gap merge refuses
    /// this pair (0.8s apart, past `merge_maximum_gap_sec`), and the S3 ④ rule
    /// still collapses it before publish.
    @Test func aDuplicateTheL1ShortGapMergeRefusesIsCollapsedBeforePublish() {
        let profile = WhisperSubtitlePackagingProfile.genericInitial
        #expect(0.8 > min(profile.wordGapBreakSec, profile.mergeMaximumGapSec))
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [
                packet(1.0, 2.0, "Hello world", sequence: 1, id: UUID()),
                packet(2.8, 3.8, "Hello world", sequence: 2, id: UUID())
            ],
            profile: profile,
            timing: context(fps: 30)
        )
        #expect(result.metrics.inputCueCount == 2)
        #expect(result.metrics.mergedAwayCueCount == 0)
        #expect(result.metrics.identicalTextAdjacentMergeCount == 1)
        #expect(result.packets.count == 1)
        #expect(result.packets[0].text == "Hello world")
    }

    /// With the stage off, the same duplicate pair publishes as two captions —
    /// the pre-fix behaviour, restored by `AISS_SUBTITLE_TIMING_POLICY=0`.
    @Test func theKillSwitchRestoresTheDuplicatePairAtPublish() {
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [
                packet(1.0, 2.0, "Hello world", sequence: 1, id: UUID()),
                packet(2.8, 3.8, "Hello world", sequence: 2, id: UUID())
            ],
            profile: .genericInitial,
            timing: .inactive
        )
        #expect(result.packets.count == 2)
        #expect(result.metrics.identicalTextAdjacentMergeCount == 0)
    }

    /// Regression rail for the placement: a long caption whose own text repeats
    /// splits into neighbouring chunks that are legitimately identical. The
    /// merge runs before the splitter, so those chunks must survive.
    @Test func aLongCaptionWhoseSplitChunksRepeatIsNeverCollapsed() {
        let repeated = String(repeating: "가나다라마바사아자차 ", count: 8)
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [packet(0, 12, repeated)],
            profile: .koreanInitial,
            timing: context(languageTag: "ko-KR", fps: 30)
        )
        #expect(result.metrics.identicalTextAdjacentMergeCount == 0)
        #expect(result.packets.count > 1)
        #expect(result.packets.allSatisfy { !$0.text.isEmpty })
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
            "identical_text_adjacent_merge_count",
            "policy_word_boundary_snap_max_sec", "policy_quantizes_to_frame_grid",
            "policy_merges_identical_adjacent_text",
            "policy_identical_text_merge_max_gap_sec",
            "policy_identical_text_merge_folds_case"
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

    @Test func autoCaptionLoRAAndDLPoliciesCanBeDisabledIndependently() throws {
        #expect(
            WhisperSubtitlePackagingProfile.autoCaptionProfile(
                forLanguageTag: "ko-KR",
                usesLoRA: false
            ) == .genericInitial
        )
        #expect(
            WhisperSubtitlePackagingProfile.autoCaptionProfile(
                forLanguageTag: "ko-KR",
                usesLoRA: true
            ) == .forLanguageTag("ko-KR")
        )

        let sourceStart = 1.017
        let chunks = [
            AppleSpeechTranscriptionChunk(
                startTime: sourceStart,
                endTime: 3.243,
                text: "안녕하세요 여러분 오늘은 자막 시작 시간 보정을 확인합니다",
                backend: .speechTranscriber,
                localeIdentifier: "ko-KR"
            )
        ]
        let withoutDL = SpeechAutoCaptionSegmentMapper.refinedSubtitleSegments(
            from: chunks,
            framesPerSecond: 30,
            usesLanguagePackagingPolicy: true,
            usesLearnedDLTiming: false,
            usesWordVADRefinement: false,
            packagesWhenTimingPolicyDisabled: true,
            recordsProbe: false
        )
        let withDL = SpeechAutoCaptionSegmentMapper.refinedSubtitleSegments(
            from: chunks,
            framesPerSecond: 30,
            usesLanguagePackagingPolicy: true,
            usesLearnedDLTiming: true,
            usesWordVADRefinement: true,
            packagesWhenTimingPolicyDisabled: true,
            recordsProbe: false
        )

        let firstWithoutDL = try #require(withoutDL.first)
        #expect(firstWithoutDL.start == sourceStart)
        #expect(withDL.allSatisfy { row in
            let startFrame = FrameClockSync.frame(for: row.start, fps: 30, mode: .nearest)
            let endFrame = FrameClockSync.frame(for: row.end, fps: 30, mode: .nearest)
            return FrameClockSync.time(for: startFrame, fps: 30) == row.start
                && FrameClockSync.time(for: endFrame, fps: 30) == row.end
        })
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
