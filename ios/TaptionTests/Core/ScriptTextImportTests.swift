import Foundation
import Testing
@testable import Taption

struct ScriptTextImportTests {
    // MARK: - Lines / ordering

    @Test func nonEmptyLinesBecomeSegmentsInOrder() {
        let segments = ScriptTextImport.makeSegments(from: "Line one\nLine two\nLine three")
        #expect(segments.count == 3)
        #expect(segments.map(\.text) == ["Line one", "Line two", "Line three"])
        #expect(segments.map(\.index) == [1, 2, 3])
        #expect(segments.allSatisfy { !$0.isGap })
        #expect(segments.allSatisfy { $0.source == ScriptTextImport.subtitleSource })
    }

    @Test func blankLinesAreIgnoredAndCreateNoGaps() {
        let segments = ScriptTextImport.makeSegments(from: "A\n\n\n   B   \n\n")
        #expect(segments.map(\.text) == ["A", "B"])
        // No gap segments and the second segment starts exactly where the first ends.
        #expect(segments.allSatisfy { !$0.isGap })
        #expect(segments[1].start == segments[0].end)
    }

    @Test func layoutIsSequentialFromZero() {
        let segments = ScriptTextImport.makeSegments(from: "one\ntwo\nthree")
        #expect(segments.first?.start == 0)
        for i in 1..<segments.count {
            #expect(segments[i].start == segments[i - 1].end)
        }
    }

    // MARK: - Timing

    @Test func durationScalesWithCharacterCount() {
        let short = ScriptTextImport.makeSegments(from: String(repeating: "a", count: 20))
        let long = ScriptTextImport.makeSegments(from: String(repeating: "a", count: 60))
        #expect(short.count == 1)
        #expect(long.count == 1)
        let shortDuration = short[0].end - short[0].start
        let longDuration = long[0].end - long[0].start
        #expect(longDuration > shortDuration)
    }

    @Test func deterministicUnderFixedProfile() {
        let text = "First narration line\nSecond narration line\n세 번째 줄"
        let a = ScriptTextImport.makeSegments(from: text)
        let b = ScriptTextImport.makeSegments(from: text)
        #expect(a.map(\.index) == b.map(\.index))
        #expect(a.map(\.start) == b.map(\.start))
        #expect(a.map(\.end) == b.map(\.end))
        #expect(a.map(\.text) == b.map(\.text))
        #expect(a.map(\.source) == b.map(\.source))
    }

    @Test func minimumDurationClampApplies() {
        // 3 English chars / 13 cps ≈ 0.23s, clamped up to the 1.2s floor.
        let segments = ScriptTextImport.makeSegments(from: "abc")
        #expect(segments.count == 1)
        #expect(segments[0].end - segments[0].start == 1.2)
    }

    @Test func maximumDurationClampApplies() {
        // 200 English chars / 13 cps ≈ 15.4s, clamped down to the 7.0s ceiling.
        let segments = ScriptTextImport.makeSegments(from: String(repeating: "a", count: 200))
        #expect(segments.count == 1)
        #expect(segments[0].end - segments[0].start == 7.0)
    }

    // MARK: - Language

    @Test func koreanUsesSlowerReadingSpeedThanEnglish() {
        let korean = ScriptTextImport.makeSegments(from: String(repeating: "가", count: 30))
        let english = ScriptTextImport.makeSegments(from: String(repeating: "a", count: 30))
        // 30 / 6.0 = 5.0s (Korean) vs 30 / 13.0 ≈ 2.308s (English).
        #expect(korean[0].end - korean[0].start == 5.0)
        #expect(english[0].end - english[0].start == 2.308)
        #expect((korean[0].end - korean[0].start) > (english[0].end - english[0].start))
    }

    @Test func detectLanguageIdentifiesHangul() {
        #expect(ScriptTextImport.detectLanguage(of: "안녕하세요") == .korean)
        #expect(ScriptTextImport.detectLanguage(of: "hello there") == .english)
        // Mixed script with any Hangul is treated as Korean.
        #expect(ScriptTextImport.detectLanguage(of: "OK 확인") == .korean)
    }

    // MARK: - Learned profile override

    @Test func learnedProfileOverridesFallbackSeed() {
        let learned: [ScriptTextImport.Language: ScriptTextImport.TimingProfile] = [
            .english: ScriptTextImport.TimingProfile(charactersPerSecond: 10, minDuration: 0.5, maxDuration: 3.0)
        ]
        let segments = ScriptTextImport.makeSegments(
            from: String(repeating: "a", count: 20),
            learnedProfiles: learned
        )
        // 20 / 10 = 2.0s under the learned profile (fallback would give 20/13 ≈ 1.538s).
        #expect(segments[0].end - segments[0].start == 2.0)
    }

    @Test func anchorOffsetsTheFirstSegment() {
        let segments = ScriptTextImport.makeSegments(from: "one\ntwo", anchor: 5.0)
        #expect(segments.first?.start == 5.0)
    }

    // MARK: - Learned packaging policy (L3)

    private static func packagingPolicy(
        maxCPS: Double,
        minDurationSec: Double,
        hardMaxDurationSec: Double
    ) -> FittedPackagingPolicy {
        FittedPackagingPolicy(
            targetCompactCharsMin: 8,
            targetCompactCharsMax: 24,
            hardMaxCompactChars: 40,
            minDurationSec: minDurationSec,
            hardMaxDurationSec: hardMaxDurationSec,
            maxCPS: maxCPS,
            maxDisplayLines: 2,
            orphanLineMaxChars: 4,
            wordGapBreakSec: 0.4,
            sampleCount: 0
        )
    }

    @Test func policyDurationUsesMaxCPSReadingSpeed() {
        let policy = Self.packagingPolicy(maxCPS: 10, minDurationSec: 0.5, hardMaxDurationSec: 8)
        // 20 non-whitespace chars / 10 cps = 2.0s.
        let duration = ScriptTextImport.estimatedDuration(
            text: String(repeating: "a", count: 20),
            policy: policy
        )
        #expect(duration == 2.0)
    }

    @Test func policyDurationCountsCompactCharsIgnoringWhitespace() {
        let policy = Self.packagingPolicy(maxCPS: 10, minDurationSec: 0.1, hardMaxDurationSec: 8)
        // "a a a a a" has 5 non-whitespace chars (not 9) → 0.5s under 10 cps.
        #expect(ScriptTextImport.estimatedDuration(text: "a a a a a", policy: policy) == 0.5)
    }

    @Test func policyDurationClampsToPolicyBand() {
        let policy = Self.packagingPolicy(maxCPS: 10, minDurationSec: 1.2, hardMaxDurationSec: 3.0)
        // 3 chars / 10 = 0.3s → clamped up to the 1.2s floor.
        #expect(ScriptTextImport.estimatedDuration(text: "abc", policy: policy) == 1.2)
        // 100 chars / 10 = 10.0s → clamped down to the 3.0s ceiling.
        #expect(
            ScriptTextImport.estimatedDuration(
                text: String(repeating: "a", count: 100),
                policy: policy
            ) == 3.0
        )
    }

    @Test func policyDurationGuardsNonPositiveCPS() {
        let policy = Self.packagingPolicy(maxCPS: 0, minDurationSec: 0.1, hardMaxDurationSec: 999)
        // A zero cps must not divide-by-zero; the 0.1 guard keeps it finite.
        let duration = ScriptTextImport.estimatedDuration(text: "abc", policy: policy)
        #expect(duration.isFinite)
        #expect(duration > 0)
    }

    @Test func makeSegmentsUsesPerLanguagePolicyTiming() {
        let policies: [ScriptTextImport.Language: FittedPackagingPolicy] = [
            .english: Self.packagingPolicy(maxCPS: 10, minDurationSec: 0.1, hardMaxDurationSec: 8),
            .korean: Self.packagingPolicy(maxCPS: 5, minDurationSec: 0.1, hardMaxDurationSec: 8)
        ]
        let segments = ScriptTextImport.makeSegments(
            from: String(repeating: "a", count: 20) + "\n" + String(repeating: "가", count: 20),
            packagingPolicies: policies
        )
        #expect(segments.count == 2)
        // English 20/10 = 2.0s; Korean 20/5 = 4.0s.
        #expect(segments[0].end - segments[0].start == 2.0)
        #expect(segments[1].end - segments[1].start == 4.0)
        // Still back-to-back with no gaps.
        #expect(segments[1].start == segments[0].end)
        #expect(segments.allSatisfy { $0.source == ScriptTextImport.subtitleSource })
    }

    @Test func makeSegmentsFallsBackToSeedForMissingPolicyLanguage() {
        // Only an English policy is supplied; the Korean line must fall back to
        // the CPS seed (Korean seed = 6.0 cps → 30/6.0 = 5.0s).
        let policies: [ScriptTextImport.Language: FittedPackagingPolicy] = [
            .english: Self.packagingPolicy(maxCPS: 10, minDurationSec: 0.1, hardMaxDurationSec: 8)
        ]
        let segments = ScriptTextImport.makeSegments(
            from: String(repeating: "가", count: 30),
            packagingPolicies: policies
        )
        #expect(segments.count == 1)
        #expect(segments[0].end - segments[0].start == 5.0)
    }

    @Test func makeSegmentsWithEmptyPolicyMapMatchesSeedPath() {
        // An empty policy map must be indistinguishable from the seed entry point.
        let text = "First narration line\nSecond narration line\n세 번째 줄"
        let viaEmptyPolicies = ScriptTextImport.makeSegments(from: text, packagingPolicies: [:])
        let viaSeed = ScriptTextImport.makeSegments(from: text)
        #expect(viaEmptyPolicies.map(\.start) == viaSeed.map(\.start))
        #expect(viaEmptyPolicies.map(\.end) == viaSeed.map(\.end))
        #expect(viaEmptyPolicies.map(\.text) == viaSeed.map(\.text))
        #expect(viaEmptyPolicies.map(\.index) == viaSeed.map(\.index))
    }
}
