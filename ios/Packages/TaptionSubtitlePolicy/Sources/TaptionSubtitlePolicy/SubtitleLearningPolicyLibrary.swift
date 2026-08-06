import Foundation

/// Versioned deployment library exported from AI Subtitle Studio's learned
/// subtitle policy. Taption vendors this package, so shipping builds do not
/// depend on a desktop-repository path. The bundled registry verifies every
/// vendored JSON file before language routing.
public enum SubtitleLearningPolicyLibrary: Sendable {
    private static let activeKoreanPolicy: ResolvedLanguageSubtitlePolicy = {
        do {
            return try LanguageSubtitlePolicyLibrary.resolve(languageTag: "ko-KR")
        } catch {
            preconditionFailure("Invalid bundled language policy: \(error)")
        }
    }()

    private static let activeKoreanLoRA: LanguageLoRAPolicy = {
        do {
            let bundle = try LanguageSubtitlePolicyLibrary.bundledResult.get()
            guard let profile = bundle.loraProfiles["kor_lora"] else {
                preconditionFailure("Missing bundled kor_lora profile")
            }
            return profile
        } catch {
            preconditionFailure("Invalid bundled kor_lora policy: \(error)")
        }
    }()

    private static let activeKoreanDL: LanguageDLPolicy = {
        do {
            let bundle = try LanguageSubtitlePolicyLibrary.bundledResult.get()
            guard let profile = bundle.dlProfiles["kor_dl"] else {
                preconditionFailure("Missing bundled kor_dl profile")
            }
            return profile
        } catch {
            preconditionFailure("Invalid bundled kor_dl policy: \(error)")
        }
    }()

    public static let libraryVersion = LanguageSubtitlePolicyLibrary.policyVersion
    public static let expectedSchema = "aiss_taption.language_policy_manifest.v1"
    public static let expectedProfileID = "kor_lora+kor_dl"

    public static let schema = "aiss_taption.language_policy_manifest.v1"
    public static let profileID = "kor_lora+kor_dl"
    /// Hash of the complete language-policy bundle, including its registry,
    /// Korean LoRA/DL pair, generic fallback and shared symbol policy.
    public static let sourceSHA256 = LanguageSubtitlePolicyLibrary.bundleSHA256
    public static let finalSourceSHA256: String? = LanguageSubtitlePolicyLibrary.bundleSHA256
    public static let learningBatchReady = activeKoreanPolicy.learningBatchReady

    public static let targetCompactCharsMin = activeKoreanPolicy.packaging.targetCompactCharsMin
    public static let targetCompactCharsMax = activeKoreanPolicy.packaging.targetCompactCharsMax
    public static let learnedTargetCompactChars = (targetCompactCharsMin + targetCompactCharsMax) / 2
    public static let hardMaxCompactChars = activeKoreanPolicy.packaging.hardMaxCompactChars
    public static let hardMaxDurationMinSec = activeKoreanPolicy.packaging.hardMaxDurationMinSec
    public static let hardMaxDurationSec = activeKoreanPolicy.packaging.hardMaxDurationSec
    public static let minDurationSec = activeKoreanPolicy.packaging.minDurationSec
    public static let maxCPS = activeKoreanPolicy.packaging.maxCPS
    public static let maxDisplayLines = activeKoreanPolicy.packaging.maxDisplayLines
    public static let orphanLineMaxChars = activeKoreanPolicy.packaging.orphanLineMaxChars
    public static let wordGapBreakSec = activeKoreanPolicy.packaging.wordGapBreakSec

    /// Timing (DL) values stay independent from the LoRA packaging values even
    /// when the current checkpoint happens to contain equal numbers.
    public static let dlHardMaxDurationMinSec = activeKoreanDL.timing.hardMaxDurationMinSec
    public static let dlHardMaxDurationSec = activeKoreanDL.timing.hardMaxDurationSec
    public static let dlMinDurationSec = activeKoreanDL.timing.minDurationSec
    public static let dlMaxCPS = activeKoreanDL.timing.maxCPS
    public static let dlWordGapBreakSec = activeKoreanDL.timing.wordGapBreakSec

    public static let minimumCoverageRatio = activeKoreanPolicy.selection.minimumCoverageRatio
    public static let maximumGapP95Sec = activeKoreanPolicy.selection.maximumGapP95Sec

    public static let naturalBreakMinCompactChars = activeKoreanPolicy.lineBreak.naturalBreakMinCompactChars
    public static let preferredLineBreakSuffixes = activeKoreanPolicy.lineBreak.preferredSuffixes
    public static let lineBreakFallback = activeKoreanPolicy.lineBreak.fallback
    public static let lineBreakPreservesSourceOrder = activeKoreanPolicy.lineBreak.preserveSourceOrder
    public static let splitPrefersNaturalBoundary = activeKoreanPolicy.split.preferNaturalBoundary
    public static let splitFallback = activeKoreanPolicy.split.fallback
    public static let splitPreservesSourceText = activeKoreanPolicy.split.preserveSourceText
    public static let splitPreservesSourceOrder = activeKoreanPolicy.split.preserveSourceOrder
    public static let mergeEnabledForShortPackets = activeKoreanPolicy.merge.enabledForShortPackets
    public static let mergeRequiresSameScope = activeKoreanPolicy.merge.requireSameScope
    public static let mergeRequiresSameSpeaker = activeKoreanPolicy.merge.requireSameSpeaker
    public static let mergeMaximumGapSec = activeKoreanPolicy.merge.maximumGapSec
    public static let mergeStrongTerminalSuffixes = activeKoreanPolicy.merge.strongTerminalSuffixes
    public static let mergeRespectsHardMaxChars = activeKoreanPolicy.merge.respectHardMaxChars
    public static let mergeRespectsHardMaxDuration = activeKoreanPolicy.merge.respectHardMaxDuration

    public static let maximumGapBridgeSec = activeKoreanPolicy.gapBridge.maximumGapSec
    public static let gapBridgeDirection = activeKoreanPolicy.gapBridge.direction
    public static let gapBridgeRequiresSameScope = activeKoreanPolicy.gapBridge.requireSameScope

    public static let highestTimingPriority = activeKoreanPolicy.timingPriority.order.first ?? ""
    public static let timingPriorityOrder = activeKoreanPolicy.timingPriority.order
    public static let immutableCutAlignedEdges = activeKoreanPolicy.timingPriority.immutableCutAlignedEdges
    public static let forbidsGapBridgeAcrossExactCut = activeKoreanPolicy.timingPriority.gapBridgeMustNotCrossCut
    public static let preservesExactCutAfterPackaging = immutableCutAlignedEdges

    public static let parentheticalTextScore = activeKoreanLoRA.benchmark.parentheticalTextScore
    public static let benchmarkPrimaryMetrics = activeKoreanLoRA.benchmark.primaryMetrics

    public static var helpVersionLabel: String {
        "LoRA Policy v\(libraryVersion)"
    }

    public static var isValid: Bool {
        schema == expectedSchema
            && profileID == expectedProfileID
            && sourceSHA256.count == 64
            && sourceSHA256.allSatisfy { $0.isHexDigit }
            && targetCompactCharsMin > 0
            && targetCompactCharsMin <= learnedTargetCompactChars
            && learnedTargetCompactChars <= targetCompactCharsMax
            && targetCompactCharsMax <= hardMaxCompactChars
            && hardMaxDurationMinSec <= hardMaxDurationSec
            && minDurationSec > 0
            && maxCPS > 0
            && activeKoreanDL.timing.isStructurallyValid
            && dlHardMaxDurationMinSec <= dlHardMaxDurationSec
            && dlMinDurationSec > 0
            && dlMaxCPS > 0
            && dlWordGapBreakSec >= 0
            && maxDisplayLines > 0
            && minimumCoverageRatio > 0
            && minimumCoverageRatio <= 1
            && maximumGapP95Sec >= 0
            && naturalBreakMinCompactChars > 0
            && preferredLineBreakSuffixes == [",", "?", "!", "~"]
            && lineBreakFallback == "target_then_hard_max"
            && lineBreakPreservesSourceOrder
            && splitPrefersNaturalBoundary
            && splitFallback == "compact_character_limit"
            && splitPreservesSourceText
            && splitPreservesSourceOrder
            && mergeEnabledForShortPackets
            && mergeRequiresSameScope
            && mergeRequiresSameSpeaker
            && mergeMaximumGapSec == wordGapBreakSec
            && mergeStrongTerminalSuffixes == ["?", "!", "~"]
            && mergeRespectsHardMaxChars
            && mergeRespectsHardMaxDuration
            && maximumGapBridgeSec >= 0
            && gapBridgeDirection == "extend_previous_end"
            && gapBridgeRequiresSameScope
            && timingPriorityOrder == [
                "cut_exact",
                "source_stt_start",
                "source_stt_end",
                "line_break_and_split",
                "gap_bridge"
            ]
            && timingPriorityOrder.first == highestTimingPriority
            && immutableCutAlignedEdges
            && forbidsGapBridgeAcrossExactCut
            && preservesExactCutAfterPackaging
            && parentheticalTextScore == "ignore"
            && (try? LanguageSubtitlePolicyLibrary.resolve(languageTag: "ko-KR"))?.profileID
                == profileID
    }

    public static var isReleaseEligible: Bool {
        isValid
            && activeKoreanPolicy.releaseEligible
            && finalSourceSHA256 == sourceSHA256
    }
}
