import Foundation

/// How much a diarization run trusts the multi-speaker split it produced.
///
/// The original contract was binary — a run either cleared the silhouette gate
/// or threw its entire clustering away — which made the feature useless on
/// exactly the content it exists for: two similar voices score well under the
/// gate and therefore assigned nothing at all. The middle band still labels the
/// subtitles, but says so.
public enum SpeakerDiarizationSeparationConfidence: String, Equatable, Sendable {
    /// Silhouette cleared the original gate. Unchanged behavior.
    case confident
    /// Below the gate but above the garbage floor: the best k is applied as a
    /// starting point the owner can correct, and the UI says the confidence was
    /// low.
    case provisional
    /// Nothing usable. Existing speaker attribution stays untouched.
    case indeterminate
}

/// The gate, the floor and the degeneracy rule as one pure, replayable policy.
///
/// Kept out of the diarizer so a field number can be turned into a test without
/// decoding audio.
public enum SpeakerDiarizationSeparationPolicy {
    /// Silhouette at or above this is accepted exactly as before.
    public static let confidentClusterScore = 0.18

    /// Hard floor. Below this the split carries no information worth showing:
    /// on standardized unit vectors an unstructured blob still returns a small
    /// positive silhouette, so the floor is what keeps noise from becoming
    /// speaker badges.
    public static let provisionalClusterScoreFloor = 0.03

    /// Degeneracy guard for the provisional band only. A "conversation" whose
    /// second speaker owns a sliver of the analysis windows is one voice with an
    /// outlier tail, not two people. The confident band is deliberately not
    /// re-gated by this rule.
    public static let minimumProvisionalMinorityWindowShare = 0.12

    public static func confidence(
        clusterScore: Double,
        clusterCount: Int,
        minorityWindowShare: Double
    ) -> SpeakerDiarizationSeparationConfidence {
        guard clusterCount >= 2, clusterScore.isFinite else { return .indeterminate }
        guard clusterScore < confidentClusterScore else { return .confident }
        guard clusterScore >= provisionalClusterScoreFloor,
              minorityWindowShare >= minimumProvisionalMinorityWindowShare else {
            return .indeterminate
        }
        return .provisional
    }

    /// Share of the analysis windows owned by the *smallest* cluster.
    public static func minorityWindowShare(labels: [Int]) -> Double {
        guard !labels.isEmpty else { return 0 }
        var counts: [Int: Int] = [:]
        for label in labels { counts[label, default: 0] += 1 }
        guard counts.count >= 2, let smallest = counts.values.min() else { return 0 }
        return Double(smallest) / Double(labels.count)
    }
}
