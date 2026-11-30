import Foundation
import Testing
@testable import TaptionSpeechPolicy

// ZIGZAG1130: behavior tests for `PencilStrokeClassificationPolicy`
// (PENCIL1128 3.2 vertical cut, 3.3 zigzag). Each rule has a stroke that the
// rule alone rejects, next to a control that differs only in that one value.

private typealias Policy = PencilStrokeClassificationPolicy
private typealias Waypoint = (t: Double, x: Double, y: Double)

/// SplitMix64. Deterministic for a given seed on every platform.
private struct StrokeSplitMix64 {
    var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double { Double(next() >> 11) / 9_007_199_254_740_992 }
    mutating func double(_ range: ClosedRange<Double>) -> Double {
        range.lowerBound + (range.upperBound - range.lowerBound) * unit()
    }
    mutating func int(_ range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.count))
    }
}

/// Samples at `hz` along straight legs between waypoints; every waypoint is a sample.
private func stroke(_ waypoints: [Waypoint], hz: Double = 240) -> [PencilStrokeSample] {
    guard let first = waypoints.first else { return [] }
    var samples = [PencilStrokeSample(time: first.t, x: first.x, y: first.y)]
    for (a, b) in zip(waypoints, waypoints.dropFirst()) {
        let steps = max(1, Int(((b.t - a.t) * hz).rounded(.up)))
        for step in 1...steps {
            let u = Double(step) / Double(steps)
            samples.append(PencilStrokeSample(
                time: a.t + (b.t - a.t) * u,
                x: a.x + (b.x - a.x) * u,
                y: a.y + (b.y - a.y) * u
            ))
        }
    }
    return samples
}

/// Starts at x 100, sweeps right, then turns `reversals` times. Every sweep is
/// `sweep` wide; reversals are `interval` apart; the first and last sweep take
/// `edge` seconds. y drifts linearly by `yDrift` over the stroke.
private func zigzag(
    reversals: Int,
    sweep: Double = 30,
    interval: Double = 0.2,
    edge: Double = 0.1,
    yDrift: Double = 0
) -> [PencilStrokeSample] {
    let total = edge * 2 + interval * Double(reversals - 1)
    var waypoints: [Waypoint] = [(0, 100, 50)]
    for turn in 0...reversals {
        let t = turn == reversals ? total : edge + interval * Double(turn)
        waypoints.append((t, turn.isMultiple(of: 2) ? 100 + sweep : 100, 50 + yDrift * t / total))
    }
    return stroke(waypoints)
}

/// A straight stroke of `length` tilted `degrees` from vertical, from (200, 20).
private func line(degrees: Double, length: Double = 80, duration: Double = 0.2) -> [PencilStrokeSample] {
    let radians = degrees * .pi / 180
    return stroke([(0, 200, 20), (duration, 200 + length * sin(radians), 20 + length * cos(radians))])
}

private func isZigzag(_ intent: PencilStrokeIntent) -> Bool {
    if case .zigzag = intent { return true }
    return false
}

private func isCut(_ intent: PencilStrokeIntent) -> Bool {
    if case .verticalCut = intent { return true }
    return false
}

struct PencilStrokeVerticalCutTests {
    @Test func aStraightDownStrokeIsACutAtItsX() {
        #expect(Policy.classify(line(degrees: 0), laneHeight: 80) == .verticalCut(x: 200, angleCorrected: false))
    }

    @Test func anUpwardStrokeIsACutToo() {
        let up = stroke([(0, 200, 100), (0.2, 200, 20)])
        #expect(Policy.classify(up, laneHeight: 80) == .verticalCut(x: 200, angleCorrected: false))
    }

    @Test func tiltDecidesUprightCorrectedOrRejected() {
        // PENCIL1128 names these four angles.
        #expect(Policy.classify(line(degrees: 14), laneHeight: 80) == .verticalCut(x: 200, angleCorrected: false))
        let tilted = line(degrees: 20)
        let midpoint = (200 + tilted[tilted.count - 1].x) / 2
        #expect(Policy.classify(tilted, laneHeight: 80) == .verticalCut(x: midpoint, angleCorrected: true))
        #expect(midpoint > 210)
        #expect(Policy.classify(line(degrees: 26), laneHeight: 80) == .unrecognized)
        guard case .verticalCut(let mirroredX, true) = Policy.classify(line(degrees: -20), laneHeight: 80) else {
            Issue.record("a 20 degree tilt to the left is a corrected cut too")
            return
        }
        #expect(abs(mirroredX - (400 - midpoint)) < 1e-9)
    }

    @Test func aStrokeShorterThanSixtyPercentOfTheLaneIsNotACut() {
        #expect(isCut(Policy.classify(line(degrees: 0, length: 65), laneHeight: 100)))
        #expect(Policy.classify(line(degrees: 0, length: 55), laneHeight: 100) == .unrecognized)
    }

    @Test func aStrokeUnderThirtySixPointsIsNotACutEvenInALowLane() {
        // 60% of a 40pt lane is 24pt; the 36pt floor still applies.
        #expect(isCut(Policy.classify(line(degrees: 0, length: 40), laneHeight: 40)))
        #expect(Policy.classify(line(degrees: 0, length: 30), laneHeight: 40) == .unrecognized)
    }

    @Test func aSlowVerticalStrokeIsNotACut() {
        #expect(isCut(Policy.classify(line(degrees: 0, duration: 0.5), laneHeight: 80)))
        #expect(Policy.classify(line(degrees: 0, duration: 0.7), laneHeight: 80) == .unrecognized)
    }

    @Test func aBowedStrokeIsNotACut() {
        // Starts and ends on the same x, bulging sideways in between.
        func bow(_ bulge: Double) -> [PencilStrokeSample] {
            (0...48).map { step in
                let u = Double(step) / 48
                return PencilStrokeSample(time: 0.3 * u, x: 200 + bulge * 4 * u * (1 - u), y: 20 + 60 * u)
            }
        }
        #expect(Policy.classify(bow(5), laneHeight: 80) == .verticalCut(x: 200, angleCorrected: false))
        #expect(Policy.classify(bow(30), laneHeight: 80) == .unrecognized)
    }
}

struct PencilStrokeZigzagTests {
    @Test func threeReversalsAreAZigzagOverTheCoveredRange() {
        #expect(Policy.classify(zigzag(reversals: 3), laneHeight: 60) == .zigzag(xRange: 100...130))
    }

    @Test func twoReversalsAreNotAZigzag() {
        // PENCIL1128 names the 2 / 3 reversal pair.
        #expect(Policy.classify(zigzag(reversals: 2), laneHeight: 60) == .unrecognized)
    }

    @Test func theCoveredRangeIsTheWholeHorizontalExtent() {
        let uneven = stroke([
            (0, 100, 50), (0.1, 160, 52), (0.3, 90, 50), (0.5, 170, 48), (0.7, 120, 50), (0.8, 150, 51)
        ])
        #expect(Policy.classify(uneven, laneHeight: 60) == .zigzag(xRange: 90...170))
    }

    @Test func sweepsUnderSixteenPointsAreNotAZigzag() {
        #expect(isZigzag(Policy.classify(zigzag(reversals: 5, sweep: 20), laneHeight: 60)))
        #expect(Policy.classify(zigzag(reversals: 5, sweep: 10), laneHeight: 60) == .unrecognized)
    }

    @Test func aShortLiftTailDoesNotCountAsAReversal() {
        // Two full reversals, then 8pt back at the lift.
        let tail = stroke([(0, 100, 50), (0.1, 130, 50), (0.3, 100, 50), (0.5, 130, 50), (0.55, 122, 50)])
        #expect(Policy.classify(tail, laneHeight: 60) == .unrecognized)
    }

    @Test func reversalsCloserThan120msAreNotAZigzag() {
        #expect(isZigzag(Policy.classify(zigzag(reversals: 3, interval: 0.15), laneHeight: 60)))
        #expect(Policy.classify(zigzag(reversals: 3, interval: 0.08), laneHeight: 60) == .unrecognized)
    }

    @Test func reversalsFurtherApartThan400msAreNotAZigzag() {
        #expect(isZigzag(Policy.classify(zigzag(reversals: 3, interval: 0.38), laneHeight: 60)))
        // 1.1 s in all, so only the interval rule can reject it.
        #expect(Policy.classify(zigzag(reversals: 3, interval: 0.45), laneHeight: 60) == .unrecognized)
    }

    @Test func aScrubLongerThan1600msIsNotAZigzag() {
        // Same six reversals 300 ms apart; only the edge sweeps differ.
        #expect(isZigzag(Policy.classify(zigzag(reversals: 6, interval: 0.3, edge: 0.04), laneHeight: 60)))
        #expect(Policy.classify(zigzag(reversals: 6, interval: 0.3, edge: 0.2), laneHeight: 60) == .unrecognized)
    }

    @Test func aScribbleTallerThanTheLaneIsNotAZigzag() {
        #expect(isZigzag(Policy.classify(zigzag(reversals: 3, yDrift: 50), laneHeight: 60)))
        #expect(Policy.classify(zigzag(reversals: 3, yDrift: 70), laneHeight: 60) == .unrecognized)
    }

    @Test func aTallNarrowScribbleNeverBecomesACut() {
        // Vertical start-to-end line, 70pt long, 0.36 s, 17pt sweeps: it meets
        // every cut rule, and is refused because it scrubs.
        let scribble = zigzag(reversals: 3, sweep: 17, interval: 0.13, edge: 0.05, yDrift: 70)
        #expect(Policy.classify(scribble, laneHeight: 60) == .unrecognized)
    }
}

struct PencilStrokeNearMissTests {
    @Test func aSlowDiagonalIsUnrecognized() {
        #expect(Policy.classify(stroke([(0, 100, 20), (1.2, 170, 90)]), laneHeight: 80) == .unrecognized)
    }

    @Test func aFastDiagonalIsUnrecognized() {
        #expect(Policy.classify(stroke([(0, 100, 20), (0.2, 170, 90)]), laneHeight: 80) == .unrecognized)
    }

    @Test func aSingleBackAndForthIsUnrecognized() {
        #expect(Policy.classify(stroke([(0, 100, 50), (0.2, 160, 50), (0.4, 100, 50)]), laneHeight: 80) == .unrecognized)
    }

    @Test func aHorizontalLineIsUnrecognized() {
        #expect(Policy.classify(stroke([(0, 100, 50), (0.3, 260, 50)]), laneHeight: 80) == .unrecognized)
    }

    @Test func unusableInputIsUnrecognized() {
        let good = zigzag(reversals: 3)
        #expect(Policy.classify([], laneHeight: 60) == .unrecognized)
        #expect(Policy.classify([good[0]], laneHeight: 60) == .unrecognized)
        #expect(Policy.classify(good, laneHeight: 0) == .unrecognized)
        #expect(Policy.classify(good, laneHeight: .nan) == .unrecognized)
        #expect(Policy.classify(Array(good.reversed()), laneHeight: 60) == .unrecognized)
        var broken = good
        broken[10] = PencilStrokeSample(time: broken[10].time, x: .nan, y: 50)
        #expect(Policy.classify(broken, laneHeight: 60) == .unrecognized)
    }
}

struct PencilStrokeScrubFrameRangeTests {
    @Test func theRangeTakesEveryFrameTheStrokeTouches() {
        #expect(Policy.scrubFrameRange(covering: 110...150, originX: 100, pointsPerFrame: 2, totalFrames: 600)
            == SpeechCleanupFrameRange(start: 5, end: 25))
        #expect(Policy.scrubFrameRange(covering: 111...149, originX: 100, pointsPerFrame: 2, totalFrames: 600)
            == SpeechCleanupFrameRange(start: 5, end: 25))
    }

    @Test func theRangeIsClampedToTheTimeline() {
        #expect(Policy.scrubFrameRange(covering: 40...150, originX: 100, pointsPerFrame: 2, totalFrames: 20)
            == SpeechCleanupFrameRange(start: 0, end: 20))
    }

    @Test func nothingCoveredGivesNoRange() {
        #expect(Policy.scrubFrameRange(covering: 10...60, originX: 100, pointsPerFrame: 2, totalFrames: 600) == nil)
        #expect(Policy.scrubFrameRange(covering: 2_000...2_100, originX: 100, pointsPerFrame: 2, totalFrames: 600) == nil)
        #expect(Policy.scrubFrameRange(covering: 110...150, originX: 100, pointsPerFrame: 0, totalFrames: 600) == nil)
        #expect(Policy.scrubFrameRange(covering: 110...150, originX: 100, pointsPerFrame: 2, totalFrames: 0) == nil)
        #expect(Policy.scrubFrameRange(covering: 110...150, originX: .nan, pointsPerFrame: 2, totalFrames: 600) == nil)
    }

    /// Stroke -> intent -> frame range -> the existing detector API.
    @Test func aZigzagSelectsTheCandidatesItCoversByThirtyPercent() throws {
        let first = UUID()
        let second = UUID()
        let candidates = SpeechCleanupCandidateDetector.detect(
            cues: [
                SpeechCleanupCue(id: first, range: SpeechCleanupFrameRange(start: 100, end: 130), text: "음"),
                SpeechCleanupCue(id: second, range: SpeechCleanupFrameRange(start: 200, end: 300), text: "어")
            ],
            speechRegions: [SpeechCleanupFrameRange(start: 0, end: 600)],
            totalFrames: 600,
            configuration: SpeechCleanupConfiguration(framesPerSecond: 30)
        )
        #expect(candidates.map(\.cueID) == [first, second])

        // One point per frame, frame 0 at x 0. The second cue is 100 frames long.
        func selected(rightEdge: Double) throws -> [UUID?] {
            let scrub = stroke([
                (0, 90, 50), (0.1, rightEdge, 50), (0.3, 90, 50), (0.5, rightEdge, 50), (0.7, 95, 50)
            ])
            guard case .zigzag(let xRange) = Policy.classify(scrub, laneHeight: 60) else {
                Issue.record("not a zigzag")
                return []
            }
            let range = try #require(Policy.scrubFrameRange(covering: xRange, originX: 0, pointsPerFrame: 1, totalFrames: 600))
            #expect(range == SpeechCleanupFrameRange(start: 90, end: Int(rightEdge)))
            return SpeechCleanupCandidateDetector.candidates(candidates, coveredBy: range).map(\.cueID)
        }
        #expect(try selected(rightEdge: 229) == [first])
        #expect(try selected(rightEdge: 231) == [first, second])
    }
}

struct PencilStrokePropertyTests {
    static let caseCount = 1_000

    @Test func generatedZigzagsClassifyAsZigzagInsideTheirBounds() {
        var failures: [String] = []
        for index in 0..<Self.caseCount where failures.count < 5 {
            let seed = 0x5A16_2A60_0000_0000 &+ UInt64(index)
            var rng = StrokeSplitMix64(seed: seed)
            let laneHeight = rng.double(40...120)
            let reversals = rng.int(3...8)
            var direction: Double = rng.int(0...1) == 0 ? 1 : -1
            let lead = rng.double(0.05...0.12)
            let tail = rng.double(0.05...0.12)
            let longestInterval = min(0.37, (1.55 - lead - tail) / Double(reversals - 1))
            let jitter = rng.double(0...0.4)
            let drift = rng.double(-0.3...0.3) * laneHeight

            var waypoints: [Waypoint] = [(0, 300, 200)]
            var t = 0.0
            var x = 300.0
            for turn in 0...reversals {
                t += turn == 0 ? lead : (turn == reversals ? tail : rng.double(0.15...longestInterval))
                x += direction * rng.double(24...90)
                direction = -direction
                waypoints.append((t, x, 200))
            }
            let total = t
            let samples = stroke(waypoints).map { sample in
                PencilStrokeSample(
                    time: sample.time,
                    x: sample.x + rng.double(-jitter...jitter),
                    y: sample.y + drift * sample.time / total + rng.double(-2...2)
                )
            }

            let minX = samples.map(\.x).min() ?? 0
            let maxX = samples.map(\.x).max() ?? 0
            guard case .zigzag(let xRange) = Policy.classify(samples, laneHeight: laneHeight) else {
                failures.append("seed=\(seed): reversals=\(reversals) total=\(total) not a zigzag")
                continue
            }
            if xRange.lowerBound < minX || xRange.upperBound > maxX
                || xRange.upperBound - xRange.lowerBound < Policy.zigzagMinimumSweepPoints {
                failures.append("seed=\(seed): range \(xRange) outside \(minX)...\(maxX)")
            }
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    @Test func generatedStraightLinesAreNeverAZigzag() {
        var failures: [String] = []
        var cuts = 0
        for index in 0..<Self.caseCount where failures.count < 5 {
            let seed = 0x11E5_2A60_0000_0000 &+ UInt64(index)
            var rng = StrokeSplitMix64(seed: seed)
            let laneHeight = rng.double(40...120)
            let angle = rng.double(0...(2 * .pi))
            let length = rng.double(5...400)
            let duration = rng.double(0.05...2)
            let jitter = rng.double(0...1)
            let samples = stroke([(0, 300, 200), (duration, 300 + length * cos(angle), 200 + length * sin(angle))])
                .map { sample in
                    PencilStrokeSample(
                        time: sample.time,
                        x: sample.x + rng.double(-jitter...jitter),
                        y: sample.y + rng.double(-jitter...jitter)
                    )
                }
            let intent = Policy.classify(samples, laneHeight: laneHeight)
            if isZigzag(intent) { failures.append("seed=\(seed): angle=\(angle) length=\(length) is a zigzag") }
            if isCut(intent) { cuts += 1 }
        }
        #expect(failures.isEmpty, "\(failures)")
        // The generator does reach the other recognized kind, so "never a
        // zigzag" is not passing only because everything is unrecognized.
        #expect(cuts > 0)
    }
}
