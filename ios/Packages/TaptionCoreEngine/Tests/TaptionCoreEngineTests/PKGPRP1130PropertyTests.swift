import Foundation
import Testing
@testable import TaptionCoreEngine

// PKGPRP1130: seeded property tests for the pure kernels of TaptionCoreEngine.
// Every random property runs `PropertyRun.caseCount` seeded cases (default
// 1,000; `PKGPRP1130_CASES` overrides) and reports the first failures with
// their seed, so a counterexample replays exactly. Enumerated properties state
// their finite domain in the doc comment: those are proofs over that domain.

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

    /// Runs `body` once per seed and records the first five failures.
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

/// The production frame rates the owner named for this audit.
let propertyFrameRates: [Double] = [23.976, 24, 25, 29.97, 30, 50, 59.94, 60, 120]

// MARK: - FrameTimeQuantizer

@Suite("PKGPRP1130 FrameTimeQuantizer")
struct FrameTimeQuantizerPropertyTests {
    /// Proof by enumeration: for every named rate and every frame 0...300_000
    /// (41 min at 120 fps, 2 h 46 min at 30 fps), `frame(for: time(for: n))`
    /// returns `n` in all three rounding modes.
    @Test func frameToTimeToFrameIsIdentityOverTheEnumeratedDomain() {
        var failures: [String] = []
        for fps in propertyFrameRates {
            let rate = FrameTimeQuantizer.rate(for: fps)
            for n in 0...300_000 {
                let time = FrameTimeQuantizer.time(for: n, rate: rate)
                for mode in [FrameRoundingMode.floor, .nearest, .ceil] {
                    let back = FrameTimeQuantizer.frame(for: time, rate: rate, mode: mode)
                    if back != n {
                        failures.append("fps=\(fps) n=\(n) mode=\(mode) -> \(back)")
                        if failures.count >= 5 { break }
                    }
                }
                if failures.count >= 5 { break }
            }
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random search above the enumerated range: frames up to 2^40
    /// (centuries at 120 fps) still round-trip exactly in every mode.
    @Test func frameToTimeToFrameIsIdentityForLargeRandomFrames() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0001) { rng, _ in
            let fps = propertyFrameRates.randomElement(using: &rng)!
            let rate = FrameTimeQuantizer.rate(for: fps)
            let n = Int.random(in: 300_000...(1 << 40), using: &rng)
            let time = FrameTimeQuantizer.time(for: n, rate: rate)
            for mode in [FrameRoundingMode.floor, .nearest, .ceil] {
                let back = FrameTimeQuantizer.frame(for: time, rate: rate, mode: mode)
                if back != n { return "fps=\(fps) n=\(n) mode=\(mode) -> \(back)" }
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// The named NTSC rates resolve to their exact 1001 rationals and the
    /// integer rates to `n/1` (enumeration over the nine named rates).
    @Test func namedRatesResolveToExactRationals() {
        let expected: [Double: String] = [
            23.976: "24000/1001", 24: "24/1", 25: "25/1", 29.97: "30000/1001", 30: "30/1",
            50: "50/1", 59.94: "60000/1001", 60: "60/1", 120: "120/1"
        ]
        for (fps, signature) in expected {
            #expect(FrameTimeQuantizer.rateSignature(fps: fps) == signature, "fps=\(fps)")
        }
    }

    /// Random search: normalizing a rate is idempotent (`rate(for: rate(for: x).fps) == rate(for: x)`)
    /// and the resolved rate stays within 1e-6 relative of the input for inputs inside 1...240.
    @Test func rateResolutionIsIdempotentAndClose() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0002) { rng, _ in
            let fps: Double
            switch Int.random(in: 0..<3, using: &rng) {
            case 0: fps = Double.random(in: 1...240, using: &rng)
            case 1: fps = Double(Int.random(in: 1...240, using: &rng)) + Double.random(in: -0.00005...0.00005, using: &rng)
            default: fps = propertyFrameRates.randomElement(using: &rng)! * (1 + Double.random(in: -0.000_001...0.000_001, using: &rng))
            }
            let first = FrameTimeQuantizer.rate(for: fps)
            let second = FrameTimeQuantizer.rate(for: first.framesPerSecond)
            if first != second { return "fps=\(fps) first=\(first.signature) second=\(second.signature)" }
            if abs(first.framesPerSecond - fps) > max(0.000_001, fps * 0.000_002) + 0.000_000_5 {
                return "fps=\(fps) resolved=\(first.framesPerSecond)"
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random search: for any time, `floor <= nearest <= ceil`, `ceil - floor <= 1`,
    /// frames are monotone in time, and snapping is idempotent.
    @Test func roundingModesAreOrderedMonotoneAndSnapIsIdempotent() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0003) { rng, _ in
            let fps = propertyFrameRates.randomElement(using: &rng)!
            let t1 = Double.random(in: 0...36_000, using: &rng)
            let t2 = Double.random(in: 0...36_000, using: &rng)
            let (lo, hi) = (min(t1, t2), max(t1, t2))
            let floorFrame = FrameTimeQuantizer.frame(for: lo, fps: fps, mode: .floor)
            let nearestFrame = FrameTimeQuantizer.frame(for: lo, fps: fps, mode: .nearest)
            let ceilFrame = FrameTimeQuantizer.frame(for: lo, fps: fps, mode: .ceil)
            guard floorFrame <= nearestFrame, nearestFrame <= ceilFrame, ceilFrame - floorFrame <= 1 else {
                return "fps=\(fps) t=\(lo) floor=\(floorFrame) nearest=\(nearestFrame) ceil=\(ceilFrame)"
            }
            for mode in [FrameRoundingMode.floor, .nearest, .ceil] {
                let a = FrameTimeQuantizer.frame(for: lo, fps: fps, mode: mode)
                let b = FrameTimeQuantizer.frame(for: hi, fps: fps, mode: mode)
                if a > b { return "fps=\(fps) mode=\(mode) t1=\(lo) t2=\(hi) frames \(a) > \(b)" }
            }
            let snapped = FrameTimeQuantizer.snappedTime(lo, fps: fps)
            let twice = FrameTimeQuantizer.snappedTime(snapped, fps: fps)
            if snapped != twice { return "fps=\(fps) t=\(lo) snapped=\(snapped) twice=\(twice)" }
            if FrameTimeQuantizer.frame(for: snapped, fps: fps) != nearestFrame {
                return "fps=\(fps) t=\(lo) snapped frame drifted"
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Proof by enumeration over the nine named rates: the common media
    /// timescales (600, 1000, 2997, 30000, 60000, 90000, 48000) give a whole
    /// unit count per frame exactly when `timescale * denominator` is divisible
    /// by `numerator`, and that count times fps reproduces the timescale.
    @Test func unitsPerFrameMatchesExactRationalArithmetic() {
        for fps in propertyFrameRates {
            let rate = FrameTimeQuantizer.rate(for: fps)
            for timescale in [Int64(600), 1_000, 2_997, 24_000, 30_000, 48_000, 60_000, 90_000, 120_000] {
                let exact = timescale * Int64(rate.denominator)
                guard exact % Int64(rate.numerator) == 0 else { continue }
                let units = FrameTimeQuantizer.unitsPerFrame(timescale: timescale, fps: fps)
                #expect(Int64(units) == exact / Int64(rate.numerator), "fps=\(fps) timescale=\(timescale) units=\(units)")
            }
        }
    }
}

// MARK: - SubtitleCueFrameSchedule

@Suite("PKGPRP1130 SubtitleCueFrameSchedule")
struct SubtitleCueFrameSchedulePropertyTests {
    /// Proof by enumeration: for every named rate and every frame boundary
    /// n in 1...20_000, two adjacent one-frame cues `[n-1, n]` and `[n, n+1]`
    /// (as seconds) own exactly frames `n-1` and `n`: no gap, no overlap.
    @Test func adjacentFrameAlignedCuesMeetOnExactlyOneFrame() {
        var failures: [String] = []
        for fps in propertyFrameRates {
            for n in 1...20_000 {
                let a = SubtitleCueFrameSchedule.interval(
                    startSeconds: FrameTimeQuantizer.time(for: n - 1, fps: fps),
                    endSeconds: FrameTimeQuantizer.time(for: n, fps: fps),
                    fps: fps
                )
                let b = SubtitleCueFrameSchedule.interval(
                    startSeconds: FrameTimeQuantizer.time(for: n, fps: fps),
                    endSeconds: FrameTimeQuantizer.time(for: n + 1, fps: fps),
                    fps: fps
                )
                guard let a, let b,
                      a.startFrame == n - 1, a.endFrameExclusive == n,
                      b.startFrame == n, b.endFrameExclusive == n + 1 else {
                    failures.append("fps=\(fps) n=\(n) a=\(String(describing: a)) b=\(String(describing: b))")
                    if failures.count >= 5 { break }
                    continue
                }
            }
            if failures.count >= 5 { break }
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random search: any cue with a positive end owns at least one frame, its
    /// start frame is the floor of its start time, it contains the frame of its
    /// start time, and it ends no later than one frame past the ceil of its end.
    @Test func everyCueOwnsAtLeastOneFrameAndCoversItsOwnStart() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0010) { rng, _ in
            let fps = propertyFrameRates.randomElement(using: &rng)!
            let start = Double.random(in: 0...7_200, using: &rng)
            let end = start + Double.random(in: 0...5, using: &rng)
            guard let interval = SubtitleCueFrameSchedule.interval(startSeconds: start, endSeconds: end, fps: fps) else {
                return end > 0 ? "fps=\(fps) start=\(start) end=\(end) returned nil" : nil
            }
            guard interval.frameCount >= 1 else { return "fps=\(fps) start=\(start) end=\(end) empty" }
            let startFrame = FrameTimeQuantizer.frame(for: start, fps: fps, mode: .floor)
            guard interval.startFrame == startFrame else { return "fps=\(fps) start=\(start) startFrame=\(interval.startFrame) expected \(startFrame)" }
            guard interval.contains(startFrame) else { return "fps=\(fps) start=\(start) does not contain its own start frame" }
            let ceilEnd = FrameTimeQuantizer.frame(for: end, fps: fps, mode: .ceil)
            guard interval.endFrameExclusive == max(startFrame + 1, ceilEnd) else {
                return "fps=\(fps) end=\(end) endFrame=\(interval.endFrameExclusive) ceil=\(ceilEnd)"
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - SubtitleRippleTimingPolicy

@Suite("PKGPRP1130 SubtitleRippleTimingPolicy")
struct SubtitleRippleTimingPolicyPropertyTests {
    /// Proof by enumeration over the box start ∈ -10...40, length ∈ 0...40,
    /// requested ∈ -50...90 (51 × 41 × 141 = 294,831 cases): the move is nil
    /// exactly when the clamped request equals the current start; otherwise it
    /// starts at `max(0, requested)`, keeps the frame length and reports the
    /// exact delta.
    @Test func moveKeepsLengthAndReportsExactDeltaOverTheEnumeratedBox() {
        var failures: [String] = []
        for start in -10...40 {
            for length in 0...40 {
                let end = start + length
                for requested in -50...90 {
                    let move = SubtitleRippleTimingPolicy.move(
                        currentStartFrame: start, currentEndFrame: end, requestedStartFrame: requested
                    )
                    let clamped = max(0, requested)
                    let ok: Bool
                    if clamped == start {
                        ok = move == nil
                    } else if let move {
                        ok = move.movedStartFrame == clamped
                            && move.movedEndFrame - move.movedStartFrame == length
                            && move.deltaFrames == clamped - start
                            && move.movedEndFrame == end + move.deltaFrames
                    } else {
                        ok = false
                    }
                    if !ok {
                        failures.append("start=\(start) end=\(end) requested=\(requested) -> \(String(describing: move))")
                        if failures.count >= 5 { break }
                    }
                }
                if failures.count >= 5 { break }
            }
            if failures.count >= 5 { break }
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random search over the whole Int range, extremes included: the policy
    /// never traps, and a non-nil move still keeps the length and the delta.
    @Test func moveIsOverflowSafeOverTheWholeIntRange() {
        let extremes = [Int.min, Int.min + 1, -1, 0, 1, Int.max - 1, Int.max]
        let failures = PropertyRun.forEachSeed(base: 0x5150_0020) { rng, _ in
            func pick() -> Int {
                Bool.random(using: &rng) ? extremes.randomElement(using: &rng)! : Int.random(in: Int.min...Int.max, using: &rng)
            }
            let start = pick(), end = pick(), requested = pick()
            guard let move = SubtitleRippleTimingPolicy.move(
                currentStartFrame: start, currentEndFrame: end, requestedStartFrame: requested
            ) else { return nil }
            let clamped = max(0, requested)
            guard move.movedStartFrame == clamped else { return "start=\(start) end=\(end) req=\(requested) movedStart=\(move.movedStartFrame)" }
            let (delta, deltaOverflow) = clamped.subtractingReportingOverflow(start)
            guard !deltaOverflow, delta == move.deltaFrames, delta != 0 else { return "start=\(start) req=\(requested) delta=\(move.deltaFrames)" }
            let (movedEnd, endOverflow) = end.addingReportingOverflow(delta)
            guard !endOverflow, movedEnd == move.movedEndFrame else { return "start=\(start) end=\(end) req=\(requested) movedEnd=\(move.movedEndFrame)" }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - TimelineIntervalIndex

@Suite("PKGPRP1130 TimelineIntervalIndex")
struct TimelineIntervalIndexPropertyTests {
    private struct Model {
        let intervals: [TimelineIntervalIndex<Int>.Interval]
        func overlapping(_ range: ClosedRange<Int>) -> Set<Int> {
            Set(intervals.filter { $0.end >= range.lowerBound && $0.start <= range.upperBound }.map(\.id))
        }
    }

    /// Random search: for random closed intervals (0...40 of them, reversed
    /// bounds included) and random queries, `overlapping`, `containing` and
    /// `first(containing:)` agree with a brute-force scan, and every answer of
    /// `overlapping` lies inside `candidateIndexRange`.
    @Test func queriesAgreeWithBruteForce() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0030) { rng, _ in
            let count = Int.random(in: 0...40, using: &rng)
            var intervals: [TimelineIntervalIndex<Int>.Interval] = []
            for id in 0..<count {
                let a = Int.random(in: -50...200, using: &rng)
                let b = Int.random(in: -50...200, using: &rng)
                intervals.append(.init(id: id, start: a, end: b))
            }
            let index = TimelineIntervalIndex(intervals)
            let model = Model(intervals: intervals)
            guard index.count == count else { return "count \(index.count) != \(count)" }
            for _ in 0..<8 {
                let a = Int.random(in: -60...210, using: &rng)
                let b = Int.random(in: -60...210, using: &rng)
                let range = min(a, b)...max(a, b)
                let got = Set(index.overlapping(range).map(\.id))
                let want = model.overlapping(range)
                if got != want { return "intervals=\(intervals.map { ($0.id, $0.start, $0.end) }) range=\(range) got=\(got.sorted()) want=\(want.sorted())" }
                if let window = index.candidateIndexRange(overlapping: range) {
                    let windowIDs = Set(window.compactMap { index.interval(atSortedIndex: $0)?.id })
                    if !want.isSubset(of: windowIDs) { return "range=\(range) candidate window misses \(want.subtracting(windowIDs))" }
                } else if !want.isEmpty {
                    return "range=\(range) nil window but \(want.count) overlaps"
                }
                let frame = Int.random(in: -60...210, using: &rng)
                let containing = Set(index.containing(frame).map(\.id))
                let wantContaining = model.overlapping(frame...frame)
                if containing != wantContaining { return "frame=\(frame) containing=\(containing) want=\(wantContaining)" }
                let first = index.first(containing: frame)
                if (first == nil) != wantContaining.isEmpty { return "frame=\(frame) first=\(String(describing: first)) want \(wantContaining)" }
                if let first, !(first.start <= frame && frame <= first.end) { return "frame=\(frame) first does not contain it: \(first)" }
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - TaptionCaptionQueuePolicy

@Suite("PKGPRP1130 TaptionCaptionQueuePolicy")
struct TaptionCaptionQueuePolicyPropertyTests {
    static let itemPhases: [TaptionCaptionQueueItemPhase] = [
        .ready, .preparing, .analyzing, .snapshotting, .exporting, .saving, .completed, .failed, .paused, .noSpeech
    ]
    static let queuePhases: [TaptionCaptionQueuePhase] = [.draft, .running, .paused, .stopped, .completed]

    /// Proof by enumeration over all 10 item phases: recovery never leaves an
    /// item in flight, is idempotent, and changes only in-flight phases.
    @Test func itemRecoveryIsIdempotentAndNeverInFlight() {
        for phase in Self.itemPhases {
            let recovered = TaptionCaptionQueuePolicy.recovered(phase)
            #expect(!recovered.isInFlight, "\(phase)")
            #expect(TaptionCaptionQueuePolicy.recovered(recovered) == recovered, "\(phase)")
            #expect(phase.isInFlight ? recovered == .paused : recovered == phase, "\(phase)")
            #expect(recovered.isSuccessful == phase.isSuccessful, "\(phase)")
        }
    }

    /// Proof by enumeration over 5 queue phases × dismissed: a recovered queue
    /// is never running, a dismissed panel always recovers to stopped, and
    /// recovery is idempotent.
    @Test func queueRecoveryIsNeverRunningAndIdempotent() {
        for phase in Self.queuePhases {
            for dismissed in [false, true] {
                let recovered = TaptionCaptionQueuePolicy.recovered(phase, panelDismissed: dismissed)
                #expect(recovered != .running, "\(phase) dismissed=\(dismissed)")
                if dismissed { #expect(recovered == .stopped, "\(phase)") }
                #expect(TaptionCaptionQueuePolicy.recovered(recovered, panelDismissed: dismissed) == recovered)
            }
        }
    }

    /// Proof by enumeration over 10 phases × retryFailed × requested (40 cases):
    /// a successful item is never selected, an unrequested item is never
    /// selected, and a failed item is selected exactly in retry mode.
    @Test func selectionNeverTouchesSuccessfulOrUnrequestedItems() {
        for phase in Self.itemPhases {
            for retryFailed in [false, true] {
                for requested in [false, true] {
                    let selected = TaptionCaptionQueuePolicy.isSelected(phase, retryFailed: retryFailed, requested: requested)
                    if phase.isSuccessful || !requested {
                        #expect(!selected, "\(phase) retry=\(retryFailed) requested=\(requested)")
                    } else if phase == .failed {
                        #expect(selected == retryFailed, "\(phase) retry=\(retryFailed)")
                    } else {
                        #expect(selected == !retryFailed, "\(phase) retry=\(retryFailed)")
                    }
                }
            }
        }
    }

    /// Random search over spent counts (nil, negatives, huge) and uptimes
    /// (NaN, infinities, negatives): retry permission matches the limit and
    /// elapsed is always finite and non-negative.
    @Test func retryBudgetAndElapsedAreTotalFunctions() {
        let specials: [Double] = [.nan, .infinity, -.infinity, -1, 0, .greatestFiniteMagnitude, -.greatestFiniteMagnitude]
        let failures = PropertyRun.forEachSeed(base: 0x5150_0040) { rng, _ in
            let spent: Int? = Bool.random(using: &rng) ? nil : Int.random(in: -5...5, using: &rng)
            let permits = TaptionCaptionQueuePolicy.permitsAutomaticRetry(spent: spent)
            if permits != (max(0, spent ?? 0) < TaptionCaptionQueuePolicy.automaticRetryLimit) { return "spent=\(String(describing: spent))" }
            func pick() -> Double { Bool.random(using: &rng) ? specials.randomElement(using: &rng)! : Double.random(in: -1e6...1e6, using: &rng) }
            let start: Double? = Bool.random(using: &rng) ? nil : pick()
            let uptime = pick()
            let elapsed = TaptionCaptionQueuePolicy.elapsed(since: start, at: uptime)
            guard elapsed.isFinite, elapsed >= 0 else { return "start=\(String(describing: start)) uptime=\(uptime) elapsed=\(elapsed)" }
            // `uptime - start` can overflow to infinity for two finite extremes; the policy maps that to 0.
            if let start, start.isFinite, uptime.isFinite, uptime >= start, (uptime - start).isFinite, elapsed != uptime - start {
                return "start=\(start) uptime=\(uptime) elapsed=\(elapsed)"
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - PackagedBatchCaptionQueueProgressSummary

@Suite("PKGPRP1130 PackagedBatchCaptionQueueProgressSummary")
struct BatchCaptionQueueProgressSummaryPropertyTests {
    /// Random search over 0...30 items with random outcomes, archived flags,
    /// durations (NaN, infinities, negatives included) and active flags: the
    /// counts match an independent model, progress stays within 0...1 and is
    /// non-decreasing in the active fraction, and the remaining estimate is nil
    /// exactly when a pending duration is unknown or no finished sample exists,
    /// otherwise non-negative and non-increasing in the active fraction.
    @Test func countsProgressAndEstimateFollowTheModel() {
        let specials: [Double] = [.nan, .infinity, -1, 0]
        let failures = PropertyRun.forEachSeed(base: 0x5150_0050) { rng, _ in
            var summary = PackagedBatchCaptionQueueProgressSummary()
            var total = 0, succeeded = 0, failed = 0, remaining = 0, terminal = 0
            var unknownPending = false, hasSample = false
            let count = Int.random(in: 0...30, using: &rng)
            for _ in 0..<count {
                let outcome = [PackagedBatchCaptionQueueProgressSummary.Outcome.pending, .succeeded, .failed].randomElement(using: &rng)!
                let archived = Int.random(in: 0..<4, using: &rng) == 0
                func pick() -> Double { Int.random(in: 0..<6, using: &rng) == 0 ? specials.randomElement(using: &rng)! : Double.random(in: 0.1...600, using: &rng) }
                let duration = pick(), seconds = pick()
                let active = Int.random(in: 0..<5, using: &rng) == 0
                summary.include(outcome: outcome, archived: archived, duration: duration, processingSeconds: seconds, isActive: active)
                total += 1
                switch outcome {
                case .succeeded:
                    succeeded += 1; terminal += 1
                    if duration.isFinite, duration > 0, seconds.isFinite, seconds > 0 { hasSample = true }
                case .failed:
                    terminal += 1
                    if !archived { failed += 1 }
                case .pending:
                    if !archived {
                        remaining += 1
                        if !(duration.isFinite && duration > 0) { unknownPending = true }
                    }
                }
            }
            guard summary.totalCount == total, summary.successfulCount == succeeded, summary.failedCount == failed,
                  summary.remainingCount == remaining, summary.terminalCount == terminal else {
                return "counts \(summary.totalCount)/\(summary.successfulCount)/\(summary.failedCount)/\(summary.remainingCount)/\(summary.terminalCount) model \(total)/\(succeeded)/\(failed)/\(remaining)/\(terminal)"
            }
            var previousProgress = -1.0
            var previousEstimate: Double?
            for fraction in [-1.0, 0, 0.25, 0.5, .nan, 0.75, 1, 2] {
                let progress = summary.overallProgress(activeFraction: fraction)
                guard progress >= 0, progress <= 1 else { return "progress \(progress) at \(fraction)" }
                if fraction.isNaN == false, fraction >= 0, previousProgress > progress + 1e-12 { return "progress not monotone at \(fraction)" }
                if !fraction.isNaN, fraction >= 0 { previousProgress = progress }
                let estimate = summary.estimatedRemainingSeconds(activeFraction: fraction)
                if unknownPending || !hasSample {
                    if estimate != nil { return "estimate \(estimate!) despite unknownPending=\(unknownPending) hasSample=\(hasSample)" }
                } else {
                    guard let estimate, estimate.isFinite, estimate >= 0 else { return "estimate \(String(describing: estimate)) at \(fraction)" }
                    if !fraction.isNaN, fraction >= 0, let previousEstimate, estimate > previousEstimate + 1e-9 { return "estimate not monotone at \(fraction)" }
                    if !fraction.isNaN, fraction >= 0 { previousEstimate = estimate }
                }
            }
            if total == 0, summary.overallProgress(activeFraction: 1) != 0 { return "empty summary has progress" }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - NLESingleVideoTrackEngine

@Suite("PKGPRP1130 NLESingleVideoTrackEngine")
struct NLESingleVideoTrackEnginePropertyTests {
    private static let timelineFPS = 30.0

    private static func clip(
        id: String, order: Int, start: Int, end: Int, sourceStart: Int, sourceFPS: Double, mediaFrames: Int, deleted: Bool = false
    ) -> NLETimelineClip {
        NLETimelineClip(
            id: id, trackID: "video_track_0", trackType: "video", trackOrder: 0, order: order,
            timelineStartFrame: start, timelineEndFrame: end,
            sourceStartFrame: sourceStart, sourceEndFrame: sourceStart + (end - start),
            sourceMediaFrameCount: mediaFrames, sourceFPS: sourceFPS, sourceInstanceID: "media-\(id)",
            isVideo: true, isDeleted: deleted
        )
    }

    /// A random single-video-track timeline: 1...6 clips at 30 fps, optional gaps,
    /// optional tombstones, and 0...2 non-video items that must survive untouched.
    private static func randomTimeline(using rng: inout PropertySeededGenerator) -> [NLETimelineClip] {
        var clips: [NLETimelineClip] = []
        var cursor = Int.random(in: 0...3, using: &rng) == 0 ? Int.random(in: 1...30, using: &rng) : 0
        let count = Int.random(in: 1...6, using: &rng)
        for order in 0..<count {
            let length = Int.random(in: 1...120, using: &rng)
            let headRoom = Int.random(in: 0...60, using: &rng)
            let tailRoom = Int.random(in: 0...60, using: &rng)
            let sourceFPS = Bool.random(using: &rng) ? 30.0 : propertyFrameRates.randomElement(using: &rng)!
            clips.append(clip(
                id: "c\(order)", order: order, start: cursor, end: cursor + length, sourceStart: headRoom,
                sourceFPS: sourceFPS, mediaFrames: headRoom + length + tailRoom,
                deleted: Int.random(in: 0..<6, using: &rng) == 0
            ))
            cursor += length
            if Int.random(in: 0..<3, using: &rng) == 0 { cursor += Int.random(in: 1...40, using: &rng) }
        }
        for extra in 0..<Int.random(in: 0...2, using: &rng) {
            clips.append(NLETimelineClip(
                id: "audio\(extra)", trackID: "audio_track_0", trackType: "audio", trackOrder: 1, order: extra,
                timelineStartFrame: extra * 50, timelineEndFrame: extra * 50 + 40, sourceStartFrame: 0, sourceEndFrame: 40,
                sourceMediaFrameCount: 40, sourceFPS: 30, sourceInstanceID: "audio-\(extra)", isVideo: false
            ))
        }
        return clips
    }

    private static func randomCommand(for clips: [NLETimelineClip], using rng: inout PropertySeededGenerator) -> NLESingleVideoTrackCommand {
        let video = clips.filter(\.isVideo)
        let target = video.randomElement(using: &rng)!
        switch Int.random(in: 0..<7, using: &rng) {
        case 0:
            return .trim(
                clipID: target.id,
                edge: Bool.random(using: &rng) ? .leading : .trailing,
                direction: Bool.random(using: &rng) ? .shorten : .lengthen,
                frameDelta: Int.random(in: 1...80, using: &rng),
                minimumFrameCount: Int.random(in: 1...10, using: &rng)
            )
        case 1:
            let frame = Int.random(in: (target.timelineStartFrame - 2)...(target.timelineEndFrame + 2), using: &rng)
            return .addCut(clipID: target.id, timelineFrame: frame, minimumSideFrames: Int.random(in: 1...5, using: &rng))
        case 2:
            return .move(clipID: target.id, direction: Bool.random(using: &rng) ? .previous : .next)
        case 3:
            return .moveToIndex(clipID: target.id, sameTrackIndex: Int.random(in: -1...video.count, using: &rng))
        case 4:
            return .delete(clipID: target.id)
        case 5:
            return .markDeleted(clipID: target.id)
        default:
            return .restore(clipID: target.id)
        }
    }

    private static func visibleVideo(_ clips: [NLETimelineClip]) -> [NLETimelineClip] {
        clips.filter { $0.isVideo && !$0.isDeleted }.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
    }

    private static func video(_ clips: [NLETimelineClip]) -> [NLETimelineClip] {
        clips.filter(\.isVideo).sorted { $0.timelineStartFrame < $1.timelineStartFrame }
    }

    /// Structural invariant every output must satisfy.
    private static func structuralViolation(_ clips: [NLETimelineClip]) -> String? {
        let ids = clips.map(\.id)
        if Set(ids).count != ids.count { return "duplicate ids \(ids)" }
        let ordered = video(clips)
        for clip in ordered {
            guard clip.timelineStartFrame >= 0, clip.timelineEndFrame > clip.timelineStartFrame,
                  clip.sourceStartFrame >= 0, clip.sourceEndFrame > clip.sourceStartFrame,
                  clip.sourceEndFrame <= clip.sourceMediaFrameCount else {
                return "invalid range \(clip.id) tl=\(clip.timelineStartFrame)..<\(clip.timelineEndFrame) src=\(clip.sourceStartFrame)..<\(clip.sourceEndFrame)/\(clip.sourceMediaFrameCount)"
            }
        }
        for (previous, current) in zip(ordered, ordered.dropFirst()) where previous.timelineEndFrame > current.timelineStartFrame {
            return "overlap \(previous.id) \(previous.timelineEndFrame) > \(current.id) \(current.timelineStartFrame)"
        }
        return nil
    }

    /// Random search: 1...12 random commands on a random timeline. A valid
    /// input never yields an invariant-violation failure; every success keeps
    /// video clips valid, sorted and non-overlapping, preserves non-video items,
    /// and obeys the command's conservation law (cut and move keep the visible
    /// frame total and the source coverage; delete removes exactly the target;
    /// trim changes exactly the applied delta; mark/restore round-trip).
    @Test func randomEditSequencesPreserveTheTrackInvariants() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0060) { rng, _ in
            var clips = Self.randomTimeline(using: &rng)
            if let violation = Self.structuralViolation(clips) { return "generator produced \(violation)" }
            let nonVideo = clips.filter { !$0.isVideo }
            let steps = Int.random(in: 1...12, using: &rng)
            for step in 0..<steps {
                // `delete` may empty the video track; nothing further applies.
                guard clips.contains(where: \.isVideo) else { break }
                let command = Self.randomCommand(for: clips, using: &rng)
                let before = clips
                let result = NLESingleVideoTrackEngine.apply(command, to: clips, timelineFPS: Self.timelineFPS)
                switch result {
                case .failure(let failure):
                    switch failure {
                    case .operationUnavailable: continue
                    default: return "step \(step) \(command) failed with \(failure) on \(before.map { ($0.id, $0.timelineStartFrame, $0.timelineEndFrame, $0.isDeleted) })"
                    }
                case .success(let outcome):
                    clips = outcome.clips
                    if let violation = Self.structuralViolation(clips) { return "step \(step) \(command): \(violation)" }
                    let afterNonVideo = clips.filter { !$0.isVideo }
                    if afterNonVideo != nonVideo { return "step \(step) \(command): non-video items changed" }
                    let beforeVisible = Self.visibleVideo(before), afterVisible = Self.visibleVideo(clips)
                    let beforeFrames = beforeVisible.reduce(0) { $0 + $1.timelineFrameCount }
                    let afterFrames = afterVisible.reduce(0) { $0 + $1.timelineFrameCount }
                    func sourceCoverage(_ list: [NLETimelineClip]) -> [String: Int] {
                        var coverage: [String: Int] = [:]
                        for clip in list { coverage[clip.sourceInstanceID, default: 0] += clip.sourceFrameCount }
                        return coverage
                    }
                    switch (command, outcome) {
                    case (.addCut(let id, let frame, _), .cutAdded(let cut)):
                        guard afterFrames == beforeFrames else { return "step \(step) cut changed visible frames \(beforeFrames) -> \(afterFrames)" }
                        guard sourceCoverage(Self.video(before)) == sourceCoverage(Self.video(clips)) else { return "step \(step) cut changed source coverage" }
                        guard let left = clips.first(where: { $0.id == id }), let right = clips.first(where: { $0.id == cut.rightClipID }),
                              left.timelineEndFrame == frame, right.timelineStartFrame == frame,
                              left.sourceEndFrame == right.sourceStartFrame,
                              Self.video(clips).count == Self.video(before).count + 1 else {
                            return "step \(step) cut at \(frame) left/right mismatch"
                        }
                    case (.move, .moved), (.moveToIndex, .moved):
                        guard afterFrames == beforeFrames else { return "step \(step) move changed visible frames" }
                        let beforeShapes = Set(Self.video(before).map { "\($0.id)|\($0.timelineFrameCount)|\($0.sourceStartFrame)|\($0.sourceEndFrame)" })
                        let afterShapes = Set(Self.video(clips).map { "\($0.id)|\($0.timelineFrameCount)|\($0.sourceStartFrame)|\($0.sourceEndFrame)" })
                        guard beforeShapes == afterShapes else { return "step \(step) move changed clip shapes" }
                        let beforeExtent = Self.video(before).last!.timelineEndFrame - Self.video(before).first!.timelineStartFrame
                        let afterExtent = Self.video(clips).last!.timelineEndFrame - Self.video(clips).first!.timelineStartFrame
                        guard beforeExtent == afterExtent else { return "step \(step) move changed extent \(beforeExtent) -> \(afterExtent)" }
                    case (.delete(let id), .deleted):
                        guard let removed = before.first(where: { $0.id == id }) else { return "step \(step) delete target missing" }
                        guard clips.first(where: { $0.id == id }) == nil else { return "step \(step) deleted clip still present" }
                        let expected = beforeFrames - (removed.isDeleted ? 0 : removed.timelineFrameCount)
                        guard afterFrames == expected else { return "step \(step) delete frames \(afterFrames) != \(expected)" }
                        let beforeOthers = Self.video(before).filter { $0.id != id }
                        guard beforeOthers.map(\.timelineFrameCount) == Self.video(clips).map(\.timelineFrameCount),
                              beforeOthers.map(\.id) == Self.video(clips).map(\.id) else { return "step \(step) delete reshaped other clips" }
                        for (old, new) in zip(beforeOthers, Self.video(clips)) {
                            let shift = old.timelineStartFrame >= removed.timelineEndFrame ? removed.timelineFrameCount : 0
                            if new.timelineStartFrame != old.timelineStartFrame - shift { return "step \(step) delete shifted \(old.id) wrongly" }
                        }
                    case (.markDeleted(let id), .visibilityChanged(let change)), (.restore(let id), .visibilityChanged(let change)):
                        guard change.clipID == id else { return "step \(step) visibility wrong clip" }
                        let expectedDeleted = if case .markDeleted = command { true } else { false }
                        guard change.isDeleted == expectedDeleted else { return "step \(step) visibility flag" }
                        let roundTrip = NLESingleVideoTrackEngine.apply(
                            expectedDeleted ? .restore(clipID: id) : .markDeleted(clipID: id), to: clips, timelineFPS: Self.timelineFPS
                        )
                        guard case .success(let back) = roundTrip, back.clips == before else { return "step \(step) mark/restore is not an involution" }
                        guard Self.video(before).map({ "\($0.timelineStartFrame)-\($0.timelineEndFrame)" }) == Self.video(clips).map({ "\($0.timelineStartFrame)-\($0.timelineEndFrame)" }) else {
                            return "step \(step) visibility moved frames"
                        }
                    case (.trim(let id, let edge, let direction, let delta, let minimum), .trimmed(let trim)):
                        guard trim.appliedFrameDelta >= 1, trim.appliedFrameDelta <= delta else { return "step \(step) applied \(trim.appliedFrameDelta) delta \(delta)" }
                        let target = before.first { $0.id == id }!
                        let edited = clips.first { $0.id == id }!
                        let change = edited.timelineFrameCount - target.timelineFrameCount
                        let expectedChange = direction == .shorten ? -trim.appliedFrameDelta : trim.appliedFrameDelta
                        guard change == expectedChange else { return "step \(step) trim \(edge)/\(direction) changed \(change) expected \(expectedChange)" }
                        guard afterFrames - beforeFrames == expectedChange else { return "step \(step) trim total \(afterFrames - beforeFrames) != \(expectedChange)" }
                        if direction == .shorten, edited.timelineFrameCount < max(1, minimum), target.timelineFrameCount >= max(1, minimum) {
                            return "step \(step) trim shortened below minimum \(minimum): \(edited.timelineFrameCount)"
                        }
                        for other in Self.video(before) where other.id != id {
                            let after = clips.first { $0.id == other.id }!
                            guard after.sourceStartFrame == other.sourceStartFrame, after.sourceEndFrame == other.sourceEndFrame,
                                  after.timelineFrameCount == other.timelineFrameCount else { return "step \(step) trim reshaped \(other.id)" }
                        }
                        // Shorten ripples later clips by the applied delta and keeps every gap.
                        if direction == .shorten {
                            let beforeGaps = zip(Self.video(before), Self.video(before).dropFirst()).map { $1.timelineStartFrame - $0.timelineEndFrame }
                            let afterGaps = zip(Self.video(clips), Self.video(clips).dropFirst()).map { $1.timelineStartFrame - $0.timelineEndFrame }
                            guard beforeGaps == afterGaps else { return "step \(step) trim shorten changed gaps \(beforeGaps) -> \(afterGaps)" }
                        }
                    default:
                        return "step \(step) \(command) produced unexpected outcome \(outcome)"
                    }
                    // The immutable index must agree with the clip list.
                    let index = NLETimelineIndex(clips: clips)
                    let maxEnd = clips.filter(\.isVideo).map(\.timelineEndFrame).max() ?? 0
                    guard index.totalFrames == maxEnd else { return "step \(step) index total \(index.totalFrames) != \(maxEnd)" }
                    guard index.visibleVideoClipCount == afterVisible.count else { return "step \(step) index visible count" }
                    let probe = Int.random(in: 0...(maxEnd + 2), using: &rng)
                    let owner = afterVisible.first { $0.containsTimelineFrame(probe) }
                    let hole = clips.contains { $0.isVideo && $0.isDeleted && $0.containsTimelineFrame(probe) }
                    if let owner, index.videoClipID(at: probe) != owner.id { return "step \(step) index at \(probe) gave \(String(describing: index.videoClipID(at: probe))) expected \(owner.id)" }
                    if owner == nil, hole, index.videoClipID(at: probe) != nil { return "step \(step) index reports footage inside hole at \(probe)" }
                }
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}
