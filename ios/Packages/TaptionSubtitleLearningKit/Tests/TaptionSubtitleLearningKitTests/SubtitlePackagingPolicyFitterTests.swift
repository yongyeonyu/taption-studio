import Foundation
import Testing
@testable import TaptionSubtitleLearningKit

struct SubtitlePackagingPolicyFitterTests {
    /// Builds N captions of a fixed compact-char length and duration.
    private func captions(count: Int, chars: Int, duration: Double) -> [TimedText] {
        (0..<count).map { i in
            TimedText(
                text: String(repeating: "가", count: chars),
                start: Double(i) * duration,
                end: Double(i) * duration + duration
            )
        }
    }

    @Test func tooFewSamplesFailsClosed() {
        #expect(SubtitlePackagingPolicyFitter.fit(captions(count: 5, chars: 18, duration: 2.0)) == nil)
    }

    @Test func fitDerivesBandFromDistribution() {
        // 40 captions of 18 chars over 2s -> tight distribution around 18 / 9 CPS.
        let policy = SubtitlePackagingPolicyFitter.fit(captions(count: 40, chars: 18, duration: 2.0))
        #expect(policy != nil)
        guard let policy else { return }
        #expect(policy.targetCompactCharsMin == 18)
        #expect(policy.targetCompactCharsMax == 18)
        #expect(policy.hardMaxCompactChars == 20)       // targetMax + 2 (p95 == 18)
        #expect(policy.minDurationSec == 2.0)
        #expect(policy.maxCPS == 9.0)                    // 18/2, clamped within [5,25]
        #expect(policy.maxDisplayLines == 1)
        #expect(policy.sampleCount == 40)
    }

    @Test func fittedPolicySerializesToPackagingSchemaKeys() throws {
        let policy = SubtitlePackagingPolicyFitter.fit(captions(count: 30, chars: 16, duration: 2.0))!
        let json = try JSONEncoder().encode(policy)
        let object = try JSONSerialization.jsonObject(with: json) as! [String: Any]
        #expect(object["target_compact_chars_min"] != nil)
        #expect(object["hard_max_compact_chars"] != nil)
        #expect(object["max_cps"] != nil)
        #expect(object["min_duration_sec"] != nil)
    }

    @Test func heldOutValidationPassesForConsistentUser() {
        // A consistent user: the fit explains their held-out captions.
        let targets = captions(count: 60, chars: 18, duration: 2.0)
        let result = SubtitlePolicyValidation.fitAndValidate(targets)
        #expect(result != nil)
        #expect(result?.report.passed == true)
        #expect((result?.report.coverage ?? 0) >= 0.85)
    }

    @Test func heldOutValidationFailsWhenPolicyDoesNotExplainHeldOut() {
        // Train slice is short captions; held-out slice is very long -> the
        // fitted band cannot cover the held-out, so validation must fail closed.
        var targets = captions(count: 48, chars: 12, duration: 2.0)
        // Make every held-out (index%5==4) caption an outlier of 45 chars.
        for i in targets.indices where i % 5 == 4 {
            targets[i] = TimedText(
                text: String(repeating: "가", count: 45),
                start: targets[i].start, end: targets[i].end
            )
        }
        let result = SubtitlePolicyValidation.fitAndValidate(targets)
        #expect(result != nil)
        #expect(result?.report.passed == false)
    }

    @Test func emptyHeldOutFailsClosed() {
        let policy = SubtitlePackagingPolicyFitter.fit(captions(count: 30, chars: 18, duration: 2.0))!
        let report = SubtitlePolicyValidation.validate(policy, against: [])
        #expect(!report.passed)
        #expect(report.heldOutCount == 0)
    }

    @Test func heldOutCaptionBelowMinimumDurationIsNotCovered() {
        let policy = FittedPackagingPolicy(
            targetCompactCharsMin: 1, targetCompactCharsMax: 24,
            hardMaxCompactChars: 60, minDurationSec: 0.5,
            hardMaxDurationSec: 5, maxCPS: 100, maxDisplayLines: 2,
            orphanLineMaxChars: 4, wordGapBreakSec: 0.65, sampleCount: 40
        )
        let caption = TimedText(text: "short", start: 0, end: 0.2)
        #expect(!SubtitlePolicyValidation.isCovered(caption, by: policy))
    }
}
