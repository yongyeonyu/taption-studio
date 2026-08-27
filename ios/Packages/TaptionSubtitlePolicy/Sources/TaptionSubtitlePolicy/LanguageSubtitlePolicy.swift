import CryptoKit
import Foundation

public struct LanguagePolicyManifest: Decodable, Equatable, Sendable {
    public let schema: String
    public let policyVersion: String
    public let bundleSHA256: String
    public let files: [String: String]

    enum CodingKeys: String, CodingKey {
        case schema, files
        case policyVersion = "policy_version"
        case bundleSHA256 = "bundle_sha256"
    }
}

public struct LanguagePolicyProfilePair: Decodable, Equatable, Sendable {
    public let loraPolicyID: String?
    public let dlPolicyID: String?

    enum CodingKeys: String, CodingKey {
        case loraPolicyID = "lora_policy_id"
        case dlPolicyID = "dl_policy_id"
    }
}

public struct LanguagePolicyRegistry: Decodable, Equatable, Sendable {
    public let schema: String
    public let policyVersion: String
    public let defaultPolicyID: String
    public let symbolPolicyID: String
    public let languageAliases: [String: String]
    public let languageProfiles: [String: LanguagePolicyProfilePair]
    public let profileFiles: [String: String]

    enum CodingKeys: String, CodingKey {
        case schema
        case policyVersion = "policy_version"
        case defaultPolicyID = "default_policy_id"
        case symbolPolicyID = "symbol_policy_id"
        case languageAliases = "language_aliases"
        case languageProfiles = "language_profiles"
        case profileFiles = "profile_files"
    }
}

public struct LanguagePackagingPolicy: Decodable, Equatable, Sendable {
    public let targetCompactCharsMin: Int
    public let targetCompactCharsMax: Int
    public let hardMaxCompactChars: Int
    public let hardMaxDurationMinSec: TimeInterval
    public let hardMaxDurationSec: TimeInterval
    public let minDurationSec: TimeInterval
    public let maxCPS: Double
    public let maxDisplayLines: Int
    public let orphanLineMaxChars: Int
    public let wordGapBreakSec: TimeInterval

    enum CodingKeys: String, CodingKey {
        case targetCompactCharsMin = "target_compact_chars_min"
        case targetCompactCharsMax = "target_compact_chars_max"
        case hardMaxCompactChars = "hard_max_compact_chars"
        case hardMaxDurationMinSec = "hard_max_duration_min_sec"
        case hardMaxDurationSec = "hard_max_duration_sec"
        case minDurationSec = "min_duration_sec"
        case maxCPS = "max_cps"
        case maxDisplayLines = "max_display_lines"
        case orphanLineMaxChars = "orphan_line_max_chars"
        case wordGapBreakSec = "word_gap_break_sec"
    }
}

public struct LanguageSelectionPolicy: Decodable, Equatable, Sendable {
    public let minimumCoverageRatio: Double
    public let maximumGapP95Sec: TimeInterval

    enum CodingKeys: String, CodingKey {
        case minimumCoverageRatio = "minimum_coverage_ratio"
        case maximumGapP95Sec = "maximum_gap_p95_sec"
    }
}

/// Learned timing limits emitted by the DL policy fitter. These values are
/// intentionally separate from the LoRA packaging profile: LoRA decides how
/// text is split, while this payload is the final authority for subtitle edge
/// repair when Timing (DL) is enabled.
public struct LanguageDLTimingPolicy: Decodable, Equatable, Sendable {
    public let hardMaxDurationMinSec: TimeInterval
    public let hardMaxDurationSec: TimeInterval
    public let minDurationSec: TimeInterval
    public let maxCPS: Double
    public let wordGapBreakSec: TimeInterval

    enum CodingKeys: String, CodingKey {
        case hardMaxDurationMinSec = "hard_max_duration_min_sec"
        case hardMaxDurationSec = "hard_max_duration_sec"
        case minDurationSec = "min_duration_sec"
        case maxCPS = "max_cps"
        case wordGapBreakSec = "word_gap_break_sec"
    }

    public var isStructurallyValid: Bool {
        hardMaxDurationMinSec.isFinite
            && hardMaxDurationMinSec > 0
            && hardMaxDurationSec.isFinite
            && hardMaxDurationSec >= hardMaxDurationMinSec
            && minDurationSec.isFinite
            && minDurationSec > 0
            && minDurationSec <= hardMaxDurationSec
            && maxCPS.isFinite
            && maxCPS > 0
            && wordGapBreakSec.isFinite
            && wordGapBreakSec >= 0
    }
}

public struct LanguageLineBreakPolicy: Decodable, Equatable, Sendable {
    public let naturalBreakMinCompactChars: Int
    public let preferredSuffixes: [String]
    public let useLanguageSpecificBoundaryLexicon: Bool?
    public let fallback: String
    public let preserveSourceOrder: Bool

    enum CodingKeys: String, CodingKey {
        case naturalBreakMinCompactChars = "natural_break_min_compact_chars"
        case preferredSuffixes = "preferred_suffixes"
        case useLanguageSpecificBoundaryLexicon = "use_language_specific_boundary_lexicon"
        case fallback
        case preserveSourceOrder = "preserve_source_order"
    }
}

public struct LanguageSplitPolicy: Decodable, Equatable, Sendable {
    public let preferNaturalBoundary: Bool
    public let fallback: String
    public let preserveSourceText: Bool
    public let preserveSourceOrder: Bool

    enum CodingKeys: String, CodingKey {
        case preferNaturalBoundary = "prefer_natural_boundary"
        case fallback
        case preserveSourceText = "preserve_source_text"
        case preserveSourceOrder = "preserve_source_order"
    }
}

public struct LanguageMergePolicy: Decodable, Equatable, Sendable {
    public let enabledForShortPackets: Bool
    public let requireSameScope: Bool
    public let requireSameSpeaker: Bool
    public let maximumGapSec: TimeInterval
    public let strongTerminalSuffixes: [String]
    public let respectHardMaxChars: Bool
    public let respectHardMaxDuration: Bool

    enum CodingKeys: String, CodingKey {
        case enabledForShortPackets = "enabled_for_short_packets"
        case requireSameScope = "require_same_scope"
        case requireSameSpeaker = "require_same_speaker"
        case maximumGapSec = "maximum_gap_sec"
        case strongTerminalSuffixes = "strong_terminal_suffixes"
        case respectHardMaxChars = "respect_hard_max_chars"
        case respectHardMaxDuration = "respect_hard_max_duration"
    }
}

public struct LanguageTimingPriorityPolicy: Decodable, Equatable, Sendable {
    public let order: [String]
    public let immutableCutAlignedEdges: Bool
    public let gapBridgeMustNotCrossCut: Bool

    enum CodingKeys: String, CodingKey {
        case order
        case immutableCutAlignedEdges = "immutable_cut_aligned_edges"
        case gapBridgeMustNotCrossCut = "gap_bridge_must_not_cross_cut"
    }
}

public struct LanguageGapBridgePolicy: Decodable, Equatable, Sendable {
    public let maximumGapSec: TimeInterval
    public let direction: String
    public let requireSameScope: Bool

    enum CodingKeys: String, CodingKey {
        case maximumGapSec = "maximum_gap_sec"
        case direction
        case requireSameScope = "require_same_scope"
    }
}

public struct LanguageBoundaryLexiconEntry: Codable, Equatable, Sendable {
    public let value: String
    public let match: String
    public let boundaryCount: Int
    public let occurrenceCount: Int
    public let mediaCount: Int
    public let boundaryRate: Double

    enum CodingKeys: String, CodingKey {
        case value, match
        case boundaryCount = "boundary_count"
        case occurrenceCount = "occurrence_count"
        case mediaCount = "media_count"
        case boundaryRate = "boundary_rate"
    }
}

public struct LanguageBoundaryLexicon: Codable, Equatable, Sendable {
    public let preferredAfter: [LanguageBoundaryLexiconEntry]
    public let avoidAfter: [LanguageBoundaryLexiconEntry]
    public let preferredContext: [LanguageBoundaryLexiconEntry]

    enum CodingKeys: String, CodingKey {
        case preferredAfter = "preferred_after"
        case avoidAfter = "avoid_after"
        case preferredContext = "preferred_context"
    }
}

public struct LanguageBenchmarkPolicy: Decodable, Equatable, Sendable {
    public let parentheticalTextScore: String
    public let primaryMetrics: [String]

    enum CodingKeys: String, CodingKey {
        case parentheticalTextScore = "parenthetical_text_score"
        case primaryMetrics = "primary_metrics"
    }
}

public struct LanguageLoRAPolicy: Decodable, Equatable, Sendable {
    public let schema: String
    public let policyVersion: String
    public let profileID: String
    public let language: String
    public let learningBatchReady: Bool
    public let releaseEligible: Bool
    public let packaging: LanguagePackagingPolicy
    public let lineBreak: LanguageLineBreakPolicy
    public let split: LanguageSplitPolicy
    public let merge: LanguageMergePolicy
    public let boundaryLexicon: LanguageBoundaryLexicon
    public let benchmark: LanguageBenchmarkPolicy

    enum CodingKeys: String, CodingKey {
        case schema, language, packaging, split, merge, benchmark
        case policyVersion = "policy_version"
        case profileID = "profile_id"
        case learningBatchReady = "learning_batch_ready"
        case releaseEligible = "release_eligible"
        case lineBreak = "line_break"
        case boundaryLexicon = "boundary_lexicon"
    }
}

public struct LanguageDLPolicy: Decodable, Equatable, Sendable {
    public let schema: String
    public let policyVersion: String
    public let profileID: String
    public let language: String
    public let learningBatchReady: Bool
    public let releaseEligible: Bool
    public let textMutationAllowed: Bool
    public let allowedAdjustments: [String]
    public let timingPriority: LanguageTimingPriorityPolicy
    public let selection: LanguageSelectionPolicy
    public let timing: LanguageDLTimingPolicy
    public let gapBridge: LanguageGapBridgePolicy

    enum CodingKeys: String, CodingKey {
        case schema, language, selection, timing
        case policyVersion = "policy_version"
        case profileID = "profile_id"
        case learningBatchReady = "learning_batch_ready"
        case releaseEligible = "release_eligible"
        case textMutationAllowed = "text_mutation_allowed"
        case allowedAdjustments = "allowed_adjustments"
        case timingPriority = "timing_priority"
        case gapBridge = "gap_bridge"
    }
}

public struct GenericLanguagePolicy: Decodable, Equatable, Sendable {
    public let schema: String
    public let policyVersion: String
    public let profileID: String
    public let languageSpecificLoRAEnabled: Bool
    public let languageSpecificDLEnabled: Bool
    public let characterScaleFromKorean: Double
    public let timingPriority: LanguageTimingPriorityPolicy
    public let packaging: LanguagePackagingPolicy
    public let timing: LanguageDLTimingPolicy
    public let selection: LanguageSelectionPolicy
    public let lineBreak: LanguageLineBreakPolicy
    public let split: LanguageSplitPolicy
    public let merge: LanguageMergePolicy
    public let gapBridge: LanguageGapBridgePolicy

    enum CodingKeys: String, CodingKey {
        case schema, packaging, timing, selection, split, merge
        case policyVersion = "policy_version"
        case profileID = "profile_id"
        case languageSpecificLoRAEnabled = "language_specific_lora_enabled"
        case languageSpecificDLEnabled = "language_specific_dl_enabled"
        case characterScaleFromKorean = "character_scale_from_korean"
        case timingPriority = "timing_priority"
        case lineBreak = "line_break"
        case gapBridge = "gap_bridge"
    }
}

public struct SubtitleSymbolPolicy: Decodable, Equatable, Sendable {
    public struct SentenceFinalASCIIPeriodPolicy: Decodable, Equatable, Sendable {
        public let action: String
        public let applyPerLine: Bool
        public let preserveDecimalPeriods: Bool
        public let preserveVersionPeriods: Bool
        public let preserveURLAndEmailPeriods: Bool
        public let preserveEllipsis: Bool
        public let preserveNonASCIIPeriods: Bool

        enum CodingKeys: String, CodingKey {
            case action
            case applyPerLine = "apply_per_line"
            case preserveDecimalPeriods = "preserve_decimal_periods"
            case preserveVersionPeriods = "preserve_version_periods"
            case preserveURLAndEmailPeriods = "preserve_url_and_email_periods"
            case preserveEllipsis = "preserve_ellipsis"
            case preserveNonASCIIPeriods = "preserve_non_ascii_periods"
        }
    }

    public let schema: String
    public let policyVersion: String
    public let profileID: String
    public let languageScope: String
    public let sentenceFinalASCIIPeriod: SentenceFinalASCIIPeriodPolicy

    enum CodingKeys: String, CodingKey {
        case schema
        case policyVersion = "policy_version"
        case profileID = "profile_id"
        case languageScope = "language_scope"
        case sentenceFinalASCIIPeriod = "sentence_final_ascii_period"
    }
}

public struct ResolvedLanguageSubtitlePolicy: Equatable, Sendable {
    public let requestedLanguage: String
    public let resolvedLanguage: String
    public let profileID: String
    public let loraPolicyID: String?
    public let dlPolicyID: String?
    public let languageSpecificLoRAEnabled: Bool
    public let languageSpecificDLEnabled: Bool
    public let loraLearningBatchReady: Bool
    public let dlLearningBatchReady: Bool
    public let loraReleaseEligible: Bool
    public let dlReleaseEligible: Bool
    public let packaging: LanguagePackagingPolicy
    /// The independently resolved DL timing payload. A missing language DL
    /// profile falls back to the generic timing contract without claiming a
    /// language-specific DL identity.
    public let dlTiming: LanguageDLTimingPolicy?
    public let dlAllowedAdjustments: [String]
    public let selection: LanguageSelectionPolicy
    public let lineBreak: LanguageLineBreakPolicy
    public let split: LanguageSplitPolicy
    public let merge: LanguageMergePolicy
    public let gapBridge: LanguageGapBridgePolicy
    public let timingPriority: LanguageTimingPriorityPolicy
    public let boundaryLexicon: LanguageBoundaryLexicon?
    public let symbolPolicy: SubtitleSymbolPolicy

    public var learningBatchReady: Bool {
        loraLearningBatchReady && dlLearningBatchReady
    }

    public var releaseEligible: Bool {
        loraReleaseEligible && dlReleaseEligible
    }
}

public enum LanguagePolicyBundleError: Error, Equatable, Sendable {
    case resourceMissing(String)
    case unsupportedSchema(String)
    case versionMismatch(String)
    case fileHashMismatch(String)
    case bundleHashMismatch
    case profileIDMismatch(String)
    case invalidContract(String)
}

public struct LanguagePolicyBundle: Equatable, Sendable {
    public let manifest: LanguagePolicyManifest
    public let registry: LanguagePolicyRegistry
    public let generic: GenericLanguagePolicy
    public let symbol: SubtitleSymbolPolicy
    public let loraProfiles: [String: LanguageLoRAPolicy]
    public let dlProfiles: [String: LanguageDLPolicy]

    public static func bundled() throws -> LanguagePolicyBundle {
        guard let resourceRoot = Bundle.module.resourceURL else {
            throw LanguagePolicyBundleError.resourceMissing("PolicyArtifacts")
        }
        let artifactRoot = resourceRoot.appendingPathComponent("PolicyArtifacts", isDirectory: true)
        let manifestURL = artifactRoot.appendingPathComponent("language_policy_manifest.json")
        guard let manifestData = try? Data(contentsOf: manifestURL) else {
            throw LanguagePolicyBundleError.resourceMissing("language_policy_manifest.json")
        }
        let manifest = try JSONDecoder().decode(LanguagePolicyManifest.self, from: manifestData)
        var files: [String: Data] = [:]
        files.reserveCapacity(manifest.files.count)
        for filename in manifest.files.keys {
            let url = artifactRoot.appendingPathComponent(filename)
            guard let data = try? Data(contentsOf: url) else {
                throw LanguagePolicyBundleError.resourceMissing(filename)
            }
            files[filename] = data
        }
        return try decode(manifestData: manifestData, files: files)
    }

    public static func decode(
        manifestData: Data,
        files: [String: Data]
    ) throws -> LanguagePolicyBundle {
        let decoder = JSONDecoder()
        let manifest = try decoder.decode(LanguagePolicyManifest.self, from: manifestData)
        guard manifest.schema == "aiss_taption.language_policy_manifest.v1" else {
            throw LanguagePolicyBundleError.unsupportedSchema(manifest.schema)
        }
        guard Set(files.keys) == Set(manifest.files.keys) else {
            throw LanguagePolicyBundleError.invalidContract("manifest_file_set")
        }
        for (filename, expectedHash) in manifest.files {
            guard let data = files[filename], sha256(data) == expectedHash else {
                throw LanguagePolicyBundleError.fileHashMismatch(filename)
            }
        }
        guard bundleSHA256(fileHashes: manifest.files) == manifest.bundleSHA256 else {
            throw LanguagePolicyBundleError.bundleHashMismatch
        }

        guard let registryData = files["language_policy_registry_v1.json"] else {
            throw LanguagePolicyBundleError.resourceMissing("language_policy_registry_v1.json")
        }
        let registry = try decoder.decode(LanguagePolicyRegistry.self, from: registryData)
        guard registry.schema == "aiss_taption.language_policy_registry.v1" else {
            throw LanguagePolicyBundleError.unsupportedSchema(registry.schema)
        }
        guard registry.policyVersion == manifest.policyVersion else {
            throw LanguagePolicyBundleError.versionMismatch("registry")
        }

        func profileData(_ profileID: String) throws -> Data {
            guard let filename = registry.profileFiles[profileID], let data = files[filename] else {
                throw LanguagePolicyBundleError.resourceMissing(profileID)
            }
            return data
        }

        let generic = try decoder.decode(
            GenericLanguagePolicy.self,
            from: profileData(registry.defaultPolicyID)
        )
        let symbol = try decoder.decode(
            SubtitleSymbolPolicy.self,
            from: profileData(registry.symbolPolicyID)
        )
        guard generic.profileID == registry.defaultPolicyID,
              symbol.profileID == registry.symbolPolicyID else {
            throw LanguagePolicyBundleError.profileIDMismatch("default_or_symbol")
        }
        guard generic.policyVersion == manifest.policyVersion,
              symbol.policyVersion == manifest.policyVersion else {
            throw LanguagePolicyBundleError.versionMismatch("default_or_symbol")
        }

        var loraProfiles: [String: LanguageLoRAPolicy] = [:]
        var dlProfiles: [String: LanguageDLPolicy] = [:]
        for (language, pair) in registry.languageProfiles {
            guard pair.loraPolicyID != nil || pair.dlPolicyID != nil else {
                throw LanguagePolicyBundleError.invalidContract("empty_profile_pair_\(language)")
            }
            if let loraPolicyID = pair.loraPolicyID {
                let lora = try decoder.decode(
                    LanguageLoRAPolicy.self,
                    from: profileData(loraPolicyID)
                )
                guard lora.profileID == loraPolicyID else {
                    throw LanguagePolicyBundleError.profileIDMismatch(language)
                }
                guard lora.language == language,
                      lora.policyVersion == manifest.policyVersion else {
                    throw LanguagePolicyBundleError.versionMismatch(language)
                }
                loraProfiles[loraPolicyID] = lora
            }
            if let dlPolicyID = pair.dlPolicyID {
                let dl = try decoder.decode(
                    LanguageDLPolicy.self,
                    from: profileData(dlPolicyID)
                )
                guard dl.profileID == dlPolicyID else {
                    throw LanguagePolicyBundleError.profileIDMismatch(language)
                }
                guard dl.language == language,
                      dl.policyVersion == manifest.policyVersion else {
                    throw LanguagePolicyBundleError.versionMismatch(language)
                }
                dlProfiles[dlPolicyID] = dl
            }
        }

        let bundle = LanguagePolicyBundle(
            manifest: manifest,
            registry: registry,
            generic: generic,
            symbol: symbol,
            loraProfiles: loraProfiles,
            dlProfiles: dlProfiles
        )
        try bundle.validateContracts()
        return bundle
    }

    public func normalizedLanguageKey(_ languageTag: String?) -> String? {
        let normalized = (languageTag ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        if let alias = registry.languageAliases[normalized] {
            return alias
        }
        let base = normalized.split(separator: "-", maxSplits: 1).first.map(String.init) ?? ""
        return registry.languageAliases[base]
    }

    public func resolve(languageTag: String?) -> ResolvedLanguageSubtitlePolicy {
        let requested = languageTag ?? ""
        if let language = normalizedLanguageKey(languageTag),
           let pair = registry.languageProfiles[language] {
            let lora = pair.loraPolicyID.flatMap { loraProfiles[$0] }
            let dl = pair.dlPolicyID.flatMap { dlProfiles[$0] }
            let profileIDs = [lora?.profileID, dl?.profileID].compactMap { $0 }
            return ResolvedLanguageSubtitlePolicy(
                requestedLanguage: requested,
                resolvedLanguage: language,
                profileID: profileIDs.isEmpty
                    ? generic.profileID
                    : profileIDs.joined(separator: "+"),
                loraPolicyID: lora?.profileID,
                dlPolicyID: dl?.profileID,
                languageSpecificLoRAEnabled: lora != nil,
                languageSpecificDLEnabled: dl != nil,
                loraLearningBatchReady: lora?.learningBatchReady ?? false,
                dlLearningBatchReady: dl?.learningBatchReady ?? false,
                loraReleaseEligible: lora?.releaseEligible ?? false,
                dlReleaseEligible: dl?.releaseEligible ?? false,
                packaging: lora?.packaging ?? generic.packaging,
                dlTiming: dl?.timing ?? generic.timing,
                dlAllowedAdjustments: dl?.allowedAdjustments ?? [],
                selection: dl?.selection ?? generic.selection,
                lineBreak: lora?.lineBreak ?? generic.lineBreak,
                split: lora?.split ?? generic.split,
                merge: lora?.merge ?? generic.merge,
                gapBridge: dl?.gapBridge ?? generic.gapBridge,
                timingPriority: dl?.timingPriority ?? generic.timingPriority,
                boundaryLexicon: lora?.boundaryLexicon,
                symbolPolicy: symbol
            )
        }
        return ResolvedLanguageSubtitlePolicy(
            requestedLanguage: requested,
            resolvedLanguage: "generic",
            profileID: generic.profileID,
            loraPolicyID: nil,
            dlPolicyID: nil,
            languageSpecificLoRAEnabled: false,
            languageSpecificDLEnabled: false,
            loraLearningBatchReady: false,
            dlLearningBatchReady: false,
            loraReleaseEligible: false,
            dlReleaseEligible: false,
            packaging: generic.packaging,
            dlTiming: generic.timing,
            dlAllowedAdjustments: [],
            selection: generic.selection,
            lineBreak: generic.lineBreak,
            split: generic.split,
            merge: generic.merge,
            gapBridge: generic.gapBridge,
            timingPriority: generic.timingPriority,
            boundaryLexicon: nil,
            symbolPolicy: symbol
        )
    }

    private func validateContracts() throws {
        let exactOrder = [
            "cut_exact", "source_stt_start", "source_stt_end",
            "line_break_and_split", "gap_bridge"
        ]
        guard generic.schema == "aiss_taption.generic_subtitle_policy.v1",
              symbol.schema == "aiss_taption.subtitle_symbol_policy.v1",
              generic.characterScaleFromKorean == 1.5,
              generic.packaging.targetCompactCharsMin == 24,
              generic.packaging.targetCompactCharsMax == 30,
              generic.packaging.hardMaxCompactChars == 39,
              generic.lineBreak.naturalBreakMinCompactChars == 14,
              generic.packaging.orphanLineMaxChars == 6,
              generic.timing.isStructurallyValid,
              generic.languageSpecificLoRAEnabled == false,
              generic.languageSpecificDLEnabled == false,
              generic.timingPriority.order == exactOrder,
              generic.timingPriority.immutableCutAlignedEdges,
              generic.timingPriority.gapBridgeMustNotCrossCut else {
            throw LanguagePolicyBundleError.invalidContract("generic")
        }
        for lora in loraProfiles.values {
            guard lora.schema == "aiss_taption.language_lora_policy.v1" else {
                throw LanguagePolicyBundleError.unsupportedSchema(lora.schema)
            }
        }
        for dl in dlProfiles.values {
            guard dl.schema == "aiss_taption.language_dl_policy.v1",
                  dl.textMutationAllowed == false,
                  dl.timing.isStructurallyValid,
                  Set(dl.allowedAdjustments) == Set([
                    "subtitle_start", "subtitle_end", "subtitle_spacing"
                  ]),
                  dl.timingPriority.order == exactOrder,
                  dl.timingPriority.immutableCutAlignedEdges,
                  dl.timingPriority.gapBridgeMustNotCrossCut else {
                throw LanguagePolicyBundleError.invalidContract(dl.profileID)
            }
        }
        let terminal = symbol.sentenceFinalASCIIPeriod
        guard terminal.action == "remove_single_terminal_period",
              terminal.applyPerLine,
              terminal.preserveDecimalPeriods,
              terminal.preserveVersionPeriods,
              terminal.preserveURLAndEmailPeriods,
              terminal.preserveEllipsis,
              terminal.preserveNonASCIIPeriods else {
            throw LanguagePolicyBundleError.invalidContract("symbol")
        }
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func bundleSHA256(fileHashes: [String: String]) -> String {
        let fields = fileHashes.keys.sorted().map { filename in
            "\"\(filename)\":\"\(fileHashes[filename] ?? "")\""
        }
        return sha256(Data("{\(fields.joined(separator: ","))}".utf8))
    }
}

public enum LanguageSubtitlePolicyLibrary: Sendable {
    public static let policyVersion = "01.02.00"
    public static let bundleSHA256 = "7aaf2f4d25d48135e0d5569ac4a4e9f76c74a07ad4ff98de3a01adeea2846c55"

    public static let bundledResult: Result<LanguagePolicyBundle, Error> = Result {
        let bundle = try LanguagePolicyBundle.bundled()
        guard bundle.manifest.policyVersion == policyVersion,
              bundle.manifest.bundleSHA256 == bundleSHA256 else {
            throw LanguagePolicyBundleError.bundleHashMismatch
        }
        return bundle
    }

    public static func resolve(languageTag: String?) throws -> ResolvedLanguageSubtitlePolicy {
        try bundledResult.get().resolve(languageTag: languageTag)
    }
}

public enum LanguageSubtitleSymbolPolicy: Sendable {
    /// Removes exactly one terminal ASCII period from each line. Periods inside
    /// decimals, versions, URLs and email addresses, ellipses and non-ASCII
    /// sentence marks remain byte-for-byte unchanged.
    public static func stripSentenceFinalASCIIPeriods(_ text: String) -> String {
        text.components(separatedBy: "\n").map { line in
            let trailingCount = line.reversed().prefix { $0 == " " || $0 == "\t" }.count
            var content = String(line.dropLast(trailingCount))
            if content.hasSuffix("."), !content.hasSuffix("..") {
                content.removeLast()
            }
            return content + String(line.suffix(trailingCount))
        }.joined(separator: "\n")
    }
}
