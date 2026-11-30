import Foundation

// ZIGZAG1130: pure Apple Pencil stroke classification (PENCIL1128 3.2, 3.3, 3.5).
// Plain values in, one intent out. UI-free, deterministic, no UIKit. It only
// names the stroke; touch capture, preview and the single commit on lift belong
// to the app's timeline owner. Predicted touches must not be passed in.

/// One captured Pencil sample: seconds on any monotonic clock, points in the
/// timeline surface's coordinate space (y grows downward or upward, either works).
public struct PencilStrokeSample: Equatable, Sendable {
    public let time: Double
    public let x: Double
    public let y: Double

    public init(time: Double, x: Double, y: Double) {
        self.time = time
        self.x = x
        self.y = y
    }
}

public enum PencilStrokeIntent: Equatable, Sendable {
    /// Cut at `x`. `angleCorrected` is true for a tilted stroke (15-25 degrees)
    /// whose x was moved to the stroke midpoint.
    case verticalCut(x: Double, angleCorrected: Bool)
    /// Scrub-delete over the covered horizontal range.
    case zigzag(xRange: ClosedRange<Double>)
    case unrecognized
}

public enum PencilStrokeClassificationPolicy {
    // MARK: Thresholds given by PENCIL1128

    /// 3.3: at least this many horizontal direction reversals.
    public static let zigzagMinimumReversals = 3
    /// 3.3: time between consecutive reversals.
    public static let zigzagReversalIntervalSeconds: ClosedRange<Double> = 0.12...0.40
    /// 3.3: every sweep next to a counted reversal travels at least this far.
    public static let zigzagMinimumSweepPoints: Double = 16
    /// 3.3: whole stroke duration.
    public static let zigzagMaximumDurationSeconds: Double = 1.6
    /// 3.2: stroke length as a share of the lane height, and its floor.
    public static let cutMinimumLaneHeightRatio: Double = 0.6
    public static let cutMinimumLengthPoints: Double = 36
    /// 3.2: whole stroke duration.
    public static let cutMaximumDurationSeconds: Double = 0.6
    /// 3.2: start-to-end angle from vertical; up to `cutUprightDegrees` as is,
    /// up to `cutTiltedDegrees` with x corrected, beyond that rejected.
    public static let cutUprightDegrees: Double = 15
    public static let cutTiltedDegrees: Double = 25
    /// 3.2: standard deviation of the horizontal deviation.
    public static let cutMaximumHorizontalDeviationPoints: Double = 6

    // MARK: Thresholds chosen here (the plan gives the basis, not the number)

    /// 3.3 says "vertical deviation <= lane height basis": the stroke's vertical
    /// extent may be at most this share of the lane height.
    public static let zigzagMaximumVerticalExtentLaneRatio: Double = 1.0

    // MARK: Classification

    public static func classify(_ samples: [PencilStrokeSample], laneHeight: Double) -> PencilStrokeIntent {
        guard laneHeight.isFinite, laneHeight > 0, isUsable(samples),
              let first = samples.first, let last = samples.last else { return .unrecognized }
        let duration = last.time - first.time

        // Reversal count and horizontal amplitude decide first (3.3). A stroke
        // that scrubs is a zigzag or nothing: it never falls through to a cut.
        let reversals = horizontalReversalIndices(samples)
        if reversals.count >= zigzagMinimumReversals {
            guard duration <= zigzagMaximumDurationSeconds else { return .unrecognized }
            for (earlier, later) in zip(reversals, reversals.dropFirst()) {
                let interval = samples[later].time - samples[earlier].time
                guard zigzagReversalIntervalSeconds.contains(interval) else { return .unrecognized }
            }
            let ys = samples.map(\.y)
            guard let minY = ys.min(), let maxY = ys.max(),
                  maxY - minY <= laneHeight * zigzagMaximumVerticalExtentLaneRatio else { return .unrecognized }
            let xs = samples.map(\.x)
            guard let minX = xs.min(), let maxX = xs.max() else { return .unrecognized }
            return .zigzag(xRange: minX...maxX)
        }

        return verticalCut(samples, first: first, last: last, duration: duration, laneHeight: laneHeight)
            ?? .unrecognized
    }

    /// The range to pass to `SpeechCleanupCandidateDetector.candidates(_:coveredBy:)`
    /// for a zigzag's covered x range: every frame the range touches, clamped to
    /// the timeline. `originX` is the x of frame 0. Nil when nothing is covered.
    public static func scrubFrameRange(
        covering xRange: ClosedRange<Double>,
        originX: Double,
        pointsPerFrame: Double,
        totalFrames: Int
    ) -> SpeechCleanupFrameRange? {
        guard originX.isFinite, pointsPerFrame.isFinite, pointsPerFrame > 0, totalFrames > 0,
              xRange.lowerBound.isFinite, xRange.upperBound.isFinite else { return nil }
        let limit = Double(totalFrames)
        let start = min(limit, max(0, ((xRange.lowerBound - originX) / pointsPerFrame).rounded(.down)))
        let end = min(limit, max(0, ((xRange.upperBound - originX) / pointsPerFrame).rounded(.up)))
        guard end > start else { return nil }
        return SpeechCleanupFrameRange(start: Int(start), end: Int(end))
    }

    // MARK: - Helpers

    static func isUsable(_ samples: [PencilStrokeSample]) -> Bool {
        guard samples.count >= 2 else { return false }
        var previous = -Double.infinity
        for sample in samples {
            guard sample.time.isFinite, sample.x.isFinite, sample.y.isFinite, sample.time >= previous else {
                return false
            }
            previous = sample.time
        }
        return true
    }

    /// Indices of the samples where horizontal travel turns around. A turn
    /// counts once x has come back `zigzagMinimumSweepPoints` from the extreme,
    /// and the first one only after that much travel from the start, so every
    /// sweep beside a counted reversal is a full sweep and jitter or a short
    /// lift tail adds none.
    static func horizontalReversalIndices(_ samples: [PencilStrokeSample]) -> [Int] {
        guard let startX = samples.first?.x else { return [] }
        var reversals: [Int] = []
        var direction = 0.0
        var extreme = 0
        for index in samples.indices.dropFirst() {
            let x = samples[index].x
            if direction == 0 {
                if abs(x - startX) >= zigzagMinimumSweepPoints {
                    direction = x > startX ? 1 : -1
                    extreme = index
                }
            } else if (x - samples[extreme].x) * direction > 0 {
                extreme = index
            } else if (samples[extreme].x - x) * direction >= zigzagMinimumSweepPoints {
                reversals.append(extreme)
                direction = -direction
                extreme = index
            }
        }
        return reversals
    }

    static func verticalCut(
        _ samples: [PencilStrokeSample],
        first: PencilStrokeSample,
        last: PencilStrokeSample,
        duration: Double,
        laneHeight: Double
    ) -> PencilStrokeIntent? {
        guard duration <= cutMaximumDurationSeconds else { return nil }
        let dx = last.x - first.x
        let dy = last.y - first.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length >= max(cutMinimumLengthPoints, laneHeight * cutMinimumLaneHeightRatio) else { return nil }
        let degreesFromVertical = atan2(abs(dx), abs(dy)) * 180 / .pi
        guard degreesFromVertical <= cutTiltedDegrees else { return nil }

        // Horizontal deviation from the start-to-end line, so an accepted tilt
        // is not counted as deviation. dy is non-zero inside the angle limit.
        let residuals = samples.map { $0.x - (first.x + dx * ($0.y - first.y) / dy) }
        let mean = residuals.reduce(0, +) / Double(residuals.count)
        let variance = residuals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(residuals.count)
        guard variance.squareRoot() <= cutMaximumHorizontalDeviationPoints else { return nil }

        if degreesFromVertical <= cutUprightDegrees {
            return .verticalCut(x: first.x, angleCorrected: false)
        }
        return .verticalCut(x: (first.x + last.x) / 2, angleCorrected: true)
    }
}
