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
            // Common 59.94/60 fps edits use a roughly half-second, 29-30
            // frame cross-fade. Keep a small fixed upper bound so the full
            // interval search remains predictable on long projects.
            maximumTransitionFrames: Int = 36,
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

    /// Thresholds for the primary dense edge-flow interval verdict. The
    /// photometric detector above only nominates an interval; these checks make
    /// sure stable edges are actually lost and replaced across that interval.
    struct EdgeFlowConfiguration: Sendable {
        let minimumTurnoverMass: Double
        let minimumMeaningfulStep: Double
        let minimumTemporalCoverage: Double
        let minimumTurnoverEntropy: Double
        let maximumSingleStepShare: Double
        let minimumBirthDeathBalance: Double
        let minimumSpatialCoverage: Double
        let minimumEdgeSupport: Double
        let maximumPlateauBaseline: Double
        let minimumPlateauContrast: Double

        init(
            minimumTurnoverMass: Double = 0.075,
            minimumMeaningfulStep: Double = 0.005,
            minimumTemporalCoverage: Double = 0.60,
            minimumTurnoverEntropy: Double = 0.75,
            maximumSingleStepShare: Double = 0.35,
            minimumBirthDeathBalance: Double = 0.50,
            // A dissolve replaces edges across the scene. Narrow subtitle,
            // badge and moving-object fades must not become a scene boundary.
            minimumSpatialCoverage: Double = 0.16,
            minimumEdgeSupport: Double = 0.025,
            maximumPlateauBaseline: Double = 0.015,
            minimumPlateauContrast: Double = 1.50
        ) {
            self.minimumTurnoverMass = minimumTurnoverMass
            self.minimumMeaningfulStep = minimumMeaningfulStep
            self.minimumTemporalCoverage = minimumTemporalCoverage
            self.minimumTurnoverEntropy = minimumTurnoverEntropy
            self.maximumSingleStepShare = maximumSingleStepShare
            self.minimumBirthDeathBalance = minimumBirthDeathBalance
            self.minimumSpatialCoverage = minimumSpatialCoverage
            self.minimumEdgeSupport = minimumEdgeSupport
            self.maximumPlateauBaseline = maximumPlateauBaseline
            self.minimumPlateauContrast = minimumPlateauContrast
        }
    }

    static func detect(
        in frames: [CutFrameFeature],
        configuration: Configuration = Configuration()
    ) -> [GradualTransitionInterval] {
        merge(
            photometricCandidates(in: frames, configuration: configuration),
            frames: frames,
            mergeGapFrames: configuration.mergeGapFrames
        )
    }

    /// Returns publishable gradual transitions. Unlike the compatibility
    /// candidate API above, this overload fails closed unless every result has
    /// temporally distributed dense edge-flow turnover evidence.
    static func detect(
        in frames: [CutFrameFeature],
        edgeFlowEvidence: [DenseEdgeFlowEvidence],
        configuration: Configuration = Configuration(),
        edgeFlowConfiguration: EdgeFlowConfiguration = EdgeFlowConfiguration()
    ) -> [GradualTransitionInterval] {
        guard edgeFlowEvidence.count == max(0, frames.count - 1) else { return [] }
        let maximumSpan = max(
            configuration.minimumTransitionFrames,
            configuration.maximumTransitionFrames
        )
        let validated = photometricCandidates(in: frames, configuration: configuration)
            .compactMap { candidate in
                let appearanceExpanded = expandAcrossSustainedAppearanceChange(
                    candidate,
                    frames: frames,
                    maximumSpan: maximumSpan
                )
                let expanded = if appearanceExpanded.upperIndex
                    - appearanceExpanded.lowerIndex >= 25 {
                    appearanceExpanded
                } else {
                    expandAcrossDistributedEdgeTurnover(
                        appearanceExpanded,
                        edgeFlowEvidence: edgeFlowEvidence,
                        maximumSpan: maximumSpan,
                        configuration: edgeFlowConfiguration
                    )
                }
                return validate(
                    expanded,
                    edgeFlowEvidence: edgeFlowEvidence,
                    plateauCount: max(2, configuration.plateauFrames),
                    configuration: edgeFlowConfiguration
                )
            }
        return merge(
            validated,
            frames: frames,
            mergeGapFrames: configuration.mergeGapFrames
        )
    }

    /// Aligns a normalized photometric seed to the complete run of global
    /// luma/chroma/spatial change. This corrects the late center produced when
    /// a nonlinear 60 fps dissolve has a visually stronger second half.
    private static func expandAcrossSustainedAppearanceChange(
        _ candidate: Candidate,
        frames: [CutFrameFeature],
        maximumSpan: Int
    ) -> Candidate {
        guard frames.count >= 2 else { return candidate }
        let changes = (1 ..< frames.count).map { index in
            CutBoundaryDetector.canonicalHardScore(
                previous: frames[index - 1],
                current: frames[index]
            )
        }
        let seedRange = candidate.lowerIndex ..< candidate.upperIndex
        guard !seedRange.isEmpty,
              seedRange.lowerBound >= 0,
              seedRange.upperBound <= changes.count else {
            return candidate
        }
        let seedMedian = median(seedRange.map { changes[$0] })
        let continuationThreshold = max(0.008, seedMedian * 0.20)
        var lowerIndex = candidate.lowerIndex
        var upperIndex = candidate.upperIndex
        let boundedMaximumSpan = max(upperIndex - lowerIndex, maximumSpan)
        while lowerIndex > 0,
              upperIndex - lowerIndex < boundedMaximumSpan,
              changes[lowerIndex - 1] >= continuationThreshold {
            lowerIndex -= 1
        }
        while upperIndex < changes.count,
              upperIndex - lowerIndex < boundedMaximumSpan,
              changes[upperIndex] >= continuationThreshold {
            upperIndex += 1
        }
        return Candidate(
            lowerIndex: lowerIndex,
            upperIndex: upperIndex,
            midpointIndex: (lowerIndex + upperIndex + 1) / 2,
            score: candidate.score
        )
    }

    /// Photometric normalization often nominates only the strongest center of
    /// a long cross-fade. Extend that seed while adjacent edge birth/death is
    /// still above the stable-plateau ceiling; otherwise the true dissolve
    /// shoulders would be misread as pre/post motion. The configured maximum
    /// span keeps this bounded and prevents continuous scene motion from
    /// growing without limit.
    private static func expandAcrossDistributedEdgeTurnover(
        _ candidate: Candidate,
        edgeFlowEvidence: [DenseEdgeFlowEvidence],
        maximumSpan: Int,
        configuration: EdgeFlowConfiguration
    ) -> Candidate {
        var lowerIndex = candidate.lowerIndex
        var upperIndex = candidate.upperIndex
        let boundedMaximumSpan = max(upperIndex - lowerIndex, maximumSpan)

        while lowerIndex > 0,
              upperIndex - lowerIndex < boundedMaximumSpan,
              edgeFlowStep(edgeFlowEvidence[lowerIndex - 1]).turnover
                > configuration.maximumPlateauBaseline {
            lowerIndex -= 1
        }
        while upperIndex < edgeFlowEvidence.count,
              upperIndex - lowerIndex < boundedMaximumSpan,
              edgeFlowStep(edgeFlowEvidence[upperIndex]).turnover
                > configuration.maximumPlateauBaseline {
            upperIndex += 1
        }
        return Candidate(
            lowerIndex: lowerIndex,
            upperIndex: upperIndex,
            midpointIndex: (lowerIndex + upperIndex) / 2,
            score: candidate.score
        )
    }

    private static func photometricCandidates(
        in frames: [CutFrameFeature],
        configuration: Configuration
    ) -> [Candidate] {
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
        return candidates
    }

    private struct Candidate: Sendable {
        let lowerIndex: Int
        let upperIndex: Int
        let midpointIndex: Int
        let score: Double
    }

    private struct EdgeFlowStep: Sendable {
        let birth: Double
        let death: Double
        let coverage: Double
        let support: Double

        var turnover: Double {
            // Birth and death may peak on different dissolve frames. Their
            // interval totals must balance, but requiring both on every pair
            // would reject a valid slow cross-fade.
            (birth + death) * 0.5 * sqrt(coverage)
        }
    }

    private static func validate(
        _ candidate: Candidate,
        edgeFlowEvidence: [DenseEdgeFlowEvidence],
        plateauCount: Int,
        configuration: EdgeFlowConfiguration
    ) -> Candidate? {
        let transitionRange = candidate.lowerIndex ..< candidate.upperIndex
        let preRange = (candidate.lowerIndex - plateauCount) ..< candidate.lowerIndex
        let postRange = candidate.upperIndex ..< (candidate.upperIndex + plateauCount)
        guard !transitionRange.isEmpty,
              preRange.lowerBound >= 0,
              postRange.upperBound <= edgeFlowEvidence.count else {
            return nil
        }

        let transition = transitionRange.map { edgeFlowStep(edgeFlowEvidence[$0]) }
        let prePlateau = preRange.map { edgeFlowStep(edgeFlowEvidence[$0]) }
        let postPlateau = postRange.map { edgeFlowStep(edgeFlowEvidence[$0]) }
        if let movingDissolve = validateMovingDissolve(
            candidate,
            transition: transition,
            configuration: configuration
        ) {
            return movingDissolve
        }
        // Three-frame plateaus are deliberately short. Their maximum is too
        // sensitive to one decode/flow spike, so compare the two robust
        // plateau medians and still enforce an absolute baseline ceiling.
        let preBaseline = median(prePlateau.map(\.turnover))
        let postBaseline = median(postPlateau.map(\.turnover))
        let plateauBaseline = max(preBaseline, postBaseline)
        guard plateauBaseline <= configuration.maximumPlateauBaseline else { return nil }

        let adjustedTurnover = transition.map {
            max(0, $0.turnover - plateauBaseline)
        }
        let turnoverMass = adjustedTurnover.reduce(0, +)
        guard turnoverMass >= configuration.minimumTurnoverMass else { return nil }

        let meaningfulSteps = adjustedTurnover.filter {
            $0 >= configuration.minimumMeaningfulStep
        }.count
        let temporalCoverage = Double(meaningfulSteps) / Double(transition.count)
        guard temporalCoverage >= configuration.minimumTemporalCoverage else { return nil }

        let probabilities = adjustedTurnover.map { $0 / max(turnoverMass, 1e-12) }
        let entropy = normalizedEntropy(probabilities)
        guard entropy >= configuration.minimumTurnoverEntropy else { return nil }

        let singleStepShare = (adjustedTurnover.max() ?? 0) / max(turnoverMass, 1e-12)
        guard singleStepShare <= configuration.maximumSingleStepShare else { return nil }

        let preBirth = median(prePlateau.map(\.birth))
        let postBirth = median(postPlateau.map(\.birth))
        let birthBaseline = max(preBirth, postBirth)
        let preDeath = median(prePlateau.map(\.death))
        let postDeath = median(postPlateau.map(\.death))
        let deathBaseline = max(preDeath, postDeath)
        let birthMass = transition.reduce(0.0) {
            $0 + max(0, $1.birth - birthBaseline)
        }
        let deathMass = transition.reduce(0.0) {
            $0 + max(0, $1.death - deathBaseline)
        }
        let birthDeathBalance = min(birthMass, deathMass)
            / max(1e-12, max(birthMass, deathMass))
        guard birthDeathBalance >= configuration.minimumBirthDeathBalance else { return nil }

        let spatialCoverage = zip(transition, adjustedTurnover).reduce(0.0) {
            $0 + $1.0.coverage * $1.1
        } / max(turnoverMass, 1e-12)
        guard spatialCoverage >= configuration.minimumSpatialCoverage else { return nil }

        let edgeSupport = median(transition.map(\.support))
        guard edgeSupport >= configuration.minimumEdgeSupport else { return nil }

        let meanTurnover = transition.map(\.turnover).reduce(0, +)
            / Double(transition.count)
        let contrastFloor = configuration.minimumMeaningfulStep * 0.5
        let plateauContrast = meanTurnover / max(contrastFloor, plateauBaseline)
        guard plateauContrast >= configuration.minimumPlateauContrast else { return nil }

        let massScore = clamp(
            turnoverMass / max(1e-12, configuration.minimumTurnoverMass * 2)
        )
        let coverageScore = clamp(
            temporalCoverage / max(1e-12, configuration.minimumTemporalCoverage)
        )
        let entropyScore = clamp(
            entropy / max(1e-12, configuration.minimumTurnoverEntropy)
        )
        let concentrationScore = clamp(
            1 - singleStepShare / max(1e-12, configuration.maximumSingleStepShare)
        )
        let balanceScore = clamp(birthDeathBalance)
        let spatialScore = clamp(spatialCoverage)
        let plateauScore = clamp(
            1 - plateauBaseline / max(1e-12, configuration.maximumPlateauBaseline)
        )
        let edgeFlowScore = clamp(
            0.24 * massScore
                + 0.16 * coverageScore
                + 0.16 * entropyScore
                + 0.14 * concentrationScore
                + 0.12 * balanceScore
                + 0.10 * spatialScore
                + 0.08 * plateauScore
        )
        return Candidate(
            lowerIndex: candidate.lowerIndex,
            upperIndex: candidate.upperIndex,
            midpointIndex: candidate.midpointIndex,
            score: clamp(0.80 * edgeFlowScore + 0.20 * candidate.score)
        )
    }

    /// Moving shots can have a higher edge-turnover baseline than the
    /// cross-fade itself. For a long, strong photometric path, validate the raw
    /// dense-flow interval instead: broad, balanced edge birth/death must be
    /// distributed over most of the interval with no hard-cut concentration.
    private static func validateMovingDissolve(
        _ candidate: Candidate,
        transition: [EdgeFlowStep],
        configuration: EdgeFlowConfiguration
    ) -> Candidate? {
        guard transition.count >= 25,
              candidate.score >= 0.65 else {
            return nil
        }
        let turnover = transition.map(\.turnover)
        let turnoverMass = turnover.reduce(0, +)
        guard turnoverMass >= configuration.minimumTurnoverMass * 3 else {
            return nil
        }
        let temporalCoverage = Double(
            turnover.filter { $0 >= configuration.minimumMeaningfulStep }.count
        ) / Double(transition.count)
        guard temporalCoverage >= 0.65 else { return nil }

        let probabilities = turnover.map { $0 / max(turnoverMass, 1e-12) }
        let entropy = normalizedEntropy(probabilities)
        guard entropy >= 0.85 else { return nil }
        let singleStepShare = (turnover.max() ?? 0) / max(turnoverMass, 1e-12)
        guard singleStepShare <= 0.15 else { return nil }

        let birthMass = transition.map(\.birth).reduce(0, +)
        let deathMass = transition.map(\.death).reduce(0, +)
        let balance = min(birthMass, deathMass)
            / max(1e-12, max(birthMass, deathMass))
        guard balance >= configuration.minimumBirthDeathBalance else { return nil }

        let spatialCoverage = zip(transition, turnover).reduce(0.0) {
            $0 + $1.0.coverage * $1.1
        } / max(turnoverMass, 1e-12)
        guard spatialCoverage >= 0.24 else { return nil }
        let edgeSupport = median(transition.map(\.support))
        guard edgeSupport >= 0.10 else { return nil }

        let score = clamp(
            0.50 * candidate.score
                + 0.15 * entropy
                + 0.15 * min(1, spatialCoverage)
                + 0.10 * balance
                + 0.10 * temporalCoverage
        )
        return Candidate(
            lowerIndex: candidate.lowerIndex,
            upperIndex: candidate.upperIndex,
            midpointIndex: candidate.midpointIndex,
            score: score
        )
    }

    private static func edgeFlowStep(_ evidence: DenseEdgeFlowEvidence) -> EdgeFlowStep {
        EdgeFlowStep(
            birth: bounded(evidence.edgeBirth),
            death: bounded(evidence.edgeDeath),
            coverage: bounded(evidence.edgeTurnoverCoverage),
            support: bounded(evidence.edgeSupport)
        )
    }

    private static func bounded(_ value: Float) -> Double {
        guard value.isFinite else { return 0 }
        return min(1, max(0, Double(value)))
    }

    private static func normalizedEntropy(_ probabilities: [Double]) -> Double {
        guard probabilities.count > 1 else { return 0 }
        let entropy = probabilities.reduce(0.0) { partial, probability in
            guard probability > 0 else { return partial }
            return partial - probability * log(probability)
        }
        return entropy / log(Double(probabilities.count))
    }

    private static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) * 0.5
        }
        return sorted[middle]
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
