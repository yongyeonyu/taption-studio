import Foundation

struct CutTransitionMetric: Sendable {
    let frame: Int
    let edgeFlowWasIndependentlyNominated: Bool
    let edgeFlowNominationMinimumLevel: Int
    let edgeFlowTrajectoryContextMinimumLevel: Int
    let hard: Double
    let structural: Double
    let structuralChangedArea: Double
    let structuralPersistence: Double
    let structuralPersistentArea: Double
    let lowTexturePersistentAppearance: Double
    let lowTexturePersistentArea: Double
    let localChange: Double
    let motionJump: Double
    let faceCandidate: Double
    let detailPair: Double
    let detailInnovation: Double
    let detailBoundaryAgreement: Double
    let persistentChange: Double
    let detailChangedArea: Double
    let detailStateMean: Double
    let subjectGeometry: Double
    let facePair: Double
    let facePairInnovation: Double
    let faceStateChange: Double
    let faceChangedArea: Double
    let faceStateMean: Double
    let faceAlignmentShift: Double
    let edgeFlowDiscontinuity: Double
    let edgeFlowWarpFailure: Double
    let edgeFlowBadTileFraction: Double
    let edgeFlowTemporalInnovationSupport: Double
    let edgeFlowTemporalInnovationTileCoverage: Double
    let edgeFlowGlobalVectorDelta: Double
    let edgeFlowGlobalVectorX: Double
    let edgeFlowGlobalVectorY: Double
    let edgeFlowSpatialTileCoverage: Double
    let edgeFlowPriorContextGlobalVectorX: Double
    let edgeFlowPriorContextGlobalVectorY: Double
    let edgeFlowPriorContextSpatialTileCoverage: Double
    let edgeFlowPriorContextTopologyScore: Double
    let edgeFlowHasPriorContextTopology: Bool
    let edgeFlowTileGrid: DenseFlowTileGrid
    let edgeFlowPriorContextTileGrid: DenseFlowTileGrid
    let edgeFlowAffineSummary: DenseFlowAffineSummary
    let edgeFlowPriorContextAffineSummary: DenseFlowAffineSummary
    let edgeFlowTrajectoryImpulseScore: Double
    let edgeFlowTrajectoryPeriodicMotionFit: Double
    let edgeFlowEffectiveTrajectoryImpulseScore: Double
    let edgeFlowTrajectoryConsensusScore: Double
    let edgeFlowTrajectoryConsensusCoverage: Double
    let edgeFlowAffineImpulseScore: Double
    let cheapEdgeWarpFailure: Double
    let cheapChangedTileFraction: Double
    let cheapEdgeSupport: Double
    let edgeFlowSupport: Double
    let edgeFlowRegionalDiscontinuity: Double
    let edgeFlowRegionalWarpFailure: Double
    let edgeFlowRegionalTemporalInnovationSupport: Double
    let edgeFlowRegionalSupport: Double
    let edgeFlowRegionalCoverage: Double
    let edgeFlowRegionalTopologySupport: Double
    let edgeFlowRegionalTopologyCoverage: Double
    let edgeFlowRegionalTopologyTurnover: Double
    let edgeFlowRegionalTrajectorySupport: Double
    let edgeFlowRegionalTrajectoryCoverage: Double
    let edgeFlowRegionalTrajectoryTurnover: Double
    let edgeFlowRegionalImpulseScore: Double
    let edgeFlowTrajectoryStrideMedian: Double
    let edgeFlowTrajectoryStrideMAD: Double
    let edgeFlowTrajectoryStrideCoverage: Double
    let edgeFlowMedianMagnitude: Double
    let edgeFlowMagnitudeMAD: Double
    let edgeFlowMagnitudeStrideRatio: Double
    let edgeFlowImpulseScore: Double
    let edgeFlowBirth: Double
    let edgeFlowDeath: Double
    let edgeFlowTurnoverCoverage: Double

    func score(for detector: CutDetectorKind) -> Double {
        switch detector {
        case .hard: hard
        case .structural: structural
        case .localChange: localChange
        case .motionJump: motionJump
        case .faceCandidate: faceCandidate
        case .gradualTransition: 0
        }
    }
}

private struct CutCandidate: Sendable {
    let frame: Int
    let kind: CutBoundaryKind
    let score: Double
    let minimumLevel: CutAnalysisLevel
    let preservesExactFrame: Bool
    let preservesAdjacentExactFrames: Bool

    init(
        frame: Int,
        kind: CutBoundaryKind,
        score: Double,
        minimumLevel: CutAnalysisLevel,
        preservesExactFrame: Bool = false,
        preservesAdjacentExactFrames: Bool = false
    ) {
        self.frame = frame
        self.kind = kind
        self.score = score
        self.minimumLevel = minimumLevel
        self.preservesExactFrame = preservesExactFrame
        self.preservesAdjacentExactFrames = preservesAdjacentExactFrames
    }
}

struct CutBoundaryDetectionOutput: Sendable {
    let boundaries: [CutBoundary]
    let candidateCount: Int
    let candidateSeconds: TimeInterval
    let refinementSeconds: TimeInterval
    let verificationSeconds: TimeInterval
}

enum CutBoundaryDetector {
    private static let regionalEdgeFlowImpulseThreshold = 0.20
    static let minimumTrajectorySpatialCoverage = 0.50
    static let trajectoryThresholdAtPlusTen = 0.27
    static let trajectoryThresholdRatio = 1.23
    // Three recurrence samples at period nine fit in one fixed 19-transition
    // owner window. Wider patterns are not treated as one continuous cadence.
    private static let maximumTrajectoryCadencePeriod = 9
    private static let trajectorySignatureSimilarity = 0.65
    private static let maximumTrackedMotionBurstSpan = 20
    private static let maximumTrackedMotionBurstAdjacentGap = 4
    private static let minimumTrackedMotionBurstEvents = 3
    private static let minimumBroadRegionalTrackCoverage = 0.75
    private static let minimumPersistentRegionalWarpFailure = 0.75
    private static let minimumTopologyCandidateScore = 1.50
    private static let minimumTopologyScoreWithoutPost = 2.00
    private static let topologyPostCollapseDelta = 0.25
    private static let topologyPostCollapseRatio = 1.15
    private static let lowTextureHardThreshold = 0.55
    private static let lowTexturePersistentThreshold = 0.55
    private static let lowTexturePersistentAreaThreshold = 0.80

    static func transitionDiagnostics(
        cache: CutAnalysisFeatureCache,
        includesGradualTransitions: Bool = true,
        cancellationToken: CutAnalysisCancellationToken,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector? = nil
    ) throws -> [CutAnalysisTransitionDiagnostic] {
        let metrics = cache.transitionMetrics
        try cancellationToken.throwIfCancelled()
        let gradualScores: [Int: Double]
        if includesGradualTransitions {
            gradualScores = Dictionary(
                uniqueKeysWithValues: try GradualTransitionDetector.detect(
                    in: cache.frames,
                    edgeFlowEvidence: cache.edgeFlowEvidence,
                    appearanceChanges: metrics.map(\.hard),
                    cancellationToken: cancellationToken,
                    tuningTelemetry: tuningTelemetry
                ).map {
                    ($0.midpointFrame, $0.score)
                }
            )
        } else {
            gradualScores = [:]
        }
        try cancellationToken.throwIfCancelled()
        return try metrics.enumerated().map { index, metric in
            if index.isMultiple(of: 120) {
                try cancellationToken.throwIfCancelled()
            }
            return CutAnalysisTransitionDiagnostic(
                frame: metric.frame,
                hard: metric.hard,
                structural: metric.structural,
                structuralChangedArea: metric.structuralChangedArea,
                structuralPersistence: metric.structuralPersistence,
                structuralPersistentArea: metric.structuralPersistentArea,
                lowTexturePersistentAppearance:
                    metric.lowTexturePersistentAppearance,
                lowTexturePersistentArea: metric.lowTexturePersistentArea,
                localChange: metric.localChange,
                motionJump: metric.motionJump,
                faceCandidate: metric.faceCandidate,
                gradualTransition: gradualScores[metric.frame] ?? 0,
                detailPair: metric.detailPair,
                detailInnovation: metric.detailInnovation,
                detailBoundaryAgreement: metric.detailBoundaryAgreement,
                persistentChange: metric.persistentChange,
                detailChangedArea: metric.detailChangedArea,
                detailStateMean: metric.detailStateMean,
                subjectGeometry: metric.subjectGeometry,
                facePair: metric.facePair,
                facePairInnovation: metric.facePairInnovation,
                faceStateChange: metric.faceStateChange,
                faceChangedArea: metric.faceChangedArea,
                faceStateMean: metric.faceStateMean,
                faceAlignmentShift: metric.faceAlignmentShift,
                edgeFlowDiscontinuity: metric.edgeFlowDiscontinuity,
                edgeFlowWarpFailure: metric.edgeFlowWarpFailure,
                edgeFlowBadTileFraction: metric.edgeFlowBadTileFraction,
                edgeFlowTemporalInnovationSupport: metric.edgeFlowTemporalInnovationSupport,
                edgeFlowTemporalInnovationTileCoverage:
                    metric.edgeFlowTemporalInnovationTileCoverage,
                edgeFlowGlobalVectorDelta: metric.edgeFlowGlobalVectorDelta,
                edgeFlowGlobalVectorX: metric.edgeFlowGlobalVectorX,
                edgeFlowGlobalVectorY: metric.edgeFlowGlobalVectorY,
                edgeFlowSpatialTileCoverage: metric.edgeFlowSpatialTileCoverage,
                edgeFlowPriorContextGlobalVectorX:
                    metric.edgeFlowPriorContextGlobalVectorX,
                edgeFlowPriorContextGlobalVectorY:
                    metric.edgeFlowPriorContextGlobalVectorY,
                edgeFlowPriorContextSpatialTileCoverage:
                    metric.edgeFlowPriorContextSpatialTileCoverage,
                edgeFlowTrajectoryImpulseScore:
                    metric.edgeFlowTrajectoryImpulseScore,
                edgeFlowTrajectoryPeriodicMotionFit:
                    metric.edgeFlowTrajectoryPeriodicMotionFit,
                edgeFlowEffectiveTrajectoryImpulseScore:
                    metric.edgeFlowEffectiveTrajectoryImpulseScore,
                edgeFlowTrajectoryConsensusScore:
                    metric.edgeFlowTrajectoryConsensusScore,
                edgeFlowTrajectoryConsensusCoverage:
                    metric.edgeFlowTrajectoryConsensusCoverage,
                edgeFlowAffineImpulseScore: metric.edgeFlowAffineImpulseScore,
                edgeFlowSupport: metric.edgeFlowSupport,
                edgeFlowRegionalDiscontinuity: metric.edgeFlowRegionalDiscontinuity,
                edgeFlowRegionalWarpFailure: metric.edgeFlowRegionalWarpFailure,
                edgeFlowRegionalTemporalInnovationSupport:
                    metric.edgeFlowRegionalTemporalInnovationSupport,
                edgeFlowRegionalSupport: metric.edgeFlowRegionalSupport,
                edgeFlowRegionalCoverage: metric.edgeFlowRegionalCoverage,
                edgeFlowRegionalTopologySupport: metric.edgeFlowRegionalTopologySupport,
                edgeFlowRegionalTopologyCoverage: metric.edgeFlowRegionalTopologyCoverage,
                edgeFlowRegionalTopologyTurnover: metric.edgeFlowRegionalTopologyTurnover,
                edgeFlowRegionalTrajectorySupport: metric.edgeFlowRegionalTrajectorySupport,
                edgeFlowRegionalTrajectoryCoverage: metric.edgeFlowRegionalTrajectoryCoverage,
                edgeFlowRegionalTrajectoryTurnover:
                    metric.edgeFlowRegionalTrajectoryTurnover,
                edgeFlowRegionalImpulseScore: metric.edgeFlowRegionalImpulseScore,
                edgeFlowTrajectoryStrideMedian: metric.edgeFlowTrajectoryStrideMedian,
                edgeFlowTrajectoryStrideMAD: metric.edgeFlowTrajectoryStrideMAD,
                edgeFlowTrajectoryStrideCoverage: metric.edgeFlowTrajectoryStrideCoverage,
                edgeFlowMedianMagnitude: metric.edgeFlowMedianMagnitude,
                edgeFlowMagnitudeMAD: metric.edgeFlowMagnitudeMAD,
                edgeFlowMagnitudeStrideRatio: metric.edgeFlowMagnitudeStrideRatio,
                edgeFlowImpulseScore: metric.edgeFlowImpulseScore,
                edgeFlowBirth: metric.edgeFlowBirth,
                edgeFlowDeath: metric.edgeFlowDeath,
                edgeFlowTurnoverCoverage: metric.edgeFlowTurnoverCoverage,
                cheapEdgeWarpFailure: metric.cheapEdgeWarpFailure,
                cheapChangedTileFraction: metric.cheapChangedTileFraction,
                cheapEdgeSupport: metric.cheapEdgeSupport
            )
        }
    }

    static func detect(
        cache: CutAnalysisFeatureCache,
        level: CutAnalysisLevel,
        profile: CutAnalysisProfile,
        progress: CutAnalysisProgressHandler?,
        boundaryResolved: CutBoundaryResolvedHandler?,
        cancellationToken: CutAnalysisCancellationToken,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector? = nil
    ) async throws -> CutBoundaryDetectionOutput {
        try cancellationToken.throwIfCancelled()
        guard cache.frames.count >= 2 else {
            return CutBoundaryDetectionOutput(
                boundaries: [],
                candidateCount: 0,
                candidateSeconds: 0,
                refinementSeconds: 0,
                verificationSeconds: 0
            )
        }
        let candidateStarted = ProcessInfo.processInfo.systemUptime
        let requestedProfile = profile.profile(for: level)
        let metrics = cache.transitionMetrics
        var candidates = primaryFlowCandidates(
            metrics: metrics,
            through: level
        )

        for detector in requestedProfile.enabledDetectors where detector != .gradualTransition {
            try cancellationToken.throwIfCancelled()
            progress?(
                CutAnalysisProgress(
                    stage: progressStage(for: detector),
                    completedUnits: 0,
                    totalUnits: metrics.count
                )
            )
            for (index, metric) in metrics.enumerated() {
                if index.isMultiple(of: 120) {
                    try cancellationToken.throwIfCancelled()
                    progress?(
                        CutAnalysisProgress(
                            stage: progressStage(for: detector),
                            completedUnits: index,
                            totalUnits: metrics.count
                        )
                    )
                }
                // Whole-field edge/flow impulses own their level assignment.
                // Appearance families may label weaker regional evidence, but
                // cannot promote or demote an already verified global break.
                if flowTopologyMinimumLevel(metric: metric) != nil
                    || flowTrajectoryMinimumLevel(
                        score: metric.edgeFlowEffectiveTrajectoryImpulseScore
                    ) != nil {
                    continue
                }
                guard let classification = minimumLevel(
                    for: metric,
                    detector: detector,
                    through: level,
                    profile: profile
                ) else {
                    continue
                }
                candidates.append(
                    CutCandidate(
                        frame: metric.frame,
                        kind: boundaryKind(for: detector),
                        score: classification.score,
                        minimumLevel: classification.level
                    )
                )
            }
        }

        if requestedProfile.enabledDetectors.contains(.gradualTransition) {
            try cancellationToken.throwIfCancelled()
            progress?(
                CutAnalysisProgress(
                    stage: .gradualTransitions,
                    completedUnits: 0,
                    totalUnits: cache.frames.count
                )
            )
            candidates.append(
                contentsOf: try gradualTransitionCandidates(
                    frames: cache.frames,
                    edgeFlowEvidence: cache.edgeFlowEvidence,
                    appearanceChanges: metrics.map(\.hard),
                    through: level,
                    profile: profile,
                    cancellationToken: cancellationToken,
                    progress: progress,
                    tuningTelemetry: tuningTelemetry
                )
            )
        }

        try cancellationToken.throwIfCancelled()
        let merged = mergeCandidates(candidates, profile: profile).sorted { $0.frame < $1.frame }
        let candidateSeconds = ProcessInfo.processInfo.systemUptime - candidateStarted
        progress?(
            CutAnalysisProgress(
                stage: .refining,
                completedUnits: 0,
                totalUnits: merged.count
            )
        )
        var refined: [CutBoundary] = []
        refined.reserveCapacity(merged.count)
        var refinementSeconds: TimeInterval = 0
        for (index, candidate) in merged.enumerated() {
            try cancellationToken.throwIfCancelled()
            let refinementStarted = ProcessInfo.processInfo.systemUptime
            let lowerBound = index == 0
                ? 1
                : max(1, (merged[index - 1].frame + candidate.frame) / 2 + 1)
            let upperBound = index + 1 == merged.count
                ? max(1, cache.frames.count - 1)
                : max(lowerBound, (candidate.frame + merged[index + 1].frame) / 2)
            let refinedCandidate = refine(
                candidate,
                metrics: metrics,
                profile: profile,
                totalFrames: cache.frames.count,
                allowedFrames: lowerBound ... upperBound
            )
            progress?(
                CutAnalysisProgress(
                    stage: .refining,
                    completedUnits: index + 1,
                    totalUnits: merged.count
                )
            )
            let boundary = CutBoundary(
                frame: refinedCandidate.frame,
                timeSeconds: Double(refinedCandidate.frame) / cache.sourceFPS,
                kind: refinedCandidate.kind,
                score: refinedCandidate.score,
                minimumLevel: refinedCandidate.minimumLevel
            )
            refinementSeconds += ProcessInfo.processInfo.systemUptime - refinementStarted
            refined.append(boundary)
            // The midpoint bounds above guarantee chronological refinement, so
            // each boundary is final when emitted. Awaiting the consumer keeps
            // app-side MainActor split application ahead of final reconciliation.
            if let boundaryResolved {
                let callbackStarted = tuningTelemetry == nil
                    ? 0
                    : ProcessInfo.processInfo.systemUptime
                await boundaryResolved(boundary, index)
                tuningTelemetry?.recordCallback(
                    seconds: ProcessInfo.processInfo.systemUptime - callbackStarted
                )
            }
            try cancellationToken.throwIfCancelled()
        }
        try cancellationToken.throwIfCancelled()
        return CutBoundaryDetectionOutput(
            boundaries: refined,
            candidateCount: candidates.count,
            candidateSeconds: candidateSeconds,
            refinementSeconds: refinementSeconds,
            // The v1 pipeline folds exact-frame verification into refinement.
            // The field is explicit so candidate-only verification can be split
            // without changing the stable result schema.
            verificationSeconds: 0
        )
    }

    static func makeTransitionMetrics(
        for frames: [CutFrameFeature],
        edgeFlowEvidence: [DenseEdgeFlowEvidence]? = nil
    ) -> [CutTransitionMetric] {
        try! makeTransitionMetrics(
            for: frames,
            edgeFlowEvidence: edgeFlowEvidence,
            cancellationToken: nil
        )
    }

    static func makeTransitionMetrics(
        for frames: [CutFrameFeature],
        edgeFlowEvidence: [DenseEdgeFlowEvidence]? = nil,
        cancellationToken: CutAnalysisCancellationToken
    ) throws -> [CutTransitionMetric] {
        try makeTransitionMetrics(
            for: frames,
            edgeFlowEvidence: edgeFlowEvidence,
            cancellationToken: Optional(cancellationToken)
        )
    }

    private static func makeTransitionMetrics(
        for frames: [CutFrameFeature],
        edgeFlowEvidence: [DenseEdgeFlowEvidence]?,
        cancellationToken: CutAnalysisCancellationToken?
    ) throws -> [CutTransitionMetric] {
        var metrics = try rawTransitionMetrics(
            for: frames,
            edgeFlowEvidence: edgeFlowEvidence,
            cancellationToken: cancellationToken
        )
        let evaluatedPairs = metrics.indices.map { index in
            guard let edgeFlowEvidence,
                  edgeFlowEvidence.indices.contains(index) else { return false }
            return edgeFlowEvidence[index].wasEvaluated
        }
        try enrichTemporalScores(
            &metrics,
            edgeFlowWasEvaluated: evaluatedPairs,
            cancellationToken: cancellationToken
        )
        try cancellationToken?.throwIfCancelled()
        return metrics
    }

    private static func rawTransitionMetrics(
        for frames: [CutFrameFeature],
        edgeFlowEvidence: [DenseEdgeFlowEvidence]?,
        cancellationToken: CutAnalysisCancellationToken?
    ) throws -> [CutTransitionMetric] {
        guard frames.count >= 2 else { return [] }
        let detailPairEvidence = try zip(frames, frames.dropFirst())
            .enumerated().map { index, pair in
            if index.isMultiple(of: 120) {
                try cancellationToken?.throwIfCancelled()
            }
            let (previous, current) = pair
            return detailPhotometricEvidence(
                previous.detailLuma,
                current.detailLuma
            )
        }
        let detailPairResiduals = detailPairEvidence.map(\.tailResidual)
        let facePairEvidence = try zip(frames, frames.dropFirst())
            .enumerated().map { index, pair in
            if index.isMultiple(of: 120) {
                try cancellationToken?.throwIfCancelled()
            }
            let (previous, current) = pair
            return alignedFaceEvidence(previous.faceLuma, current.faceLuma)
        }
        let facePairResiduals = facePairEvidence.map(\.tailResidual)
        return try (1 ..< frames.count).map { frameIndex in
            if frameIndex.isMultiple(of: 120) {
                try cancellationToken?.throwIfCancelled()
            }
            let previous = frames[frameIndex - 1]
            let current = frames[frameIndex]
            let photometricEvidence = translatedPhotometricSpatialEvidence(
                previous.spatialLuma,
                current.spatialLuma
            )
            let photometricResidual = photometricEvidence.residual
            let localPeak = upperQuartileMeanDifference(previous.spatialLuma, current.spatialLuma)
            let detailPeak = detailPairEvidence[frameIndex - 1].tailResidual
            let faceDetail = facePairEvidence[frameIndex - 1].tailResidual
            let subjectChange = subjectGeometryChange(previous, current)
            let persistentLocal = persistentDetailChange(
                frames: frames,
                pairResiduals: detailPairResiduals,
                boundaryIndex: frameIndex
            )
            let persistentStructural = persistentSpatialChange(
                frames: frames,
                boundaryIndex: frameIndex
            )
            let persistentAppearance = persistentGlobalAppearanceChange(
                frames: frames,
                boundaryIndex: frameIndex
            )
            let persistentFace = persistentFaceChange(
                frames: frames,
                pairResiduals: facePairResiduals,
                boundaryIndex: frameIndex
            )
            let skin = Double(abs(previous.centralSkinRatio - current.centralSkinRatio))
            let denseFlow = if let edgeFlowEvidence,
                               edgeFlowEvidence.indices.contains(frameIndex - 1) {
                edgeFlowEvidence[frameIndex - 1]
            } else {
                DenseEdgeFlowEvidence.zero
            }

            // Level-scaled verification features deliberately do not alter
            // classification. They consume additional cold work, while the
            // canonical fixed lattice keeps every lower-level result stable.
            let hard = canonicalHardScore(previous: previous, current: current)
            // Structural cuts are evaluated after a robust global translation
            // and gain/offset fit. A flash or exposure ramp is therefore cheap
            // to explain, while layout and viewpoint changes retain residual
            // spatial evidence.
            let structural = clamp(photometricResidual)
            // Static local edits must remain visible on both sides of the
            // boundary. Pair-only detail peaks are deliberately excluded here:
            // they also fire on ordinary walking, camera shake and continuous
            // face motion and belong to the temporal-innovation cascade below.
            let localChange = clamp(
                persistentLocal.score * 0.82 + localPeak * 0.10
                    + photometricResidual * 0.05 + skin * 0.03
            )
            let faceCandidate = clamp(persistentFace.score)
            return CutTransitionMetric(
                frame: current.frame,
                edgeFlowWasIndependentlyNominated:
                    denseFlow.wasIndependentlyNominated,
                edgeFlowNominationMinimumLevel:
                    denseFlow.nominationMinimumLevel,
                edgeFlowTrajectoryContextMinimumLevel:
                    denseFlow.trajectoryContextMinimumLevel,
                hard: hard,
                structural: structural,
                structuralChangedArea: photometricEvidence.changedArea,
                structuralPersistence: persistentStructural.score,
                structuralPersistentArea: persistentStructural.changedArea,
                lowTexturePersistentAppearance: persistentAppearance.score,
                lowTexturePersistentArea: persistentAppearance.changedArea,
                localChange: localChange,
                motionJump: max(detailPeak * 0.55, subjectChange),
                faceCandidate: faceCandidate,
                detailPair: detailPeak,
                detailInnovation: 0,
                detailBoundaryAgreement: persistentLocal.boundaryAgreement,
                persistentChange: persistentLocal.score,
                detailChangedArea: persistentLocal.changedArea,
                detailStateMean: persistentLocal.meanResidual,
                subjectGeometry: subjectChange,
                facePair: faceDetail,
                facePairInnovation: 0,
                faceStateChange: persistentFace.score,
                faceChangedArea: persistentFace.changedArea,
                faceStateMean: persistentFace.meanResidual,
                faceAlignmentShift: persistentFace.alignmentShift,
                edgeFlowDiscontinuity: Double(denseFlow.discontinuityScore),
                edgeFlowWarpFailure: Double(denseFlow.edgeWarpFailure),
                edgeFlowBadTileFraction: Double(denseFlow.badTileFraction),
                edgeFlowTemporalInnovationSupport: Double(
                    denseFlow.flowTemporalInnovationSupport
                ),
                edgeFlowTemporalInnovationTileCoverage: Double(
                    denseFlow.flowTemporalInnovationTileCoverage
                ),
                edgeFlowGlobalVectorDelta: Double(denseFlow.globalVectorDelta),
                edgeFlowGlobalVectorX: Double(denseFlow.globalVectorX),
                edgeFlowGlobalVectorY: Double(denseFlow.globalVectorY),
                edgeFlowSpatialTileCoverage: Double(
                    denseFlow.flowSpatialTileCoverage
                ),
                edgeFlowPriorContextGlobalVectorX: Double(
                    denseFlow.priorContextGlobalVectorX
                ),
                edgeFlowPriorContextGlobalVectorY: Double(
                    denseFlow.priorContextGlobalVectorY
                ),
                edgeFlowPriorContextSpatialTileCoverage: Double(
                    denseFlow.priorContextSpatialTileCoverage
                ),
                edgeFlowPriorContextTopologyScore: Double(
                    denseFlow.priorContextTopologyScore
                ),
                edgeFlowHasPriorContextTopology:
                    denseFlow.hasPriorContextTopology,
                edgeFlowTileGrid: denseFlow.flowTileGrid,
                edgeFlowPriorContextTileGrid:
                    denseFlow.priorContextFlowTileGrid,
                edgeFlowAffineSummary: denseFlow.flowAffineSummary,
                edgeFlowPriorContextAffineSummary:
                    denseFlow.priorContextFlowAffineSummary,
                edgeFlowTrajectoryImpulseScore: 0,
                edgeFlowTrajectoryPeriodicMotionFit: 0,
                edgeFlowEffectiveTrajectoryImpulseScore: 0,
                edgeFlowTrajectoryConsensusScore: 0,
                edgeFlowTrajectoryConsensusCoverage: 0,
                edgeFlowAffineImpulseScore: 0,
                cheapEdgeWarpFailure: Double(denseFlow.cheapEdgeWarpFailure),
                cheapChangedTileFraction: Double(
                    denseFlow.cheapChangedTileFraction
                ),
                cheapEdgeSupport: Double(denseFlow.cheapEdgeSupport),
                edgeFlowSupport: Double(denseFlow.edgeSupport),
                edgeFlowRegionalDiscontinuity: 0,
                edgeFlowRegionalWarpFailure: Double(denseFlow.regionalEdgeWarpFailure),
                edgeFlowRegionalTemporalInnovationSupport: Double(
                    denseFlow.regionalFlowTemporalInnovationSupport
                ),
                edgeFlowRegionalSupport: Double(denseFlow.regionalEdgeSupport),
                edgeFlowRegionalCoverage: Double(denseFlow.regionalCoverage),
                edgeFlowRegionalTopologySupport: Double(
                    denseFlow.regionalTopologyEdgeSupport
                ),
                edgeFlowRegionalTopologyCoverage: Double(
                    denseFlow.regionalTopologyCoverage
                ),
                edgeFlowRegionalTopologyTurnover: Double(
                    denseFlow.regionalTopologyTurnover
                ),
                edgeFlowRegionalTrajectorySupport: Double(
                    denseFlow.regionalTrajectoryEdgeSupport
                ),
                edgeFlowRegionalTrajectoryCoverage: Double(
                    denseFlow.regionalTrajectoryCoverage
                ),
                edgeFlowRegionalTrajectoryTurnover: Double(
                    denseFlow.regionalTrajectoryTurnover
                ),
                edgeFlowRegionalImpulseScore: 0,
                edgeFlowTrajectoryStrideMedian: Double(denseFlow.trajectoryStrideMedian),
                edgeFlowTrajectoryStrideMAD: Double(denseFlow.trajectoryStrideMAD),
                edgeFlowTrajectoryStrideCoverage: Double(denseFlow.trajectoryStrideCoverage),
                edgeFlowMedianMagnitude: Double(denseFlow.flowMedianMagnitude),
                edgeFlowMagnitudeMAD: Double(denseFlow.flowMagnitudeMAD),
                edgeFlowMagnitudeStrideRatio: 0,
                edgeFlowImpulseScore: 0,
                edgeFlowBirth: Double(denseFlow.edgeBirth),
                edgeFlowDeath: Double(denseFlow.edgeDeath),
                edgeFlowTurnoverCoverage: Double(denseFlow.edgeTurnoverCoverage)
            )
        }
    }

    private static func enrichTemporalScores(
        _ metrics: inout [CutTransitionMetric],
        edgeFlowWasEvaluated: [Bool],
        cancellationToken: CutAnalysisCancellationToken?
    ) throws {
        guard !metrics.isEmpty else { return }
        let original = metrics
        let rawEdgeFlowTrajectories = try original.indices.map { index in
            if index.isMultiple(of: 120) {
                try cancellationToken?.throwIfCancelled()
            }
            return primaryEdgeFlowTrajectoryImpulseEvidence(
                at: index,
                metrics: original,
                wasEvaluated: edgeFlowWasEvaluated
            )
        }
        let edgeFlowDiscontinuities = try original.indices.map { index in
            if index.isMultiple(of: 120) {
                try cancellationToken?.throwIfCancelled()
            }
            return primaryEdgeFlowDiscontinuity(
                at: index,
                metrics: original,
                wasEvaluated: edgeFlowWasEvaluated
            )
        }
        let baseTrajectoryPeriodicMotionFits = try rawEdgeFlowTrajectories.indices.map { index in
            if index.isMultiple(of: 120) {
                try cancellationToken?.throwIfCancelled()
            }
            return trajectoryPeriodicMotionFit(
                at: index,
                evidence: rawEdgeFlowTrajectories,
                metrics: original,
                topologyVerdicts: edgeFlowDiscontinuities
            )
        }
        let trajectoryCadenceExtensionFits = try trajectoryCadenceRunExtensionFits(
            baseFits: baseTrajectoryPeriodicMotionFits,
            evidence: rawEdgeFlowTrajectories,
            metrics: original,
            topologyVerdicts: edgeFlowDiscontinuities,
            cancellationToken: cancellationToken
        )
        let trajectoryTrackedMotionBurstFits = try trajectoryTrackedMotionBurstFits(
            baseFits: baseTrajectoryPeriodicMotionFits,
            evidence: rawEdgeFlowTrajectories,
            metrics: original,
            topologyVerdicts: edgeFlowDiscontinuities,
            cancellationToken: cancellationToken
        )
        let trajectoryPeriodicMotionFits = rawEdgeFlowTrajectories.indices.map {
            max(
                baseTrajectoryPeriodicMotionFits[$0],
                max(
                    trajectoryCadenceExtensionFits[$0],
                    trajectoryTrackedMotionBurstFits[$0]
                )
            )
        }
        for index in metrics.indices {
            if index.isMultiple(of: 120) {
                try cancellationToken?.throwIfCancelled()
            }
            let motion = temporalInnovation(
                at: index,
                metrics: original,
                value: { $0.motionJump }
            )
            let face = temporalInnovation(
                at: index,
                metrics: original,
                value: { $0.faceCandidate }
            )
            let detail = temporalInnovation(
                at: index,
                metrics: original,
                value: { $0.detailPair }
            )
            let facePair = temporalInnovation(
                at: index,
                metrics: original,
                value: { $0.facePair }
            )
            let edgeFlowDiscontinuity = edgeFlowDiscontinuities[index]
            let edgeFlowRegionalDiscontinuity = primaryRegionalEdgeFlowDiscontinuity(
                at: index,
                metrics: original,
                wasEvaluated: edgeFlowWasEvaluated
            )
            let edgeFlowImpulseScore = primaryEdgeFlowImpulseScore(
                at: index,
                metrics: original,
                wasEvaluated: edgeFlowWasEvaluated
            )
            let edgeFlowTrajectory = rawEdgeFlowTrajectories[index]
            let edgeFlowTrajectoryPeriodicMotionFit =
                trajectoryPeriodicMotionFits[index]
            let edgeFlowEffectiveTrajectoryImpulseScore =
                original[index].edgeFlowWasIndependentlyNominated
                    && edgeFlowTrajectoryPeriodicMotionFit == 0
                    ? edgeFlowTrajectory.score
                    : 0
            let edgeFlowRegionalImpulseScore = primaryRegionalEdgeFlowImpulseScore(
                at: index,
                metrics: original,
                wasEvaluated: edgeFlowWasEvaluated
            )
            let edgeFlowMagnitudeStrideRatio = edgeFlowMagnitudeStrideRatio(
                at: index,
                metrics: original,
                wasEvaluated: edgeFlowWasEvaluated
            )

            // Absolute innovation, rather than a pure ratio, prevents codec
            // noise over a nearly static frame from becoming a high score.
            // Global scene motion is already represented by the structural
            // cascade, so attenuate temporal candidates as its scope grows.
            let globalMotionPenalty = clamp(1 - original[index].structural / 0.018)
            let faceGlobalPenalty = clamp(1 - original[index].structural / 0.006)
            let motionScore = clamp(motion * 18 * globalMotionPenalty)
            let faceScore = clamp(face * 9 * faceGlobalPenalty)
            metrics[index] = CutTransitionMetric(
                frame: original[index].frame,
                edgeFlowWasIndependentlyNominated:
                    original[index].edgeFlowWasIndependentlyNominated,
                edgeFlowNominationMinimumLevel:
                    original[index].edgeFlowNominationMinimumLevel,
                edgeFlowTrajectoryContextMinimumLevel:
                    original[index].edgeFlowTrajectoryContextMinimumLevel,
                hard: original[index].hard,
                structural: original[index].structural,
                structuralChangedArea: original[index].structuralChangedArea,
                structuralPersistence: original[index].structuralPersistence,
                structuralPersistentArea: original[index].structuralPersistentArea,
                lowTexturePersistentAppearance:
                    original[index].lowTexturePersistentAppearance,
                lowTexturePersistentArea:
                    original[index].lowTexturePersistentArea,
                localChange: original[index].localChange,
                motionJump: motionScore,
                faceCandidate: faceScore,
                detailPair: original[index].detailPair,
                detailInnovation: detail,
                detailBoundaryAgreement: original[index].detailBoundaryAgreement,
                persistentChange: original[index].persistentChange,
                detailChangedArea: original[index].detailChangedArea,
                detailStateMean: original[index].detailStateMean,
                subjectGeometry: original[index].subjectGeometry,
                facePair: original[index].facePair,
                facePairInnovation: facePair,
                faceStateChange: original[index].faceStateChange,
                faceChangedArea: original[index].faceChangedArea,
                faceStateMean: original[index].faceStateMean,
                faceAlignmentShift: original[index].faceAlignmentShift,
                edgeFlowDiscontinuity: edgeFlowDiscontinuity,
                edgeFlowWarpFailure: original[index].edgeFlowWarpFailure,
                edgeFlowBadTileFraction: original[index].edgeFlowBadTileFraction,
                edgeFlowTemporalInnovationSupport: original[index].edgeFlowTemporalInnovationSupport,
                edgeFlowTemporalInnovationTileCoverage:
                    original[index].edgeFlowTemporalInnovationTileCoverage,
                edgeFlowGlobalVectorDelta: original[index].edgeFlowGlobalVectorDelta,
                edgeFlowGlobalVectorX: original[index].edgeFlowGlobalVectorX,
                edgeFlowGlobalVectorY: original[index].edgeFlowGlobalVectorY,
                edgeFlowSpatialTileCoverage:
                    original[index].edgeFlowSpatialTileCoverage,
                edgeFlowPriorContextGlobalVectorX:
                    original[index].edgeFlowPriorContextGlobalVectorX,
                edgeFlowPriorContextGlobalVectorY:
                    original[index].edgeFlowPriorContextGlobalVectorY,
                edgeFlowPriorContextSpatialTileCoverage:
                    original[index].edgeFlowPriorContextSpatialTileCoverage,
                edgeFlowPriorContextTopologyScore:
                    original[index].edgeFlowPriorContextTopologyScore,
                edgeFlowHasPriorContextTopology:
                    original[index].edgeFlowHasPriorContextTopology,
                edgeFlowTileGrid: original[index].edgeFlowTileGrid,
                edgeFlowPriorContextTileGrid:
                    original[index].edgeFlowPriorContextTileGrid,
                edgeFlowAffineSummary: original[index].edgeFlowAffineSummary,
                edgeFlowPriorContextAffineSummary:
                    original[index].edgeFlowPriorContextAffineSummary,
                edgeFlowTrajectoryImpulseScore: edgeFlowTrajectory.score,
                edgeFlowTrajectoryPeriodicMotionFit:
                    edgeFlowTrajectoryPeriodicMotionFit,
                edgeFlowEffectiveTrajectoryImpulseScore:
                    edgeFlowEffectiveTrajectoryImpulseScore,
                edgeFlowTrajectoryConsensusScore:
                    edgeFlowTrajectory.consensusScore,
                edgeFlowTrajectoryConsensusCoverage:
                    edgeFlowTrajectory.consensusCoverage,
                edgeFlowAffineImpulseScore: edgeFlowTrajectory.affineScore,
                cheapEdgeWarpFailure: original[index].cheapEdgeWarpFailure,
                cheapChangedTileFraction:
                    original[index].cheapChangedTileFraction,
                cheapEdgeSupport: original[index].cheapEdgeSupport,
                edgeFlowSupport: original[index].edgeFlowSupport,
                edgeFlowRegionalDiscontinuity: edgeFlowRegionalDiscontinuity,
                edgeFlowRegionalWarpFailure: original[index].edgeFlowRegionalWarpFailure,
                edgeFlowRegionalTemporalInnovationSupport:
                    original[index].edgeFlowRegionalTemporalInnovationSupport,
                edgeFlowRegionalSupport: original[index].edgeFlowRegionalSupport,
                edgeFlowRegionalCoverage: original[index].edgeFlowRegionalCoverage,
                edgeFlowRegionalTopologySupport:
                    original[index].edgeFlowRegionalTopologySupport,
                edgeFlowRegionalTopologyCoverage:
                    original[index].edgeFlowRegionalTopologyCoverage,
                edgeFlowRegionalTopologyTurnover:
                    original[index].edgeFlowRegionalTopologyTurnover,
                edgeFlowRegionalTrajectorySupport:
                    original[index].edgeFlowRegionalTrajectorySupport,
                edgeFlowRegionalTrajectoryCoverage:
                    original[index].edgeFlowRegionalTrajectoryCoverage,
                edgeFlowRegionalTrajectoryTurnover:
                    original[index].edgeFlowRegionalTrajectoryTurnover,
                edgeFlowRegionalImpulseScore: edgeFlowRegionalImpulseScore,
                edgeFlowTrajectoryStrideMedian:
                    original[index].edgeFlowTrajectoryStrideMedian,
                edgeFlowTrajectoryStrideMAD: original[index].edgeFlowTrajectoryStrideMAD,
                edgeFlowTrajectoryStrideCoverage:
                    original[index].edgeFlowTrajectoryStrideCoverage,
                edgeFlowMedianMagnitude: original[index].edgeFlowMedianMagnitude,
                edgeFlowMagnitudeMAD: original[index].edgeFlowMagnitudeMAD,
                edgeFlowMagnitudeStrideRatio: edgeFlowMagnitudeStrideRatio,
                edgeFlowImpulseScore: edgeFlowImpulseScore,
                edgeFlowBirth: original[index].edgeFlowBirth,
                edgeFlowDeath: original[index].edgeFlowDeath,
                edgeFlowTurnoverCoverage: original[index].edgeFlowTurnoverCoverage
            )
        }
    }

    private static func temporalInnovation(
        at index: Int,
        metrics: [CutTransitionMetric],
        value: (CutTransitionMetric) -> Double
    ) -> Double {
        let current = value(metrics[index])
        let lower = max(0, index - 8)
        let upper = min(metrics.count - 1, index + 8)
        let neighborhood = (lower ... upper).compactMap { neighbor -> Double? in
            abs(neighbor - index) > 1 ? value(metrics[neighbor]) : nil
        }.sorted()
        let upperQuartile = neighborhood.isEmpty
            ? 0
            : neighborhood[min(neighborhood.count - 1, neighborhood.count * 3 / 4)]
        let adjacent = (
            value(metrics[max(0, index - 1)])
                + value(metrics[min(metrics.count - 1, index + 1)])
        ) * 0.5
        // A single edited transition may leak into an adjacent decoded frame,
        // hence the 0.72 allowance. Smooth motion remains close to both the
        // local upper quartile and the adjacent-frame magnitude.
        let expected = max(upperQuartile, adjacent * 0.72)
        return max(0, current - expected)
    }

    /// A hard topology break must exceed the fixed physical band and collapse
    /// on the immediately forced post pair. This local three-pair context is
    /// independent of how many other pairs a sensitivity level evaluated, so
    /// fast continuous camera motion cannot raise a level-dependent baseline.
    private static func primaryEdgeFlowDiscontinuity(
        at index: Int,
        metrics: [CutTransitionMetric],
        wasEvaluated: [Bool]
    ) -> Double {
        guard metrics.indices.contains(index),
              wasEvaluated.indices.contains(index),
              wasEvaluated[index],
              metrics[index].edgeFlowSupport
                >= Double(DenseEdgeFlowAnalyzer.minimumEdgeSupport) else {
            return 0
        }
        let topology = edgeFlowTopologyScore(metrics[index])
        guard topology >= minimumTopologyCandidateScore else { return 0 }
        if metrics.indices.contains(index + 1),
           wasEvaluated.indices.contains(index + 1),
           wasEvaluated[index + 1] {
            let postTopology = edgeFlowTopologyScore(metrics[index + 1])
            let postCollapsed = topology - postTopology
                    >= topologyPostCollapseDelta
                && topology >= max(
                    minimumTopologyCandidateScore,
                    postTopology * topologyPostCollapseRatio
                )
            guard postCollapsed else { return 0 }
        } else {
            // Production nominations always publish the forced post context.
            // The terminal pair and older/shared prepared caches have no post.
            // Only an unequivocal >=2.0 topology break is one-sided evidence;
            // trajectory-only last-frame motion remains conservatively absent.
            guard topology >= minimumTopologyScoreWithoutPost else { return 0 }
        }

        let preTopology: Double
        if metrics.indices.contains(index - 1), wasEvaluated[index - 1] {
            preTopology = edgeFlowTopologyScore(metrics[index - 1])
        } else if metrics[index].edgeFlowHasPriorContextTopology {
            preTopology = metrics[index].edgeFlowPriorContextTopologyScore
        } else {
            preTopology = 0
        }
        // A one-frame flash produces two companion impulses: the entry fails
        // post collapse, and the exit is rejected by its comparable pre pulse.
        let isPulseRebound = preTopology >= minimumTopologyCandidateScore
            && preTopology >= topology * 0.85
        return isPulseRebound ? 0 : 1
    }

    struct FlowTrajectoryMotionSignature {
        let translationX: Double
        let translationY: Double
        let horizontalX: Double
        let horizontalY: Double
        let verticalX: Double
        let verticalY: Double

        static let zero = Self(
            translationX: 0,
            translationY: 0,
            horizontalX: 0,
            horizontalY: 0,
            verticalX: 0,
            verticalY: 0
        )

        var normSquared: Double {
            translationX * translationX + translationY * translationY
                + horizontalX * horizontalX + horizontalY * horizontalY
                + verticalX * verticalX + verticalY * verticalY
        }

        func dot(_ other: Self) -> Double {
            translationX * other.translationX
                + translationY * other.translationY
                + horizontalX * other.horizontalX
                + horizontalY * other.horizontalY
                + verticalX * other.verticalX
                + verticalY * other.verticalY
        }
    }

    struct FlowTrajectoryImpulseEvidence {
        let score: Double
        let consensusScore: Double
        let consensusCoverage: Double
        let affineScore: Double
        let motionSignature: FlowTrajectoryMotionSignature

        static let zero = Self(
            score: 0,
            consensusScore: 0,
            consensusCoverage: 0,
            affineScore: 0,
            motionSignature: .zero
        )
    }

    /// Measures a one-pair outlier in signed edge-supported flow. The global
    /// translation and robust affine parameters provide a physical displacement
    /// score, while the same-tile residual cutoff proves that at least half of
    /// the 16x9 lattice changed trajectory together. Local foreground motion
    /// therefore cannot masquerade as a whole-field edit, and zoom/rotation do
    /// not disappear when their opposite vectors cancel in the global median.
    private static func primaryEdgeFlowTrajectoryImpulseEvidence(
        at index: Int,
        metrics: [CutTransitionMetric],
        wasEvaluated: [Bool]
    ) -> FlowTrajectoryImpulseEvidence {
        guard metrics.indices.contains(index - 1),
              metrics.indices.contains(index + 1),
              wasEvaluated.indices.contains(index + 1),
              wasEvaluated[index],
              wasEvaluated[index + 1] else {
            return .zero
        }
        let current = metrics[index]
        let post = metrics[index + 1]
        guard current.edgeFlowSpatialTileCoverage
                >= minimumTrajectorySpatialCoverage,
              post.edgeFlowSpatialTileCoverage
                >= minimumTrajectorySpatialCoverage else {
            return .zero
        }

        let preVector: SIMD2<Double>
        let preTileGrid: DenseFlowTileGrid
        let preAffine: DenseFlowAffineSummary
        let preCoverage: Double
        if wasEvaluated[index - 1],
           metrics[index - 1].edgeFlowSpatialTileCoverage
            >= minimumTrajectorySpatialCoverage {
            preVector = SIMD2(
                metrics[index - 1].edgeFlowGlobalVectorX,
                metrics[index - 1].edgeFlowGlobalVectorY
            )
            preTileGrid = metrics[index - 1].edgeFlowTileGrid
            preAffine = metrics[index - 1].edgeFlowAffineSummary
            preCoverage = metrics[index - 1].edgeFlowSpatialTileCoverage
        } else if current.edgeFlowPriorContextSpatialTileCoverage
                    >= minimumTrajectorySpatialCoverage {
            preVector = SIMD2(
                current.edgeFlowPriorContextGlobalVectorX,
                current.edgeFlowPriorContextGlobalVectorY
            )
            preTileGrid = current.edgeFlowPriorContextTileGrid
            preAffine = current.edgeFlowPriorContextAffineSummary
            preCoverage = current.edgeFlowPriorContextSpatialTileCoverage
        } else {
            return .zero
        }
        guard preCoverage >= minimumTrajectorySpatialCoverage else { return .zero }

        let currentVector = SIMD2(
            current.edgeFlowGlobalVectorX,
            current.edgeFlowGlobalVectorY
        )
        let postVector = SIMD2(
            post.edgeFlowGlobalVectorX,
            post.edgeFlowGlobalVectorY
        )
        let midpoint = (preVector + postVector) * 0.5
        let residualVector = currentVector - midpoint
        let plateauVector = postVector - preVector
        let residual = hypot(residualVector.x, residualVector.y)
        let plateau = hypot(plateauVector.x, plateauVector.y)
        let globalScore = max(0, residual - 0.5 * plateau)
        let motionSignature = FlowTrajectoryMotionSignature(
            translationX: residualVector.x,
            translationY: residualVector.y,
            horizontalX: Double(current.edgeFlowAffineSummary.horizontalX)
                - (Double(preAffine.horizontalX)
                    + Double(post.edgeFlowAffineSummary.horizontalX)) * 0.5,
            horizontalY: Double(current.edgeFlowAffineSummary.horizontalY)
                - (Double(preAffine.horizontalY)
                    + Double(post.edgeFlowAffineSummary.horizontalY)) * 0.5,
            verticalX: Double(current.edgeFlowAffineSummary.verticalX)
                - (Double(preAffine.verticalX)
                    + Double(post.edgeFlowAffineSummary.verticalX)) * 0.5,
            verticalY: Double(current.edgeFlowAffineSummary.verticalY)
                - (Double(preAffine.verticalY)
                    + Double(post.edgeFlowAffineSummary.verticalY)) * 0.5
        )
        let affineScore = affineTrajectoryImpulse(
            pre: preAffine,
            current: current.edgeFlowAffineSummary,
            post: post.edgeFlowAffineSummary
        )

        let grids = [
            preTileGrid,
            current.edgeFlowTileGrid,
            post.edgeFlowTileGrid,
        ]
        let activeTileCount = grids.map(\.activeTileCount).max() ?? 0
        guard activeTileCount > 0 else { return .zero }
        var tileScores: [Double] = []
        tileScores.reserveCapacity(DenseFlowTileGrid.tileCount)
        for tile in 0 ..< DenseFlowTileGrid.tileCount {
            guard let pre = preTileGrid.vector(at: tile),
                  let current = current.edgeFlowTileGrid.vector(at: tile),
                  let post = post.edgeFlowTileGrid.vector(at: tile) else {
                continue
            }
            let tileResidual = hypot(
                current.x - (pre.x + post.x) * 0.5,
                current.y - (pre.y + post.y) * 0.5
            )
            let tilePlateau = hypot(post.x - pre.x, post.y - pre.y)
            tileScores.append(max(0, tileResidual - 0.5 * tilePlateau))
        }
        let requiredConsensusTiles = Int(
            ceil(Double(activeTileCount) * minimumTrajectorySpatialCoverage)
        )
        let plusTenConsensusCount = tileScores.filter {
            $0 >= trajectoryThresholdAtPlusTen
        }.count
        let consensusCoverage = Double(plusTenConsensusCount)
            / Double(activeTileCount)
        guard tileScores.count >= requiredConsensusTiles else {
            return FlowTrajectoryImpulseEvidence(
                score: 0,
                consensusScore: 0,
                consensusCoverage: consensusCoverage,
                affineScore: affineScore,
                motionSignature: motionSignature
            )
        }
        tileScores.sort(by: >)
        let consensusScore = tileScores[requiredConsensusTiles - 1]
        let modelScore = max(globalScore, affineScore)
        return FlowTrajectoryImpulseEvidence(
            score: min(modelScore, consensusScore),
            consensusScore: consensusScore,
            consensusCoverage: consensusCoverage,
            affineScore: affineScore,
            motionSignature: motionSignature
        )
    }

    /// Returns a non-zero fit only when the signed translation/affine residual
    /// participates in a repeated physical motion trajectory. The comparison
    /// set is fixed by the candidate's minimum nomination band, so preparing a
    /// more sensitive cold cache cannot add context that changes an earlier
    /// verdict. Two nearby impulses alone never form a cadence model.
    private static func trajectoryPeriodicMotionFit(
        at index: Int,
        evidence: [FlowTrajectoryImpulseEvidence],
        metrics: [CutTransitionMetric],
        topologyVerdicts: [Double]
    ) -> Double {
        guard evidence.indices.contains(index),
              metrics.indices.contains(index),
              topologyVerdicts.indices.contains(index),
              metrics[index].edgeFlowWasIndependentlyNominated,
              evidence[index].score >= trajectoryThresholdAtPlusTen,
              signatureNorm(evidence[index].motionSignature) > 1e-9,
              !hasIndependentTrajectoryCutCorroboration(
                  metric: metrics[index],
                  topologyVerdict: topologyVerdicts[index]
              ) else {
            return 0
        }

        let nominationBand = metrics[index].edgeFlowNominationMinimumLevel
        func isEligible(_ candidate: Int) -> Bool {
            evidence.indices.contains(candidate)
                && metrics[candidate].edgeFlowTrajectoryContextMinimumLevel
                    <= nominationBand
                && evidence[candidate].score >= trajectoryThresholdAtPlusTen
                && signatureNorm(evidence[candidate].motionSignature) > 1e-9
                && topologyVerdicts.indices.contains(candidate)
                && !hasIndependentTrajectoryCutCorroboration(
                    metric: metrics[candidate],
                    topologyVerdict: topologyVerdicts[candidate]
                )
        }

        func fit(first: Int, middle: Int, last: Int) -> Double {
            guard isEligible(first), isEligible(middle), isEligible(last) else {
                return 0
            }
            let outerSimilarity = signatureCosineSimilarity(
                evidence[first].motionSignature,
                evidence[last].motionSignature
            )
            let middleToFirst = signatureCosineSimilarity(
                evidence[middle].motionSignature,
                evidence[first].motionSignature
            )
            let middleToLast = signatureCosineSimilarity(
                evidence[middle].motionSignature,
                evidence[last].motionSignature
            )
            let repeatedPulse = outerSimilarity >= trajectorySignatureSimilarity
                && middleToFirst >= trajectorySignatureSimilarity
                && middleToLast >= trajectorySignatureSimilarity
            if repeatedPulse {
                return min(1, max(outerSimilarity, 0))
            }
            // A camera cadence can alternate acceleration direction on every
            // phase. Three equally spaced phases are sufficient only when the
            // period is at least two transitions; period-one rebound remains
            // governed by the stricter four-phase model below so two genuine
            // nearby edits cannot suppress one another.
            let alternatingPulse = middle - first >= 2
                && last - middle >= 2
                && outerSimilarity >= trajectorySignatureSimilarity
                && middleToFirst <= -trajectorySignatureSimilarity
                && middleToLast <= -trajectorySignatureSimilarity
            if alternatingPulse {
                return min(1, max(outerSimilarity, 0))
            }
            return 0
        }

        // Two true cuts two frames apart create a synthetic opposite residual
        // between them. Remove only that rebound; the two outer impulses remain
        // independent exact-frame candidates.
        let reboundFit = fitTrajectoryRebound(
            at: index,
            evidence: evidence,
            isEligible: isEligible
        )
        if reboundFit > 0 { return reboundFit }

        for firstPeriod in 1 ... maximumTrajectoryCadencePeriod {
            for secondPeriod in max(1, firstPeriod - 1)
                ... min(maximumTrajectoryCadencePeriod, firstPeriod + 1) {
                let centeredFit = fit(
                    first: index - firstPeriod,
                    middle: index,
                    last: index + secondPeriod
                )
                if centeredFit > 0 { return centeredFit }

                let leadingFit = fit(
                    first: index,
                    middle: index + firstPeriod,
                    last: index + firstPeriod + secondPeriod
                )
                if leadingFit > 0 { return leadingFit }

                let trailingFit = fit(
                    first: index - firstPeriod - secondPeriod,
                    middle: index - secondPeriod,
                    last: index
                )
                if trailingFit > 0 { return trailingFit }
            }
        }
        // Oscillatory acceleration needs a fourth alternating phase before it
        // is considered an established motion model. This distinguishes a
        // continuous cadence from the three residuals produced by two real
        // cuts only two frames apart.
        for firstPeriod in 1 ... maximumTrajectoryCadencePeriod {
            for secondPeriod in max(1, firstPeriod - 1)
                ... min(maximumTrajectoryCadencePeriod, firstPeriod + 1) {
                for thirdPeriod in max(1, secondPeriod - 1)
                ... min(maximumTrajectoryCadencePeriod, secondPeriod + 1) {
                    guard firstPeriod + secondPeriod + thirdPeriod <= 18 else {
                        continue
                    }
                    let starts = [
                        index,
                        index - firstPeriod,
                        index - firstPeriod - secondPeriod,
                        index - firstPeriod - secondPeriod - thirdPeriod,
                    ]
                    for first in starts {
                        let frames = [
                            first,
                            first + firstPeriod,
                            first + firstPeriod + secondPeriod,
                            first + firstPeriod + secondPeriod + thirdPeriod,
                        ]
                        guard frames.contains(index),
                              frames.allSatisfy(isEligible) else {
                            continue
                        }
                        let firstThird = signatureCosineSimilarity(
                            evidence[frames[0]].motionSignature,
                            evidence[frames[2]].motionSignature
                        )
                        let secondFourth = signatureCosineSimilarity(
                            evidence[frames[1]].motionSignature,
                            evidence[frames[3]].motionSignature
                        )
                        let firstSecond = signatureCosineSimilarity(
                            evidence[frames[0]].motionSignature,
                            evidence[frames[1]].motionSignature
                        )
                        let secondThird = signatureCosineSimilarity(
                            evidence[frames[1]].motionSignature,
                            evidence[frames[2]].motionSignature
                        )
                        let thirdFourth = signatureCosineSimilarity(
                            evidence[frames[2]].motionSignature,
                            evidence[frames[3]].motionSignature
                        )
                        if firstThird >= trajectorySignatureSimilarity,
                           secondFourth >= trajectorySignatureSimilarity,
                           firstSecond <= -trajectorySignatureSimilarity,
                           secondThird <= -trajectorySignatureSimilarity,
                           thirdFourth <= -trajectorySignatureSimilarity {
                            return min(1, min(firstThird, secondFourth))
                        }
                    }
                }
            }
        }
        return 0
    }

    /// Extends established recurrence in one bounded pass per owner band.
    /// Each transition inspects at most nine retained phase signatures, so
    /// unmatched +10 footage remains O(N) instead of rescanning its prefix for
    /// every candidate.
    static func trajectoryCadenceRunExtensionFits(
        baseFits: [Double],
        evidence: [FlowTrajectoryImpulseEvidence],
        metrics: [CutTransitionMetric],
        topologyVerdicts: [Double],
        cancellationToken: CutAnalysisCancellationToken?
    ) throws -> [Double] {
        guard evidence.count == baseFits.count,
              evidence.count == metrics.count,
              evidence.count == topologyVerdicts.count else {
            return Array(repeating: 0, count: evidence.count)
        }
        var fits = Array(repeating: 0.0, count: evidence.count)

        for ownerBand in -10 ... 10 {
            var seedIndices: [Int] = []
            var phaseSignatures: [FlowTrajectoryMotionSignature] = []
            var establishedTail: Int?

            for index in evidence.indices {
                if index.isMultiple(of: 120) {
                    try cancellationToken?.throwIfCancelled()
                }
                let isContextEvent = metrics[index]
                        .edgeFlowTrajectoryContextMinimumLevel <= ownerBand
                    && evidence[index].score >= trajectoryThresholdAtPlusTen
                    && signatureNorm(evidence[index].motionSignature) > 1e-9
                guard isContextEvent else { continue }

                let corroborated = hasIndependentTrajectoryCutCorroboration(
                    metric: metrics[index],
                    topologyVerdict: topologyVerdicts[index]
                )
                let isSeed = baseFits[index] > 0
                    && metrics[index].edgeFlowNominationMinimumLevel <= ownerBand
                    && !corroborated
                if isSeed {
                    if let previous = seedIndices.last,
                       index - previous > maximumTrajectoryCadencePeriod {
                        seedIndices.removeAll(keepingCapacity: true)
                        phaseSignatures.removeAll(keepingCapacity: true)
                        establishedTail = nil
                    }
                    seedIndices.append(index)
                    if seedIndices.count > maximumTrajectoryCadencePeriod {
                        seedIndices.removeFirst(
                            seedIndices.count - maximumTrajectoryCadencePeriod
                        )
                    }
                    if seedIndices.count >= 3 {
                        phaseSignatures = seedIndices.map {
                            evidence[$0].motionSignature
                        }
                        establishedTail = index
                    }
                    continue
                }

                guard let previousAccepted = establishedTail else { continue }
                guard index - previousAccepted <= maximumTrajectoryCadencePeriod,
                      !corroborated else {
                    seedIndices.removeAll(keepingCapacity: true)
                    phaseSignatures.removeAll(keepingCapacity: true)
                    establishedTail = nil
                    continue
                }
                let phaseFit = phaseSignatures.map {
                    signatureCosineSimilarity(
                        evidence[index].motionSignature,
                        $0
                    )
                }.max() ?? 0
                guard phaseFit >= trajectorySignatureSimilarity else {
                    seedIndices.removeAll(keepingCapacity: true)
                    phaseSignatures.removeAll(keepingCapacity: true)
                    establishedTail = nil
                    continue
                }
                establishedTail = index
                if baseFits[index] == 0,
                   metrics[index].edgeFlowWasIndependentlyNominated,
                   metrics[index].edgeFlowNominationMinimumLevel == ownerBand {
                    fits[index] = min(1, phaseFit)
                }
            }
        }
        return fits
    }

    /// Rejects an irregular burst of trackable motion without requiring a
    /// perfectly periodic cadence. If dense flow continues to explain the
    /// regional edges and at least three trajectory impulses occur inside a
    /// short physical window, they describe one continuing camera/object
    /// track rather than three edits. A topology or persistent appearance
    /// break is independent cut evidence and is never removed here.
    static func trajectoryTrackedMotionBurstFits(
        baseFits: [Double],
        evidence: [FlowTrajectoryImpulseEvidence],
        metrics: [CutTransitionMetric],
        topologyVerdicts: [Double],
        cancellationToken: CutAnalysisCancellationToken?
    ) throws -> [Double] {
        guard baseFits.count == evidence.count,
              evidence.count == metrics.count,
              evidence.count == topologyVerdicts.count else {
            return Array(repeating: 0, count: evidence.count)
        }
        var fits = Array(repeating: 0.0, count: evidence.count)

        func isTrackableMotion(_ candidate: Int, ownerBand: Int) -> Bool {
            evidence.indices.contains(candidate)
                && metrics[candidate].edgeFlowTrajectoryContextMinimumLevel
                    <= ownerBand
                && baseFits[candidate] == 0
                && evidence[candidate].score >= trajectoryThresholdAtPlusTen
                && signatureNorm(evidence[candidate].motionSignature) > 1e-9
                && topologyVerdicts[candidate] < 1
                && metrics[candidate].edgeFlowRegionalWarpFailure
                    < Double(DenseEdgeFlowAnalyzer.regionalTopologyFailureThreshold)
                && !hasIndependentTrajectoryCutCorroboration(
                    metric: metrics[candidate],
                    topologyVerdict: topologyVerdicts[candidate]
                )
        }

        for index in evidence.indices {
            if index.isMultiple(of: 120) {
                try cancellationToken?.throwIfCancelled()
            }
            guard metrics[index].edgeFlowWasIndependentlyNominated else { continue }
            let ownerBand = metrics[index].edgeFlowNominationMinimumLevel
            guard isTrackableMotion(index, ownerBand: ownerBand) else { continue }

            let lowerBound = max(0, index - maximumTrackedMotionBurstSpan)
            let upperBound = min(
                evidence.count - 1,
                index + maximumTrackedMotionBurstSpan
            )
            let events = (lowerBound ... upperBound).filter {
                isTrackableMotion($0, ownerBand: ownerBand)
            }
            for start in events.indices {
                var end = start
                while end + 1 < events.count,
                      events[end + 1] - events[start]
                        <= maximumTrackedMotionBurstSpan {
                    end += 1
                }
                guard end - start + 1 >= minimumTrackedMotionBurstEvents,
                      events[start ... end].contains(index) else {
                    continue
                }
                let trackedRun = Array(events[start ... end])
                let hasRapidAdjacentImpulse = zip(
                    trackedRun,
                    trackedRun.dropFirst()
                ).contains {
                    $1 - $0 <= maximumTrackedMotionBurstAdjacentGap
                }
                guard hasRapidAdjacentImpulse else { continue }
                fits[index] = min(
                    1,
                    evidence[index].score / trajectoryThresholdAtPlusTen
                )
                break
            }
        }
        return fits
    }

    private static func hasIndependentTrajectoryCutCorroboration(
        metric: CutTransitionMetric,
        topologyVerdict: Double
    ) -> Bool {
        let primaryFlowUnavailable = metric.edgeFlowSupport
                < Double(DenseEdgeFlowAnalyzer.minimumEdgeSupport)
            && metric.edgeFlowRegionalSupport
                < Double(DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport)
            && metric.edgeFlowSpatialTileCoverage
                < minimumTrajectorySpatialCoverage
            && metric.cheapEdgeSupport < 0.01
        return hasIndependentTrajectoryCutCorroboration(
            topologyVerdict: topologyVerdict,
            hard: metric.hard,
            structural: metric.structural,
            subjectGeometry: metric.subjectGeometry,
            structuralPersistence: metric.structuralPersistence,
            structuralPersistentArea: metric.structuralPersistentArea,
            persistentChange: metric.persistentChange,
            detailBoundaryAgreement: metric.detailBoundaryAgreement,
            lowTexturePersistentAppearance:
                metric.lowTexturePersistentAppearance,
            lowTexturePersistentArea: metric.lowTexturePersistentArea,
            primaryFlowUnavailable: primaryFlowUnavailable
        )
    }

    static func hasIndependentTrajectoryCutCorroboration(
        topologyVerdict: Double,
        hard: Double,
        structural: Double,
        subjectGeometry: Double,
        structuralPersistence: Double,
        structuralPersistentArea: Double,
        persistentChange: Double,
        detailBoundaryAgreement: Double,
        lowTexturePersistentAppearance: Double,
        lowTexturePersistentArea: Double,
        primaryFlowUnavailable: Bool
    ) -> Bool {
        let persistentStructure = structuralPersistence >= 0.02
            && structuralPersistentArea >= 0.06
            && structural >= structuralPersistence * 0.65
        let persistentLocalState = hard < 0.01
            && structural < 0.003
            && subjectGeometry < 0.015
            && persistentChange >= 0.02
            && detailBoundaryAgreement >= 0.55
        let persistentLowTextureAppearance = lowTexturePersistentAppearance
                >= lowTexturePersistentThreshold
            && lowTexturePersistentArea >= lowTexturePersistentAreaThreshold
            && primaryFlowUnavailable
        return topologyVerdict > 0
            || persistentStructure
            || persistentLocalState
            || persistentLowTextureAppearance
    }

    private static func fitTrajectoryRebound(
        at index: Int,
        evidence: [FlowTrajectoryImpulseEvidence],
        isEligible: (Int) -> Bool
    ) -> Double {
        let first = index - 1
        let last = index + 1
        guard isEligible(first), isEligible(last) else { return 0 }
        let outerSimilarity = signatureCosineSimilarity(
            evidence[first].motionSignature,
            evidence[last].motionSignature
        )
        let currentToFirst = signatureCosineSimilarity(
            evidence[index].motionSignature,
            evidence[first].motionSignature
        )
        let currentToLast = signatureCosineSimilarity(
            evidence[index].motionSignature,
            evidence[last].motionSignature
        )
        guard outerSimilarity >= trajectorySignatureSimilarity,
              currentToFirst <= -trajectorySignatureSimilarity,
              currentToLast <= -trajectorySignatureSimilarity else {
            return 0
        }
        return min(1, outerSimilarity)
    }

    private static func signatureNorm(
        _ signature: FlowTrajectoryMotionSignature
    ) -> Double {
        sqrt(signature.normSquared)
    }

    private static func signatureCosineSimilarity(
        _ lhs: FlowTrajectoryMotionSignature,
        _ rhs: FlowTrajectoryMotionSignature
    ) -> Double {
        let lhsNorm = signatureNorm(lhs)
        let rhsNorm = signatureNorm(rhs)
        guard lhsNorm > 1e-9, rhsNorm > 1e-9 else { return 0 }
        return lhs.dot(rhs) / (lhsNorm * rhsNorm)
    }

    private static func affineTrajectoryImpulse(
        pre: DenseFlowAffineSummary,
        current: DenseFlowAffineSummary,
        post: DenseFlowAffineSummary
    ) -> Double {
        var residualEnergy = 0.0
        var plateauEnergy = 0.0
        for row in 0 ..< DenseFlowTileGrid.rows {
            for column in 0 ..< DenseFlowTileGrid.columns {
                let position = SIMD2(
                    (Double(column) + 0.5) * 2
                        / Double(DenseFlowTileGrid.columns) - 1,
                    (Double(row) + 0.5) * 2
                        / Double(DenseFlowTileGrid.rows) - 1
                )
                let preVector = pre.vector(at: position)
                let currentVector = current.vector(at: position)
                let postVector = post.vector(at: position)
                let residual = currentVector - (preVector + postVector) * 0.5
                let plateau = postVector - preVector
                residualEnergy += residual.x * residual.x + residual.y * residual.y
                plateauEnergy += plateau.x * plateau.x + plateau.y * plateau.y
            }
        }
        let count = Double(DenseFlowTileGrid.tileCount)
        return max(
            0,
            sqrt(residualEnergy / count) - 0.5 * sqrt(plateauEnergy / count)
        )
    }

    /// Detects a one-pair whole-field trajectory break relative to the local
    /// flow on both sides. The absolute flow magnitude is not evidence: the
    /// score is the isolated change in flow/edge turnover over its own local
    /// baseline, and both the edge-warp and turnover onsets must peak at the
    /// same exact transition.
    private static func primaryEdgeFlowImpulseScore(
        at index: Int,
        metrics: [CutTransitionMetric],
        wasEvaluated: [Bool]
    ) -> Double {
        guard metrics.indices.contains(index),
              metrics.indices.contains(index - 1),
              metrics.indices.contains(index + 1),
              wasEvaluated.indices.contains(index), wasEvaluated[index],
              metrics[index].edgeFlowSupport
                >= Double(DenseEdgeFlowAnalyzer.minimumEdgeSupport) else {
            return 0
        }
        let neighborIndices = edgeFlowNeighborIndices(
            at: index,
            count: metrics.count,
            wasEvaluated: wasEvaluated
        )
        guard neighborIndices.count >= 2 else { return 0 }

        let current = metrics[index]
        guard current.edgeFlowTurnoverCoverage
                >= max(
                    metrics[index - 1].edgeFlowTurnoverCoverage,
                    metrics[index + 1].edgeFlowTurnoverCoverage
                ),
              current.edgeFlowWarpFailure
                >= max(
                    metrics[index - 1].edgeFlowWarpFailure,
                    metrics[index + 1].edgeFlowWarpFailure
                ) else {
            return 0
        }

        let vectorBaseline = max(
            0.02,
            median(neighborIndices.map { metrics[$0].edgeFlowGlobalVectorDelta })
        )
        let temporalBaseline = max(
            0.02,
            median(
                neighborIndices.map { metrics[$0].edgeFlowTemporalInnovationSupport }
            )
        )
        let turnoverBaseline = median(
            neighborIndices.map { metrics[$0].edgeFlowTurnoverCoverage }
        )
        let trajectoryInnovation = min(
            current.edgeFlowGlobalVectorDelta / vectorBaseline,
            current.edgeFlowTemporalInnovationSupport / temporalBaseline
        )
        let edgeTurnoverInnovation = max(
            0,
            current.edgeFlowTurnoverCoverage - turnoverBaseline
        )
        return trajectoryInnovation * edgeTurnoverInnovation
    }

    /// Local edits and pose jumps occupy too little of the frame for the global
    /// coverage gate. They still require a temporally isolated failure inside
    /// one compact edge-supported tile cluster; legacy face/detail scores only
    /// nominate that region and never create a boundary on their own.
    private static func primaryRegionalEdgeFlowDiscontinuity(
        at index: Int,
        metrics: [CutTransitionMetric],
        wasEvaluated: [Bool]
    ) -> Double {
        let metric = metrics[index]
        guard wasEvaluated.indices.contains(index), wasEvaluated[index] else {
            return 0
        }
        let topology = metric.edgeFlowRegionalWarpFailure
            / Double(DenseEdgeFlowAnalyzer.regionalTopologyFailureThreshold)
        let trajectory = metric.edgeFlowRegionalTemporalInnovationSupport
            / Double(DenseEdgeFlowAnalyzer.regionalTemporalSupportThreshold)
        let cheapIsolation = cheapEdgeIsolated(
            at: index,
            metrics: metrics
        )
        let topologyBreak = metric.edgeFlowRegionalTopologySupport
                >= Double(DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport)
            && metric.edgeFlowRegionalTopologyCoverage
                >= Double(DenseEdgeFlowAnalyzer.minimumRegionalCoverage)
            && topology >= 1
            && cheapIsolation
        let trajectoryBreak = metric.edgeFlowRegionalTrajectorySupport
                >= Double(DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport)
            && metric.edgeFlowRegionalTrajectoryCoverage
                >= Double(DenseEdgeFlowAnalyzer.minimumRegionalCoverage)
            && trajectory >= 1
            && cheapIsolation
        return topologyBreak || trajectoryBreak ? 1 : 0
    }

    private static func primaryRegionalEdgeFlowImpulseScore(
        at index: Int,
        metrics: [CutTransitionMetric],
        wasEvaluated: [Bool]
    ) -> Double {
        guard metrics.indices.contains(index),
              wasEvaluated.indices.contains(index), wasEvaluated[index] else {
            return 0
        }
        let current = metrics[index]
        guard current.edgeFlowRegionalTrajectorySupport
                >= Double(DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport),
              current.edgeFlowRegionalTrajectoryCoverage
                >= Double(DenseEdgeFlowAnalyzer.minimumRegionalCoverage),
              cheapEdgeIsolated(at: index, metrics: metrics) else {
            return 0
        }
        return current.edgeFlowRegionalTemporalInnovationSupport
            / Double(DenseEdgeFlowAnalyzer.regionalTemporalSupportThreshold)
            * current.edgeFlowRegionalTrajectoryTurnover
    }

    private static func edgeFlowMagnitudeStrideRatio(
        at index: Int,
        metrics: [CutTransitionMetric],
        wasEvaluated: [Bool]
    ) -> Double {
        guard metrics.indices.contains(index),
              wasEvaluated.indices.contains(index), wasEvaluated[index] else {
            return 0
        }
        let neighborIndices = edgeFlowNeighborIndices(
            at: index,
            count: metrics.count,
            wasEvaluated: wasEvaluated
        )
        guard neighborIndices.count >= 2 else { return 0 }
        let baseline = median(neighborIndices.map { metrics[$0].edgeFlowMedianMagnitude })
        guard baseline >= 0.10 else { return 0 }
        return metrics[index].edgeFlowMedianMagnitude / baseline
    }

    private static func edgeFlowTopologyScore(_ metric: CutTransitionMetric) -> Double {
        min(
            metric.edgeFlowWarpFailure / Double(DenseEdgeFlowAnalyzer.topologyFailureThreshold),
            metric.edgeFlowBadTileFraction / Double(DenseEdgeFlowAnalyzer.topologyTileThreshold)
        )
    }

    private static func edgeFlowTrajectoryScore(_ metric: CutTransitionMetric) -> Double {
        min(
            metric.edgeFlowGlobalVectorDelta
                / Double(DenseEdgeFlowAnalyzer.globalVectorDeltaThreshold),
            metric.edgeFlowTemporalInnovationSupport
                / Double(DenseEdgeFlowAnalyzer.temporalSupportThreshold)
        )
    }

    private static func edgeFlowNeighborIndices(
        at index: Int,
        count: Int,
        wasEvaluated: [Bool]
    ) -> [Int] {
        guard count > 1 else { return [] }
        let lower = max(0, index - 4)
        let upper = min(count - 1, index + 4)
        return (lower ... upper).filter {
            abs($0 - index) > 1
                && wasEvaluated.indices.contains($0)
                && wasEvaluated[$0]
        }
    }

    /// Level-independent isolation baseline. Production records these cheap
    /// Sobel scalars for every transition, including pairs that skip Vision,
    /// so adding dense-flow work at a slower level cannot demote an existing
    /// candidate by changing its comparison set.
    private static func cheapEdgeIsolated(
        at index: Int,
        metrics: [CutTransitionMetric]
    ) -> Bool {
        guard metrics.indices.contains(index) else { return false }
        let current = max(
            metrics[index].cheapEdgeWarpFailure,
            metrics[index].cheapChangedTileFraction
        )
        let lower = max(0, index - 4)
        let upper = min(metrics.count - 1, index + 4)
        let neighbors = (lower ... upper).compactMap { neighbor -> Double? in
            guard abs(neighbor - index) > 1 else { return nil }
            return max(
                metrics[neighbor].cheapEdgeWarpFailure,
                metrics[neighbor].cheapChangedTileFraction
            )
        }.sorted()
        let baseline = neighbors.isEmpty
            ? 0
            : neighbors[min(neighbors.count - 1, neighbors.count * 3 / 4)]
        return current >= 0.08
            && current - baseline >= 0.08
            && current >= max(0.08, baseline * 1.25)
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

    private static func gradualTransitionCandidates(
        frames: [CutFrameFeature],
        edgeFlowEvidence: [DenseEdgeFlowEvidence],
        appearanceChanges: [Double],
        through requestedLevel: CutAnalysisLevel,
        profile: CutAnalysisProfile,
        cancellationToken: CutAnalysisCancellationToken,
        progress: CutAnalysisProgressHandler?,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector?
    ) throws -> [CutCandidate] {
        try cancellationToken.throwIfCancelled()
        guard frames.count >= 9 else { return [] }
        let intervals = try GradualTransitionDetector.detect(
            in: frames,
            edgeFlowEvidence: edgeFlowEvidence,
            appearanceChanges: appearanceChanges,
            cancellationToken: cancellationToken,
            progress: progress,
            tuningTelemetry: tuningTelemetry
        )
        try cancellationToken.throwIfCancelled()
        return intervals.compactMap { interval in
            guard let minimumLevel = minimumLevel(
                for: interval.score,
                detector: .gradualTransition,
                through: requestedLevel,
                profile: profile
            ) else {
                return nil
            }
            return CutCandidate(
                frame: interval.midpointFrame,
                kind: .gradualTransition,
                score: interval.score,
                minimumLevel: minimumLevel
            )
        }
    }

    private static func primaryFlowCandidates(
        metrics: [CutTransitionMetric],
        through requestedLevel: CutAnalysisLevel
    ) -> [CutCandidate] {
        return metrics.compactMap { metric in
            let topologyLevel = availabilityClampedFlowLevel(
                physicalLevel: flowTopologyMinimumLevel(metric: metric),
                metric: metric,
                allowsContextAvailability: true
            )
            let trajectoryLevel = availabilityClampedFlowLevel(
                physicalLevel: flowTrajectoryMinimumLevel(
                    score: metric.edgeFlowEffectiveTrajectoryImpulseScore
                ),
                metric: metric,
                allowsContextAvailability: false
            )
            let lowTextureLevel = lowTextureHardFallbackMinimumLevel(metric: metric)
            let minimumLevel = [topologyLevel, trajectoryLevel, lowTextureLevel]
                .compactMap { $0 }
                .min()
            guard let minimumLevel,
                  minimumLevel <= requestedLevel else {
                return nil
            }
            let kind: CutBoundaryKind = if lowTextureLevel == minimumLevel
                || minimumLevel.rawValue <= -9 {
                .hard
            } else if minimumLevel.rawValue <= 2 {
                .structural
            } else {
                .motionJump
            }
            let topologyOwnsLevel = topologyLevel == minimumLevel
            let lowTextureOwnsLevel = lowTextureLevel == minimumLevel
            let score: Double
            if lowTextureOwnsLevel {
                score = metric.lowTexturePersistentAppearance
            } else if topologyOwnsLevel {
                score = edgeFlowTopologyScore(metric)
            } else {
                score = metric.edgeFlowEffectiveTrajectoryImpulseScore
            }
            return CutCandidate(
                frame: metric.frame,
                kind: kind,
                score: score,
                minimumLevel: minimumLevel,
                preservesExactFrame: true,
                preservesAdjacentExactFrames: trajectoryLevel == minimumLevel
            )
        }
    }

    private static func availabilityClampedFlowLevel(
        physicalLevel: CutAnalysisLevel?,
        metric: CutTransitionMetric,
        allowsContextAvailability: Bool
    ) -> CutAnalysisLevel? {
        guard let physicalLevel else { return nil }
        let independentAvailability = metric.edgeFlowWasIndependentlyNominated
            ? metric.edgeFlowNominationMinimumLevel
            : 11
        let availabilityRawValue = allowsContextAvailability
            ? min(
                independentAvailability,
                metric.edgeFlowTrajectoryContextMinimumLevel
            )
            : independentAvailability
        guard let availabilityLevel = CutAnalysisLevel(
            rawValue: availabilityRawValue
        ) else {
            return nil
        }
        return max(physicalLevel, availabilityLevel)
    }

    private static func lowTextureHardFallbackMinimumLevel(
        metric: CutTransitionMetric
    ) -> CutAnalysisLevel? {
        let primaryFlowUnavailable = metric.edgeFlowSupport
                < Double(DenseEdgeFlowAnalyzer.minimumEdgeSupport)
            && metric.edgeFlowRegionalSupport
                < Double(DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport)
            && metric.edgeFlowSpatialTileCoverage
                < minimumTrajectorySpatialCoverage
            && metric.cheapEdgeSupport < 0.01
        guard primaryFlowUnavailable,
              metric.hard >= lowTextureHardThreshold,
              metric.lowTexturePersistentAppearance
                >= lowTexturePersistentThreshold,
              metric.lowTexturePersistentArea
                >= lowTexturePersistentAreaThreshold else {
            return nil
        }
        return CutAnalysisLevel(rawValue: -10)
    }

    static func flowTrajectoryThreshold(for level: CutAnalysisLevel) -> Double {
        trajectoryThresholdAtPlusTen
            * pow(
                trajectoryThresholdRatio,
                Double(10 - level.rawValue)
            )
    }

    static func flowTrajectoryMinimumLevel(score: Double) -> CutAnalysisLevel? {
        guard score >= trajectoryThresholdAtPlusTen else { return nil }
        for level in CutAnalysisLevel.allCases
        where score >= flowTrajectoryThreshold(for: level) {
            return level
        }
        return nil
    }

    static func flowTopologyMinimumLevel(metric: CutTransitionMetric) -> CutAnalysisLevel? {
        guard metric.edgeFlowDiscontinuity >= 1 else { return nil }
        let score = edgeFlowTopologyScore(metric)
        let level: Int? = if score >= 2.0 {
            -10
        } else if score >= 1.80 {
            -9
        } else if score >= 1.60 {
            -8
        } else if score >= 1.50 {
            -7
        } else {
            nil
        }
        return level.flatMap(CutAnalysisLevel.init(rawValue:))
    }

    private static func minimumLevel(
        for metric: CutTransitionMetric,
        detector: CutDetectorKind,
        through requestedLevel: CutAnalysisLevel,
        profile: CutAnalysisProfile
    ) -> (level: CutAnalysisLevel, score: Double)? {
        let familyLevels = semanticLevelRange(for: detector)
        for level in CutAnalysisLevel.allCases
        where level <= requestedLevel && familyLevels.contains(level.rawValue) {
            let levelProfile = profile.profile(for: level)
            guard levelProfile.enabledDetectors.contains(detector),
                  let score = semanticScore(for: metric, detector: detector, level: level) else {
                continue
            }
            if score >= levelProfile.threshold(for: detector) {
                return (level, score)
            }
        }
        return nil
    }

    private static func semanticScore(
        for metric: CutTransitionMetric,
        detector: CutDetectorKind,
        level: CutAnalysisLevel
    ) -> Double? {
        guard primaryEdgeFlowPasses(metric: metric, detector: detector, level: level) else {
            return nil
        }
        switch (detector, level.rawValue) {
        case (.hard, -10 ... -9):
            return metric.hard

        case (.structural, -8 ... -3):
            let minimumArea: Double = switch level.rawValue {
            case -8: 0.45
            case -7: 0.55
            case -6: 0.20
            case -5: 0.20
            case -4: 0.10
            default: 0.06
            }
            guard metric.structuralPersistentArea >= minimumArea,
                  metric.structural >= metric.structuralPersistence * 0.65 else {
                return nil
            }
            return metric.structuralPersistence

        case (.structural, -2):
            // A crop/reframe is global enough to appear in the spatial grid,
            // but occupies a smaller, bounded area than subject removal. The
            // upper area bound also rejects long dissolve windows.
            guard (0.015 ... 0.035).contains(metric.structuralPersistentArea),
                  metric.structuralPersistence < 0.003,
                  metric.structural >= metric.structuralPersistence * 0.50,
                  metric.faceStateChange >= 0.15,
                  metric.faceChangedArea <= 0.10,
                  metric.hard < 0.01 else {
                return nil
            }
            return metric.structuralPersistence

        case (.localChange, -1):
            guard metric.edgeFlowRegionalTopologyCoverage
                    >= minimumBroadRegionalTrackCoverage,
                  metric.detailBoundaryAgreement >= 0.80,
                  metric.detailChangedArea >= 0.015 else {
                return nil
            }
            return metric.detailInnovation

        case (.localChange, 0):
            // A person disappearance is a persistent state change with a
            // concentrated pairwise discontinuity. Smooth zoom and shake may
            // have a high long-window score, but not this innovation peak.
            let compactPersistentChange = metric.hard < 0.01
                && metric.structural < 0.003
                && metric.subjectGeometry < 0.015
                && metric.persistentChange >= 0.02
                && metric.detailBoundaryAgreement >= 0.55
            let trackedRegionalStateBreak = highConfidenceRegionalStateBreak(
                regionalCoverage: metric.edgeFlowRegionalTopologyCoverage,
                regionalWarpFailure: metric.edgeFlowRegionalWarpFailure,
                hard: metric.hard,
                structural: metric.structural,
                persistentChange: metric.persistentChange,
                detailBoundaryAgreement: metric.detailBoundaryAgreement,
                detailChangedArea: metric.detailChangedArea
            )
            guard compactPersistentChange || trackedRegionalStateBreak else {
                return nil
            }
            return metric.detailInnovation

        case (.localChange, 1):
            let translatedOrScaledSubject = metric.motionJump >= 0.55
                || (metric.motionJump >= 0.42 && metric.subjectGeometry < 0.035)
            guard translatedOrScaledSubject,
                  metric.subjectGeometry >= 0.02,
                  metric.subjectGeometry <= 0.05 else {
                return nil
            }
            return metric.localChange

        case (.localChange, 2):
            guard metric.subjectGeometry < 0.01,
                  metric.hard < 0.01,
                  metric.structuralPersistence < 0.0012 else {
                return nil
            }
            let smallObject = (0.002 ... 0.006).contains(metric.detailChangedArea)
                && (0.0035 ... 0.008).contains(metric.persistentChange)
                && (0.00015 ... 0.0007).contains(metric.detailStateMean)
                && metric.detailBoundaryAgreement >= 0.50
            let minuteMarker = metric.detailChangedArea < 0.001
                && (0.00045 ... 0.001).contains(metric.persistentChange)
                && metric.detailStateMean < 0.00012
                && metric.detailBoundaryAgreement >= 0.85
            guard smallObject || minuteMarker else { return nil }
            return metric.detailInnovation

        case (.motionJump, 3):
            guard (0.35 ... 0.60).contains(metric.motionJump),
                  (0.035 ... 0.055).contains(metric.subjectGeometry),
                  metric.facePairInnovation >= 0.08,
                  metric.faceAlignmentShift >= 0.50 else {
                return nil
            }
            return metric.faceAlignmentShift * 0.20

        case (.motionJump, 4):
            let alignedHeadJump = metric.faceAlignmentShift >= 0.70
                && metric.faceStateChange >= 0.05
                && metric.subjectGeometry < 0.015
            let staticHeadScaleJump = metric.faceStateChange >= 0.095
                && metric.faceChangedArea >= 0.35
                && metric.subjectGeometry < 0.015
            let trackedHeadJump = (0.20 ... 0.28).contains(metric.motionJump)
                && (0.025 ... 0.032).contains(metric.subjectGeometry)
                && metric.faceChangedArea >= 0.20
            guard metric.hard < 0.01,
                  metric.structural < 0.003,
                  metric.facePairInnovation >= 0.025,
                  alignedHeadJump || staticHeadScaleJump || trackedHeadJump else {
                return nil
            }
            return metric.faceStateChange

        case (.motionJump, 5):
            guard metric.motionJump >= 0.90, metric.subjectGeometry >= 0.10 else { return nil }
            return metric.subjectGeometry * 0.10

        case (.motionJump, 6):
            guard metric.motionJump >= 0.68,
                  (0.058 ... 0.095).contains(metric.subjectGeometry) else {
                return nil
            }
            return metric.subjectGeometry * 0.10

        case (.motionJump, 7):
            guard metric.motionJump >= 0.23,
                  (0.033 ... 0.055).contains(metric.subjectGeometry),
                  metric.faceChangedArea >= 0.30,
                  metric.faceAlignmentShift < 0.20 else {
                return nil
            }
            return metric.subjectGeometry * 0.10

        case (.faceCandidate, 8):
            guard metric.faceChangedArea >= 0.25,
                  metric.facePairInnovation >= 0.10,
                  metric.faceStateMean >= 0.03 else {
                return nil
            }
            return metric.faceStateChange

        case (.faceCandidate, 9):
            let persistentFaceBreak = metric.faceCandidate >= 0.09
            let localizedHandBreak = metric.detailInnovation >= 0.0032
                && metric.faceStateChange >= 0.01
            guard metric.faceChangedArea >= 0.30,
                  metric.facePairInnovation >= 0.025,
                  metric.faceStateMean >= 0.035,
                  metric.motionJump < 0.18,
                  metric.structural < 0.002,
                  metric.hard < 0.005,
                  persistentFaceBreak || localizedHandBreak else {
                return nil
            }
            return metric.facePairInnovation

        case (.faceCandidate, 10):
            guard metric.faceChangedArea < 0.15,
                  metric.facePairInnovation >= 0.10,
                  (0.045 ... 0.08).contains(metric.faceStateChange),
                  metric.motionJump < 0.15,
                  metric.structural < 0.001 else {
                return nil
            }
            return metric.faceStateMean

        default:
            return nil
        }
    }

    static func primaryEdgeFlowPasses(
        metric: CutTransitionMetric,
        detector: CutDetectorKind,
        level: CutAnalysisLevel
    ) -> Bool {
        switch detector {
        case .hard, .structural:
            // Global topology and trajectory candidates are emitted above at
            // their fixed physical minimum level. Appearance cannot resurrect
            // topology or trajectory evidence that is below those bands.
            false
        case .localChange where level.rawValue == -1 || level.rawValue == 0:
            metric.edgeFlowRegionalDiscontinuity >= 1
                && metric.edgeFlowRegionalTopologySupport
                    >= Double(DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport)
                && metric.edgeFlowRegionalTopologyCoverage
                    >= minimumBroadRegionalTrackCoverage
                && metric.edgeFlowRegionalWarpFailure
                    >= Double(DenseEdgeFlowAnalyzer.regionalTopologyFailureThreshold)
        case .localChange where level.rawValue == 2:
            metric.edgeFlowRegionalDiscontinuity >= 1
                && metric.edgeFlowRegionalTopologySupport
                    >= Double(DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport)
                && metric.edgeFlowRegionalTopologyCoverage
                    >= Double(DenseEdgeFlowAnalyzer.minimumRegionalCoverage)
                && metric.edgeFlowRegionalWarpFailure
                    >= Double(DenseEdgeFlowAnalyzer.regionalTopologyFailureThreshold)
        case .localChange, .motionJump, .faceCandidate:
            metric.edgeFlowRegionalImpulseScore >= regionalEdgeFlowImpulseThreshold
        case .gradualTransition:
            true
        }
    }

    /// A tracked subject/object may disappear while the global scene remains
    /// nearly unchanged. Dense regional topology nominates the event; global
    /// luma/chroma histograms and spatial residuals veto a scene-wide cut;
    /// persistent detail pixels prove that the new state survives afterward.
    static func highConfidenceRegionalStateBreak(
        regionalCoverage: Double,
        regionalWarpFailure: Double,
        hard: Double,
        structural: Double,
        persistentChange: Double,
        detailBoundaryAgreement: Double,
        detailChangedArea: Double
    ) -> Bool {
        regionalCoverage >= minimumBroadRegionalTrackCoverage
            && regionalWarpFailure >= minimumPersistentRegionalWarpFailure
            && hard < 0.02
            && structural < 0.006
            && persistentChange >= 0.02
            && detailBoundaryAgreement >= 0.55
            && detailChangedArea >= 0.02
    }

    private static func minimumLevel(
        for score: Double,
        detector: CutDetectorKind,
        through requestedLevel: CutAnalysisLevel,
        profile: CutAnalysisProfile
    ) -> CutAnalysisLevel? {
        let familyLevels = semanticLevelRange(for: detector)
        for level in CutAnalysisLevel.allCases
        where level <= requestedLevel && familyLevels.contains(level.rawValue) {
            let levelProfile = profile.profile(for: level)
            guard levelProfile.enabledDetectors.contains(detector) else { continue }
            if score >= levelProfile.threshold(for: detector) {
                return level
            }
        }
        return nil
    }

    /// Each score has meaning only inside one semantic sensitivity family.
    /// Keeping those families disjoint prevents a very small but high-scoring
    /// face or motion event from being mislabeled as an obvious global cut at
    /// a lower level. Requested levels remain cumulative because every family
    /// whose minimum level is at or below the request is still evaluated.
    private static func semanticLevelRange(for detector: CutDetectorKind) -> ClosedRange<Int> {
        switch detector {
        case .hard: -10 ... -9
        case .structural: -8 ... -2
        case .localChange: -1 ... 2
        case .motionJump: 3 ... 7
        case .faceCandidate: 8 ... 10
        case .gradualTransition: 10 ... 10
        }
    }

    private static func mergeCandidates(
        _ candidates: [CutCandidate],
        profile: CutAnalysisProfile
    ) -> [CutCandidate] {
        let exactFlowFrames = candidates.compactMap { candidate in
            candidate.preservesExactFrame ? candidate.frame : nil
        }
        // Lower-sensitivity candidates are considered first and can never be
        // displaced by a detector that only appears at a higher level. This is
        // the monotonicity invariant that keeps every -10 result at -9...+10.
        let prioritized = candidates.sorted { lhs, rhs in
            if lhs.minimumLevel != rhs.minimumLevel { return lhs.minimumLevel < rhs.minimumLevel }
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.frame < rhs.frame
        }
        var accepted: [CutCandidate] = []
        for candidate in prioritized {
            if candidate.kind == .gradualTransition,
               exactFlowFrames.contains(where: { abs($0 - candidate.frame) <= 12 }) {
                continue
            }
            let minimumDistance = max(
                profile.profile(for: candidate.minimumLevel).minimumDistanceFrames,
                clusteringRadius(for: candidate.kind)
            )
            // Local-state evidence needs 15 stable frames on each side. If a
            // stronger accepted cut sits inside that support window, a second
            // local candidate is an echo of the stronger transition rather
            // than independently verifiable evidence.
            if candidate.kind == .localChange,
               accepted.contains(where: { existing in
                   existing.minimumLevel < candidate.minimumLevel
                       && abs(existing.frame - candidate.frame) <= 20
               }) {
                continue
            }
            guard !accepted.contains(where: { existing in
                if candidate.preservesAdjacentExactFrames,
                   existing.preservesAdjacentExactFrames {
                    return candidate.frame == existing.frame
                }
                let existingDistance = max(
                    profile.profile(for: existing.minimumLevel).minimumDistanceFrames,
                    clusteringRadius(for: existing.kind)
                )
                return abs(existing.frame - candidate.frame) <= max(minimumDistance, existingDistance)
            }) else {
                continue
            }
            accepted.append(candidate)
        }
        return accepted
    }

    private static func clusteringRadius(for kind: CutBoundaryKind) -> Int {
        switch kind {
        case .hard: 2
        case .structural: 4
        case .localChange, .motionJump, .faceCandidate: 8
        case .gradualTransition: 2
        }
    }

    private static func refine(
        _ candidate: CutCandidate,
        metrics: [CutTransitionMetric],
        profile: CutAnalysisProfile,
        totalFrames: Int,
        allowedFrames: ClosedRange<Int>
    ) -> CutCandidate {
        guard candidate.kind != .gradualTransition, !candidate.preservesExactFrame else {
            return candidate
        }
        let radius = profile.profile(for: candidate.minimumLevel).refinementRadiusFrames
        let detector = detectorKind(for: candidate.kind)
        let firstFrame = max(allowedFrames.lowerBound, candidate.frame - radius)
        let lastFrame = min(allowedFrames.upperBound, candidate.frame + radius)
        guard firstFrame <= lastFrame else { return candidate }
        let lowerIndex = max(0, firstFrame - 1)
        let upperIndex = min(metrics.count - 1, lastFrame - 1)
        let matching = metrics[lowerIndex ... upperIndex]
        guard let strongest = matching.max(by: { lhs, rhs in
            let lhsScore = semanticScore(
                for: lhs,
                detector: detector,
                level: candidate.minimumLevel
            ) ?? 0
            let rhsScore = semanticScore(
                for: rhs,
                detector: detector,
                level: candidate.minimumLevel
            ) ?? 0
            if lhsScore != rhsScore { return lhsScore < rhsScore }
            return abs(lhs.frame - candidate.frame) > abs(rhs.frame - candidate.frame)
        }) else {
            return candidate
        }
        let strongestScore = semanticScore(
            for: strongest,
            detector: detector,
            level: candidate.minimumLevel
        ) ?? candidate.score
        return CutCandidate(
            frame: min(max(1, strongest.frame), max(1, totalFrames - 1)),
            kind: candidate.kind,
            score: strongestScore,
            minimumLevel: candidate.minimumLevel,
            preservesExactFrame: candidate.preservesExactFrame,
            preservesAdjacentExactFrames: candidate.preservesAdjacentExactFrames
        )
    }

    private static func progressStage(for detector: CutDetectorKind) -> CutAnalysisProgressStage {
        switch detector {
        case .hard: .hardCuts
        case .structural: .structuralCuts
        case .localChange: .localChanges
        case .motionJump: .motionJumps
        case .faceCandidate: .faceCandidates
        case .gradualTransition: .gradualTransitions
        }
    }

    private static func boundaryKind(for detector: CutDetectorKind) -> CutBoundaryKind {
        switch detector {
        case .hard: .hard
        case .structural: .structural
        case .localChange: .localChange
        case .motionJump: .motionJump
        case .faceCandidate: .faceCandidate
        case .gradualTransition: .gradualTransition
        }
    }

    private static func detectorKind(for boundary: CutBoundaryKind) -> CutDetectorKind {
        switch boundary {
        case .hard: .hard
        case .structural: .structural
        case .localChange: .localChange
        case .motionJump: .motionJump
        case .faceCandidate: .faceCandidate
        case .gradualTransition: .gradualTransition
        }
    }

    private static func histogramDistance(_ lhs: [Float], _ rhs: [Float]) -> Double {
        zip(lhs, rhs).reduce(0) { partial, pair in
            partial + Double(abs(pair.0 - pair.1))
        }
    }

    /// Fixed-lattice global appearance evidence shared with gradual interval
    /// alignment. It deliberately excludes level-scaled verification features
    /// so a more sensitive cache cannot move a lower-level boundary.
    static func canonicalHardScore(
        previous: CutFrameFeature,
        current: CutFrameFeature
    ) -> Double {
        let spatial = meanAbsoluteDifference(
            previous.spatialLuma,
            current.spatialLuma
        )
        let lumaHistogram = histogramDistance(
            previous.lumaHistogram,
            current.lumaHistogram
        ) * 0.5
        let chromaHistogram = histogramDistance(
            previous.chromaHistogram,
            current.chromaHistogram
        ) * 0.25
        let luma = Double(abs(previous.meanLuma - current.meanLuma))
        let edge = Double(abs(previous.edgeEnergy - current.edgeEnergy))
        return clamp(
            spatial * 0.34 + lumaHistogram * 0.28 + chromaHistogram * 0.20
                + luma * 0.12 + edge * 0.06
        )
    }

    private static func meanAbsoluteDifference(_ lhs: [Float], _ rhs: [Float]) -> Double {
        let count = min(lhs.count, rhs.count)
        guard count > 0 else { return 0 }
        var sum = 0.0
        for index in 0 ..< count {
            sum += Double(abs(lhs[index] - rhs[index]))
        }
        return sum / Double(count)
    }

    private static func upperQuartileMeanDifference(_ lhs: [Float], _ rhs: [Float]) -> Double {
        let differences = zip(lhs, rhs).map { Double(abs($0 - $1)) }.sorted(by: >)
        guard !differences.isEmpty else { return 0 }
        let count = max(1, differences.count / 4)
        return differences.prefix(count).reduce(0, +) / Double(count)
    }

    private static func upperTailMeanDifference(_ lhs: [UInt8], _ rhs: [UInt8]) -> Double {
        let count = min(lhs.count, rhs.count)
        guard count > 0 else { return 0 }
        let differences = (0 ..< count).map { index in
            Double(abs(Int(lhs[index]) - Int(rhs[index]))) / 255
        }.sorted(by: >)
        let selectedCount = max(1, differences.count / 20)
        return differences.prefix(selectedCount).reduce(0, +) / Double(selectedCount)
    }

    private struct FaceDifferenceEvidence {
        let tailResidual: Double
        let changedArea: Double
        let meanResidual: Double
        let alignmentShift: Double

        static let zero = Self(
            tailResidual: 0,
            changedArea: 0,
            meanResidual: 0,
            alignmentShift: 0
        )
    }

    private struct PersistentFaceEvidence {
        let score: Double
        let changedArea: Double
        let meanResidual: Double
        let alignmentShift: Double

        static let zero = Self(score: 0, changedArea: 0, meanResidual: 0, alignmentShift: 0)
    }

    private static func alignedFaceEvidence(
        _ lhs: [UInt8],
        _ rhs: [UInt8]
    ) -> FaceDifferenceEvidence {
        let width = 48
        let height = 36
        guard lhs.count == width * height, rhs.count == width * height else { return .zero }
        var best = FaceDifferenceEvidence(
            tailResidual: .greatestFiniteMagnitude,
            changedArea: 1,
            meanResidual: .greatestFiniteMagnitude,
            alignmentShift: 1
        )
        let sampleStride = 2
        for shiftY in -2 ... 2 {
            for shiftX in -2 ... 2 {
                var leftSum = 0.0
                var rightSum = 0.0
                var count = 0
                for y in stride(from: 0, to: height, by: sampleStride) {
                    let otherY = y + shiftY * sampleStride
                    guard otherY >= 0, otherY < height else { continue }
                    for x in stride(from: 0, to: width, by: sampleStride) {
                        let otherX = x + shiftX * sampleStride
                        guard otherX >= 0, otherX < width else { continue }
                        leftSum += Double(lhs[y * width + x]) / 255
                        rightSum += Double(rhs[otherY * width + otherX]) / 255
                        count += 1
                    }
                }
                guard count >= 64 else { continue }
                let leftMean = leftSum / Double(count)
                let rightMean = rightSum / Double(count)
                var covariance = 0.0
                var variance = 0.0
                for y in stride(from: 0, to: height, by: sampleStride) {
                    let otherY = y + shiftY * sampleStride
                    guard otherY >= 0, otherY < height else { continue }
                    for x in stride(from: 0, to: width, by: sampleStride) {
                        let otherX = x + shiftX * sampleStride
                        guard otherX >= 0, otherX < width else { continue }
                        let left = Double(lhs[y * width + x]) / 255 - leftMean
                        let right = Double(rhs[otherY * width + otherX]) / 255 - rightMean
                        covariance += left * right
                        variance += left * left
                    }
                }
                let scale = min(1.5, max(0.5, variance > 1e-9 ? covariance / variance : 1))
                let offset = rightMean - scale * leftMean
                var histogram = Array(repeating: 0, count: 64)
                for y in stride(from: 0, to: height, by: sampleStride) {
                    let otherY = y + shiftY * sampleStride
                    guard otherY >= 0, otherY < height else { continue }
                    for x in stride(from: 0, to: width, by: sampleStride) {
                        let otherX = x + shiftX * sampleStride
                        guard otherX >= 0, otherX < width else { continue }
                        let predicted = scale * Double(lhs[y * width + x]) / 255 + offset
                        let residual = abs(predicted - Double(rhs[otherY * width + otherX]) / 255)
                        histogram[min(63, Int(residual * 64))] += 1
                    }
                }
                let selectedCount = max(1, count / 24)
                var remaining = selectedCount
                var tailTotal = 0.0
                for bucket in histogram.indices.reversed() where remaining > 0 {
                    let selected = min(remaining, histogram[bucket])
                    tailTotal += Double(selected) * (Double(bucket) + 0.5) / 64
                    remaining -= selected
                }
                let tail = tailTotal / Double(selectedCount)
                let changedCount = histogram.enumerated().reduce(0) { partial, entry in
                    entry.offset >= 4 ? partial + entry.element : partial
                }
                let meanResidual = histogram.enumerated().reduce(0.0) { partial, entry in
                    partial + Double(entry.element) * (Double(entry.offset) + 0.5) / 64
                } / Double(count)
                let evidence = FaceDifferenceEvidence(
                    tailResidual: tail,
                    changedArea: Double(changedCount) / Double(count),
                    meanResidual: meanResidual,
                    alignmentShift: min(1, hypot(Double(shiftX), Double(shiftY)) / sqrt(8))
                )
                if evidence.meanResidual < best.meanResidual {
                    best = evidence
                }
            }
        }
        return best.tailResidual.isFinite ? best : .zero
    }

    private static func subjectGeometryChange(
        _ lhs: CutFrameFeature,
        _ rhs: CutFrameFeature
    ) -> Double {
        guard lhs.centralSkinRatio > 0, rhs.centralSkinRatio > 0 else { return 0 }
        let position = hypot(
            Double(lhs.subjectCenterX - rhs.subjectCenterX),
            Double(lhs.subjectCenterY - rhs.subjectCenterY)
        )
        let shape = hypot(
            Double(lhs.subjectSpreadX - rhs.subjectSpreadX),
            Double(lhs.subjectSpreadY - rhs.subjectSpreadY)
        )
        return clamp(position * 3.2 + shape * 5.0)
    }

    private struct PersistentSpatialEvidence {
        let score: Double
        let changedArea: Double

        static let zero = Self(score: 0, changedArea: 0)
    }

    /// Raw appearance fallback for scenes where edge-supported flow is
    /// physically unavailable. Fifteen stable frames on both sides make a
    /// single flash vanish from the medians, while a persistent low-texture
    /// wall-to-sky change retains broad histogram and spatial evidence.
    private static func persistentGlobalAppearanceChange(
        frames: [CutFrameFeature],
        boundaryIndex: Int
    ) -> PersistentSpatialEvidence {
        let plateauFrames = 15
        let preRange = max(0, boundaryIndex - plateauFrames) ..< boundaryIndex
        let postRange = boundaryIndex ..< min(frames.count, boundaryIndex + plateauFrames)
        guard preRange.count == plateauFrames, postRange.count == plateauFrames else {
            return .zero
        }
        let preMidpoint = preRange.lowerBound + preRange.count / 2
        let postMidpoint = postRange.lowerBound + postRange.count / 2
        let between = rawAppearanceDifference(
            frames: frames,
            lhs: preRange,
            rhs: postRange
        )
        let preDrift = rawAppearanceDifference(
            frames: frames,
            lhs: preRange.lowerBound ..< preMidpoint,
            rhs: preMidpoint ..< preRange.upperBound
        )
        let postDrift = rawAppearanceDifference(
            frames: frames,
            lhs: postRange.lowerBound ..< postMidpoint,
            rhs: postMidpoint ..< postRange.upperBound
        )
        return PersistentSpatialEvidence(
            score: max(0, between.score - max(preDrift.score, postDrift.score) * 0.90),
            changedArea: max(
                0,
                between.changedArea
                    - max(preDrift.changedArea, postDrift.changedArea) * 0.90
            )
        )
    }

    private static func rawAppearanceDifference(
        frames: [CutFrameFeature],
        lhs: Range<Int>,
        rhs: Range<Int>
    ) -> PersistentSpatialEvidence {
        guard !lhs.isEmpty, !rhs.isEmpty else { return .zero }
        func averageHistogram(
            range: Range<Int>,
            value: (CutFrameFeature) -> [Float]
        ) -> [Float] {
            let count = range.map { value(frames[$0]).count }.min() ?? 0
            guard count > 0 else { return [] }
            var result = Array(repeating: Float.zero, count: count)
            for frame in range {
                let histogram = value(frames[frame])
                for index in 0 ..< count { result[index] += histogram[index] }
            }
            return result.map { $0 / Float(range.count) }
        }
        let lhsSpatial = medianSpatial(frames: frames, range: lhs)
        let rhsSpatial = medianSpatial(frames: frames, range: rhs)
        let count = min(lhsSpatial.count, rhsSpatial.count)
        guard count > 0 else { return .zero }
        let spatial = meanAbsoluteDifference(lhsSpatial, rhsSpatial)
        let lumaHistogram = histogramDistance(
            averageHistogram(range: lhs, value: \CutFrameFeature.lumaHistogram),
            averageHistogram(range: rhs, value: \CutFrameFeature.lumaHistogram)
        ) * 0.5
        let chromaHistogram = histogramDistance(
            averageHistogram(range: lhs, value: \CutFrameFeature.chromaHistogram),
            averageHistogram(range: rhs, value: \CutFrameFeature.chromaHistogram)
        ) * 0.25
        let lhsMean = lhs.reduce(0.0) { $0 + Double(frames[$1].meanLuma) }
            / Double(lhs.count)
        let rhsMean = rhs.reduce(0.0) { $0 + Double(frames[$1].meanLuma) }
            / Double(rhs.count)
        let changedCount = (0 ..< count).filter {
            abs(lhsSpatial[$0] - rhsSpatial[$0]) >= 0.25
        }.count
        return PersistentSpatialEvidence(
            score: clamp(
                spatial * 0.40 + lumaHistogram * 0.35
                    + chromaHistogram * 0.15 + abs(lhsMean - rhsMean) * 0.10
            ),
            changedArea: Double(changedCount) / Double(count)
        )
    }

    private static func persistentSpatialChange(
        frames: [CutFrameFeature],
        boundaryIndex: Int
    ) -> PersistentSpatialEvidence {
        let plateauFrames = 15
        let preRange = max(0, boundaryIndex - plateauFrames) ..< boundaryIndex
        let postRange = boundaryIndex ..< min(frames.count, boundaryIndex + plateauFrames)
        guard preRange.count == plateauFrames, postRange.count == plateauFrames else { return .zero }
        let preMidpoint = preRange.lowerBound + preRange.count / 2
        let postMidpoint = postRange.lowerBound + postRange.count / 2
        let between = translatedPhotometricSpatialEvidence(
            medianSpatial(frames: frames, range: preRange),
            medianSpatial(frames: frames, range: postRange)
        )
        let preDrift = translatedPhotometricSpatialEvidence(
            medianSpatial(frames: frames, range: preRange.lowerBound ..< preMidpoint),
            medianSpatial(frames: frames, range: preMidpoint ..< preRange.upperBound)
        )
        let postDrift = translatedPhotometricSpatialEvidence(
            medianSpatial(frames: frames, range: postRange.lowerBound ..< postMidpoint),
            medianSpatial(frames: frames, range: postMidpoint ..< postRange.upperBound)
        )
        return PersistentSpatialEvidence(
            score: max(
                0,
                between.residual - max(preDrift.residual, postDrift.residual) * 0.85
            ),
            changedArea: max(
                0,
                between.changedArea - max(preDrift.changedArea, postDrift.changedArea) * 0.85
            )
        )
    }

    private static func medianSpatial(
        frames: [CutFrameFeature],
        range: Range<Int>
    ) -> [Float] {
        guard let first = range.first else { return [] }
        let count = frames[first].spatialLuma.count
        guard count > 0 else { return [] }
        return columnMedians(range: range, featureCount: count) { frames[$0].spatialLuma }
    }

    /// Per-feature upper median over a frame window. Values are gathered into
    /// one reusable column-major buffer and each column is sorted in place, so
    /// the selected element is exactly the one the former per-feature
    /// allocate-and-sort produced.
    private static func columnMedians<Value: Comparable>(
        range: Range<Int>,
        featureCount: Int,
        row: (Int) -> [Value]
    ) -> [Value] {
        let window = range.count
        guard window > 0, featureCount > 0, let first = range.first else { return [] }
        let seed = row(first)[0]
        var columns = Array(repeating: seed, count: featureCount * window)
        columns.withUnsafeMutableBufferPointer { buffer in
            for (offset, frameIndex) in range.enumerated() {
                row(frameIndex).withUnsafeBufferPointer { values in
                    for feature in 0 ..< featureCount {
                        buffer[feature * window + offset] = values[feature]
                    }
                }
            }
        }
        var medians: [Value] = []
        medians.reserveCapacity(featureCount)
        columns.withUnsafeMutableBufferPointer { buffer in
            for feature in 0 ..< featureCount {
                let start = feature * window
                var column = buffer[start ..< start + window]
                column.sort()
                medians.append(column[start + window / 2])
            }
        }
        return medians
    }

    private struct DetailDifferenceEvidence {
        let tailResidual: Double
        let changedArea: Double
        let meanResidual: Double

        static let zero = Self(tailResidual: 0, changedArea: 0, meanResidual: 0)
    }

    private struct PersistentDetailEvidence {
        let score: Double
        let changedArea: Double
        let meanResidual: Double
        let boundaryAgreement: Double

        static let zero = Self(score: 0, changedArea: 0, meanResidual: 0, boundaryAgreement: 0)
    }

    private static func persistentDetailChange(
        frames: [CutFrameFeature],
        pairResiduals: [Double],
        boundaryIndex: Int
    ) -> PersistentDetailEvidence {
        let plateauFrames = 15
        let preRange = max(0, boundaryIndex - plateauFrames) ..< boundaryIndex
        let postRange = boundaryIndex ..< min(frames.count, boundaryIndex + plateauFrames)
        guard preRange.count == plateauFrames, postRange.count == plateauFrames else { return .zero }
        let pre = medianDetail(frames: frames, range: preRange)
        let post = medianDetail(frames: frames, range: postRange)
        let between = detailPhotometricEvidence(pre, post)
        let preMidpoint = preRange.lowerBound + preRange.count / 2
        let postMidpoint = postRange.lowerBound + postRange.count / 2
        let preDrift = detailPhotometricEvidence(
            medianDetail(frames: frames, range: preRange.lowerBound ..< preMidpoint),
            medianDetail(frames: frames, range: preMidpoint ..< preRange.upperBound)
        )
        let postDrift = detailPhotometricEvidence(
            medianDetail(frames: frames, range: postRange.lowerBound ..< postMidpoint),
            medianDetail(frames: frames, range: postMidpoint ..< postRange.upperBound)
        )
        let pairMotion = max(
            averageDetailMotion(pairResiduals: pairResiduals, frameRange: preRange),
            averageDetailMotion(pairResiduals: pairResiduals, frameRange: postRange)
        )
        let score = max(
            0,
            between.tailResidual
                - max(preDrift.tailResidual, postDrift.tailResidual) * 0.85
                - pairMotion * 0.15
        )
        let changedArea = max(
            0,
            between.changedArea - max(preDrift.changedArea, postDrift.changedArea) * 0.85
        )
        let meanResidual = max(
            0,
            between.meanResidual - max(preDrift.meanResidual, postDrift.meanResidual) * 0.85
        )
        let boundaryAgreement = residualAgreement(
            detailPhotometricResiduals(
                frames[boundaryIndex - 1].detailLuma,
                frames[boundaryIndex].detailLuma
            ),
            detailPhotometricResiduals(pre, post)
        )
        return PersistentDetailEvidence(
            score: score,
            changedArea: changedArea,
            meanResidual: meanResidual,
            boundaryAgreement: boundaryAgreement
        )
    }

    private static func persistentFaceChange(
        frames: [CutFrameFeature],
        pairResiduals: [Double],
        boundaryIndex: Int
    ) -> PersistentFaceEvidence {
        let plateauFrames = 15
        let preRange = max(0, boundaryIndex - plateauFrames) ..< boundaryIndex
        let postRange = boundaryIndex ..< min(frames.count, boundaryIndex + plateauFrames)
        guard preRange.count == plateauFrames, postRange.count == plateauFrames else { return .zero }
        let pre = medianFace(frames: frames, range: preRange)
        let post = medianFace(frames: frames, range: postRange)
        guard !pre.isEmpty, !post.isEmpty else { return .zero }
        let between = alignedFaceEvidence(pre, post)
        let preMidpoint = preRange.lowerBound + preRange.count / 2
        let postMidpoint = postRange.lowerBound + postRange.count / 2
        let preDrift = alignedFaceEvidence(
            medianFace(frames: frames, range: preRange.lowerBound ..< preMidpoint),
            medianFace(frames: frames, range: preMidpoint ..< preRange.upperBound)
        )
        let postDrift = alignedFaceEvidence(
            medianFace(frames: frames, range: postRange.lowerBound ..< postMidpoint),
            medianFace(frames: frames, range: postMidpoint ..< postRange.upperBound)
        )
        let pairMotion = max(
            averageDetailMotion(pairResiduals: pairResiduals, frameRange: preRange),
            averageDetailMotion(pairResiduals: pairResiduals, frameRange: postRange)
        )
        // A true edit creates two internally stable states. Natural head turns,
        // walking and zooming keep drifting inside at least one side of the
        // candidate window, even when decoding quantizes them into 1 px steps.
        let stabilityPenalty = max(preDrift.tailResidual, postDrift.tailResidual) * 0.80
            + pairMotion * 0.12
        let score = max(0, between.tailResidual - stabilityPenalty)
        let changedArea = max(
            0,
            between.changedArea - max(preDrift.changedArea, postDrift.changedArea) * 0.80
        )
        let meanResidual = max(
            0,
            between.meanResidual - max(preDrift.meanResidual, postDrift.meanResidual) * 0.80
        )
        let alignmentShift = max(
            0,
            between.alignmentShift - max(preDrift.alignmentShift, postDrift.alignmentShift) * 0.80
        )
        return PersistentFaceEvidence(
            score: score,
            changedArea: changedArea,
            meanResidual: meanResidual,
            alignmentShift: alignmentShift
        )
    }

    private static func medianFace(
        frames: [CutFrameFeature],
        range: Range<Int>
    ) -> [UInt8] {
        guard let first = range.first else { return [] }
        let count = frames[first].faceLuma.count
        guard count > 0, range.allSatisfy({ frames[$0].faceLuma.count == count }) else { return [] }
        return columnMedians(range: range, featureCount: count) { frames[$0].faceLuma }
    }

    private static func medianDetail(
        frames: [CutFrameFeature],
        range: Range<Int>
    ) -> [UInt8] {
        guard let first = range.first else { return [] }
        let count = frames[first].detailLuma.count
        guard count > 0 else { return [] }
        return columnMedians(range: range, featureCount: count) { frames[$0].detailLuma }
    }

    private static func averageDetailMotion(
        pairResiduals: [Double],
        frameRange: Range<Int>
    ) -> Double {
        guard frameRange.count >= 2 else { return 0 }
        var total = 0.0
        var count = 0
        for index in frameRange.lowerBound ..< (frameRange.upperBound - 1) {
            guard pairResiduals.indices.contains(index) else { continue }
            total += pairResiduals[index]
            count += 1
        }
        return count > 0 ? total / Double(count) : 0
    }

    private static func detailPhotometricEvidence(
        _ lhs: [UInt8],
        _ rhs: [UInt8]
    ) -> DetailDifferenceEvidence {
        let residuals = detailPhotometricResiduals(lhs, rhs)
        guard residuals.count >= 8 else { return .zero }
        let ordered = residuals.sorted(by: >)
        let selectedCount = max(1, residuals.count / 20)
        return DetailDifferenceEvidence(
            tailResidual: ordered.prefix(selectedCount).reduce(0, +) / Double(selectedCount),
            changedArea: Double(residuals.filter { $0 >= 0.04 }.count) / Double(residuals.count),
            meanResidual: residuals.reduce(0, +) / Double(residuals.count)
        )
    }

    private static func detailPhotometricResiduals(
        _ lhs: [UInt8],
        _ rhs: [UInt8]
    ) -> [Double] {
        let count = min(lhs.count, rhs.count)
        guard count >= 8 else { return [] }
        let lhsMean = lhs.prefix(count).reduce(0.0) { $0 + Double($1) / 255 } / Double(count)
        let rhsMean = rhs.prefix(count).reduce(0.0) { $0 + Double($1) / 255 } / Double(count)
        var covariance = 0.0
        var variance = 0.0
        for index in 0 ..< count {
            let left = Double(lhs[index]) / 255 - lhsMean
            let right = Double(rhs[index]) / 255 - rhsMean
            covariance += left * right
            variance += left * left
        }
        let scale = min(1.75, max(0.25, variance > 1e-9 ? covariance / variance : 1))
        let offset = rhsMean - scale * lhsMean
        return (0 ..< count).map { index in
            abs(scale * Double(lhs[index]) / 255 + offset - Double(rhs[index]) / 255)
        }
    }

    private static func residualAgreement(_ lhs: [Double], _ rhs: [Double]) -> Double {
        let count = min(lhs.count, rhs.count)
        guard count > 0 else { return 0 }
        var overlap = 0.0
        var leftTotal = 0.0
        var rightTotal = 0.0
        for index in 0 ..< count {
            let left = lhs[index]
            let right = rhs[index]
            overlap += min(left, right)
            leftTotal += left
            rightTotal += right
        }
        guard leftTotal > 1e-9, rightTotal > 1e-9 else { return 0 }
        // The harmonic mean penalizes both a transient boundary pair that does
        // not persist and a long-window state difference caused elsewhere in
        // the shot. True local edits align in both directions.
        let pairCoverage = overlap / leftTotal
        let stateCoverage = overlap / rightTotal
        return clamp(2 * pairCoverage * stateCoverage / (pairCoverage + stateCoverage + 1e-12))
    }

    private static func centralDetailDifference(_ lhs: [UInt8], _ rhs: [UInt8]) -> Double {
        let width = 32
        let height = 18
        guard lhs.count == width * height, rhs.count == width * height else { return 0 }
        var sum = 0.0
        var count = 0
        for y in height / 5 ..< height * 4 / 5 {
            for x in width / 4 ..< width * 3 / 4 {
                let index = y * width + x
                sum += Double(abs(Int(lhs[index]) - Int(rhs[index]))) / 255
                count += 1
            }
        }
        return count > 0 ? sum / Double(count) : 0
    }

    private static func centralDifference(_ lhs: [Float], _ rhs: [Float]) -> Double {
        let side = Int(Double(min(lhs.count, rhs.count)).squareRoot())
        guard side >= 4, side * side <= lhs.count, side * side <= rhs.count else {
            return meanAbsoluteDifference(lhs, rhs)
        }
        var sum = 0.0
        var count = 0
        for y in side / 4 ..< side * 3 / 4 {
            for x in side / 4 ..< side * 3 / 4 {
                let index = y * side + x
                sum += Double(abs(lhs[index] - rhs[index]))
                count += 1
            }
        }
        return count > 0 ? sum / Double(count) : 0
    }

    private struct SpatialDifferenceEvidence {
        let residual: Double
        let changedArea: Double

        static let zero = Self(residual: 0, changedArea: 0)
    }

    private static func translatedPhotometricSpatialEvidence(
        _ lhs: [Float],
        _ rhs: [Float]
    ) -> SpatialDifferenceEvidence {
        let side = Int(Double(min(lhs.count, rhs.count)).squareRoot())
        guard side >= 4, side * side <= lhs.count, side * side <= rhs.count else {
            return SpatialDifferenceEvidence(
                residual: demeanedSpatialDifference(lhs, rhs),
                changedArea: 0
            )
        }
        var best = SpatialDifferenceEvidence(residual: .greatestFiniteMagnitude, changedArea: 1)
        for shiftY in -1 ... 1 {
            for shiftX in -1 ... 1 {
                var leftMean = 0.0
                var rightMean = 0.0
                var count = 0
                for y in 0 ..< side {
                    let otherY = y + shiftY
                    guard otherY >= 0, otherY < side else { continue }
                    for x in 0 ..< side {
                        let otherX = x + shiftX
                        guard otherX >= 0, otherX < side else { continue }
                        leftMean += Double(lhs[y * side + x])
                        rightMean += Double(rhs[otherY * side + otherX])
                        count += 1
                    }
                }
                guard count >= side * side / 2 else { continue }
                leftMean /= Double(count)
                rightMean /= Double(count)

                var covariance = 0.0
                var variance = 0.0
                for y in 0 ..< side {
                    let otherY = y + shiftY
                    guard otherY >= 0, otherY < side else { continue }
                    for x in 0 ..< side {
                        let otherX = x + shiftX
                        guard otherX >= 0, otherX < side else { continue }
                        let left = Double(lhs[y * side + x]) - leftMean
                        let right = Double(rhs[otherY * side + otherX]) - rightMean
                        covariance += left * right
                        variance += left * left
                    }
                }
                let gain = min(1.75, max(0.25, variance > 1e-12 ? covariance / variance : 1))
                let offset = rightMean - gain * leftMean
                var residuals: [Double] = []
                residuals.reserveCapacity(count)
                for y in 0 ..< side {
                    let otherY = y + shiftY
                    guard otherY >= 0, otherY < side else { continue }
                    for x in 0 ..< side {
                        let otherX = x + shiftX
                        guard otherX >= 0, otherX < side else { continue }
                        let prediction = gain * Double(lhs[y * side + x]) + offset
                        residuals.append(abs(prediction - Double(rhs[otherY * side + otherX])))
                    }
                }
                let evidence = SpatialDifferenceEvidence(
                    residual: residuals.reduce(0, +) / Double(count),
                    changedArea: Double(residuals.filter { $0 >= 0.01 }.count) / Double(count)
                )
                if evidence.residual < best.residual { best = evidence }
            }
        }
        return best.residual.isFinite ? best : .zero
    }

    private static func demeanedSpatialDifference(_ lhs: [Float], _ rhs: [Float]) -> Double {
        let count = min(lhs.count, rhs.count)
        guard count > 0 else { return 0 }
        let lhsMean = Double(lhs.prefix(count).reduce(0, +)) / Double(count)
        let rhsMean = Double(rhs.prefix(count).reduce(0, +)) / Double(count)
        var total = 0.0
        for index in 0 ..< count {
            total += abs((Double(lhs[index]) - lhsMean) - (Double(rhs[index]) - rhsMean))
        }
        return total / Double(count)
    }

    private static func clamp(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}
