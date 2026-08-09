import Foundation

struct CutTransitionMetric: Sendable {
    let frame: Int
    let hard: Double
    let structural: Double
    let structuralChangedArea: Double
    let structuralPersistence: Double
    let structuralPersistentArea: Double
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
}

struct CutBoundaryDetectionOutput: Sendable {
    let boundaries: [CutBoundary]
    let candidateCount: Int
    let candidateSeconds: TimeInterval
    let refinementSeconds: TimeInterval
    let verificationSeconds: TimeInterval
}

enum CutBoundaryDetector {
    static func transitionDiagnostics(
        cache: CutAnalysisFeatureCache,
        cancellationToken: CutAnalysisCancellationToken
    ) throws -> [CutAnalysisTransitionDiagnostic] {
        let metrics = cache.transitionMetrics
        try cancellationToken.throwIfCancelled()
        let gradualScores = Dictionary(
            uniqueKeysWithValues: GradualTransitionDetector.detect(in: cache.frames).map {
                ($0.midpointFrame, $0.score)
            }
        )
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
                faceAlignmentShift: metric.faceAlignmentShift
            )
        }
    }

    static func detect(
        cache: CutAnalysisFeatureCache,
        level: CutAnalysisLevel,
        profile: CutAnalysisProfile,
        progress: CutAnalysisProgressHandler?,
        boundaryResolved: CutBoundaryResolvedHandler?,
        cancellationToken: CutAnalysisCancellationToken
    ) async throws -> CutBoundaryDetectionOutput {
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
        var candidates: [CutCandidate] = []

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
                contentsOf: gradualTransitionCandidates(
                    frames: cache.frames,
                    through: level,
                    profile: profile,
                    cancellationToken: cancellationToken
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
            let frameFeature = cache.frames[
                min(max(0, refinedCandidate.frame), cache.frames.count - 1)
            ]
            progress?(
                CutAnalysisProgress(
                    stage: .refining,
                    completedUnits: index + 1,
                    totalUnits: merged.count
                )
            )
            let boundary = CutBoundary(
                frame: refinedCandidate.frame,
                timeSeconds: frameFeature.presentationSeconds,
                kind: refinedCandidate.kind,
                score: refinedCandidate.score,
                minimumLevel: refinedCandidate.minimumLevel
            )
            refinementSeconds += ProcessInfo.processInfo.systemUptime - refinementStarted
            refined.append(boundary)
            // The midpoint bounds above guarantee chronological refinement, so
            // each boundary is final when emitted. Awaiting the consumer keeps
            // app-side MainActor split application ahead of final reconciliation.
            await boundaryResolved?(boundary, index)
        }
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

    static func makeTransitionMetrics(for frames: [CutFrameFeature]) -> [CutTransitionMetric] {
        var metrics = rawTransitionMetrics(for: frames)
        enrichTemporalScores(&metrics)
        return metrics
    }

    private static func rawTransitionMetrics(for frames: [CutFrameFeature]) -> [CutTransitionMetric] {
        guard frames.count >= 2 else { return [] }
        let detailPairEvidence = zip(frames, frames.dropFirst()).map { previous, current in
            detailPhotometricEvidence(previous.detailLuma, current.detailLuma)
        }
        let detailPairResiduals = detailPairEvidence.map(\.tailResidual)
        let facePairEvidence = zip(frames, frames.dropFirst()).map { previous, current in
            alignedFaceEvidence(previous.faceLuma, current.faceLuma)
        }
        let facePairResiduals = facePairEvidence.map(\.tailResidual)
        return (1 ..< frames.count).map { frameIndex in
            let previous = frames[frameIndex - 1]
            let current = frames[frameIndex]
            let lumaHistogram = histogramDistance(previous.lumaHistogram, current.lumaHistogram) * 0.5
            let chromaHistogram = histogramDistance(previous.chromaHistogram, current.chromaHistogram) * 0.25
            let verificationLuma = histogramDistance(
                previous.verificationLumaHistogram,
                current.verificationLumaHistogram
            ) * 0.5
            let verificationChroma = histogramDistance(
                previous.verificationChromaHistogram,
                current.verificationChromaHistogram
            ) * 0.25
            let verificationEdge = Double(
                abs(previous.verificationEdgeEnergy - current.verificationEdgeEnergy)
            )
            let spatial = meanAbsoluteDifference(previous.spatialLuma, current.spatialLuma)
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
            let persistentFace = persistentFaceChange(
                frames: frames,
                pairResiduals: facePairResiduals,
                boundaryIndex: frameIndex
            )
            let luma = Double(abs(previous.meanLuma - current.meanLuma))
            let edge = Double(abs(previous.edgeEnergy - current.edgeEnergy))
            let skin = Double(abs(previous.centralSkinRatio - current.centralSkinRatio))

            let canonicalHard = clamp(
                spatial * 0.34 + lumaHistogram * 0.28 + chromaHistogram * 0.20
                    + luma * 0.12 + edge * 0.06
            )
            let verificationHard = clamp(
                verificationLuma * 0.55 + verificationChroma * 0.35
                    + verificationEdge * 0.10
            )
            let hard = clamp(canonicalHard * 0.98 + verificationHard * 0.02)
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
                hard: hard,
                structural: structural,
                structuralChangedArea: photometricEvidence.changedArea,
                structuralPersistence: persistentStructural.score,
                structuralPersistentArea: persistentStructural.changedArea,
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
                faceAlignmentShift: persistentFace.alignmentShift
            )
        }
    }

    private static func enrichTemporalScores(_ metrics: inout [CutTransitionMetric]) {
        guard !metrics.isEmpty else { return }
        let original = metrics
        for index in metrics.indices {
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
                hard: original[index].hard,
                structural: original[index].structural,
                structuralChangedArea: original[index].structuralChangedArea,
                structuralPersistence: original[index].structuralPersistence,
                structuralPersistentArea: original[index].structuralPersistentArea,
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
                faceAlignmentShift: original[index].faceAlignmentShift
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

    private static func gradualTransitionCandidates(
        frames: [CutFrameFeature],
        through requestedLevel: CutAnalysisLevel,
        profile: CutAnalysisProfile,
        cancellationToken: CutAnalysisCancellationToken
    ) -> [CutCandidate] {
        guard frames.count >= 9, !cancellationToken.isCancelled, !Task.isCancelled else {
            return []
        }
        let intervals = GradualTransitionDetector.detect(in: frames)
        guard !cancellationToken.isCancelled, !Task.isCancelled else { return [] }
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
            guard metric.detailBoundaryAgreement >= 0.80,
                  metric.detailChangedArea >= 0.015 else {
                return nil
            }
            return metric.detailInnovation

        case (.localChange, 0):
            // A person disappearance is a persistent state change with a
            // concentrated pairwise discontinuity. Smooth zoom and shake may
            // have a high long-window score, but not this innovation peak.
            guard metric.hard < 0.01,
                  metric.structural < 0.003,
                  metric.subjectGeometry < 0.015,
                  metric.persistentChange >= 0.02,
                  metric.detailBoundaryAgreement >= 0.55 else {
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
        guard candidate.kind != .gradualTransition else { return candidate }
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
            minimumLevel: candidate.minimumLevel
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
        return (0 ..< count).map { featureIndex in
            let values = range.map { frames[$0].spatialLuma[featureIndex] }.sorted()
            return values[values.count / 2]
        }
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
        return (0 ..< count).map { featureIndex in
            let values = range.map { frames[$0].faceLuma[featureIndex] }.sorted()
            return values[values.count / 2]
        }
    }

    private static func medianDetail(
        frames: [CutFrameFeature],
        range: Range<Int>
    ) -> [UInt8] {
        guard let first = range.first else { return [] }
        let count = frames[first].detailLuma.count
        guard count > 0 else { return [] }
        return (0 ..< count).map { featureIndex in
            let values = range.map { frames[$0].detailLuma[featureIndex] }.sorted()
            return values[values.count / 2]
        }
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
