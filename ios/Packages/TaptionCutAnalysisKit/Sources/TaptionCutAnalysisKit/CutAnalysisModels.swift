import Foundation

#if canImport(Darwin)
import Darwin
#endif

public struct CutAnalysisLevel: RawRepresentable, Codable, Hashable, Comparable, Sendable {
    public static let allowedRange = -10 ... 10
    public static let allCases: [Self] = allowedRange.map { Self(rawValue: $0)! }

    public let rawValue: Int

    public init?(rawValue: Int) {
        guard Self.allowedRange.contains(rawValue) else { return nil }
        self.rawValue = rawValue
    }

    public init(validating rawValue: Int) throws {
        guard let level = Self(rawValue: rawValue) else {
            throw CutAnalysisError.invalidLevel(rawValue)
        }
        self = level
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public init(from decoder: Decoder) throws {
        try self.init(validating: decoder.singleValueContainer().decode(Int.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public enum CutBoundaryKind: String, Codable, CaseIterable, Sendable {
    case hard
    case structural
    case localChange = "local_change"
    case motionJump = "motion_jump"
    case faceCandidate = "face_candidate"
    case gradualTransition = "gradual_transition"
}

public struct CutBoundary: Codable, Equatable, Sendable {
    public let frame: Int
    public let timeSeconds: Double
    public let kind: CutBoundaryKind
    public let score: Double
    public let minimumLevel: CutAnalysisLevel

    public init(
        frame: Int,
        timeSeconds: Double,
        kind: CutBoundaryKind,
        score: Double,
        minimumLevel: CutAnalysisLevel
    ) {
        self.frame = frame
        self.timeSeconds = timeSeconds
        self.kind = kind
        self.score = score
        self.minimumLevel = minimumLevel
    }
}

/// Raw per-frame detector evidence exposed only to the native tuning lab.
/// Shipping clients must depend on `CutBoundary`, not on these internal score
/// weights, so the v1 implementation can be tuned without widening its API.
@_spi(Tuning)
public struct CutAnalysisTransitionDiagnostic: Codable, Equatable, Sendable {
    public let frame: Int
    public let hard: Double
    public let structural: Double
    public let structuralChangedArea: Double
    public let structuralPersistence: Double
    public let structuralPersistentArea: Double
    public let lowTexturePersistentAppearance: Double
    public let lowTexturePersistentArea: Double
    public let localChange: Double
    public let motionJump: Double
    public let faceCandidate: Double
    public let gradualTransition: Double
    public let detailPair: Double
    public let detailInnovation: Double
    public let detailBoundaryAgreement: Double
    public let persistentChange: Double
    public let detailChangedArea: Double
    public let detailStateMean: Double
    public let subjectGeometry: Double
    public let facePair: Double
    public let facePairInnovation: Double
    public let faceStateChange: Double
    public let faceChangedArea: Double
    public let faceStateMean: Double
    public let faceAlignmentShift: Double
    public let edgeFlowDiscontinuity: Double
    public let edgeFlowWarpFailure: Double
    public let edgeFlowBadTileFraction: Double
    public let edgeFlowTemporalInnovationSupport: Double
    public let edgeFlowTemporalInnovationTileCoverage: Double
    public let edgeFlowGlobalVectorDelta: Double
    public let edgeFlowGlobalVectorX: Double
    public let edgeFlowGlobalVectorY: Double
    public let edgeFlowSpatialTileCoverage: Double
    public let edgeFlowPriorContextGlobalVectorX: Double
    public let edgeFlowPriorContextGlobalVectorY: Double
    public let edgeFlowPriorContextSpatialTileCoverage: Double
    public let edgeFlowTrajectoryImpulseScore: Double
    public let edgeFlowTrajectoryPeriodicMotionFit: Double
    public let edgeFlowEffectiveTrajectoryImpulseScore: Double
    public let edgeFlowTrajectoryConsensusScore: Double
    public let edgeFlowTrajectoryConsensusCoverage: Double
    public let edgeFlowAffineImpulseScore: Double
    public let edgeFlowSupport: Double
    public let edgeFlowRegionalDiscontinuity: Double
    public let edgeFlowRegionalWarpFailure: Double
    public let edgeFlowRegionalTemporalInnovationSupport: Double
    public let edgeFlowRegionalSupport: Double
    public let edgeFlowRegionalCoverage: Double
    public let edgeFlowRegionalTopologySupport: Double
    public let edgeFlowRegionalTopologyCoverage: Double
    public let edgeFlowRegionalTopologyTurnover: Double
    public let edgeFlowRegionalTrajectorySupport: Double
    public let edgeFlowRegionalTrajectoryCoverage: Double
    public let edgeFlowRegionalTrajectoryTurnover: Double
    public let edgeFlowRegionalImpulseScore: Double
    public let edgeFlowTrajectoryStrideMedian: Double
    public let edgeFlowTrajectoryStrideMAD: Double
    public let edgeFlowTrajectoryStrideCoverage: Double
    public let edgeFlowMedianMagnitude: Double
    public let edgeFlowMagnitudeMAD: Double
    public let edgeFlowMagnitudeStrideRatio: Double
    public let edgeFlowImpulseScore: Double
    public let edgeFlowBirth: Double
    public let edgeFlowDeath: Double
    public let edgeFlowTurnoverCoverage: Double
    /// Edge-only nomination inputs (before Vision); diagnostics only.
    public let cheapEdgeWarpFailure: Double
    public let cheapChangedTileFraction: Double
    public let cheapEdgeSupport: Double

    public init(
        frame: Int,
        hard: Double,
        structural: Double,
        structuralChangedArea: Double,
        structuralPersistence: Double,
        structuralPersistentArea: Double,
        lowTexturePersistentAppearance: Double,
        lowTexturePersistentArea: Double,
        localChange: Double,
        motionJump: Double,
        faceCandidate: Double,
        gradualTransition: Double,
        detailPair: Double,
        detailInnovation: Double,
        detailBoundaryAgreement: Double,
        persistentChange: Double,
        detailChangedArea: Double,
        detailStateMean: Double,
        subjectGeometry: Double,
        facePair: Double,
        facePairInnovation: Double,
        faceStateChange: Double,
        faceChangedArea: Double,
        faceStateMean: Double,
        faceAlignmentShift: Double,
        edgeFlowDiscontinuity: Double,
        edgeFlowWarpFailure: Double,
        edgeFlowBadTileFraction: Double,
        edgeFlowTemporalInnovationSupport: Double,
        edgeFlowTemporalInnovationTileCoverage: Double,
        edgeFlowGlobalVectorDelta: Double,
        edgeFlowGlobalVectorX: Double,
        edgeFlowGlobalVectorY: Double,
        edgeFlowSpatialTileCoverage: Double,
        edgeFlowPriorContextGlobalVectorX: Double,
        edgeFlowPriorContextGlobalVectorY: Double,
        edgeFlowPriorContextSpatialTileCoverage: Double,
        edgeFlowTrajectoryImpulseScore: Double,
        edgeFlowTrajectoryPeriodicMotionFit: Double,
        edgeFlowEffectiveTrajectoryImpulseScore: Double,
        edgeFlowTrajectoryConsensusScore: Double,
        edgeFlowTrajectoryConsensusCoverage: Double,
        edgeFlowAffineImpulseScore: Double,
        edgeFlowSupport: Double,
        edgeFlowRegionalDiscontinuity: Double,
        edgeFlowRegionalWarpFailure: Double,
        edgeFlowRegionalTemporalInnovationSupport: Double,
        edgeFlowRegionalSupport: Double,
        edgeFlowRegionalCoverage: Double,
        edgeFlowRegionalTopologySupport: Double,
        edgeFlowRegionalTopologyCoverage: Double,
        edgeFlowRegionalTopologyTurnover: Double,
        edgeFlowRegionalTrajectorySupport: Double,
        edgeFlowRegionalTrajectoryCoverage: Double,
        edgeFlowRegionalTrajectoryTurnover: Double,
        edgeFlowRegionalImpulseScore: Double,
        edgeFlowTrajectoryStrideMedian: Double,
        edgeFlowTrajectoryStrideMAD: Double,
        edgeFlowTrajectoryStrideCoverage: Double,
        edgeFlowMedianMagnitude: Double,
        edgeFlowMagnitudeMAD: Double,
        edgeFlowMagnitudeStrideRatio: Double,
        edgeFlowImpulseScore: Double,
        edgeFlowBirth: Double,
        edgeFlowDeath: Double,
        edgeFlowTurnoverCoverage: Double,
        cheapEdgeWarpFailure: Double = 0,
        cheapChangedTileFraction: Double = 0,
        cheapEdgeSupport: Double = 0
    ) {
        self.frame = frame
        self.hard = hard
        self.structural = structural
        self.structuralChangedArea = structuralChangedArea
        self.structuralPersistence = structuralPersistence
        self.structuralPersistentArea = structuralPersistentArea
        self.lowTexturePersistentAppearance = lowTexturePersistentAppearance
        self.lowTexturePersistentArea = lowTexturePersistentArea
        self.localChange = localChange
        self.motionJump = motionJump
        self.faceCandidate = faceCandidate
        self.gradualTransition = gradualTransition
        self.detailPair = detailPair
        self.detailInnovation = detailInnovation
        self.detailBoundaryAgreement = detailBoundaryAgreement
        self.persistentChange = persistentChange
        self.detailChangedArea = detailChangedArea
        self.detailStateMean = detailStateMean
        self.subjectGeometry = subjectGeometry
        self.facePair = facePair
        self.facePairInnovation = facePairInnovation
        self.faceStateChange = faceStateChange
        self.faceChangedArea = faceChangedArea
        self.faceStateMean = faceStateMean
        self.faceAlignmentShift = faceAlignmentShift
        self.edgeFlowDiscontinuity = edgeFlowDiscontinuity
        self.edgeFlowWarpFailure = edgeFlowWarpFailure
        self.edgeFlowBadTileFraction = edgeFlowBadTileFraction
        self.edgeFlowTemporalInnovationSupport = edgeFlowTemporalInnovationSupport
        self.edgeFlowTemporalInnovationTileCoverage = edgeFlowTemporalInnovationTileCoverage
        self.edgeFlowGlobalVectorDelta = edgeFlowGlobalVectorDelta
        self.edgeFlowGlobalVectorX = edgeFlowGlobalVectorX
        self.edgeFlowGlobalVectorY = edgeFlowGlobalVectorY
        self.edgeFlowSpatialTileCoverage = edgeFlowSpatialTileCoverage
        self.edgeFlowPriorContextGlobalVectorX = edgeFlowPriorContextGlobalVectorX
        self.edgeFlowPriorContextGlobalVectorY = edgeFlowPriorContextGlobalVectorY
        self.edgeFlowPriorContextSpatialTileCoverage =
            edgeFlowPriorContextSpatialTileCoverage
        self.edgeFlowTrajectoryImpulseScore = edgeFlowTrajectoryImpulseScore
        self.edgeFlowTrajectoryPeriodicMotionFit = edgeFlowTrajectoryPeriodicMotionFit
        self.edgeFlowEffectiveTrajectoryImpulseScore =
            edgeFlowEffectiveTrajectoryImpulseScore
        self.edgeFlowTrajectoryConsensusScore = edgeFlowTrajectoryConsensusScore
        self.edgeFlowTrajectoryConsensusCoverage = edgeFlowTrajectoryConsensusCoverage
        self.edgeFlowAffineImpulseScore = edgeFlowAffineImpulseScore
        self.edgeFlowSupport = edgeFlowSupport
        self.edgeFlowRegionalDiscontinuity = edgeFlowRegionalDiscontinuity
        self.edgeFlowRegionalWarpFailure = edgeFlowRegionalWarpFailure
        self.edgeFlowRegionalTemporalInnovationSupport = edgeFlowRegionalTemporalInnovationSupport
        self.edgeFlowRegionalSupport = edgeFlowRegionalSupport
        self.edgeFlowRegionalCoverage = edgeFlowRegionalCoverage
        self.edgeFlowRegionalTopologySupport = edgeFlowRegionalTopologySupport
        self.edgeFlowRegionalTopologyCoverage = edgeFlowRegionalTopologyCoverage
        self.edgeFlowRegionalTopologyTurnover = edgeFlowRegionalTopologyTurnover
        self.edgeFlowRegionalTrajectorySupport = edgeFlowRegionalTrajectorySupport
        self.edgeFlowRegionalTrajectoryCoverage = edgeFlowRegionalTrajectoryCoverage
        self.edgeFlowRegionalTrajectoryTurnover = edgeFlowRegionalTrajectoryTurnover
        self.edgeFlowRegionalImpulseScore = edgeFlowRegionalImpulseScore
        self.edgeFlowTrajectoryStrideMedian = edgeFlowTrajectoryStrideMedian
        self.edgeFlowTrajectoryStrideMAD = edgeFlowTrajectoryStrideMAD
        self.edgeFlowTrajectoryStrideCoverage = edgeFlowTrajectoryStrideCoverage
        self.edgeFlowMedianMagnitude = edgeFlowMedianMagnitude
        self.edgeFlowMagnitudeMAD = edgeFlowMagnitudeMAD
        self.edgeFlowMagnitudeStrideRatio = edgeFlowMagnitudeStrideRatio
        self.edgeFlowImpulseScore = edgeFlowImpulseScore
        self.edgeFlowBirth = edgeFlowBirth
        self.edgeFlowDeath = edgeFlowDeath
        self.edgeFlowTurnoverCoverage = edgeFlowTurnoverCoverage
        self.cheapEdgeWarpFailure = cheapEdgeWarpFailure
        self.cheapChangedTileFraction = cheapChangedTileFraction
        self.cheapEdgeSupport = cheapEdgeSupport
    }
}

public struct CutAnalysisResult: Codable, Equatable, Sendable {
    public let level: CutAnalysisLevel
    public let sourceFPS: Double
    public let totalFrames: Int
    public let decodedFrameCount: Int
    public let candidateCount: Int
    public let verifiedCount: Int
    public let rejectedCount: Int
    public let boundaries: [CutBoundary]
    public let decodeSeconds: TimeInterval
    public let featureExtractionSeconds: TimeInterval
    public let candidateSeconds: TimeInterval
    public let refinementSeconds: TimeInterval
    public let verificationSeconds: TimeInterval
    public let analysisSeconds: TimeInterval

    public var detectedFrames: [Int] {
        boundaries.map(\.frame)
    }

    public var totalSeconds: TimeInterval {
        decodeSeconds + analysisSeconds
    }

    public init(
        level: CutAnalysisLevel,
        sourceFPS: Double,
        totalFrames: Int,
        decodedFrameCount: Int,
        candidateCount: Int,
        verifiedCount: Int,
        rejectedCount: Int,
        boundaries: [CutBoundary],
        decodeSeconds: TimeInterval,
        featureExtractionSeconds: TimeInterval,
        candidateSeconds: TimeInterval,
        refinementSeconds: TimeInterval,
        verificationSeconds: TimeInterval,
        analysisSeconds: TimeInterval
    ) {
        self.level = level
        self.sourceFPS = sourceFPS
        self.totalFrames = totalFrames
        self.decodedFrameCount = decodedFrameCount
        self.candidateCount = candidateCount
        self.verifiedCount = verifiedCount
        self.rejectedCount = rejectedCount
        self.boundaries = boundaries
        self.decodeSeconds = decodeSeconds
        self.featureExtractionSeconds = featureExtractionSeconds
        self.candidateSeconds = candidateSeconds
        self.refinementSeconds = refinementSeconds
        self.verificationSeconds = verificationSeconds
        self.analysisSeconds = analysisSeconds
    }
}

@_spi(Tuning)
public struct CutAnalysisTuningTelemetry: Codable, Equatable, Sendable {
    public let readerSetupSeconds: TimeInterval
    public let readerWaitSeconds: TimeInterval
    public let canonicalExtractionSeconds: TimeInterval
    public let verificationDetailSeconds: TimeInterval
    public let orientationScaleSeconds: TimeInterval
    public let sobelSeconds: TimeInterval
    public let cheapEdgeSeconds: TimeInterval
    public let visionRequestCount: Int
    public let independentVisionRequestCount: Int
    public let forcedContextVisionRequestCount: Int
    public let visionSeconds: TimeInterval
    public let metricConstructionSeconds: TimeInterval
    public let gradualSeedCount: Int
    /// Every bounded gradual-transition window considered before cheap rejection.
    public let gradualFullWindowCount: Int
    /// Windows that reached full photometric validation after cheap rejection.
    public let gradualEvaluatedWindowCount: Int
    public let gradualAcceptedIntervalCount: Int
    public let callbackCount: Int
    public let callbackSeconds: TimeInterval
    public let scratchPeakBytes: UInt64
    public let cacheBytes: UInt64
    public let timeToFirstBoundarySeconds: TimeInterval?
    public let totalWallSeconds: TimeInterval
}

@_spi(Tuning)
public struct CutAnalysisTuningRun: Codable, Equatable, Sendable {
    public let result: CutAnalysisResult
    public let telemetry: CutAnalysisTuningTelemetry
}

enum CutAnalysisTuningVisionRequestKind {
    case independentNomination
    case forcedContext
}

final class CutAnalysisTuningTelemetryCollector: @unchecked Sendable {
    private struct State {
        var readerSetupSeconds: TimeInterval = 0
        var readerWaitSeconds: TimeInterval = 0
        var canonicalExtractionSeconds: TimeInterval = 0
        var verificationDetailSeconds: TimeInterval = 0
        var orientationScaleSeconds: TimeInterval = 0
        var sobelSeconds: TimeInterval = 0
        var cheapEdgeSeconds: TimeInterval = 0
        var visionRequestCount = 0
        var independentVisionRequestCount = 0
        var forcedContextVisionRequestCount = 0
        var visionSeconds: TimeInterval = 0
        var metricConstructionSeconds: TimeInterval = 0
        var gradualSeedCount = 0
        var gradualFullWindowCount = 0
        var gradualEvaluatedWindowCount = 0
        var gradualAcceptedIntervalCount = 0
        var callbackCount = 0
        var callbackSeconds: TimeInterval = 0
        var scratchPeakBytes: UInt64 = 0
        var timeToFirstBoundarySeconds: TimeInterval?
    }

    private let startedUptime: TimeInterval
    private let lock = NSLock()
    private var state = State()

    init(startedUptime: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        self.startedUptime = startedUptime
    }

    func recordReaderSetup(seconds: TimeInterval) {
        update { $0.readerSetupSeconds += max(0, seconds) }
    }

    func recordReaderWait(seconds: TimeInterval) {
        update { $0.readerWaitSeconds += max(0, seconds) }
    }

    func recordCanonicalExtraction(seconds: TimeInterval) {
        update { $0.canonicalExtractionSeconds += max(0, seconds) }
    }

    func recordVerificationDetail(seconds: TimeInterval) {
        update { $0.verificationDetailSeconds += max(0, seconds) }
    }

    func recordOrientationScale(seconds: TimeInterval) {
        update { $0.orientationScaleSeconds += max(0, seconds) }
    }

    func recordSobel(seconds: TimeInterval) {
        update { $0.sobelSeconds += max(0, seconds) }
    }

    func recordCheapEdge(seconds: TimeInterval) {
        update { $0.cheapEdgeSeconds += max(0, seconds) }
    }

    func recordVisionRequest(
        kind: CutAnalysisTuningVisionRequestKind,
        seconds: TimeInterval
    ) {
        update {
            $0.visionRequestCount += 1
            switch kind {
            case .independentNomination:
                $0.independentVisionRequestCount += 1
            case .forcedContext:
                $0.forcedContextVisionRequestCount += 1
            }
            $0.visionSeconds += max(0, seconds)
        }
    }

    func recordMetricConstruction(seconds: TimeInterval) {
        update { $0.metricConstructionSeconds += max(0, seconds) }
    }

    func recordGradualScan(
        seeds: Int,
        fullWindows: Int,
        evaluatedWindows: Int,
        acceptedIntervals: Int
    ) {
        update {
            $0.gradualSeedCount += max(0, seeds)
            $0.gradualFullWindowCount += max(0, fullWindows)
            $0.gradualEvaluatedWindowCount += max(0, evaluatedWindows)
            $0.gradualAcceptedIntervalCount += max(0, acceptedIntervals)
        }
    }

    func recordCallback(seconds: TimeInterval) {
        update {
            $0.callbackCount += 1
            $0.callbackSeconds += max(0, seconds)
            if $0.timeToFirstBoundarySeconds == nil {
                $0.timeToFirstBoundarySeconds = max(
                    0,
                    ProcessInfo.processInfo.systemUptime - startedUptime
                )
            }
        }
    }

    func recordScratchBytes(_ bytes: UInt64) {
        update { $0.scratchPeakBytes = max($0.scratchPeakBytes, bytes) }
    }

    func snapshot(
        cacheBytes: UInt64,
        totalWallSeconds: TimeInterval
    ) -> CutAnalysisTuningTelemetry {
        lock.lock()
        defer { lock.unlock() }
        return CutAnalysisTuningTelemetry(
            readerSetupSeconds: state.readerSetupSeconds,
            readerWaitSeconds: state.readerWaitSeconds,
            canonicalExtractionSeconds: state.canonicalExtractionSeconds,
            verificationDetailSeconds: state.verificationDetailSeconds,
            orientationScaleSeconds: state.orientationScaleSeconds,
            sobelSeconds: state.sobelSeconds,
            cheapEdgeSeconds: state.cheapEdgeSeconds,
            visionRequestCount: state.visionRequestCount,
            independentVisionRequestCount: state.independentVisionRequestCount,
            forcedContextVisionRequestCount: state.forcedContextVisionRequestCount,
            visionSeconds: state.visionSeconds,
            metricConstructionSeconds: state.metricConstructionSeconds,
            gradualSeedCount: state.gradualSeedCount,
            gradualFullWindowCount: state.gradualFullWindowCount,
            gradualEvaluatedWindowCount: state.gradualEvaluatedWindowCount,
            gradualAcceptedIntervalCount: state.gradualAcceptedIntervalCount,
            callbackCount: state.callbackCount,
            callbackSeconds: state.callbackSeconds,
            scratchPeakBytes: state.scratchPeakBytes,
            cacheBytes: cacheBytes,
            timeToFirstBoundarySeconds: state.timeToFirstBoundarySeconds,
            totalWallSeconds: max(0, totalWallSeconds)
        )
    }

    private func update(_ body: (inout State) -> Void) {
        lock.lock()
        body(&state)
        lock.unlock()
    }
}

public enum CutAnalysisProgressStage: String, Codable, Sendable {
    case preparing
    case decoding
    case hardCuts = "hard_cuts"
    case structuralCuts = "structural_cuts"
    case localChanges = "local_changes"
    case motionJumps = "motion_jumps"
    case faceCandidates = "face_candidates"
    case gradualTransitions = "gradual_transitions"
    case refining
    case complete
}

public struct CutAnalysisProgress: Codable, Equatable, Sendable {
    public let stage: CutAnalysisProgressStage
    public let completedUnits: Int
    public let totalUnits: Int

    public var fractionCompleted: Double {
        guard totalUnits > 0 else { return 0 }
        return min(1, max(0, Double(completedUnits) / Double(totalUnits)))
    }

    public init(stage: CutAnalysisProgressStage, completedUnits: Int, totalUnits: Int) {
        self.stage = stage
        self.completedUnits = completedUnits
        self.totalUnits = totalUnits
    }
}

public typealias CutAnalysisProgressHandler = @Sendable (CutAnalysisProgress) -> Void
public typealias CutBoundaryResolvedHandler = @Sendable (_ boundary: CutBoundary, _ index: Int) async -> Void

public struct CutAnalysisSourceMetadata: Codable, Equatable, Sendable {
    public let sourceFPS: Double
    public let totalFrames: Int
    public let durationSeconds: Double

    public init(sourceFPS: Double, totalFrames: Int, durationSeconds: Double) {
        self.sourceFPS = sourceFPS
        self.totalFrames = totalFrames
        self.durationSeconds = durationSeconds
    }
}

/// Benchmark-only engine knobs. Each flag isolates one cost source so a
/// Pareto benchmark can measure its time and its exact-frame accuracy effect
/// independently. `shipping` is the behaviour of this source version.
@_spi(Tuning)
public struct CutAnalysisEngineOptions: Codable, Equatable, Sendable {
    /// Level-scaled verification lattice that no detector reads.
    public var verificationLattice: Bool
    /// Positional cadence nominations added on top of edge nominations.
    public var cadenceAudit: Bool
    /// Level +10 sends every adjacent pair to Vision.
    public var plusTenEveryPair: Bool
    /// Longest decoded side requested from the reader; nil keeps the source size.
    public var decodeMaximumLongSide: Int?
    /// Minimum edge-nomination score for levels -10...-2; nil keeps the
    /// linear schedule. Higher levels always keep the linear schedule, so
    /// nominations stay nested.
    public var fastTierEdgeThreshold: Float?

    public init(
        verificationLattice: Bool,
        cadenceAudit: Bool,
        plusTenEveryPair: Bool,
        decodeMaximumLongSide: Int?,
        fastTierEdgeThreshold: Float? = nil
    ) {
        self.verificationLattice = verificationLattice
        self.cadenceAudit = cadenceAudit
        self.plusTenEveryPair = plusTenEveryPair
        self.decodeMaximumLongSide = decodeMaximumLongSide
        self.fastTierEdgeThreshold = fastTierEdgeThreshold
    }

    /// Sealed v1.3.4 behaviour, kept so benchmarks can reproduce it exactly.
    public static let legacyV134 = Self(
        verificationLattice: true,
        cadenceAudit: true,
        plusTenEveryPair: true,
        decodeMaximumLongSide: nil
    )

    /// v1.4.0 (CUT015E): no unread verification lattice, no positional
    /// cadence nominations, and an edge-only prefilter of 0.60 for the fast
    /// tier (-10...-2). Every accepted boundary of the benchmark had an edge
    /// score of at least 0.73 at those levels.
    public static let v140 = Self(
        verificationLattice: false,
        cadenceAudit: false,
        plusTenEveryPair: true,
        decodeMaximumLongSide: nil,
        fastTierEdgeThreshold: 0.60
    )

    public static let shipping = v140
}

public struct CutAnalysisResourcePolicy: Codable, Equatable, Sendable {
    /// The tune cache intentionally keeps reusable low-resolution features for
    /// every source frame. Refuse an unbounded allocation instead of letting a
    /// long Photos asset push the process into memory pressure termination.
    public let maximumCachedFrames: Int

    public static let mobileDefault = Self(maximumCachedFrames: 120_000)

    public init(maximumCachedFrames: Int) {
        self.maximumCachedFrames = max(1, maximumCachedFrames)
    }
}

public final class CutAnalysisCancellationToken: @unchecked Sendable {
    private static let backgroundCPUUtilizationTarget: TimeInterval = 0.60
    private static let backgroundCPUSleepSliceSeconds: TimeInterval = 0.05
    private static let backgroundCPUMaximumIdleSecondsPerOperation: TimeInterval = 10

    private let lock = NSLock()
    private var cancelled = false
    private var backgroundSafeComputePreferred = false

    public init() {}

    public var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    public var prefersBackgroundSafeCompute: Bool {
        lock.lock()
        defer { lock.unlock() }
        return backgroundSafeComputePreferred
    }

    public func setPrefersBackgroundSafeCompute(_ preferred: Bool) {
        lock.lock()
        backgroundSafeComputePreferred = preferred
        lock.unlock()
    }

    public func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    func throwIfCancelled() throws {
        if isCancelled || Task.isCancelled {
            throw CutAnalysisError.cancelled
        }
    }

    struct BackgroundCPUUsageSnapshot {
        let wallSeconds: TimeInterval
        let processCPUSeconds: TimeInterval
    }

    func backgroundCPUUsageSnapshot(
        wallClock: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        processCPUClock: () -> TimeInterval = CutAnalysisCancellationToken.processCPUSeconds
    ) -> BackgroundCPUUsageSnapshot {
        BackgroundCPUUsageSnapshot(
            wallSeconds: wallClock(),
            processCPUSeconds: processCPUClock()
        )
    }

    func paceBackgroundCPU(
        after started: BackgroundCPUUsageSnapshot?,
        wallClock: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        processCPUClock: () -> TimeInterval = CutAnalysisCancellationToken.processCPUSeconds,
        sleep: (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }
    ) throws {
        guard let started, prefersBackgroundSafeCompute else { return }
        var fixedFallbackIdleSeconds: TimeInterval?
        var sleptSeconds = 0.0
        while true {
            try throwIfCancelled()
            guard prefersBackgroundSafeCompute else { return }
            let elapsed = max(0, wallClock() - started.wallSeconds)
            guard elapsed.isFinite else { return }
            let measuredProcessCPUSeconds = processCPUClock()
                - started.processCPUSeconds
            let idleSeconds: TimeInterval
            if let fixedFallbackIdleSeconds {
                idleSeconds = fixedFallbackIdleSeconds
            } else if measuredProcessCPUSeconds.isFinite {
                idleSeconds = max(
                    0,
                    max(0, measuredProcessCPUSeconds)
                        / Self.backgroundCPUUtilizationTarget - elapsed
                )
            } else {
                fixedFallbackIdleSeconds = elapsed
                    * (1 / Self.backgroundCPUUtilizationTarget - 1)
                continue
            }
            guard idleSeconds > 0 else { return }
            let remainingIdleLimit = Self.backgroundCPUMaximumIdleSecondsPerOperation
                - sleptSeconds
            guard remainingIdleLimit > 0 else {
                throw CutAnalysisError.backgroundCPUOvercommitted
            }
            let slice = min(
                idleSeconds,
                Self.backgroundCPUSleepSliceSeconds,
                remainingIdleLimit
            )
            sleep(slice)
            sleptSeconds += slice
            if fixedFallbackIdleSeconds != nil {
                fixedFallbackIdleSeconds = idleSeconds - slice
            }
        }
    }

    private static func processCPUSeconds() -> TimeInterval {
        #if canImport(Darwin)
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return .nan }
        return TimeInterval(usage.ru_utime.tv_sec)
            + TimeInterval(usage.ru_utime.tv_usec) / 1_000_000
            + TimeInterval(usage.ru_stime.tv_sec)
            + TimeInterval(usage.ru_stime.tv_usec) / 1_000_000
        #else
        return .nan
        #endif
    }
}

public enum CutAnalysisError: Error, Equatable, Sendable {
    case invalidLevel(Int)
    case invalidProfile(String)
    case missingVideoTrack
    case cannotCreateReader(String)
    case cannotStartReader
    case unsupportedPixelBuffer
    case decodeFailed(String)
    case resourceLimitExceeded(requiredFrames: Int, maximumFrames: Int)
    case insufficientFeatureCache(preparedLevel: Int, requestedLevel: Int)
    case backgroundCPUOvercommitted
    case cancelled
}

extension CutAnalysisError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .invalidLevel(level):
            "Cut-analysis level \(level) is outside -10...+10."
        case let .invalidProfile(reason):
            "Invalid cut-analysis profile: \(reason)"
        case .missingVideoTrack:
            "The source contains no video track."
        case let .cannotCreateReader(reason):
            "The video reader could not be created: \(reason)"
        case .cannotStartReader:
            "The video reader could not start."
        case .unsupportedPixelBuffer:
            "The decoder did not provide a supported bi-planar YUV frame."
        case let .decodeFailed(reason):
            "Video decoding failed: \(reason)"
        case let .resourceLimitExceeded(requiredFrames, maximumFrames):
            "The reusable feature cache requires \(requiredFrames) frames; the configured limit is \(maximumFrames)."
        case let .insufficientFeatureCache(preparedLevel, requestedLevel):
            "The feature cache was prepared for level \(preparedLevel), not the requested level \(requestedLevel)."
        case .backgroundCPUOvercommitted:
            "Background CPU load stayed above the safe analysis budget."
        case .cancelled:
            "Cut analysis was cancelled."
        }
    }
}
