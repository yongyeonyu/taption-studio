import Foundation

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
}
