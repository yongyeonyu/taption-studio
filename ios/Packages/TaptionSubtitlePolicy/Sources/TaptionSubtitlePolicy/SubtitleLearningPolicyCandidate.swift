import Foundation

/// Non-runtime metadata for the next AI Subtitle Studio learning checkpoint.
///
/// This candidate is intentionally separate from
/// `SubtitleLearningPolicyLibrary`: Taption keeps consuming the release-eligible
/// 1.0.0 snapshot until the full promotion gate passes.
public enum SubtitleLearningPolicyCandidate: Sendable {
    public static let metadataSchema = "taption.subtitle_policy_candidate_metadata.v1"
    public static let candidateSourceSchema = "aiss_taption.subtitle_learning_candidate.v1"
    public static let candidatePolicySchema = "aiss_taption.subtitle_learning_policy.v1"
    public static let profileID = "korean_lora_deep_v1"

    public static let baseLibraryVersion = "1.0.0"
    public static let baseSourceSHA256 = "c32ba64257a9dc46c8b46e49c7a4843084872f533aa970eb809dd4e62eb68897"
    public static let candidateVersion = "1.1.0"
    public static let candidateCanonicalSHA256 = "5c72cae7122ffaccc386dcda1aeffa756be798cbf16e0310fad2580f9c65d638"
    public static let candidateFileSHA256 = "1c0b22acad0c46341fd0268f7058249de9df3ee1813a42d294a9599e915a4766"
    public static let trainingBatchSHA256 = "dfdbbb7a28911c5bf7b15a61c715d023873b3e49cd1728ea8a1e7255b540f0c1"
    public static let highBundleSHA256 = "813a1fbb4a0c58134abe69331300f37cde13e05e65d2844bb9d9e758878f7b13"
    public static let retrievalIndexSHA256 = "69f26f26b3c91362f0cd06c9263cbe5ebd98f8cd0833018b91544d3b7b68071e"

    public static let completedMediaCount = 8
    public static let totalTargetMediaCount = 52
    public static let pendingMediaCount = 44
    public static let failedMediaCount = 0
    public static let missingMediaCount = 0
    public static let trainingMediaCount = 150
    public static let trainingWindowCount = 397
    public static let uniqueTrainingRowCount = 14_610
    public static let assignedTrainingRowCount = 14_610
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
        let hashes = [
            baseSourceSHA256,
            candidateCanonicalSHA256,
            candidateFileSHA256,
            trainingBatchSHA256,
            highBundleSHA256,
            retrievalIndexSHA256
        ]
        return metadataSchema == "taption.subtitle_policy_candidate_metadata.v1"
            && candidateSourceSchema == "aiss_taption.subtitle_learning_candidate.v1"
            && candidatePolicySchema == SubtitleLearningPolicyLibrary.schema
            && profileID == SubtitleLearningPolicyLibrary.profileID
            && baseLibraryVersion == SubtitleLearningPolicyLibrary.libraryVersion
            && baseSourceSHA256 == SubtitleLearningPolicyLibrary.sourceSHA256
            && hashes.allSatisfy { hash in
                hash.count == 64 && hash.allSatisfy { $0.isHexDigit }
            }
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
