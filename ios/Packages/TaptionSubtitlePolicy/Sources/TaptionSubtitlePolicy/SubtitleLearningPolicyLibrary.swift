import Foundation

/// Versioned deployment library exported from AI Subtitle Studio's learned
/// subtitle policy. Taption vendors this package, so shipping builds do not
/// depend on a desktop-repository path or runtime JSON parsing.
public enum SubtitleLearningPolicyLibrary: Sendable {
    public static let libraryVersion = "1.0.0"
    public static let expectedSchema = "aiss_taption.subtitle_learning_policy.v1"
    public static let expectedProfileID = "korean_lora_deep_v1"

    public static let schema = "aiss_taption.subtitle_learning_policy.v1"
    public static let profileID = "korean_lora_deep_v1"
    /// Interim source snapshot while the full-video + all independent 3-minute
    /// benchmark is still running. A release update remains closed until the AI
    /// source owner supplies the final pinned hash.
    public static let sourceSHA256 = "d7f8c5d7732d91c60fb221d5ddfbf2c58736136c40b5789a66000165bedb77a0"
    public static let finalSourceSHA256: String? = nil
    public static let learningBatchReady = false

    public static let targetCompactCharsMin = 16
    public static let targetCompactCharsMax = 20
    public static let learnedTargetCompactChars = 18
    public static let hardMaxCompactChars = 26
    public static let hardMaxDurationMinSec: TimeInterval = 2.8
    public static let hardMaxDurationSec: TimeInterval = 3.2
    public static let minDurationSec: TimeInterval = 0.3
    public static let maxCPS = 10.0
    public static let maxDisplayLines = 1
    public static let orphanLineMaxChars = 4
    public static let wordGapBreakSec: TimeInterval = 0.65

    public static let minimumCoverageRatio = 0.985
    public static let maximumGapP95Sec: TimeInterval = 0.12

    public static let naturalBreakMinCompactChars = 9
    public static let preferredLineBreakSuffixes = [",", "?", "!", "~"]
    public static let lineBreakFallback = "target_then_hard_max"
    public static let lineBreakPreservesSourceOrder = true
    public static let splitPrefersNaturalBoundary = true
    public static let splitFallback = "compact_character_limit"
    public static let splitPreservesSourceText = true
    public static let splitPreservesSourceOrder = true
    public static let mergeEnabledForShortPackets = true
    public static let mergeRequiresSameScope = true
    public static let mergeRequiresSameSpeaker = true
    public static let mergeMaximumGapSec: TimeInterval = 0.65
    public static let mergeStrongTerminalSuffixes = ["?", "!", "~"]
    public static let mergeRespectsHardMaxChars = true
    public static let mergeRespectsHardMaxDuration = true

    public static let maximumGapBridgeSec: TimeInterval = 5.0
    public static let gapBridgeDirection = "extend_previous_end"
    public static let gapBridgeRequiresSameScope = true

    public static let highestTimingPriority = "cut_exact"
    public static let timingPriorityOrder = [
        "cut_exact",
        "source_stt_start",
        "source_stt_end",
        "line_break_and_split",
        "gap_bridge"
    ]
    public static let immutableCutAlignedEdges = true
    public static let forbidsGapBridgeAcrossExactCut = true
    public static let preservesExactCutAfterPackaging = immutableCutAlignedEdges

    public static let parentheticalTextScore = "ignore"
    public static let benchmarkPrimaryMetrics = [
        "segment_duration", "line_break_position", "start_time", "end_time"
    ]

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
    }

    public static var isReleaseEligible: Bool {
        isValid
            && learningBatchReady
            && finalSourceSHA256 == sourceSHA256
    }
}
