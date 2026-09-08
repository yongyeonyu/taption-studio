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
        let minimumHighMotionCoverageContrast: Double

        init(
            minimumTurnoverMass: Double = 0.075,
            minimumMeaningfulStep: Double = 0.005,
            minimumTemporalCoverage: Double = 0.60,
            minimumTurnoverEntropy: Double = 0.75,
            maximumSingleStepShare: Double = 0.35,
            minimumBirthDeathBalance: Double = 0.60,
            // A dissolve replaces edges across the scene. Narrow subtitle,
            // badge and moving-object fades must not become a scene boundary.
            minimumSpatialCoverage: Double = 0.16,
            minimumEdgeSupport: Double = 0.025,
            maximumPlateauBaseline: Double = 0.015,
            minimumPlateauContrast: Double = 1.50,
            minimumHighMotionCoverageContrast: Double = 1.25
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
            self.minimumHighMotionCoverageContrast = minimumHighMotionCoverageContrast
        }
    }

    static func detect(
        in frames: [CutFrameFeature],
        configuration: Configuration = Configuration()
    ) -> [GradualTransitionInterval] {
        (try? detectPhotometric(
            in: frames,
            configuration: configuration,
            cancellationToken: nil,
            progress: nil,
            tuningTelemetry: nil
        )) ?? []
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
        (try? detectValidated(
            in: frames,
            edgeFlowEvidence: edgeFlowEvidence,
            configuration: configuration,
            edgeFlowConfiguration: edgeFlowConfiguration,
            appearanceChanges: nil,
            cancellationToken: nil,
            progress: nil,
            tuningTelemetry: nil
        )) ?? []
    }

    static func detect(
        in frames: [CutFrameFeature],
        edgeFlowEvidence: [DenseEdgeFlowEvidence],
        configuration: Configuration = Configuration(),
        edgeFlowConfiguration: EdgeFlowConfiguration = EdgeFlowConfiguration(),
        appearanceChanges: [Double]? = nil,
        cancellationToken: CutAnalysisCancellationToken,
        progress: CutAnalysisProgressHandler? = nil,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector? = nil
    ) throws -> [GradualTransitionInterval] {
        try detectValidated(
            in: frames,
            edgeFlowEvidence: edgeFlowEvidence,
            configuration: configuration,
            edgeFlowConfiguration: edgeFlowConfiguration,
            appearanceChanges: appearanceChanges,
            cancellationToken: cancellationToken,
            progress: progress,
            tuningTelemetry: tuningTelemetry
        )
    }

    private static func detectPhotometric(
        in frames: [CutFrameFeature],
        configuration: Configuration,
        cancellationToken: CutAnalysisCancellationToken?,
        progress: CutAnalysisProgressHandler?,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector?
    ) throws -> [GradualTransitionInterval] {
        try checkCancellation(cancellationToken)
        let candidates = try photometricCandidates(
            in: frames,
            configuration: configuration,
            cancellationToken: cancellationToken,
            progress: progress,
            tuningTelemetry: tuningTelemetry
        )
        try checkCancellation(cancellationToken)
        return merge(
            candidates,
            frames: frames,
            mergeGapFrames: configuration.mergeGapFrames
        )
    }

    private static func detectValidated(
        in frames: [CutFrameFeature],
        edgeFlowEvidence: [DenseEdgeFlowEvidence],
        configuration: Configuration,
        edgeFlowConfiguration: EdgeFlowConfiguration,
        appearanceChanges suppliedAppearanceChanges: [Double]?,
        cancellationToken: CutAnalysisCancellationToken?,
        progress: CutAnalysisProgressHandler?,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector?
    ) throws -> [GradualTransitionInterval] {
        try checkCancellation(cancellationToken)
        guard edgeFlowEvidence.count == max(0, frames.count - 1) else { return [] }
        let maximumSpan = max(
            configuration.minimumTransitionFrames,
            configuration.maximumTransitionFrames
        )
        let photometric = try photometricCandidates(
            in: frames,
            configuration: configuration,
            cancellationToken: cancellationToken,
            progress: progress,
            tuningTelemetry: tuningTelemetry
        )
        guard !photometric.isEmpty else { return [] }
        var validated: [Candidate] = []
        validated.reserveCapacity(photometric.count)
        let appearanceChanges = if let suppliedAppearanceChanges,
            suppliedAppearanceChanges.count == frames.count - 1 {
            suppliedAppearanceChanges
        } else {
            try sustainedAppearanceChanges(
                in: frames,
                cancellationToken: cancellationToken
            )
        }
        for (index, candidate) in photometric.enumerated() {
            if index.isMultiple(of: 16) {
                try checkCancellation(cancellationToken)
            }
            let appearanceExpanded = expandAcrossSustainedAppearanceChange(
                candidate,
                changes: appearanceChanges,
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
            if let result = validate(
                expanded,
                edgeFlowEvidence: edgeFlowEvidence,
                plateauCount: max(2, configuration.plateauFrames),
                configuration: edgeFlowConfiguration
            ) {
                validated.append(result)
            }
        }
        try checkCancellation(cancellationToken)
        let merged = merge(
            validated,
            frames: frames,
            mergeGapFrames: configuration.mergeGapFrames
        )
        tuningTelemetry?.recordGradualScan(
            seeds: 0,
            fullWindows: 0,
            evaluatedWindows: 0,
            acceptedIntervals: merged.count
        )
        return merged
    }

    /// Aligns a normalized photometric seed to the complete run of global
    /// luma/chroma/spatial change. This corrects the late center produced when
    /// a nonlinear 60 fps dissolve has a visually stronger second half.
    private static func expandAcrossSustainedAppearanceChange(
        _ candidate: Candidate,
        changes: [Double],
        maximumSpan: Int
    ) -> Candidate {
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

    private static func sustainedAppearanceChanges(
        in frames: [CutFrameFeature],
        cancellationToken: CutAnalysisCancellationToken?
    ) throws -> [Double] {
        guard frames.count >= 2 else { return [] }
        var changes: [Double] = []
        changes.reserveCapacity(frames.count - 1)
        for index in 1 ..< frames.count {
            if index.isMultiple(of: 120) {
                try checkCancellation(cancellationToken)
            }
            changes.append(
                CutBoundaryDetector.canonicalHardScore(
                    previous: frames[index - 1],
                    current: frames[index]
                )
            )
        }
        try checkCancellation(cancellationToken)
        return changes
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
        configuration: Configuration,
        cancellationToken: CutAnalysisCancellationToken?,
        progress: CutAnalysisProgressHandler?,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector?
    ) throws -> [Candidate] {
        let plateauCount = max(2, configuration.plateauFrames)
        let minimumSpan = max(3, configuration.minimumTransitionFrames)
        let maximumSpan = max(minimumSpan, configuration.maximumTransitionFrames)
        guard frames.count >= plateauCount * 2 + minimumSpan + 1 else { return [] }

        var normalizedFrames: [PhotometricallyNormalizedFrame] = []
        normalizedFrames.reserveCapacity(frames.count)
        var sampleCount = Int.max
        let progressStride = max(1, frames.count / 100)
        for (index, frame) in frames.enumerated() {
            if index.isMultiple(of: 32) {
                try checkCancellation(cancellationToken)
            }
            if index.isMultiple(of: progressStride) {
                progress?(
                    CutAnalysisProgress(
                        stage: .gradualTransitions,
                        completedUnits: index / 5,
                        totalUnits: frames.count
                    )
                )
            }
            let normalized = PhotometricallyNormalizedFrame(samples: frame.detailLuma)
            normalizedFrames.append(normalized)
            sampleCount = min(sampleCount, normalized.count)
        }
        guard sampleCount >= 8 else {
            return []
        }

        var candidates: [Candidate] = []
        var fullWindowCount = 0
        var evaluatedWindowCount = 0
        var workspace = PhotometricWorkspace(
            sampleCount: sampleCount,
            maximumSpan: maximumSpan
        )
        let pathMetrics = try PhotometricPathMetrics(
            normalizedFrames: normalizedFrames,
            sampleCount: sampleCount,
            cancellationToken: cancellationToken
        )
        let lastStart = frames.count - plateauCount - minimumSpan - 1
        guard lastStart >= plateauCount else { return [] }

        for lowerIndex in plateauCount ... lastStart {
            if lowerIndex.isMultiple(of: 16) {
                try checkCancellation(cancellationToken)
            }
            if lowerIndex.isMultiple(of: progressStride) {
                progress?(
                    CutAnalysisProgress(
                        stage: .gradualTransitions,
                        completedUnits: min(
                            frames.count,
                            frames.count / 5 + (lowerIndex * 4) / 5
                        ),
                        totalUnits: frames.count
                    )
                )
            }
            let largestSpan = min(maximumSpan, frames.count - plateauCount - 1 - lowerIndex)
            guard largestSpan >= minimumSpan else { continue }
            for span in minimumSpan ... largestSpan {
                let upperIndex = lowerIndex + span
                fullWindowCount += 1
                guard pathMetrics.canSatisfyNecessaryBounds(
                    lowerIndex: lowerIndex,
                    upperIndex: upperIndex,
                    sampleCount: sampleCount,
                    configuration: configuration
                ) else {
                    continue
                }
                evaluatedWindowCount += 1
                if let candidate = evaluate(
                    normalizedFrames: normalizedFrames,
                    lowerIndex: lowerIndex,
                    upperIndex: upperIndex,
                    plateauCount: plateauCount,
                    sampleCount: sampleCount,
                    configuration: configuration,
                    pathMetrics: pathMetrics,
                    workspace: &workspace
                ) {
                    candidates.append(candidate)
                }
            }
        }
        try checkCancellation(cancellationToken)
        progress?(
            CutAnalysisProgress(
                stage: .gradualTransitions,
                completedUnits: frames.count,
                totalUnits: frames.count
            )
        )
        tuningTelemetry?.recordGradualScan(
            seeds: candidates.count,
            fullWindows: fullWindowCount,
            evaluatedWindows: evaluatedWindowCount,
            acceptedIntervals: 0
        )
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
            prePlateau: prePlateau,
            postPlateau: postPlateau,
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
        prePlateau: [EdgeFlowStep],
        postPlateau: [EdgeFlowStep],
        configuration: EdgeFlowConfiguration
    ) -> Candidate? {
        guard transition.count >= 25,
              candidate.score >= 0.65 else {
            return nil
        }
        let turnover = transition.map(\.turnover)
        let turnoverMass = turnover.reduce(0, +)
        // A moving shot can sustain balanced edge turnover without a cut.
        // Require measured excess over both neighboring motion baselines;
        // raw interval mass alone increases with duration even for a pan.
        let baseline = max(median(prePlateau.map(\.turnover)), median(postPlateau.map(\.turnover)))
        let plateauCoverage = max(
            median(prePlateau.map(\.coverage)),
            median(postPlateau.map(\.coverage))
        )
        let transitionCoverage = median(transition.map(\.coverage))
        let coverageContrast = transitionCoverage / max(1e-12, plateauCoverage)
        guard baseline <= configuration.maximumPlateauBaseline
            || coverageContrast >= configuration.minimumHighMotionCoverageContrast else {
            return nil
        }
        guard turnoverMass / Double(transition.count) - baseline
                >= configuration.minimumMeaningfulStep else { return nil }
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

    /// Holds only per-frame normalization statistics and a shared reference to
    /// the cache's UInt8 detail samples. The previous implementation
    /// materialized a second `[Double]` copy of every 24x24 grid, which added
    /// roughly 553 MB at the public 120,000-frame resource limit.
    private struct PhotometricallyNormalizedFrame {
        let samples: [UInt8]
        let scale: Double
        let offset: Double

        init(samples: [UInt8]) {
            self.samples = samples
            guard !samples.isEmpty else {
                scale = 0
                offset = 0
                return
            }
            var total = 0.0
            for sample in samples {
                total += Double(sample) / 255
            }
            let resolvedMean = total / Double(samples.count)
            var variance = 0.0
            for sample in samples {
                let centered = Double(sample) / 255 - resolvedMean
                variance += centered * centered
            }
            let resolvedDeviation = sqrt(variance / Double(samples.count))
            if resolvedDeviation >= 1.0 / 1_024 {
                scale = 1 / (255 * resolvedDeviation)
                offset = -resolvedMean / resolvedDeviation
            } else {
                scale = 0
                offset = 0
            }
        }

        var count: Int { samples.count }

        @inline(__always)
        subscript(index: Int) -> Double {
            Double(samples[index]) * scale + offset
        }
    }

    /// Reuses the three short-lived buffers across every candidate window.
    /// Their maximum size is bounded by the configured transition span rather
    /// than the source duration.
    private struct PhotometricWorkspace {
        var direction: [Double]
        var projections: [Double]
        var increments: [Double]

        init(sampleCount: Int, maximumSpan: Int) {
            direction = Array(repeating: 0, count: sampleCount)
            projections = []
            projections.reserveCapacity(maximumSpan + 1)
            increments = []
            increments.reserveCapacity(maximumSpan)
        }

        mutating func reset() {
            projections.removeAll(keepingCapacity: true)
            increments.removeAll(keepingCapacity: true)
        }
    }

    /// Computes each adjacent-frame scalar distance once. Every bounded window
    /// is accumulated in the same order used by full validation, avoiding a
    /// long-source prefix subtraction at exact threshold boundaries.
    private struct PhotometricPathMetrics {
        let steps: [(rootMeanSquare: Double, absolute: Double)]
        let rootMeanSquareNorms: [Double]
        let absoluteNorms: [Double]

        init(
            normalizedFrames: [PhotometricallyNormalizedFrame],
            sampleCount: Int,
            cancellationToken: CutAnalysisCancellationToken?
        ) throws {
            var resolvedSteps: [(rootMeanSquare: Double, absolute: Double)] = []
            resolvedSteps.reserveCapacity(max(0, normalizedFrames.count - 1))
            var resolvedRootNorms: [Double] = []
            var resolvedAbsoluteNorms: [Double] = []
            resolvedRootNorms.reserveCapacity(normalizedFrames.count)
            resolvedAbsoluteNorms.reserveCapacity(normalizedFrames.count)
            for (frameIndex, frame) in normalizedFrames.enumerated() {
                if frameIndex.isMultiple(of: 32) {
                    try checkCancellation(cancellationToken)
                }
                var energy = 0.0
                var absolute = 0.0
                for sampleIndex in 0 ..< sampleCount {
                    let value = frame[sampleIndex]
                    energy += value * value
                    absolute += abs(value)
                }
                resolvedRootNorms.append(sqrt(energy / Double(sampleCount)))
                resolvedAbsoluteNorms.append(absolute)
            }
            if normalizedFrames.count >= 2 {
                for index in 1 ..< normalizedFrames.count {
                    if index.isMultiple(of: 32) {
                        try checkCancellation(cancellationToken)
                    }
                    let distances = stepDistances(
                        normalizedFrames[index - 1],
                        normalizedFrames[index],
                        count: sampleCount
                    )
                    resolvedSteps.append(distances)
                }
            }
            try checkCancellation(cancellationToken)
            steps = resolvedSteps
            rootMeanSquareNorms = resolvedRootNorms
            absoluteNorms = resolvedAbsoluteNorms
        }

        func canSatisfyNecessaryBounds(
            lowerIndex: Int,
            upperIndex: Int,
            sampleCount: Int,
            configuration: Configuration
        ) -> Bool {
            guard lowerIndex >= 0,
                  upperIndex > lowerIndex,
                  upperIndex <= steps.count else {
                return false
            }
            let path = distances(lowerIndex: lowerIndex, upperIndex: upperIndex)
            let rootPath = path.rootMeanSquare
            let span = Double(upperIndex - lowerIndex)
            let rootTolerance = max(1e-10, abs(rootPath) * span * 1e-12)
            // Endpoint RMS cannot exceed the sum of adjacent RMS distances.
            if rootPath + rootTolerance < configuration.minimumEndpointDistance {
                return false
            }
            if configuration.minimumPathEfficiency > 0 {
                let maximumEndpointDistance = rootMeanSquareNorms[lowerIndex]
                    + rootMeanSquareNorms[upperIndex]
                let maximumAdmissiblePath = maximumEndpointDistance
                    / configuration.minimumPathEfficiency
                let tolerance = max(
                    rootTolerance,
                    abs(maximumAdmissiblePath) * span * 1e-12
                )
                if rootPath > maximumAdmissiblePath + tolerance {
                    return false
                }
            }
            if configuration.minimumPixelPathEfficiency > 0 {
                let absolutePath = path.absolute
                let maximumEndpointDistance = absoluteNorms[lowerIndex]
                    + absoluteNorms[upperIndex]
                let maximumAdmissiblePath = maximumEndpointDistance
                    / configuration.minimumPixelPathEfficiency
                let tolerance = max(
                    1e-10 * Double(sampleCount),
                    max(abs(absolutePath), abs(maximumAdmissiblePath)) * span * 1e-12
                )
                if absolutePath > maximumAdmissiblePath + tolerance {
                    return false
                }
            }
            return true
        }

        func distances(lowerIndex: Int, upperIndex: Int)
            -> (rootMeanSquare: Double, absolute: Double) {
            var rootMeanSquare = 0.0
            var absolute = 0.0
            for index in lowerIndex ..< upperIndex {
                rootMeanSquare += steps[index].rootMeanSquare
                absolute += steps[index].absolute
            }
            return (rootMeanSquare, absolute)
        }

        func averageRootMeanSquare(in range: ClosedRange<Int>) -> Double {
            guard range.upperBound > range.lowerBound else { return 0 }
            var total = 0.0
            var count = 0
            for index in range.lowerBound ..< range.upperBound {
                total += steps[index].rootMeanSquare
                count += 1
            }
            return count > 0 ? total / Double(count) : 0
        }
    }

    private static func checkCancellation(
        _ cancellationToken: CutAnalysisCancellationToken?
    ) throws {
        if let cancellationToken {
            try cancellationToken.throwIfCancelled()
        } else if Task<Never, Never>.isCancelled {
            throw CutAnalysisError.cancelled
        }
    }

    private static func evaluate(
        normalizedFrames: [PhotometricallyNormalizedFrame],
        lowerIndex: Int,
        upperIndex: Int,
        plateauCount: Int,
        sampleCount: Int,
        configuration: Configuration,
        pathMetrics: PhotometricPathMetrics,
        workspace: inout PhotometricWorkspace
    ) -> Candidate? {
        workspace.reset()
        let first = normalizedFrames[lowerIndex]
        let last = normalizedFrames[upperIndex]
        var directionEnergy = 0.0
        for index in 0 ..< sampleCount {
            let component = last[index] - first[index]
            workspace.direction[index] = component
            directionEnergy += component * component
        }
        guard directionEnergy > 1e-12 else { return nil }
        let endpointDistance = sqrt(directionEnergy / Double(sampleCount))
        guard endpointDistance >= configuration.minimumEndpointDistance else { return nil }

        var pathResidualTotal = 0.0
        for frameIndex in lowerIndex ... upperIndex {
            let current = normalizedFrames[frameIndex]
            let projection = endpointProjection(
                current,
                origin: first,
                direction: workspace.direction,
                energy: directionEnergy,
                count: sampleCount
            )
            workspace.projections.append(projection)
            if frameIndex != lowerIndex, frameIndex != upperIndex {
                pathResidualTotal += perpendicularResidual(
                    current,
                    origin: first,
                    direction: workspace.direction,
                    projection: projection,
                    count: sampleCount
                )
            }
        }

        let transitionSteps = workspace.projections.count - 1
        guard transitionSteps >= 3 else { return nil }
        let distances = pathMetrics.distances(
            lowerIndex: lowerIndex,
            upperIndex: upperIndex
        )
        let pathLength = distances.rootMeanSquare
        let pixelPathLength = distances.absolute
        let pathEfficiency = endpointDistance / max(endpointDistance, pathLength)
        guard pathEfficiency >= configuration.minimumPathEfficiency else { return nil }
        var endpointPixelDistance = 0.0
        for component in workspace.direction {
            endpointPixelDistance += abs(component)
        }
        let pixelPathEfficiency = endpointPixelDistance
            / max(endpointPixelDistance, pixelPathLength)
        guard pixelPathEfficiency >= configuration.minimumPixelPathEfficiency else { return nil }
        let interiorCount = max(1, workspace.projections.count - 2)
        let pathResidualRatio = pathResidualTotal
            / Double(interiorCount)
            / max(endpointDistance, 1e-9)
        guard pathResidualRatio <= configuration.maximumPathResidualRatio else { return nil }

        var positiveTravel = 0.0
        var backwardTravel = 0.0
        for index in 1 ..< workspace.projections.count {
            let increment = workspace.projections[index] - workspace.projections[index - 1]
            workspace.increments.append(increment)
            positiveTravel += max(0, increment)
            backwardTravel += max(0, -increment)
        }
        guard positiveTravel > 0.75 else { return nil }
        let monotonicity = positiveTravel / max(1e-9, positiveTravel + backwardTravel)
        guard monotonicity >= configuration.minimumMonotonicity,
              backwardTravel <= configuration.maximumBackwardTravel else {
            return nil
        }

        let meaningfulStep = max(0.025, positiveTravel * 0.035)
        var distributedSteps = 0
        var maximumStep = -Double.infinity
        for increment in workspace.increments {
            if increment >= meaningfulStep { distributedSteps += 1 }
            maximumStep = max(maximumStep, increment)
        }
        let requiredDistributedSteps = min(4, max(3, transitionSteps / 4))
        guard distributedSteps >= requiredDistributedSteps else { return nil }
        let distributedStepFraction = Double(distributedSteps) / Double(transitionSteps)
        guard distributedStepFraction >= configuration.minimumDistributedStepFraction else {
            return nil
        }
        if !maximumStep.isFinite { maximumStep = positiveTravel }
        let singleStepShare = maximumStep / max(1e-9, positiveTravel)
        guard singleStepShare <= configuration.maximumSingleStepShare else { return nil }

        var overshoot = 0.0
        for projection in workspace.projections {
            overshoot += max(0, -projection) + max(0, projection - 1)
        }
        guard overshoot <= 0.16 else { return nil }

        let preRange = (lowerIndex - plateauCount) ... lowerIndex
        let postRange = upperIndex ... (upperIndex + plateauCount)
        let preMotion = pathMetrics.averageRootMeanSquare(in: preRange)
        let postMotion = pathMetrics.averageRootMeanSquare(in: postRange)
        let plateauMotionRatio = max(preMotion, postMotion) / max(endpointDistance, 1e-9)
        guard plateauMotionRatio <= configuration.maximumPlateauMotionRatio else { return nil }

        let preProjectionDrift = plateauProjectionDrift(
            normalizedFrames,
            range: preRange,
            target: 0,
            origin: first,
            direction: workspace.direction,
            directionEnergy: directionEnergy,
            sampleCount: sampleCount
        )
        let postProjectionDrift = plateauProjectionDrift(
            normalizedFrames,
            range: postRange,
            target: 1,
            origin: first,
            direction: workspace.direction,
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

    private static func endpointProjection(
        _ samples: PhotometricallyNormalizedFrame,
        origin: PhotometricallyNormalizedFrame,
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
        _ samples: PhotometricallyNormalizedFrame,
        origin: PhotometricallyNormalizedFrame,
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

    private static func plateauProjectionDrift(
        _ normalizedFrames: [PhotometricallyNormalizedFrame],
        range: ClosedRange<Int>,
        target: Double,
        origin: PhotometricallyNormalizedFrame,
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

    private static func stepDistances(
        _ lhs: PhotometricallyNormalizedFrame,
        _ rhs: PhotometricallyNormalizedFrame,
        count: Int
    ) -> (rootMeanSquare: Double, absolute: Double) {
        var energy = 0.0
        var absolute = 0.0
        for index in 0 ..< count {
            let difference = lhs[index] - rhs[index]
            energy += difference * difference
            absolute += abs(difference)
        }
        return (sqrt(energy / Double(count)), absolute)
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
