import Foundation

/// Non-runtime metadata for the next AI Subtitle Studio learning checkpoint.
///
/// This candidate is intentionally separate from
/// `SubtitleLearningPolicyLibrary`: Taption keeps consuming the owner-confirmed
/// 01.01.00 snapshot while the remaining 44/52 inputs build a future 01.02.00
/// candidate. No candidate artifact exists yet and runtime auto-replace stays off.
public enum SubtitleLearningPolicyCandidate: Sendable {
    public static let metadataSchema = "taption.subtitle_policy_candidate_metadata.v1"
    public static let candidateSourceSchema = "aiss_taption.language_policy_candidate.v1"
    public static let candidatePolicySchema = "aiss_taption.language_policy_manifest.v1"
    public static let profileID = "kor_lora+kor_dl"

    public static let baseLibraryVersion = LanguageSubtitlePolicyLibrary.policyVersion
    public static let baseSourceSHA256 = LanguageSubtitlePolicyLibrary.bundleSHA256
    public static let candidateVersion = "01.02.00"
    public static let candidateAvailable = false
    public static let candidateCanonicalSHA256: String? = nil

    public static let completedMediaCount = 8
    public static let totalTargetMediaCount = 52
    public static let pendingMediaCount = 44
    public static let failedMediaCount = 0
    public static let missingMediaCount = 0
    public static let uniqueTrainingRowCount = 2_610
    public static let assignedTrainingRowCount = 2_610
    public static let duplicateTrainingRowCount = 0
    public static let missingTrainingRowCount = 0

    public static let trainingWindowSeconds: TimeInterval = 180
    public static let includesFinalShortTail = true
    public static let wholeMediaSecondTrainingPass = false

    public static let learningBatchReady = false
    public static let releaseEligible = false
    public static let runtimeAutoReplace = false
    public static let requiresPythonSwiftParity = true
    public static let requiresFullMediaValidation = true
    public static let requiresAllIndependentWindowValidation = true

    public static let timingPriorityOrder = [
        "cut_exact",
        "source_stt_start",
        "source_stt_end",
        "line_break_and_split",
        "gap_bridge"
    ]
    public static let immutableCutAlignedEdges = true
    public static let gapBridgeMustNotCrossCut = true

    public static var progressFraction: Double {
        Double(completedMediaCount) / Double(totalTargetMediaCount)
    }

    public static var isMetadataValid: Bool {
        return metadataSchema == "taption.subtitle_policy_candidate_metadata.v1"
            && candidateSourceSchema == "aiss_taption.language_policy_candidate.v1"
            && candidatePolicySchema == SubtitleLearningPolicyLibrary.schema
            && profileID == SubtitleLearningPolicyLibrary.profileID
            && baseLibraryVersion == SubtitleLearningPolicyLibrary.libraryVersion
            && baseSourceSHA256 == SubtitleLearningPolicyLibrary.sourceSHA256
            && baseSourceSHA256.count == 64
            && baseSourceSHA256.allSatisfy { $0.isHexDigit }
            && candidateAvailable == false
            && candidateCanonicalSHA256 == nil
            && completedMediaCount + pendingMediaCount == totalTargetMediaCount
            && failedMediaCount == 0
            && missingMediaCount == 0
            && uniqueTrainingRowCount == assignedTrainingRowCount
            && duplicateTrainingRowCount == 0
            && missingTrainingRowCount == 0
            && timingPriorityOrder == SubtitleLearningPolicyLibrary.timingPriorityOrder
            && timingPriorityOrder.first == "cut_exact"
            && immutableCutAlignedEdges
            && gapBridgeMustNotCrossCut
    }

    public static var mayReplaceActiveRuntime: Bool {
        isMetadataValid
            && learningBatchReady
            && releaseEligible
            && runtimeAutoReplace
            && requiresPythonSwiftParity
            && requiresFullMediaValidation
            && requiresAllIndependentWindowValidation
    }
}
