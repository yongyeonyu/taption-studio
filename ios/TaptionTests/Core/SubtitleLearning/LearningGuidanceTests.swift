import TaptionSubtitleLearningKit
import Testing
@testable import Taption

struct LearningGuidanceTests {
    private func caps(_ n: Int, _ chars: Int, _ dur: Double) -> [TimedText] {
        (0..<n).map { i in
            TimedText(text: String(repeating: "가", count: chars), start: Double(i) * dur, end: Double(i) * dur + dur)
        }
    }

    @Test func tooFewSamplesAsksForMore() {
        let g = LearningGuidance.explain(targets: caps(6, 18, 2.0))
        #expect(g.kind == .needMoreSamples)
        #expect(g.detail.contains("14")) // default minSamples 20 - 6
    }

    @Test func consistentUserIsReady() {
        let g = LearningGuidance.explain(targets: caps(60, 18, 2.0))
        #expect(g.kind == .ready)
    }

    @Test func inconsistentLengthIsExplained() {
        // Train slice short; held-out slice much longer in characters but with a
        // long duration (so it is NOT too-fast) -> the dominant held-out
        // violation is tooLong, pointing guidance at length variance.
        var targets = caps(48, 12, 3.0)
        for i in targets.indices where i % 5 == 4 {
            targets[i] = TimedText(text: String(repeating: "가", count: 45), start: targets[i].start, end: targets[i].start + 12.0)
        }
        let g = LearningGuidance.explain(targets: targets)
        #expect(g.kind == .inconsistentLength)
    }
}
