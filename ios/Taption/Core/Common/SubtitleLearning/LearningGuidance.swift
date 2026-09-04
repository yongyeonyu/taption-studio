import Foundation
import TaptionSubtitleLearningKit

/// Turns the fail-closed validation result into actionable guidance (idea D):
/// instead of a silent "not activated", tell the user why and what to do. Pure;
/// user-facing detail is English per the app string policy.
public struct LearningGuidanceMessage: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case needMoreSamples
        case captionsTooLong
        case captionsTooFast
        case inconsistentLength
        case ready
    }
    public let kind: Kind
    public let detail: String
}

public enum LearningGuidance {
    public static func explain(
        targets: [TimedText],
        tuning: SubtitlePackagingPolicyFitter.Tuning = .init(),
        holdoutStride: Int = 5,
        threshold: Double = SubtitlePolicyValidation.defaultCoverageThreshold
    ) -> LearningGuidanceMessage {
        let usable = targets.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.end > $0.start
        }
        if usable.count < tuning.minSamples {
            let needed = tuning.minSamples - usable.count
            return LearningGuidanceMessage(
                kind: .needMoreSamples,
                detail: "Add \(needed) more example caption\(needed == 1 ? "" : "s") to start learning."
            )
        }

        guard let result = SubtitlePolicyValidation.fitAndValidate(
            targets, tuning: tuning, holdoutStride: holdoutStride, threshold: threshold
        ) else {
            return LearningGuidanceMessage(
                kind: .needMoreSamples,
                detail: "Add more example captions — not enough after the validation split."
            )
        }

        if result.report.passed {
            return LearningGuidanceMessage(
                kind: .ready,
                detail: "Ready — \(Int((result.report.coverage * 100).rounded()))% of your examples fit this style."
            )
        }

        // Failed: lint the held-out slice against the fitted policy to find the
        // dominant reason.
        let (_, heldOut) = SubtitlePolicyValidation.split(targets, holdoutStride: holdoutStride)
        var tally: [SubtitleLintFinding.Kind: Int] = [:]
        for span in heldOut {
            for finding in SubtitleLintEngine.lint(text: span.text, duration: span.duration, policy: result.policy) {
                tally[finding.kind, default: 0] += 1
            }
        }
        let dominant = tally.max { lhs, rhs in
            lhs.value < rhs.value || (lhs.value == rhs.value && lhs.key.rawValue > rhs.key.rawValue)
        }?.key

        switch dominant {
        case .tooLong:
            return LearningGuidanceMessage(
                kind: .inconsistentLength,
                detail: "Your caption lengths vary a lot — add more examples at your usual length so the style is consistent."
            )
        case .tooFast:
            return LearningGuidanceMessage(
                kind: .captionsTooFast,
                detail: "Some examples read too fast for their duration — add examples with comfortable timing."
            )
        case .tooShortDuration:
            return LearningGuidanceMessage(
                kind: .captionsTooFast,
                detail: "Some examples are on screen very briefly — add examples that stay long enough to read."
            )
        default:
            return LearningGuidanceMessage(
                kind: .inconsistentLength,
                detail: "Your examples are too varied to learn a consistent style yet — add more."
            )
        }
    }
}
