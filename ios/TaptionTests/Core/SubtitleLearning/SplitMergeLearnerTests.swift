import Testing
@testable import Taption

struct SplitMergeLearnerTests {
    @Test func learnsGapThresholdBetweenBridgedAndBreak() {
        // 10 target captions the user broke apart with ~0.8s gaps; each target
        // merged two raw spans separated by a small ~0.2s bridged gap.
        var raw: [TimedText] = []
        var target: [TimedText] = []
        var t = 0.0
        for i in 0..<10 {
            // two raw spans with a 0.2s internal gap
            raw.append(TimedText(text: "part one", start: t, end: t + 0.9))
            raw.append(TimedText(text: "part two", start: t + 1.1, end: t + 2.0))
            target.append(TimedText(text: "문장 종결어미\(i % 3 == 0 ? "다" : "요")", start: t, end: t + 2.0))
            t += 2.8 // 0.8s break gap to the next caption
        }
        let policy = SplitMergeLearner.learn(raw: raw, target: target)
        #expect(policy != nil)
        guard let policy else { return }
        // Threshold sits between the bridged (0.2) and break (0.8) gaps.
        #expect(policy.wordGapBreakSec > 0.2 && policy.wordGapBreakSec < 0.8)
        #expect(policy.boundarySampleCount == 9)
    }

    @Test func learnsPreferredBreakSuffixes() {
        var target: [TimedText] = []
        var t = 0.0
        // "요" endings dominate the split boundaries.
        for i in 0..<12 {
            let suffix = i < 8 ? "요" : "다"
            target.append(TimedText(text: "밤이 고요\(suffix)", start: t, end: t + 1.0))
            t += 2.0
        }
        let policy = SplitMergeLearner.learn(raw: [], target: target)
        #expect(policy != nil)
        // The most frequent break suffix is the whole last eojeol "고요요"/"고요다";
        // both derive from the last token, so the top suffix reflects the majority.
        #expect(policy?.preferredBreakSuffixes.first?.value == "고요요")
        #expect(policy?.preferredBreakSuffixes.first?.count == 8)
    }

    @Test func tooFewBoundariesReturnsNil() {
        let target = [
            TimedText(text: "one", start: 0, end: 1),
            TimedText(text: "two", start: 2, end: 3)
        ]
        #expect(SplitMergeLearner.learn(raw: [], target: target) == nil)
    }

    @Test func lastEojeolHandlesSpaceAndSpaceless() {
        #expect(SplitMergeLearner.lastEojeol("밤이 고요하다") == "고요하다")
        #expect(SplitMergeLearner.lastEojeol("hello world!") == "world")
        #expect(SplitMergeLearner.lastEojeol("고요") == "고요")
        #expect(SplitMergeLearner.lastEojeol("   ") == nil)
    }

    @Test func serializesToBoundaryLexiconKeys() throws {
        var target: [TimedText] = []
        for i in 0..<10 { target.append(TimedText(text: "종결요", start: Double(i) * 2, end: Double(i) * 2 + 1)) }
        let policy = SplitMergeLearner.learn(raw: [], target: target)!
        let obj = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(policy)) as! [String: Any]
        #expect(obj["word_gap_break_sec"] != nil)
        #expect(obj["preferred_break_suffixes"] != nil)
    }
}
