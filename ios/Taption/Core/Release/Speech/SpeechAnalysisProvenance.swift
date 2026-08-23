import Foundation
import TaptionSubtitlePolicy

/// One runtime or model participating in a persisted speech-analysis result.
/// Code and model identity stay separate so a permissive wrapper can never hide
/// an unverified model artifact.
nonisolated struct SpeechAnalysisComponentProvenance: Codable, Equatable, Sendable {
    let role: String
    let engineID: String
    let engineVersion: String
    let modelID: String
    let modelVersion: String
    let artifactSHA256: String
    let codeLicense: String
    let modelLicense: String
    let source: String
}

/// Stable key/value storage used instead of a dictionary so project JSON and
/// cache headers have deterministic order and therefore deterministic hashes.
nonisolated struct SpeechAnalysisParameter: Codable, Equatable, Sendable {
    let key: String
    let value: String
}

/// Reopen-safe evidence attached to VAD, silence and word-boundary analysis.
/// `generatedByCommitSHA` identifies first-party fusion code while component
/// hashes identify third-party artifacts independently.
nonisolated struct SpeechAnalysisProvenance: Codable, Equatable, Sendable {
    static let currentSchema = "taption.speech_analysis_provenance.v1"

    let schema: String
    let purpose: String
    let strategyID: String
    let strategyVersion: String
    let generatedByCommitSHA: String
    let timingDomain: String
    let sourceFPS: Double?
    let components: [SpeechAnalysisComponentProvenance]
    let parameters: [SpeechAnalysisParameter]

    init(
        schema: String = SpeechAnalysisProvenance.currentSchema,
        purpose: String,
        strategyID: String,
        strategyVersion: String,
        generatedByCommitSHA: String,
        timingDomain: String = "seconds_before_existing_canonical_frame_mapping",
        sourceFPS: Double? = nil,
        components: [SpeechAnalysisComponentProvenance],
        parameters: [SpeechAnalysisParameter]
    ) {
        self.schema = schema
        self.purpose = purpose
        self.strategyID = strategyID
        self.strategyVersion = strategyVersion
        self.generatedByCommitSHA = generatedByCommitSHA
        self.timingDomain = timingDomain
        if let sourceFPS, sourceFPS.isFinite, sourceFPS > 0 {
            self.sourceFPS = sourceFPS
        } else {
            self.sourceFPS = nil
        }
        self.components = components.sorted {
            if $0.role != $1.role { return $0.role < $1.role }
            return $0.engineID < $1.engineID
        }
        self.parameters = parameters.sorted {
            if $0.key != $1.key { return $0.key < $1.key }
            return $0.value < $1.value
        }
    }

    static let legacyUnknown = SpeechAnalysisProvenance(
        purpose: "unknown",
        strategyID: "legacy_unknown",
        strategyVersion: "unknown",
        generatedByCommitSHA: "unavailable",
        components: [],
        parameters: []
    )

    func withSourceFPS(_ fps: Double?) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            schema: schema,
            purpose: purpose,
            strategyID: strategyID,
            strategyVersion: strategyVersion,
            generatedByCommitSHA: generatedByCommitSHA,
            timingDomain: timingDomain,
            sourceFPS: fps,
            components: components,
            parameters: parameters
        )
    }

    /// Stable analysis identity deliberately excludes only the app commit. VAD
    /// caches store ranges *after* frame-grid normalization, so source FPS is
    /// part of the key; code/model license and source fields are included so a
    /// legal-provenance correction can never be hidden by an older cache entry.
    var cacheKeyComponent: String {
        let componentKeys = components.map {
            [
                $0.role,
                $0.engineID,
                $0.engineVersion,
                $0.modelID,
                $0.modelVersion,
                $0.artifactSHA256,
                $0.codeLicense,
                $0.modelLicense,
                $0.source
            ].joined(separator: ":")
        }
        let parameterKeys = parameters.map { "\($0.key)=\($0.value)" }
        let sourceFPSKey = sourceFPS.map { String(Double($0)) } ?? "unresolved_source_fps"
        return (
            [schema, purpose, strategyID, strategyVersion, timingDomain, sourceFPSKey]
                + componentKeys
                + parameterKeys
        )
            .joined(separator: "|")
    }

    var estimatedUTF8ByteCount: Int {
        cacheKeyComponent.utf8.count
            + generatedByCommitSHA.utf8.count
            + timingDomain.utf8.count
            + 64
    }

    /// Stable, duplicate-free storage for project state and final recognition
    /// packets. Results from different strategies (for example STT1 and STT2)
    /// remain distinct even when they share the same purpose.
    static func normalized(_ values: [SpeechAnalysisProvenance]) -> [SpeechAnalysisProvenance] {
        var seen: Set<String> = []
        return values
            .sorted {
                if $0.purpose != $1.purpose { return $0.purpose < $1.purpose }
                return $0.cacheKeyComponent < $1.cacheKeyComponent
            }
            .filter { seen.insert($0.cacheKeyComponent).inserted }
    }

    /// Structured diagnostics intentionally contain no recognized text, file
    /// path or media identity. Indexed fields keep every component/license/hash
    /// visible without deriving unstable keys from third-party identifiers.
    func automationFields(prefix: String) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "\(prefix)_schema": .string(schema),
            "\(prefix)_purpose": .string(purpose),
            "\(prefix)_strategy_id": .string(strategyID),
            "\(prefix)_strategy_version": .string(strategyVersion),
            "\(prefix)_generated_by_commit_sha": .string(generatedByCommitSHA),
            "\(prefix)_timing_domain": .string(timingDomain),
            "\(prefix)_component_count": .int(components.count),
            "\(prefix)_parameter_count": .int(parameters.count)
        ]
        if let sourceFPS {
            fields["\(prefix)_source_fps"] = .double(sourceFPS)
        }
        for (index, component) in components.enumerated() {
            let key = "\(prefix)_component_\(index)"
            fields["\(key)_role"] = .string(component.role)
            fields["\(key)_engine_id"] = .string(component.engineID)
            fields["\(key)_engine_version"] = .string(component.engineVersion)
            fields["\(key)_model_id"] = .string(component.modelID)
            fields["\(key)_model_version"] = .string(component.modelVersion)
            fields["\(key)_artifact_sha256"] = .string(component.artifactSHA256)
            fields["\(key)_code_license"] = .string(component.codeLicense)
            fields["\(key)_model_license"] = .string(component.modelLicense)
            fields["\(key)_source"] = .string(component.source)
        }
        for (index, parameter) in parameters.enumerated() {
            fields["\(prefix)_parameter_\(index)_key"] = .string(parameter.key)
            fields["\(prefix)_parameter_\(index)_value"] = .string(parameter.value)
        }
        return fields
    }
}

nonisolated enum SpeechAnalysisKnownArtifacts {
    static func learnedSubtitlePolicy(
        _ resolution: LearnedSubtitlePolicyResolution,
        usesWordVADRefinement: Bool
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: "subtitle_policy",
            strategyID: "language_policy_resolution",
            strategyVersion: LanguageSubtitlePolicyLibrary.policyVersion,
            generatedByCommitSHA: BuildInfo.commitSHA,
            components: [],
            parameters: [
                SpeechAnalysisParameter(
                    key: "requested_language",
                    value: resolution.requestedLanguageTag
                ),
                SpeechAnalysisParameter(
                    key: "language_hint",
                    value: resolution.hintLanguageTag
                ),
                SpeechAnalysisParameter(
                    key: "detected_language",
                    value: resolution.detectedLanguageTag ?? ""
                ),
                SpeechAnalysisParameter(
                    key: "effective_language",
                    value: resolution.effectiveLanguageTag
                ),
                SpeechAnalysisParameter(
                    key: "language_resolution_source",
                    value: resolution.languageResolutionSource
                ),
                SpeechAnalysisParameter(
                    key: "resolved_language",
                    value: resolution.resolvedLanguage
                ),
                SpeechAnalysisParameter(
                    key: "lora_requested",
                    value: String(resolution.requestedLoRA)
                ),
                SpeechAnalysisParameter(
                    key: "lora_effective",
                    value: String(resolution.effectiveLoRA)
                ),
                SpeechAnalysisParameter(key: "lora_status", value: resolution.loraStatus),
                SpeechAnalysisParameter(
                    key: "lora_profile_id",
                    value: resolution.loraProfileID ?? ""
                ),
                SpeechAnalysisParameter(
                    key: "dl_requested",
                    value: String(resolution.requestedDL)
                ),
                SpeechAnalysisParameter(
                    key: "dl_effective",
                    value: String(resolution.effectiveDL)
                ),
                SpeechAnalysisParameter(key: "dl_status", value: resolution.dlStatus),
                SpeechAnalysisParameter(
                    key: "dl_profile_id",
                    value: resolution.dlProfileID ?? ""
                ),
                SpeechAnalysisParameter(
                    key: "uses_word_vad_refinement",
                    value: String(usesWordVADRefinement)
                ),
                SpeechAnalysisParameter(
                    key: "policy_bundle_sha256",
                    value: LanguageSubtitlePolicyLibrary.bundleSHA256
                )
            ]
        )
    }

    static let libfvadCommit = "532ab666c20d3cfda38bca63abbb0f152706c369"
    static let libfvadPayloadSHA256 = "00e01b74b025fbbd6f63023df415cae663d0f9f6fdf478e2954fd6c739dbcf24"
    static let webRTCAPMCommit = "846fe90a289f58b7c9303a635142aa2c7caa93e5"

    static var webRTCAPMBinarySHA256: String {
        #if targetEnvironment(simulator)
        "ad99de78bc6efcdf580bd1a744ee7fdecddcd8f45f208f2b7a7c905bf6bd1015"
        #else
        "dd6c6f2b11f1233e6ccfdbd5f50fb9b512135e8dcf53753392d08db6c190b90e"
        #endif
    }

    static let libfvad = SpeechAnalysisComponentProvenance(
        role: "primary_vad",
        engineID: "dpirch/libfvad",
        engineVersion: libfvadCommit,
        modelID: "webrtc_gmm_vad_tables",
        modelVersion: libfvadCommit,
        artifactSHA256: libfvadPayloadSHA256,
        codeLicense: "BSD-3-Clause",
        modelLicense: "BSD-3-Clause_embedded_source_tables",
        source: "https://github.com/dpirch/libfvad"
    )

    static let firstPartyDSP = SpeechAnalysisComponentProvenance(
        role: "boundary_support",
        engineID: "taption.adaptive_dsp_vad_support",
        engineVersion: "1",
        modelID: "none",
        modelVersion: "not_applicable",
        artifactSHA256: "first_party_source_at_generated_by_commit_sha",
        codeLicense: "Taption-proprietary",
        modelLicense: "not_applicable",
        source: "app_bundle"
    )

    static var webRTCAPMNoiseSuppression: SpeechAnalysisComponentProvenance {
        SpeechAnalysisComponentProvenance(
            role: "noise_suppression_preprocessor",
            engineID: "webrtc-audio-processing",
            engineVersion: webRTCAPMCommit,
            modelID: "apm_noise_suppression_moderate",
            modelVersion: "v2.1",
            artifactSHA256: webRTCAPMBinarySHA256,
            codeLicense: "BSD-3-Clause+Apache-2.0-notices",
            modelLicense: "BSD-noticed_embedded_rnnoise_assets",
            source: "https://gitlab.freedesktop.org/pulseaudio/webrtc-audio-processing"
        )
    }

    static let argmaxOSSSwiftVersion = "1.0.0"
    static let argmaxOSSSwiftRevision = "25c62997041c134b03ca82731ce2f6fd2cae1eb9"

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func whisperWordBoundaries(
        descriptor: WhisperRecognitionModelDescriptor,
        installInfo: WhisperRecognitionModelInstallInfo?,
        languageTag: String,
        sourceFPS: Double?,
        wordTimestampsEnabled: Bool,
        alignmentHeadsAvailable: Bool
    ) -> SpeechAnalysisProvenance {
        let installedVersion = nonEmpty(installInfo?.installedVersion)
            ?? descriptor.availableVersion
        let artifactSHA256 = nonEmpty(installInfo?.checksum)
            ?? nonEmpty(descriptor.checksum)
            ?? "unavailable_unverified_local_artifact"
        return SpeechAnalysisProvenance(
            purpose: "word_boundary",
            strategyID: "whisper_attention_dtw:\(descriptor.id.rawValue)",
            strategyVersion: "1",
            generatedByCommitSHA: BuildInfo.commitSHA,
            sourceFPS: sourceFPS,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "word_boundary_alignment",
                    engineID: "argmaxinc/argmax-oss-swift",
                    engineVersion: "\(argmaxOSSSwiftVersion)@\(argmaxOSSSwiftRevision)",
                    modelID: descriptor.runtimeVariant,
                    modelVersion: installedVersion,
                    artifactSHA256: artifactSHA256,
                    codeLicense: "MIT+Apache-2.0-notices",
                    modelLicense: "MIT",
                    source: "https://github.com/argmaxinc/argmax-oss-swift"
                )
            ],
            parameters: [
                SpeechAnalysisParameter(key: "alignment_heads_available", value: String(alignmentHeadsAvailable)),
                SpeechAnalysisParameter(key: "language_tag", value: languageTag),
                SpeechAnalysisParameter(key: "model_repository", value: descriptor.modelRepository),
                SpeechAnalysisParameter(key: "word_timestamps_enabled", value: String(wordTimestampsEnabled))
            ]
        )
    }

    static func appleSpeechWordBoundaries(
        languageTag: String,
        sourceFPS: Double?
    ) -> SpeechAnalysisProvenance {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersion
        let osVersionString = "\(osVersion.majorVersion).\(osVersion.minorVersion).\(osVersion.patchVersion)"
        return SpeechAnalysisProvenance(
            purpose: "word_boundary",
            strategyID: "apple_speechtranscriber_system_segmentation",
            strategyVersion: "1",
            generatedByCommitSHA: BuildInfo.commitSHA,
            sourceFPS: sourceFPS,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "transcript_boundary_provider",
                    engineID: "com.apple.Speech.SpeechTranscriber",
                    engineVersion: "iOS \(osVersionString)",
                    modelID: "system_managed_locale_model",
                    modelVersion: "unavailable_system_managed",
                    artifactSHA256: "unavailable_system_managed",
                    codeLicense: "Apple-platform-SDK-terms",
                    modelLicense: "Apple-system-managed-model-terms",
                    source: "system_framework"
                )
            ],
            parameters: [
                SpeechAnalysisParameter(key: "boundary_granularity", value: "segment_not_word"),
                SpeechAnalysisParameter(key: "language_tag", value: languageTag),
                SpeechAnalysisParameter(key: "word_boundary_available", value: "false")
            ]
        )
    }

    static func proportionalGraphemeBoundaries(
        sourceFPS: Double?,
        parentWordStrategyID: String?
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: "grapheme_boundary",
            strategyID: "unicode_extended_grapheme_proportional_v1",
            strategyVersion: "1",
            generatedByCommitSHA: BuildInfo.commitSHA,
            sourceFPS: sourceFPS,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "grapheme_boundary_derivation",
                    engineID: "taption.swift_character_proportional_aligner",
                    engineVersion: "1",
                    modelID: "none",
                    modelVersion: "not_applicable",
                    artifactSHA256: "first_party_source_at_generated_by_commit_sha",
                    codeLicense: "Taption-proprietary",
                    modelLicense: "not_applicable",
                    source: "app_bundle"
                )
            ],
            parameters: [
                SpeechAnalysisParameter(
                    key: "grapheme_definition",
                    value: "Swift.Character_unicode_extended_grapheme_cluster"
                ),
                SpeechAnalysisParameter(
                    key: "parent_word_strategy_id",
                    value: parentWordStrategyID ?? "unavailable"
                ),
                SpeechAnalysisParameter(
                    key: "timing_quality",
                    value: "estimated_proportional_not_acoustic"
                ),
                SpeechAnalysisParameter(
                    key: "weighting",
                    value: "letters_numbers=4;punctuation_symbols=1;whitespace=0"
                )
            ]
        )
    }

    static func subtitleBoundaryMidpointFallback(
        sourceFPS: Double?,
        boundaryDLStatus: String
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: "subtitle_boundary",
            strategyID: "taption.subtitle_boundary.midpoint_50_50_v1",
            strategyVersion: "1",
            generatedByCommitSHA: BuildInfo.commitSHA,
            timingDomain: "canonical_integer_frames",
            sourceFPS: sourceFPS,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "boundary_fallback",
                    engineID: "taption.integer_frame_midpoint",
                    engineVersion: "1",
                    modelID: "none",
                    modelVersion: "not_applicable",
                    artifactSHA256: "first_party_source_at_generated_by_commit_sha",
                    codeLicense: "Taption-proprietary",
                    modelLicense: "not_applicable",
                    source: "app_bundle"
                )
            ],
            parameters: [
                SpeechAnalysisParameter(key: "boundary_dl_status", value: boundaryDLStatus),
                SpeechAnalysisParameter(key: "fallback_ratio", value: "1:1"),
                SpeechAnalysisParameter(key: "odd_frame_rule", value: "floor_from_left_end")
            ]
        )
    }

    static func subtitleBoundaryRatioFallback(
        sourceFPS: Double?,
        boundaryDLStatus: String
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: "subtitle_boundary",
            strategyID: "taption.subtitle_boundary.vad_ratio_30_70_v1",
            strategyVersion: "1",
            generatedByCommitSHA: BuildInfo.commitSHA,
            timingDomain: "canonical_integer_frames",
            sourceFPS: sourceFPS,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "boundary_fallback",
                    engineID: "taption.integer_frame_vad_ratio",
                    engineVersion: "1",
                    modelID: "none",
                    modelVersion: "not_applicable",
                    artifactSHA256: "first_party_source_at_generated_by_commit_sha",
                    codeLicense: "Taption-proprietary",
                    modelLicense: "not_applicable",
                    source: "app_bundle"
                )
            ],
            parameters: [
                SpeechAnalysisParameter(key: "boundary_dl_status", value: boundaryDLStatus),
                SpeechAnalysisParameter(key: "fallback_ratio", value: "3:7"),
                SpeechAnalysisParameter(
                    key: "integer_frame_rule",
                    value: "floor_from_left_with_minimum_one_frame"
                )
            ]
        )
    }

    static func subtitleBoundaryMLP(
        sourceFPS: Double,
        modelID: String,
        modelVersion: String,
        artifactSHA256: String,
        codeLicense: String,
        modelLicense: String,
        sourceRevision: String,
        architecture: String,
        predictedRatio: Double,
        confidence: Double,
        trainingExampleCount: Int,
        testMediaCount: Int,
        testExampleCount: Int,
        testMAERatio: Double,
        testMAEFrames: Double,
        ratioBaselineMAE: Double,
        ratioBaselineMAEFrames: Double,
        medianBaselineMAE: Double,
        medianBaselineMAEFrames: Double
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: "subtitle_boundary_dl",
            strategyID: "taption.subtitle_boundary.mlp_v1",
            strategyVersion: modelVersion,
            generatedByCommitSHA: BuildInfo.commitSHA,
            timingDomain: "canonical_integer_frames",
            sourceFPS: sourceFPS,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "subtitle_boundary_model",
                    engineID: "taption.first_party_dense_runtime",
                    engineVersion: "1",
                    modelID: modelID,
                    modelVersion: modelVersion,
                    artifactSHA256: artifactSHA256,
                    codeLicense: codeLicense,
                    modelLicense: modelLicense,
                    source: "app_bundle"
                )
            ],
            parameters: [
                SpeechAnalysisParameter(key: "offline", value: "true"),
                SpeechAnalysisParameter(key: "actual_neural_inference", value: "true"),
                SpeechAnalysisParameter(
                    key: "architecture",
                    value: architecture
                ),
                SpeechAnalysisParameter(key: "source_revision", value: sourceRevision),
                SpeechAnalysisParameter(key: "predicted_ratio", value: String(predictedRatio)),
                SpeechAnalysisParameter(key: "confidence", value: String(confidence)),
                SpeechAnalysisParameter(
                    key: "training_example_count",
                    value: String(trainingExampleCount)
                ),
                SpeechAnalysisParameter(key: "test_media_count", value: String(testMediaCount)),
                SpeechAnalysisParameter(key: "test_example_count", value: String(testExampleCount)),
                SpeechAnalysisParameter(key: "test_mae_ratio", value: String(testMAERatio)),
                SpeechAnalysisParameter(key: "test_mae_frames", value: String(testMAEFrames)),
                SpeechAnalysisParameter(
                    key: "ratio_30_70_baseline_mae",
                    value: String(ratioBaselineMAE)
                ),
                SpeechAnalysisParameter(
                    key: "ratio_30_70_baseline_mae_frames",
                    value: String(ratioBaselineMAEFrames)
                ),
                SpeechAnalysisParameter(
                    key: "training_median_baseline_mae",
                    value: String(medianBaselineMAE)
                ),
                SpeechAnalysisParameter(
                    key: "training_median_baseline_mae_frames",
                    value: String(medianBaselineMAEFrames)
                )
            ]
        )
    }

    static func subtitleBoundaryMLPUnavailable(
        sourceFPS: Double,
        status: String
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: "subtitle_boundary_dl",
            strategyID: "taption.subtitle_boundary.mlp_v1",
            strategyVersion: "unavailable",
            generatedByCommitSHA: BuildInfo.commitSHA,
            timingDomain: "canonical_integer_frames",
            sourceFPS: sourceFPS,
            components: [],
            parameters: [
                SpeechAnalysisParameter(key: "offline", value: "true"),
                SpeechAnalysisParameter(key: "actual_neural_inference", value: "false"),
                SpeechAnalysisParameter(key: "runtime_status", value: status)
            ]
        )
    }

    static func subtitleBoundaryExactCutFinalizer(
        sourceFPS: Double?,
        snapThresholdFrames: Int
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: "subtitle_boundary",
            strategyID: "taption.subtitle_boundary.exact_cut_finalizer_v1",
            strategyVersion: "1",
            generatedByCommitSHA: BuildInfo.commitSHA,
            timingDomain: "canonical_integer_frames",
            sourceFPS: sourceFPS,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "final_boundary_authority",
                    engineID: "taption.exact_cut_magnet",
                    engineVersion: "1",
                    modelID: "none",
                    modelVersion: "not_applicable",
                    artifactSHA256: "first_party_source_at_generated_by_commit_sha",
                    codeLicense: "Taption-proprietary",
                    modelLicense: "not_applicable",
                    source: "app_bundle"
                )
            ],
            parameters: [
                SpeechAnalysisParameter(key: "priority", value: "highest_final"),
                SpeechAnalysisParameter(
                    key: "snap_threshold_frames",
                    value: String(max(0, snapThresholdFrames))
                )
            ]
        )
    }

    static func subtitleLearnedTimingPolicy(
        profile: SubtitleDLTimingProfile,
        sourceFPS: Double?
    ) -> SpeechAnalysisProvenance {
        SpeechAnalysisProvenance(
            purpose: "subtitle_readability_timing",
            strategyID: "taption.learned_timing_policy:\(profile.profileID)",
            strategyVersion: profile.policyVersion,
            generatedByCommitSHA: BuildInfo.commitSHA,
            timingDomain: "canonical_integer_frames",
            sourceFPS: sourceFPS,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "learned_policy_artifact",
                    engineID: "taption.language_subtitle_policy",
                    engineVersion: profile.policyVersion,
                    modelID: profile.profileID,
                    modelVersion: profile.policyVersion,
                    artifactSHA256: profile.sourceSHA256,
                    codeLicense: "Taption-proprietary",
                    modelLicense: "Taption-proprietary-policy-data",
                    source: "app_bundle"
                )
            ],
            parameters: [
                SpeechAnalysisParameter(
                    key: "actual_neural_boundary_inference",
                    value: "false"
                ),
                SpeechAnalysisParameter(
                    key: "maximum_gap_bridge_sec",
                    value: String(profile.maximumGapBridgeSec)
                ),
                SpeechAnalysisParameter(
                    key: "word_gap_break_sec",
                    value: String(profile.wordGapBreakSec)
                )
            ]
        )
    }
}

/// Exact rational rate stored beside every persisted speech timeline. Seconds
/// are decoder I/O only; integer frames remain the project authority.
nonisolated struct SpeechTimelineFrameRate: Codable, Equatable, Hashable, Sendable {
    let numerator: Int32
    let denominator: Int32

    init(fps: Double) {
        let rate = FrameTimeQuantizer.rate(for: fps)
        numerator = rate.numerator
        denominator = rate.denominator
    }

    var framesPerSecond: Double {
        guard denominator > 0 else { return 0 }
        return Double(numerator) / Double(denominator)
    }
}

/// Half-open frame interval `[start, end)`.
nonisolated struct SpeechTimelineFrameRange: Codable, Equatable, Hashable, Sendable {
    let start: Int
    let end: Int

    init(start: Int, end: Int) {
        self.start = max(0, start)
        self.end = max(self.start, end)
    }

    var duration: Int { end - start }
}

/// One visible portion of a canonical interval mapped back onto the source
/// clip's own frame clock. A word that crosses clips owns multiple spans rather
/// than pretending two different source clocks are one range.
nonisolated struct SpeechTimelineSourceFrameSpan: Codable, Equatable, Sendable {
    let clipID: String
    let sourceID: String
    let sourceFrameRate: SpeechTimelineFrameRate
    let canonicalFrameRange: SpeechTimelineFrameRange
    let sourceFrameRange: SpeechTimelineFrameRange
}

/// Pure mapping input assembled from the current NLE clip graph before the
/// off-main speech timeline builder runs.
nonisolated struct SpeechTimelineSourceFrameMap: Equatable, Sendable {
    let clipID: String
    let sourceID: String
    let canonicalFrameRate: SpeechTimelineFrameRate
    let canonicalFrameRange: SpeechTimelineFrameRange
    let sourceFrameRate: SpeechTimelineFrameRate
    let sourceFrameRange: SpeechTimelineFrameRange

    func sourceFrame(forCanonicalFrame frame: Int) -> Int {
        let boundedFrame = min(
            max(frame, canonicalFrameRange.start),
            canonicalFrameRange.end
        )
        let offset = boundedFrame - canonicalFrameRange.start
        let canonicalDuration = canonicalFrameRange.duration
        let sourceDuration = sourceFrameRange.duration
        guard canonicalDuration > 0, sourceDuration > 0 else {
            return sourceFrameRange.start
        }
        let convertedOffset: Int
        let (numerator, overflow) = Int64(offset)
            .multipliedReportingOverflow(by: Int64(sourceDuration))
        let denominator = Int64(canonicalDuration)
        if overflow || denominator <= 0 {
            convertedOffset = Int(
                (Double(offset) * Double(sourceDuration) / Double(canonicalDuration)).rounded()
            )
        } else {
            let quotient = numerator / denominator
            let remainder = numerator % denominator
            let threshold = (denominator / 2) + (denominator % 2)
            convertedOffset = Int(quotient + (remainder >= threshold ? 1 : 0))
        }
        return min(
            max(sourceFrameRange.start + convertedOffset, sourceFrameRange.start),
            sourceFrameRange.end
        )
    }
}

nonisolated enum SpeechTimelineUnitKind: String, Codable, Equatable, Sendable {
    case word
    case grapheme
    case silence
    case unknown
}

nonisolated enum SpeechTimelineTimingQuality: String, Codable, Equatable, Sendable {
    case alignedAcoustic = "aligned_acoustic"
    case engineReported = "engine_reported"
    case estimatedProportional = "estimated_proportional"
    case binaryVADComplement = "binary_vad_complement"
    case unknown
}

/// One unit in the immutable recognition hierarchy. `text` stays verbatim for
/// words and graphemes; silence/unknown units carry an empty string.
nonisolated struct SpeechTimelineUnit: Codable, Equatable, Sendable {
    let id: String
    let kind: SpeechTimelineUnitKind
    let parentID: String?
    let ordinal: Int
    let text: String
    let tokenIDs: [Int]
    let canonicalFrameRange: SpeechTimelineFrameRange
    let sourceFrameSpans: [SpeechTimelineSourceFrameSpan]
    let confidence: Double?
    let confidenceKind: String
    let timingQuality: SpeechTimelineTimingQuality
    let provenanceID: String?
    let flags: [String]
}

/// Final subtitle text/timing snapshot kept next to raw decoder words. Later
/// subtitle edits may change the canonical subtitle track without erasing this
/// original recognition evidence.
nonisolated struct SpeechTimelineSubtitleCue: Codable, Equatable, Sendable {
    let id: String
    let ordinal: Int
    let text: String
    let canonicalFrameRange: SpeechTimelineFrameRange
    let sourceFrameSpans: [SpeechTimelineSourceFrameSpan]
    let flags: [String]
}

nonisolated struct SpeechTimelineProvenanceRecord: Codable, Equatable, Sendable {
    let id: String
    let provenance: SpeechAnalysisProvenance
}

/// Reopen-safe word, visible-character and silence result for one completed
/// recognition job. The project manifest separately hashes the encoded asset.
nonisolated struct SpeechTimelineAnalysis: Codable, Equatable, Sendable {
    static let currentSchema = "taption.speech_timeline_analysis.v1"

    let schema: String
    let recognitionJobID: String
    let canonicalFrameRate: SpeechTimelineFrameRate
    let totalCanonicalFrames: Int
    let vadStatus: String
    let subtitleCues: [SpeechTimelineSubtitleCue]
    let units: [SpeechTimelineUnit]
    let provenanceTable: [SpeechTimelineProvenanceRecord]
    /// Optional additive v1 field so projects written before final-boundary
    /// provenance continue to decode without migration.
    let boundaryDecisions: [SubtitleFinalBoundaryDecision]?

    var wordCount: Int { units.filter { $0.kind == .word }.count }
    var graphemeCount: Int { units.filter { $0.kind == .grapheme }.count }
    var silenceCount: Int { units.filter { $0.kind == .silence }.count }
    var unknownCount: Int { units.filter { $0.kind == .unknown }.count }

    /// Verbatim decoder reconstruction. Leading separators carried by Whisper
    /// words remain present; editable subtitle normalization is not consulted.
    var recognizedWordText: String {
        units.lazy.filter { $0.kind == .word }.map(\.text).joined()
    }
}

/// Deterministic phase-one strategy: retain Whisper word/token evidence, derive
/// Unicode graphemes inside each word, and materialize VAD's exact complement.
/// Grapheme boundaries are explicitly estimated, never reported as acoustic
/// character recognition.
nonisolated enum SpeechTimelineAnalysisBuilder {
    static func make(
        recognitionJobID: UUID,
        wordTimings: [SubtitleWordTiming],
        vadSpeechRanges: [RecognitionTimeRange],
        vadStatus: String,
        subtitleCues: [SubtitleSegment],
        canonicalFPS: Double,
        totalCanonicalFrames: Int,
        sourceFrameMaps: [SpeechTimelineSourceFrameMap],
        provenances: [SpeechAnalysisProvenance],
        boundaryDecisions: [SubtitleFinalBoundaryDecision] = []
    ) -> SpeechTimelineAnalysis? {
        guard canonicalFPS.isFinite,
              canonicalFPS > 0,
              totalCanonicalFrames > 0 else {
            return nil
        }

        let frameRate = SpeechTimelineFrameRate(fps: canonicalFPS)
        let words = normalizedWordTimings(wordTimings)
        let normalizedInputProvenances = SpeechAnalysisProvenance.normalized(provenances)
        let wordProvenanceCandidates = normalizedInputProvenances.filter {
            $0.purpose == "word_boundary"
        }
        let fallbackWordStrategyID = wordProvenanceCandidates.count == 1
            ? wordProvenanceCandidates[0].strategyID
            : nil
        func effectiveWordStrategyID(for word: SubtitleWordTiming) -> String? {
            word.provenanceStrategyID ?? fallbackWordStrategyID
        }
        let parentWordStrategyIDs = Array(
            Set(words.compactMap(effectiveWordStrategyID))
        ).sorted()
        let derivedGraphemeProvenances: [SpeechAnalysisProvenance]
        if words.isEmpty {
            derivedGraphemeProvenances = []
        } else if parentWordStrategyIDs.isEmpty {
            derivedGraphemeProvenances = [
                SpeechAnalysisKnownArtifacts.proportionalGraphemeBoundaries(
                    sourceFPS: canonicalFPS,
                    parentWordStrategyID: nil
                )
            ]
        } else {
            derivedGraphemeProvenances = parentWordStrategyIDs.map {
                SpeechAnalysisKnownArtifacts.proportionalGraphemeBoundaries(
                    sourceFPS: canonicalFPS,
                    parentWordStrategyID: $0
                )
            }
        }
        let normalizedProvenances = SpeechAnalysisProvenance.normalized(
            normalizedInputProvenances + derivedGraphemeProvenances
        )
        let provenanceTable = normalizedProvenances.enumerated().map { index, value in
            SpeechTimelineProvenanceRecord(id: "provenance:\(index)", provenance: value)
        }
        func provenanceID(for purpose: String, strategyID: String?) -> String? {
            let candidates = provenanceTable.filter { $0.provenance.purpose == purpose }
            if let strategyID {
                return candidates.first { $0.provenance.strategyID == strategyID }?.id
            }
            return candidates.count == 1 ? candidates[0].id : nil
        }
        func graphemeProvenanceID(parentWordStrategyID: String?) -> String? {
            let parentStrategyValue = parentWordStrategyID ?? "unavailable"
            return provenanceTable.first { record in
                record.provenance.purpose == "grapheme_boundary"
                    && record.provenance.parameters.contains {
                        $0.key == "parent_word_strategy_id"
                            && $0.value == parentStrategyValue
                    }
            }?.id
        }

        let orderedSourceMaps = sourceFrameMaps.sorted { lhs, rhs in
            if lhs.canonicalFrameRange.start != rhs.canonicalFrameRange.start {
                return lhs.canonicalFrameRange.start < rhs.canonicalFrameRange.start
            }
            if lhs.canonicalFrameRange.end != rhs.canonicalFrameRange.end {
                return lhs.canonicalFrameRange.end < rhs.canonicalFrameRange.end
            }
            return lhs.clipID < rhs.clipID
        }
        let cues = subtitleCues
            .filter { !$0.isGap && !$0.text.isEmpty }
            .enumerated()
            .compactMap { offset, cue -> SpeechTimelineSubtitleCue? in
                guard let range = canonicalRange(
                    start: cue.start,
                    end: cue.end,
                    fps: canonicalFPS,
                    totalFrames: totalCanonicalFrames,
                    startMode: .nearest,
                    endMode: .nearest,
                    requiresNonEmpty: true
                ) else {
                    return nil
                }
                let spans = sourceSpans(for: range, maps: orderedSourceMaps)
                return SpeechTimelineSubtitleCue(
                    id: "cue:\(cue.id.uuidString.lowercased())",
                    ordinal: offset,
                    text: cue.text,
                    canonicalFrameRange: range,
                    sourceFrameSpans: spans,
                    flags: spans.isEmpty ? ["source_mapping_unavailable"] : []
                )
            }

        func segmentID(for cue: SpeechTimelineSubtitleCue) -> UUID? {
            guard cue.id.hasPrefix("cue:") else { return nil }
            return UUID(uuidString: String(cue.id.dropFirst("cue:".count)))
        }
        func pairKey(left: UUID, right: UUID) -> String {
            "\(left.uuidString.lowercased())|\(right.uuidString.lowercased())"
        }
        var cuesBySegmentID: [UUID: SpeechTimelineSubtitleCue] = [:]
        for cue in cues {
            if let id = segmentID(for: cue) { cuesBySegmentID[id] = cue }
        }
        let adjacentCuePairs = Set(
            (0..<max(0, cues.count - 1)).compactMap { index -> String? in
                guard let leftID = segmentID(for: cues[index]),
                      let rightID = segmentID(for: cues[index + 1]) else {
                    return nil
                }
                return pairKey(left: leftID, right: rightID)
            }
        )
        let persistedBoundaryDecisions = boundaryDecisions
            .filter { decision in
                guard decision.leftSegmentID != decision.rightSegmentID,
                      let leftCue = cuesBySegmentID[decision.leftSegmentID],
                      let rightCue = cuesBySegmentID[decision.rightSegmentID],
                      adjacentCuePairs.contains(pairKey(
                          left: decision.leftSegmentID,
                          right: decision.rightSegmentID
                      )),
                      [
                        decision.leftEndFrameBeforeResolution,
                        decision.resolvedBoundaryFrame
                      ].contains(leftCue.canonicalFrameRange.end),
                      rightCue.canonicalFrameRange.start == decision.resolvedBoundaryFrame else {
                    return false
                }
                let resolvedFrameIsValid = decision.resolvedBoundaryFrame
                    > decision.leftEndFrameBeforeResolution
                    && decision.resolvedBoundaryFrame
                        <= decision.rightStartFrameBeforeResolution
                    && decision.resolvedBoundaryFrame <= totalCanonicalFrames
                return decision.leftEndFrameBeforeResolution >= 0
                    && decision.rightStartFrameBeforeResolution
                        >= decision.leftEndFrameBeforeResolution
                    && resolvedFrameIsValid
                    && provenanceTable.contains {
                        $0.provenance.strategyID == decision.provenanceStrategyID
                    }
            }
            .sorted { lhs, rhs in
                if lhs.resolvedBoundaryFrame != rhs.resolvedBoundaryFrame {
                    return lhs.resolvedBoundaryFrame < rhs.resolvedBoundaryFrame
                }
                if lhs.leftSegmentID != rhs.leftSegmentID {
                    return lhs.leftSegmentID.uuidString < rhs.leftSegmentID.uuidString
                }
                return lhs.rightSegmentID.uuidString < rhs.rightSegmentID.uuidString
            }

        var units: [SpeechTimelineUnit] = []
        units.reserveCapacity(words.count * 5 + vadSpeechRanges.count + 1)

        for (wordIndex, word) in words.enumerated() {
            guard let range = canonicalRange(
                start: word.start,
                end: word.end,
                fps: canonicalFPS,
                totalFrames: totalCanonicalFrames,
                startMode: .nearest,
                endMode: .nearest,
                requiresNonEmpty: true
            ) else {
                continue
            }
            let wordID = "word:\(wordIndex)"
            let spans = sourceSpans(for: range, maps: orderedSourceMaps)
            let wordStrategyID = effectiveWordStrategyID(for: word)
            let wordProvenanceID = provenanceID(
                for: "word_boundary",
                strategyID: wordStrategyID
            )
            let graphemeProvenanceID = graphemeProvenanceID(
                parentWordStrategyID: wordStrategyID
            )
            var wordFlags = ["raw_recognition_word"]
            if spans.isEmpty { wordFlags.append("source_mapping_unavailable") }
            units.append(
                SpeechTimelineUnit(
                    id: wordID,
                    kind: .word,
                    parentID: parentCueID(for: range, cues: cues),
                    ordinal: wordIndex,
                    text: word.text,
                    tokenIDs: word.tokenIDs,
                    canonicalFrameRange: range,
                    sourceFrameSpans: spans,
                    confidence: word.probability,
                    confidenceKind: "engine_word_probability_uncalibrated",
                    timingQuality: wordProvenanceID == nil ? .engineReported : .alignedAcoustic,
                    provenanceID: wordProvenanceID,
                    flags: wordFlags.sorted()
                )
            )

            let graphemes = audibleGraphemes(in: word.text)
            let weights = graphemes.map { graphemeWeight($0.character) }
            let totalWeight = max(1, weights.reduce(0, +))
            var accumulatedWeight = 0
            for (graphemeIndex, grapheme) in graphemes.enumerated() {
                let startOffset = proportionalOffset(
                    duration: range.duration,
                    accumulatedWeight: accumulatedWeight,
                    totalWeight: totalWeight
                )
                accumulatedWeight += weights[graphemeIndex]
                let endOffset = proportionalOffset(
                    duration: range.duration,
                    accumulatedWeight: accumulatedWeight,
                    totalWeight: totalWeight
                )
                let graphemeRange = SpeechTimelineFrameRange(
                    start: range.start + startOffset,
                    end: range.start + endOffset
                )
                let graphemeSpans = sourceSpans(for: graphemeRange, maps: orderedSourceMaps)
                var graphemeFlags = [
                    "not_acoustically_recognized",
                    "unicode_extended_grapheme_cluster"
                ]
                if grapheme.isPunctuationOrSymbol {
                    graphemeFlags.append("non_acoustic_punctuation_or_symbol")
                }
                if graphemeSpans.isEmpty {
                    graphemeFlags.append("source_mapping_unavailable")
                }
                units.append(
                    SpeechTimelineUnit(
                        id: "grapheme:\(wordIndex):\(graphemeIndex)",
                        kind: .grapheme,
                        parentID: wordID,
                        ordinal: graphemeIndex,
                        text: String(grapheme.character),
                        tokenIDs: [],
                        canonicalFrameRange: graphemeRange,
                        sourceFrameSpans: graphemeSpans,
                        confidence: word.probability,
                        confidenceKind: "inherited_word_probability_uncalibrated",
                        timingQuality: .estimatedProportional,
                        provenanceID: graphemeProvenanceID,
                        flags: graphemeFlags.sorted()
                    )
                )
            }
        }

        let authoritativeVAD = vadStatus == "complete" || vadStatus == "empty"
        if authoritativeVAD {
            let speechFrames = normalizedSpeechFrameRanges(
                vadSpeechRanges,
                fps: canonicalFPS,
                totalFrames: totalCanonicalFrames
            )
            let silenceRanges = complement(
                of: speechFrames,
                totalFrames: totalCanonicalFrames
            )
            let vadProvenanceID = provenanceID(
                for: "vad_silence_boundaries",
                strategyID: nil
            )
            for (index, range) in silenceRanges.enumerated() {
                let spans = sourceSpans(for: range, maps: orderedSourceMaps)
                var flags = ["vad_complement", silenceClass(for: range, totalFrames: totalCanonicalFrames)]
                if spans.isEmpty { flags.append("source_mapping_unavailable") }
                units.append(
                    SpeechTimelineUnit(
                        id: "silence:\(index)",
                        kind: .silence,
                        parentID: nil,
                        ordinal: index,
                        text: "",
                        tokenIDs: [],
                        canonicalFrameRange: range,
                        sourceFrameSpans: spans,
                        confidence: nil,
                        confidenceKind: "binary_vad_no_calibrated_probability",
                        timingQuality: .binaryVADComplement,
                        provenanceID: vadProvenanceID,
                        flags: flags.sorted()
                    )
                )
            }
        } else {
            let range = SpeechTimelineFrameRange(start: 0, end: totalCanonicalFrames)
            let spans = sourceSpans(for: range, maps: orderedSourceMaps)
            var flags = ["not_classified_as_silence", "vad_status:\(vadStatus)"]
            if spans.isEmpty { flags.append("source_mapping_unavailable") }
            units.append(
                SpeechTimelineUnit(
                    id: "unknown:0",
                    kind: .unknown,
                    parentID: nil,
                    ordinal: 0,
                    text: "",
                    tokenIDs: [],
                    canonicalFrameRange: range,
                    sourceFrameSpans: spans,
                    confidence: nil,
                    confidenceKind: "unavailable",
                    timingQuality: .unknown,
                    provenanceID: nil,
                    flags: flags.sorted()
                )
            )
        }

        return SpeechTimelineAnalysis(
            schema: SpeechTimelineAnalysis.currentSchema,
            recognitionJobID: recognitionJobID.uuidString.lowercased(),
            canonicalFrameRate: frameRate,
            totalCanonicalFrames: totalCanonicalFrames,
            vadStatus: vadStatus,
            subtitleCues: cues,
            units: units,
            provenanceTable: provenanceTable,
            boundaryDecisions: persistedBoundaryDecisions.isEmpty
                ? nil
                : persistedBoundaryDecisions
        )
    }

    private struct AudibleGrapheme {
        let character: Character
        let isPunctuationOrSymbol: Bool
    }

    private static func audibleGraphemes(in text: String) -> [AudibleGrapheme] {
        text.compactMap { character in
            let scalars = character.unicodeScalars
            let isWhitespace = scalars.allSatisfy {
                CharacterSet.whitespacesAndNewlines.contains($0)
            }
            guard !isWhitespace else { return nil }
            let isPunctuationOrSymbol = scalars.allSatisfy {
                CharacterSet.punctuationCharacters.contains($0)
                    || CharacterSet.symbols.contains($0)
            }
            return AudibleGrapheme(
                character: character,
                isPunctuationOrSymbol: isPunctuationOrSymbol
            )
        }
    }

    private static func graphemeWeight(_ character: Character) -> Int {
        character.unicodeScalars.allSatisfy {
            CharacterSet.punctuationCharacters.contains($0)
                || CharacterSet.symbols.contains($0)
        } ? 1 : 4
    }

    private static func proportionalOffset(
        duration: Int,
        accumulatedWeight: Int,
        totalWeight: Int
    ) -> Int {
        guard duration > 0, totalWeight > 0, accumulatedWeight > 0 else { return 0 }
        let numerator = Int64(duration) * Int64(accumulatedWeight)
        let denominator = Int64(totalWeight)
        let quotient = numerator / denominator
        let remainder = numerator % denominator
        let threshold = (denominator / 2) + (denominator % 2)
        return min(duration, Int(quotient + (remainder >= threshold ? 1 : 0)))
    }

    private static func normalizedWordTimings(
        _ values: [SubtitleWordTiming]
    ) -> [SubtitleWordTiming] {
        var result: [SubtitleWordTiming] = []
        for value in values
            .filter({
                $0.end > $0.start
                    && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            })
            .sorted(by: wordTimingPrecedes) {
            if result.last != value {
                result.append(value)
            }
        }
        return result
    }

    private static func wordTimingPrecedes(
        _ lhs: SubtitleWordTiming,
        _ rhs: SubtitleWordTiming
    ) -> Bool {
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end < rhs.end }
        if lhs.text != rhs.text { return lhs.text < rhs.text }
        return lhs.tokenIDs.lexicographicallyPrecedes(rhs.tokenIDs)
    }

    private static func canonicalRange(
        start: TimeInterval,
        end: TimeInterval,
        fps: Double,
        totalFrames: Int,
        startMode: FrameRoundingMode,
        endMode: FrameRoundingMode,
        requiresNonEmpty: Bool
    ) -> SpeechTimelineFrameRange? {
        guard start.isFinite, end.isFinite, end > start, totalFrames > 0 else { return nil }
        let startFrame = min(
            max(0, FrameTimeQuantizer.frame(for: max(0, start), fps: fps, mode: startMode)),
            totalFrames
        )
        var endFrame = min(
            max(0, FrameTimeQuantizer.frame(for: max(0, end), fps: fps, mode: endMode)),
            totalFrames
        )
        if requiresNonEmpty, endFrame <= startFrame, startFrame < totalFrames {
            endFrame = startFrame + 1
        }
        guard endFrame >= startFrame, !requiresNonEmpty || endFrame > startFrame else { return nil }
        return SpeechTimelineFrameRange(start: startFrame, end: endFrame)
    }

    private static func normalizedSpeechFrameRanges(
        _ ranges: [RecognitionTimeRange],
        fps: Double,
        totalFrames: Int
    ) -> [SpeechTimelineFrameRange] {
        let ordered = ranges.compactMap {
            canonicalRange(
                start: $0.start,
                end: $0.end,
                fps: fps,
                totalFrames: totalFrames,
                startMode: .floor,
                endMode: .ceil,
                requiresNonEmpty: true
            )
        }.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.end < $1.end
        }
        var merged: [SpeechTimelineFrameRange] = []
        for range in ordered {
            if let last = merged.last, range.start <= last.end {
                merged[merged.count - 1] = SpeechTimelineFrameRange(
                    start: last.start,
                    end: max(last.end, range.end)
                )
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    private static func complement(
        of speech: [SpeechTimelineFrameRange],
        totalFrames: Int
    ) -> [SpeechTimelineFrameRange] {
        var cursor = 0
        var result: [SpeechTimelineFrameRange] = []
        for range in speech {
            if range.start > cursor {
                result.append(SpeechTimelineFrameRange(start: cursor, end: range.start))
            }
            cursor = max(cursor, range.end)
        }
        if cursor < totalFrames {
            result.append(SpeechTimelineFrameRange(start: cursor, end: totalFrames))
        }
        return result
    }

    private static func silenceClass(
        for range: SpeechTimelineFrameRange,
        totalFrames: Int
    ) -> String {
        if range.start == 0, range.end == totalFrames { return "whole_media_silence" }
        if range.start == 0 { return "leading_silence" }
        if range.end == totalFrames { return "trailing_silence" }
        return "inter_speech_silence"
    }

    private static func sourceSpans(
        for range: SpeechTimelineFrameRange,
        maps: [SpeechTimelineSourceFrameMap]
    ) -> [SpeechTimelineSourceFrameSpan] {
        maps.compactMap { map in
            let start = max(range.start, map.canonicalFrameRange.start)
            let end = min(range.end, map.canonicalFrameRange.end)
            guard end > start else { return nil }
            return SpeechTimelineSourceFrameSpan(
                clipID: map.clipID,
                sourceID: map.sourceID,
                sourceFrameRate: map.sourceFrameRate,
                canonicalFrameRange: SpeechTimelineFrameRange(start: start, end: end),
                sourceFrameRange: SpeechTimelineFrameRange(
                    start: map.sourceFrame(forCanonicalFrame: start),
                    end: map.sourceFrame(forCanonicalFrame: end)
                )
            )
        }
    }

    private static func parentCueID(
        for range: SpeechTimelineFrameRange,
        cues: [SpeechTimelineSubtitleCue]
    ) -> String? {
        cues
            .map { cue in
                (
                    cue,
                    max(
                        0,
                        min(range.end, cue.canonicalFrameRange.end)
                            - max(range.start, cue.canonicalFrameRange.start)
                    )
                )
            }
            .filter { $0.1 > 0 }
            .max { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
                return lhs.0.ordinal > rhs.0.ordinal
            }?
            .0.id
    }
}
