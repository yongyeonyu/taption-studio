import Foundation

/// One temporally distributed transition. The midpoint is the single boundary
/// frame published for all overlapping windows that describe the same event.
struct GradualTransitionInterval: Sendable, Equatable {
    let startFrame: Int
    let endFrame: Int
    let midpointFrame: Int
    let score: Double
}

/// Detects dissolves from the cached detail grid without relying on fixture
/// frame numbers or expected boundary spacing.
enum GradualTransitionDetector {
    struct Configuration: Sendable {
        let minimumTransitionFrames: Int
        let maximumTransitionFrames: Int
        let plateauFrames: Int
        let minimumEndpointDistance: Double
        let minimumMonotonicity: Double
        let maximumBackwardTravel: Double
        let maximumSingleStepShare: Double
        let minimumDistributedStepFraction: Double
        let minimumPathEfficiency: Double
        let minimumPixelPathEfficiency: Double
        let maximumPathResidualRatio: Double
        let maximumPlateauMotionRatio: Double
        let maximumPlateauProjectionDrift: Double
        let mergeGapFrames: Int

        init(
            minimumTransitionFrames: Int = 6,
            maximumTransitionFrames: Int = 24,
            plateauFrames: Int = 3,
            minimumEndpointDistance: Double = 0.14,
            minimumMonotonicity: Double = 0.82,
            maximumBackwardTravel: Double = 0.14,
            maximumSingleStepShare: Double = 0.18,
            minimumDistributedStepFraction: Double = 0.75,
            minimumPathEfficiency: Double = 0,
            minimumPixelPathEfficiency: Double = 0.60,
            maximumPathResidualRatio: Double = 0.46,
            maximumPlateauMotionRatio: Double = 0.34,
            maximumPlateauProjectionDrift: Double = 0.18,
            mergeGapFrames: Int = 2
        ) {
            self.minimumTransitionFrames = minimumTransitionFrames
            self.maximumTransitionFrames = maximumTransitionFrames
            self.plateauFrames = plateauFrames
            self.minimumEndpointDistance = minimumEndpointDistance
            self.minimumMonotonicity = minimumMonotonicity
            self.maximumBackwardTravel = maximumBackwardTravel
            self.maximumSingleStepShare = maximumSingleStepShare
            self.minimumDistributedStepFraction = minimumDistributedStepFraction
            self.minimumPathEfficiency = minimumPathEfficiency
            self.minimumPixelPathEfficiency = minimumPixelPathEfficiency
            self.maximumPathResidualRatio = maximumPathResidualRatio
            self.maximumPlateauMotionRatio = maximumPlateauMotionRatio
            self.maximumPlateauProjectionDrift = maximumPlateauProjectionDrift
            self.mergeGapFrames = mergeGapFrames
        }
    }

    static func detect(
        in frames: [CutFrameFeature],
        configuration: Configuration = Configuration()
    ) -> [GradualTransitionInterval] {
        let plateauCount = max(2, configuration.plateauFrames)
        let minimumSpan = max(3, configuration.minimumTransitionFrames)
        let maximumSpan = max(minimumSpan, configuration.maximumTransitionFrames)
        guard frames.count >= plateauCount * 2 + minimumSpan + 1 else { return [] }

        let normalizedFrames = frames.map { photometricallyNormalized($0.detailLuma) }
        guard let sampleCount = normalizedFrames.map(\.count).min(), sampleCount >= 8 else {
            return []
        }

        var candidates: [Candidate] = []
        let lastStart = frames.count - plateauCount - minimumSpan - 1
        guard lastStart >= plateauCount else { return [] }

        for lowerIndex in plateauCount ... lastStart {
            let largestSpan = min(maximumSpan, frames.count - plateauCount - 1 - lowerIndex)
            guard largestSpan >= minimumSpan else { continue }
            for span in minimumSpan ... largestSpan {
                let upperIndex = lowerIndex + span
                if let candidate = evaluate(
                    normalizedFrames: normalizedFrames,
                    lowerIndex: lowerIndex,
                    upperIndex: upperIndex,
                    plateauCount: plateauCount,
                    sampleCount: sampleCount,
                    configuration: configuration
                ) {
                    candidates.append(candidate)
                }
            }
        }
        return merge(candidates, frames: frames, mergeGapFrames: configuration.mergeGapFrames)
    }

    private struct Candidate: Sendable {
        let lowerIndex: Int
        let upperIndex: Int
        let midpointIndex: Int
        let score: Double
    }

    private static func evaluate(
        normalizedFrames: [[Double]],
        lowerIndex: Int,
        upperIndex: Int,
        plateauCount: Int,
        sampleCount: Int,
        configuration: Configuration
    ) -> Candidate? {
        let first = normalizedFrames[lowerIndex]
        let last = normalizedFrames[upperIndex]
        var direction = Array(repeating: 0.0, count: sampleCount)
        var directionEnergy = 0.0
        for index in 0 ..< sampleCount {
            let component = last[index] - first[index]
            direction[index] = component
            directionEnergy += component * component
        }
        guard directionEnergy > 1e-12 else { return nil }
        let endpointDistance = sqrt(directionEnergy / Double(sampleCount))
        guard endpointDistance >= configuration.minimumEndpointDistance else { return nil }

        var projections: [Double] = []
        projections.reserveCapacity(upperIndex - lowerIndex + 1)
        var pathResidualTotal = 0.0
        for frameIndex in lowerIndex ... upperIndex {
            let current = normalizedFrames[frameIndex]
            let projection = endpointProjection(
                current,
                origin: first,
                direction: direction,
                energy: directionEnergy,
                count: sampleCount
            )
            projections.append(projection)
            if frameIndex != lowerIndex, frameIndex != upperIndex {
                pathResidualTotal += perpendicularResidual(
                    current,
                    origin: first,
                    direction: direction,
                    projection: projection,
                    count: sampleCount
                )
            }
        }

        let transitionSteps = projections.count - 1
        guard transitionSteps >= 3 else { return nil }
        var pathLength = 0.0
        var pixelPathLength = 0.0
        for frameIndex in (lowerIndex + 1) ... upperIndex {
            pathLength += rootMeanSquareDistance(
                normalizedFrames[frameIndex - 1],
                normalizedFrames[frameIndex],
                count: sampleCount
            )
            for sampleIndex in 0 ..< sampleCount {
                pixelPathLength += abs(
                    normalizedFrames[frameIndex][sampleIndex]
                        - normalizedFrames[frameIndex - 1][sampleIndex]
                )
            }
        }
        let pathEfficiency = endpointDistance / max(endpointDistance, pathLength)
        guard pathEfficiency >= configuration.minimumPathEfficiency else { return nil }
        let endpointPixelDistance = direction.reduce(0.0) { $0 + abs($1) }
        let pixelPathEfficiency = endpointPixelDistance
            / max(endpointPixelDistance, pixelPathLength)
        guard pixelPathEfficiency >= configuration.minimumPixelPathEfficiency else { return nil }
        let interiorCount = max(1, projections.count - 2)
        let pathResidualRatio = pathResidualTotal
            / Double(interiorCount)
            / max(endpointDistance, 1e-9)
        guard pathResidualRatio <= configuration.maximumPathResidualRatio else { return nil }

        let increments = zip(projections, projections.dropFirst()).map { $1 - $0 }
        let positiveTravel = increments.reduce(0.0) { $0 + max(0, $1) }
        let backwardTravel = increments.reduce(0.0) { $0 + max(0, -$1) }
        guard positiveTravel > 0.75 else { return nil }
        let monotonicity = positiveTravel / max(1e-9, positiveTravel + backwardTravel)
        guard monotonicity >= configuration.minimumMonotonicity,
              backwardTravel <= configuration.maximumBackwardTravel else {
            return nil
        }

        let meaningfulStep = max(0.025, positiveTravel * 0.035)
        let distributedSteps = increments.filter { $0 >= meaningfulStep }.count
        let requiredDistributedSteps = min(4, max(3, transitionSteps / 4))
        guard distributedSteps >= requiredDistributedSteps else { return nil }
        let distributedStepFraction = Double(distributedSteps) / Double(transitionSteps)
        guard distributedStepFraction >= configuration.minimumDistributedStepFraction else {
            return nil
        }
        let maximumStep = increments.max() ?? positiveTravel
        let singleStepShare = maximumStep / max(1e-9, positiveTravel)
        guard singleStepShare <= configuration.maximumSingleStepShare else { return nil }

        let overshoot = projections.reduce(0.0) { partial, projection in
            partial + max(0, -projection) + max(0, projection - 1)
        }
        guard overshoot <= 0.16 else { return nil }

        let preRange = (lowerIndex - plateauCount) ... lowerIndex
        let postRange = upperIndex ... (upperIndex + plateauCount)
        let preMotion = averageStepDistance(
            normalizedFrames,
            range: preRange,
            sampleCount: sampleCount
        )
        let postMotion = averageStepDistance(
            normalizedFrames,
            range: postRange,
            sampleCount: sampleCount
        )
        let plateauMotionRatio = max(preMotion, postMotion) / max(endpointDistance, 1e-9)
        guard plateauMotionRatio <= configuration.maximumPlateauMotionRatio else { return nil }

        let preProjectionDrift = plateauProjectionDrift(
            normalizedFrames,
            range: preRange,
            target: 0,
            origin: first,
            direction: direction,
            directionEnergy: directionEnergy,
            sampleCount: sampleCount
        )
        let postProjectionDrift = plateauProjectionDrift(
            normalizedFrames,
            range: postRange,
            target: 1,
            origin: first,
            direction: direction,
            directionEnergy: directionEnergy,
            sampleCount: sampleCount
        )
        let plateauProjectionDrift = max(preProjectionDrift, postProjectionDrift)
        guard plateauProjectionDrift <= configuration.maximumPlateauProjectionDrift else {
            return nil
        }

        let strengthScore = clamp((endpointDistance - configuration.minimumEndpointDistance) / 0.55)
        let monotonicScore = clamp(
            (monotonicity - configuration.minimumMonotonicity)
                / max(0.01, 1 - configuration.minimumMonotonicity)
        )
        let distributionScore = clamp(
            (configuration.maximumSingleStepShare - singleStepShare)
                / max(0.01, configuration.maximumSingleStepShare)
        )
        let pathScore = clamp(
            1 - pathResidualRatio / configuration.maximumPathResidualRatio
        )
        let plateauScore = clamp(
            1 - plateauMotionRatio / configuration.maximumPlateauMotionRatio
        )
        let fillScore = clamp(distributedStepFraction)
        let score = clamp(
            0.18 * strengthScore
                + 0.18 * monotonicScore
                + 0.18 * distributionScore
                + 0.22 * pathScore
                + 0.16 * plateauScore
                + 0.08 * fillScore
        )
        return Candidate(
            lowerIndex: lowerIndex,
            upperIndex: upperIndex,
            midpointIndex: (lowerIndex + upperIndex) / 2,
            score: score
        )
    }

    private static func photometricallyNormalized(_ samples: [UInt8]) -> [Double] {
        guard !samples.isEmpty else { return [] }
        let values = samples.map { Double($0) / 255 }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0.0) { partial, value in
            let centered = value - mean
            return partial + centered * centered
        } / Double(values.count)
        let deviation = sqrt(variance)
        guard deviation >= 1.0 / 1_024 else {
            return Array(repeating: 0, count: samples.count)
        }
        // Per-frame centering removes additive exposure changes and the unit
        // contrast scale removes positive photometric gain.
        return values.map { ($0 - mean) / deviation }
    }

    private static func endpointProjection(
        _ samples: [Double],
        origin: [Double],
        direction: [Double],
        energy: Double,
        count: Int
    ) -> Double {
        var dot = 0.0
        for index in 0 ..< count {
            dot += (samples[index] - origin[index]) * direction[index]
        }
        return dot / energy
    }

    private static func perpendicularResidual(
        _ samples: [Double],
        origin: [Double],
        direction: [Double],
        projection: Double,
        count: Int
    ) -> Double {
        var energy = 0.0
        for index in 0 ..< count {
            let predicted = origin[index] + projection * direction[index]
            let error = samples[index] - predicted
            energy += error * error
        }
        return sqrt(energy / Double(count))
    }

    private static func averageStepDistance(
        _ normalizedFrames: [[Double]],
        range: ClosedRange<Int>,
        sampleCount: Int
    ) -> Double {
        guard range.upperBound > range.lowerBound else { return 0 }
        var total = 0.0
        var steps = 0
        for frameIndex in (range.lowerBound + 1) ... range.upperBound {
            total += rootMeanSquareDistance(
                normalizedFrames[frameIndex - 1],
                normalizedFrames[frameIndex],
                count: sampleCount
            )
            steps += 1
        }
        return steps > 0 ? total / Double(steps) : 0
    }

    private static func plateauProjectionDrift(
        _ normalizedFrames: [[Double]],
        range: ClosedRange<Int>,
        target: Double,
        origin: [Double],
        direction: [Double],
        directionEnergy: Double,
        sampleCount: Int
    ) -> Double {
        var largest = 0.0
        for frameIndex in range {
            let projection = endpointProjection(
                normalizedFrames[frameIndex],
                origin: origin,
                direction: direction,
                energy: directionEnergy,
                count: sampleCount
            )
            largest = max(largest, abs(projection - target))
        }
        return largest
    }

    private static func rootMeanSquareDistance(
        _ lhs: [Double],
        _ rhs: [Double],
        count: Int
    ) -> Double {
        var energy = 0.0
        for index in 0 ..< count {
            let difference = lhs[index] - rhs[index]
            energy += difference * difference
        }
        return sqrt(energy / Double(count))
    }

    private static func merge(
        _ candidates: [Candidate],
        frames: [CutFrameFeature],
        mergeGapFrames: Int
    ) -> [GradualTransitionInterval] {
        guard !candidates.isEmpty else { return [] }
        let ordered = candidates.sorted { lhs, rhs in
            if lhs.lowerIndex != rhs.lowerIndex { return lhs.lowerIndex < rhs.lowerIndex }
            if lhs.upperIndex != rhs.upperIndex { return lhs.upperIndex < rhs.upperIndex }
            return lhs.score > rhs.score
        }
        var clusters: [[Candidate]] = []
        var clusterUpperIndex = -1
        for candidate in ordered {
            if let lastCluster = clusters.indices.last,
               candidate.lowerIndex <= clusterUpperIndex + max(0, mergeGapFrames) {
                clusters[lastCluster].append(candidate)
                clusterUpperIndex = max(clusterUpperIndex, candidate.upperIndex)
            } else {
                clusters.append([candidate])
                clusterUpperIndex = candidate.upperIndex
            }
        }
        return clusters.compactMap { cluster in
            guard let best = cluster.max(by: { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score < rhs.score }
                let lhsSpan = lhs.upperIndex - lhs.lowerIndex
                let rhsSpan = rhs.upperIndex - rhs.lowerIndex
                return lhsSpan > rhsSpan
            }) else {
                return nil
            }
            return GradualTransitionInterval(
                startFrame: frames[best.lowerIndex].frame,
                endFrame: frames[best.upperIndex].frame,
                midpointFrame: frames[best.midpointIndex].frame,
                score: best.score
            )
        }
        .sorted { $0.midpointFrame < $1.midpointFrame }
    }

    private static func clamp(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}
