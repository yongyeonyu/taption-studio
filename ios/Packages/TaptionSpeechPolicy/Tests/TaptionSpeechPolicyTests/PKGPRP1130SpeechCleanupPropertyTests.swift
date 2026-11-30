import Foundation
import Testing
@testable import TaptionSpeechPolicy

// PKGPRP1130: seeded property tests for `SpeechCleanupCandidateDetector`.
// Every property runs `PropertyRun.caseCount` seeded cases (default 1,000;
// `PKGPRP1130_CASES` overrides) and reports the first failures with their seed.

/// SplitMix64. Deterministic for a given seed on every platform.
struct PropertySeededGenerator: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum PropertyRun {
    static var caseCount: Int {
        if let raw = ProcessInfo.processInfo.environment["PKGPRP1130_CASES"], let value = Int(raw), value > 0 {
            return value
        }
        return 1_000
    }

    static func forEachSeed(base: UInt64, count: Int = caseCount, _ body: (inout PropertySeededGenerator, UInt64) -> String?) -> [String] {
        var failures: [String] = []
        for index in 0..<count {
            let seed = base &+ UInt64(index)
            var rng = PropertySeededGenerator(seed: seed)
            if let failure = body(&rng, seed) {
                failures.append("seed=\(seed): \(failure)")
                if failures.count >= 5 { break }
            }
        }
        return failures
    }
}

@Suite("PKGPRP1130 SpeechCleanupCandidateDetector")
struct SpeechCleanupCandidateDetectorPropertyTests {
    typealias Range_ = SpeechCleanupFrameRange

    private struct Scenario {
        var cues: [SpeechCleanupCue]
        var regions: [Range_]
        var totalFrames: Int
        var configuration: SpeechCleanupConfiguration
        var locked: [Range_] { cues.filter(\.isLocked).map(\.range) }
    }

    private static let hesitations = ["음", "어", "um", "uh", "흠", "ummm", "어어"]
    private static let markers = ["그", "막", "약간", "like", "so", "you know", "그니까"]
    private static let content = ["오늘은", "편집", "얘기", "video", "cut", "사람", "진짜", "좋아"]

    private static func range(_ start: Int, _ end: Int) -> Range_ { Range_(start: start, end: end) }

    /// Random cues (filler-only, mixed, content; some locked; some with word
    /// timings; some straddling or outside the timeline), random VAD regions
    /// (overlapping allowed) and a random configuration.
    private static func scenario(using rng: inout PropertySeededGenerator) -> Scenario {
        let fps = [24.0, 25, 29.97, 30, 60].randomElement(using: &rng)!
        let totalFrames = Int.random(in: 1...3_000, using: &rng)
        var cues: [SpeechCleanupCue] = []
        var cursor = Int.random(in: -20...40, using: &rng)
        for _ in 0..<Int.random(in: 0...8, using: &rng) {
            let length = Int.random(in: 0...200, using: &rng)
            let start = cursor
            let end = start + length
            cursor = end + Int.random(in: -10...300, using: &rng)
            var words: [SpeechCleanupWord] = []
            let text: String
            switch Int.random(in: 0..<4, using: &rng) {
            case 0:
                text = (0..<Int.random(in: 1...3, using: &rng)).map { _ in hesitations.randomElement(using: &rng)! }.joined(separator: " ")
            case 1:
                text = (0..<Int.random(in: 1...3, using: &rng)).map { _ in (hesitations + markers).randomElement(using: &rng)! }.joined(separator: ", ")
            case 2:
                text = ""
            default:
                let tokens = (0..<Int.random(in: 2...6, using: &rng)).map { _ in (hesitations + markers + content).randomElement(using: &rng)! }
                text = tokens.joined(separator: " ")
                if Bool.random(using: &rng), length >= tokens.count {
                    var wordStart = start
                    let step = max(1, length / tokens.count)
                    for token in tokens {
                        let wordEnd = min(end, wordStart + step)
                        words.append(SpeechCleanupWord(text: token, range: range(wordStart, wordEnd)))
                        wordStart = wordEnd
                    }
                }
            }
            cues.append(SpeechCleanupCue(
                id: UUID(), range: range(start, end), text: text, words: words,
                isLocked: Int.random(in: 0..<5, using: &rng) == 0
            ))
        }
        var regions: [Range_] = []
        for _ in 0..<Int.random(in: 0...6, using: &rng) {
            let start = Int.random(in: -20...(totalFrames + 20), using: &rng)
            regions.append(range(start, start + Int.random(in: 0...400, using: &rng)))
        }
        let configuration = SpeechCleanupConfiguration(
            framesPerSecond: fps,
            longSilenceSeconds: Double.random(in: 0.2...3, using: &rng),
            keepPaddingSeconds: Double.random(in: 0...0.5, using: &rng),
            sparseWindowSeconds: Double.random(in: 1...12, using: &rng),
            sparseSpeechRatio: Double.random(in: 0.05...0.6, using: &rng),
            minimumCutFrames: Int.random(in: 1...6, using: &rng)
        )
        return Scenario(cues: cues, regions: regions, totalFrames: totalFrames, configuration: configuration)
    }

    private static func detect(_ scenario: Scenario) -> [SpeechCleanupCandidate] {
        SpeechCleanupCandidateDetector.detect(
            cues: scenario.cues, speechRegions: scenario.regions,
            totalFrames: scenario.totalFrames, configuration: scenario.configuration
        )
    }

    private static func overlaps(_ a: Range_, _ b: Range_) -> Bool { a.overlap(with: b) > 0 }

    /// Random search: every candidate lies inside `[0, totalFrames]`, filler
    /// candidates lie inside their own cue, the result is sorted by
    /// (start, end, kind) and carries no duplicate identity.
    @Test func candidatesLieInsideTheTimelineAndTheirCue() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0100) { rng, _ in
            let scenario = Self.scenario(using: &rng)
            let found = Self.detect(scenario)
            let keys = found.map { ($0.range.start, $0.range.end, $0.kind.rawValue) }
            for (a, b) in zip(keys, keys.dropFirst()) where !(a < b || a == b) { return "not sorted: \(a) then \(b)" }
            if Set(found.map(\.id)).count != found.count { return "duplicate ids \(found.map(\.id))" }
            for candidate in found {
                guard candidate.range.start >= 0, candidate.range.end <= scenario.totalFrames else {
                    return "\(candidate.kind) \(candidate.range.start)..<\(candidate.range.end) outside 0..<\(scenario.totalFrames)"
                }
                guard candidate.score.isFinite, candidate.score >= 0, candidate.score <= 1 else { return "score \(candidate.score)" }
                if let cueID = candidate.cueID {
                    guard let cue = scenario.cues.first(where: { $0.id == cueID }) else { return "unknown cue \(cueID)" }
                    guard !cue.isLocked else { return "locked cue proposed: \(cue.text)" }
                    guard candidate.range.start >= cue.range.start, candidate.range.end <= cue.range.end else {
                        return "\(candidate.kind) \(candidate.range.start)..<\(candidate.range.end) outside cue \(cue.range.start)..<\(cue.range.end)"
                    }
                }
            }
            return nil
        }
        // Counterexample (PKGPRP1130, package source unchanged): a filler cue or
        // filler word that lies entirely past `totalFrames` is clamped to the
        // empty range `[totalFrames, totalFrames)` and still emitted, so it
        // also fails the "inside the timeline" bound. See result.md.
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Minimal deterministic counterexample for the issue above: one filler
    /// cue at 944..<1104 on a 500-frame timeline yields a candidate 944..<944.
    @Test func fillerCueBeyondTheTimelineIsNotDropped() {
        let cue = SpeechCleanupCue(id: UUID(), range: Self.range(944, 1_104), text: "음 어")
        let found = SpeechCleanupCandidateDetector.detect(cues: [cue], speechRegions: [], totalFrames: 500, configuration: SpeechCleanupConfiguration(framesPerSecond: 30))
        #expect(found.filter { $0.kind == .fillerCue }.isEmpty)
    }

    /// Random search: no candidate proposed for a cut (every kind except
    /// sparse speech) is empty.
    @Test func cutSuggestedCandidatesAreNeverEmpty() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0101) { rng, _ in
            let scenario = Self.scenario(using: &rng)
            for candidate in Self.detect(scenario) where candidate.kind.isCutSuggested && candidate.range.isEmpty {
                return "\(candidate.kind) empty at \(candidate.range.start) totalFrames=\(scenario.totalFrames) cue=\(String(describing: scenario.cues.first { $0.id == candidate.cueID }?.range))"
            }
            return nil
        }
        // Same counterexample as above (filler cue past `totalFrames`).
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random search: a long-silence candidate never overlaps a VAD speech
    /// region, a non-filler cue or a locked cue, and long-silence candidates
    /// never overlap each other. This is the "a VAD miss can never cut
    /// captioned words" rule.
    @Test func longSilenceNeverOverlapsSpeechOrProtectedCues() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0102) { rng, _ in
            let scenario = Self.scenario(using: &rng)
            let found = Self.detect(scenario)
            let fillerCueIDs = Set(found.filter { $0.kind == .fillerCue }.compactMap(\.cueID))
            let protected = scenario.cues.filter { $0.isLocked || !fillerCueIDs.contains($0.id) }.map(\.range)
            let silences = found.filter { $0.kind == .longSilence }
            for silence in silences {
                for region in scenario.regions where Self.overlaps(silence.range, region) {
                    return "silence \(silence.range.start)..<\(silence.range.end) overlaps VAD \(region.start)..<\(region.end)"
                }
                for cue in protected where Self.overlaps(silence.range, cue) {
                    return "silence \(silence.range.start)..<\(silence.range.end) overlaps protected cue \(cue.start)..<\(cue.end)"
                }
            }
            for (a, b) in zip(silences, silences.dropFirst()) where Self.overlaps(a.range, b.range) { return "silences overlap" }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random search: detection is deterministic and independent of the input
    /// order of cues and VAD regions (compared as sets).
    @Test func detectionIsDeterministicAndOrderIndependent() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0103) { rng, _ in
            var scenario = Self.scenario(using: &rng)
            let first = Self.detect(scenario)
            let second = Self.detect(scenario)
            guard first == second else { return "two runs differ" }
            scenario.cues.shuffle(using: &rng)
            scenario.regions.shuffle(using: &rng)
            let shuffled = Self.detect(scenario)
            guard Set(first) == Set(shuffled) else { return "input order changed the result: \(first.count) vs \(shuffled.count)" }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random search: the one-tap cut plan is sorted and disjoint, every range
    /// is at least `minimumCutFrames` long, no range touches a locked cue or a
    /// protected (non-filler) cue, and the plan covers only frames that some
    /// cut-suggested candidate proposed.
    @Test func cutPlanIsDisjointRespectsLocksAndCoversOnlyProposedFrames() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0104) { rng, _ in
            let scenario = Self.scenario(using: &rng)
            let found = Self.detect(scenario)
            let minimum = Int.random(in: 1...6, using: &rng)
            let plan = SpeechCleanupCandidateDetector.cutPlan(for: found, excluding: scenario.locked, minimumCutFrames: minimum)
            for (a, b) in zip(plan, plan.dropFirst()) where !(a.end <= b.start) { return "plan not sorted/disjoint: \(a.start)..<\(a.end) then \(b.start)..<\(b.end)" }
            let proposed = found.filter { $0.kind.isCutSuggested }.map(\.range)
            for cut in plan {
                guard cut.length >= minimum else { return "sliver \(cut.start)..<\(cut.end) < \(minimum)" }
                for lock in scenario.locked where Self.overlaps(cut, lock) { return "cut \(cut.start)..<\(cut.end) overlaps locked \(lock.start)..<\(lock.end)" }
                for frame in cut.start..<cut.end where !proposed.contains(where: { $0.start <= frame && frame < $0.end }) {
                    return "cut frame \(frame) was never proposed"
                }
            }
            return nil
        }
        // Counterexample (PKGPRP1130, package source unchanged): `complement`
        // does not clamp a gap to `bounds.end`, so subtracting a locked range
        // that starts AFTER a cut extends the cut up to that lock. The plan then
        // cuts frames nobody proposed, overlaps its own ranges and can reach
        // into speech. See result.md and the minimal case below.
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Minimal deterministic counterexample for the issue above: a single
    /// long-silence candidate 10..<20 with a locked cue at 30..<40 must give
    /// the plan [10..<20]; the package returns [10..<30].
    @Test func cutPlanWithALaterLockKeepsOnlyTheProposedFrames() {
        let candidate = SpeechCleanupCandidate(kind: .longSilence, range: Self.range(10, 20), cueID: nil, matchedText: nil, score: 1)
        let plan = SpeechCleanupCandidateDetector.cutPlan(for: [candidate], excluding: [Self.range(30, 40)], minimumCutFrames: 2)
        #expect(plan == [Self.range(10, 20)])
    }

    /// Random search: a sparse-speech span is never fully covered by the
    /// long-silence candidates of the same run, and sparse spans do not overlap.
    @Test func sparseSpansAreNotRepeatedSilences() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0105) { rng, _ in
            let scenario = Self.scenario(using: &rng)
            let found = Self.detect(scenario)
            let silences = found.filter { $0.kind == .longSilence }.map(\.range)
            let sparse = found.filter { $0.kind == .sparseSpeech }.map(\.range)
            for (a, b) in zip(sparse, sparse.dropFirst()) where Self.overlaps(a, b) { return "sparse spans overlap" }
            for span in sparse {
                let silent = silences.reduce(0) { $0 + $1.overlap(with: span) }
                if silent >= span.length { return "sparse span \(span.start)..<\(span.end) fully silent" }
                guard span.length > 0 else { return "empty sparse span" }
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random search: a scrub selects a candidate exactly when at least the
    /// minimum share of the candidate lies inside the scrubbed range.
    @Test func scrubSelectionMatchesTheOverlapRule() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0106) { rng, _ in
            let scenario = Self.scenario(using: &rng)
            let found = Self.detect(scenario)
            let a = Int.random(in: 0...scenario.totalFrames, using: &rng)
            let b = Int.random(in: 0...scenario.totalFrames, using: &rng)
            let scrub = Self.range(min(a, b), max(a, b))
            let minimum = Double.random(in: 0.05...1, using: &rng)
            let selected = Set(SpeechCleanupCandidateDetector.candidates(found, coveredBy: scrub, minimumOverlap: minimum).map(\.id))
            for candidate in found {
                let expected = candidate.range.length > 0
                    && Double(candidate.range.overlap(with: scrub)) / Double(candidate.range.length) >= minimum
                if selected.contains(candidate.id) != expected { return "\(candidate.id) scrub \(scrub.start)..<\(scrub.end) min=\(minimum)" }
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}
