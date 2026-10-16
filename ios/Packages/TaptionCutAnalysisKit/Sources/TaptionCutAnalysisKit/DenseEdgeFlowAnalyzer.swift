import Accelerate
import CoreVideo
import Foundation
@preconcurrency import Vision

/// Compact signed flow vectors for the fixed 16x9 physical analysis lattice.
/// Unsupported tiles use one sentinel component; supported values retain
/// 1/64-pixel precision without keeping Vision's full 320x180 field alive.
struct DenseFlowTileGrid: Equatable, Sendable {
    static let columns = 16
    static let rows = 9
    static let tileCount = columns * rows

    private static let quantizationScale: Float = 64
    private static let unsupported = Int16.min

    let components: [Int16]
    let activeTileCount: Int

    init(vectors: [SIMD2<Float>?], activeTileCount: Int = tileCount) {
        precondition(vectors.count == Self.tileCount)
        var components: [Int16] = []
        components.reserveCapacity(Self.tileCount * 2)
        for vector in vectors {
            guard let vector else {
                components.append(Self.unsupported)
                components.append(Self.unsupported)
                continue
            }
            components.append(Self.quantize(vector.x))
            components.append(Self.quantize(vector.y))
        }
        self.components = components
        self.activeTileCount = min(Self.tileCount, max(0, activeTileCount))
    }

    static let empty = Self(
        vectors: Array(repeating: nil, count: tileCount),
        activeTileCount: 0
    )

    func vector(at index: Int) -> SIMD2<Double>? {
        guard (0 ..< Self.tileCount).contains(index) else { return nil }
        let horizontal = components[index * 2]
        let vertical = components[index * 2 + 1]
        guard horizontal != Self.unsupported, vertical != Self.unsupported else {
            return nil
        }
        return SIMD2(
            Double(horizontal) / Double(Self.quantizationScale),
            Double(vertical) / Double(Self.quantizationScale)
        )
    }

    func robustAffineSummary() -> DenseFlowAffineSummary {
        let supported = (0 ..< Self.tileCount).filter { vector(at: $0) != nil }
        guard supported.count >= 8,
              let initial = affineFit(indices: supported) else {
            return .zero
        }
        let residuals = supported.map { index in
            affineResidual(index: index, summary: initial)
        }
        let center = Self.median(residuals)
        let deviation = Self.median(residuals.map { abs($0 - center) })
        let limit = max(0.35, center + 2.5 * max(0.04, deviation))
        let inliers = zip(supported, residuals).compactMap { index, residual in
            residual <= limit ? index : nil
        }
        guard inliers.count >= max(8, supported.count / 2),
              let refined = affineFit(indices: inliers) else {
            return initial
        }
        return refined
    }

    private func affineFit(indices: [Int]) -> DenseFlowAffineSummary? {
        var normal = Array(
            repeating: Array(repeating: 0.0, count: 3),
            count: 3
        )
        var horizontal = Array(repeating: 0.0, count: 3)
        var vertical = Array(repeating: 0.0, count: 3)
        for index in indices {
            guard let vector = vector(at: index) else { continue }
            let position = Self.normalizedPosition(at: index)
            let basis = [1.0, position.x, position.y]
            for row in 0 ..< 3 {
                horizontal[row] += basis[row] * vector.x
                vertical[row] += basis[row] * vector.y
                for column in 0 ..< 3 {
                    normal[row][column] += basis[row] * basis[column]
                }
            }
        }
        guard let horizontalFit = Self.solve3x3(normal, rhs: horizontal),
              let verticalFit = Self.solve3x3(normal, rhs: vertical) else {
            return nil
        }
        return DenseFlowAffineSummary(
            translationX: Float(horizontalFit[0]),
            translationY: Float(verticalFit[0]),
            horizontalX: Float(horizontalFit[1]),
            horizontalY: Float(horizontalFit[2]),
            verticalX: Float(verticalFit[1]),
            verticalY: Float(verticalFit[2])
        )
    }

    private func affineResidual(
        index: Int,
        summary: DenseFlowAffineSummary
    ) -> Double {
        guard let vector = vector(at: index) else { return .infinity }
        let position = Self.normalizedPosition(at: index)
        let predicted = summary.vector(at: position)
        return hypot(vector.x - predicted.x, vector.y - predicted.y)
    }

    private static func normalizedPosition(at index: Int) -> SIMD2<Double> {
        let column = index % columns
        let row = index / columns
        return SIMD2(
            (Double(column) + 0.5) * 2 / Double(columns) - 1,
            (Double(row) + 0.5) * 2 / Double(rows) - 1
        )
    }

    private static func quantize(_ value: Float) -> Int16 {
        let scaled = Int((value * quantizationScale).rounded())
        return Int16(clamping: min(Int(Int16.max), max(Int(Int16.min) + 1, scaled)))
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

    private static func solve3x3(
        _ coefficients: [[Double]],
        rhs: [Double]
    ) -> [Double]? {
        var matrix = zip(coefficients, rhs).map { row, value in row + [value] }
        for pivot in 0 ..< 3 {
            guard let bestRow = (pivot ..< 3).max(by: {
                abs(matrix[$0][pivot]) < abs(matrix[$1][pivot])
            }), abs(matrix[bestRow][pivot]) > 1e-9 else {
                return nil
            }
            if bestRow != pivot { matrix.swapAt(bestRow, pivot) }
            let divisor = matrix[pivot][pivot]
            for column in pivot ..< 4 {
                matrix[pivot][column] /= divisor
            }
            for row in 0 ..< 3 where row != pivot {
                let factor = matrix[row][pivot]
                for column in pivot ..< 4 {
                    matrix[row][column] -= factor * matrix[pivot][column]
                }
            }
        }
        return matrix.map { $0[3] }
    }
}

struct DenseFlowAffineSummary: Equatable, Sendable {
    let translationX: Float
    let translationY: Float
    let horizontalX: Float
    let horizontalY: Float
    let verticalX: Float
    let verticalY: Float

    static let zero = Self(
        translationX: 0,
        translationY: 0,
        horizontalX: 0,
        horizontalY: 0,
        verticalX: 0,
        verticalY: 0
    )

    func vector(at position: SIMD2<Double>) -> SIMD2<Double> {
        SIMD2(
            Double(translationX) + Double(horizontalX) * position.x
                + Double(horizontalY) * position.y,
            Double(translationY) + Double(verticalX) * position.x
                + Double(verticalY) * position.y
        )
    }
}

/// Scalar evidence for one adjacent-frame transition. The detector deliberately
/// describes failed edge correspondence and a change in the flow trajectory;
/// the magnitude of the current flow field is never a boundary score by itself.
struct DenseEdgeFlowEvidence: Equatable, Sendable {
    /// `false` means this adjacent pair was intentionally not sent to Vision.
    /// It must not be interpreted as a measured zero by temporal gates.
    let wasEvaluated: Bool
    var wasIndependentlyNominated: Bool
    var nominationMinimumLevel: Int
    var trajectoryContextMinimumLevel: Int
    let edgeWarpFailure: Float
    let badTileFraction: Float
    let flowTemporalInnovationSupport: Float
    let flowTemporalInnovationTileCoverage: Float
    let globalVectorDelta: Float
    let globalVectorX: Float
    let globalVectorY: Float
    let flowSpatialTileCoverage: Float
    var priorContextGlobalVectorX: Float
    var priorContextGlobalVectorY: Float
    var priorContextSpatialTileCoverage: Float
    var priorContextTopologyScore: Float
    var hasPriorContextTopology: Bool
    let flowTileGrid: DenseFlowTileGrid
    var priorContextFlowTileGrid: DenseFlowTileGrid
    let flowAffineSummary: DenseFlowAffineSummary
    var priorContextFlowAffineSummary: DenseFlowAffineSummary
    let cheapEdgeWarpFailure: Float
    let cheapChangedTileFraction: Float
    let cheapEdgeSupport: Float
    let edgeSupport: Float
    let regionalEdgeWarpFailure: Float
    let regionalFlowTemporalInnovationSupport: Float
    let regionalEdgeSupport: Float
    let regionalCoverage: Float
    let edgeBirth: Float
    let edgeDeath: Float
    let edgeTurnoverCoverage: Float
    let regionalTopologyEdgeSupport: Float
    let regionalTopologyCoverage: Float
    let regionalTopologyTurnover: Float
    let regionalTrajectoryEdgeSupport: Float
    let regionalTrajectoryCoverage: Float
    let regionalTrajectoryTurnover: Float
    let trajectoryStrideMedian: Float
    let trajectoryStrideMAD: Float
    let trajectoryStrideCoverage: Float
    let flowMedianMagnitude: Float
    let flowMagnitudeMAD: Float

    init(
        wasEvaluated: Bool = true,
        wasIndependentlyNominated: Bool = true,
        nominationMinimumLevel: Int = -10,
        trajectoryContextMinimumLevel: Int = -10,
        edgeWarpFailure: Float,
        badTileFraction: Float,
        flowTemporalInnovationSupport: Float,
        flowTemporalInnovationTileCoverage: Float = 0,
        globalVectorDelta: Float,
        globalVectorX: Float = 0,
        globalVectorY: Float = 0,
        flowSpatialTileCoverage: Float = 0,
        priorContextGlobalVectorX: Float = 0,
        priorContextGlobalVectorY: Float = 0,
        priorContextSpatialTileCoverage: Float = 0,
        priorContextTopologyScore: Float = 0,
        hasPriorContextTopology: Bool = false,
        flowTileGrid: DenseFlowTileGrid = .empty,
        priorContextFlowTileGrid: DenseFlowTileGrid = .empty,
        flowAffineSummary: DenseFlowAffineSummary? = nil,
        priorContextFlowAffineSummary: DenseFlowAffineSummary? = nil,
        cheapEdgeWarpFailure: Float? = nil,
        cheapChangedTileFraction: Float? = nil,
        cheapEdgeSupport: Float? = nil,
        edgeSupport: Float,
        regionalEdgeWarpFailure: Float = 0,
        regionalFlowTemporalInnovationSupport: Float = 0,
        regionalEdgeSupport: Float = 0,
        regionalCoverage: Float = 0,
        edgeBirth: Float = 0,
        edgeDeath: Float = 0,
        edgeTurnoverCoverage: Float = 0,
        regionalTopologyEdgeSupport: Float = 0,
        regionalTopologyCoverage: Float = 0,
        regionalTopologyTurnover: Float = 0,
        regionalTrajectoryEdgeSupport: Float = 0,
        regionalTrajectoryCoverage: Float = 0,
        regionalTrajectoryTurnover: Float = 0,
        trajectoryStrideMedian: Float = 0,
        trajectoryStrideMAD: Float = 0,
        trajectoryStrideCoverage: Float = 0,
        flowMedianMagnitude: Float = 0,
        flowMagnitudeMAD: Float = 0
    ) {
        self.wasEvaluated = wasEvaluated
        self.wasIndependentlyNominated = wasIndependentlyNominated
        self.nominationMinimumLevel = nominationMinimumLevel
        self.trajectoryContextMinimumLevel = trajectoryContextMinimumLevel
        self.edgeWarpFailure = edgeWarpFailure
        self.badTileFraction = badTileFraction
        self.flowTemporalInnovationSupport = flowTemporalInnovationSupport
        self.flowTemporalInnovationTileCoverage = flowTemporalInnovationTileCoverage
        self.globalVectorDelta = globalVectorDelta
        self.globalVectorX = globalVectorX
        self.globalVectorY = globalVectorY
        self.flowSpatialTileCoverage = flowSpatialTileCoverage
        self.priorContextGlobalVectorX = priorContextGlobalVectorX
        self.priorContextGlobalVectorY = priorContextGlobalVectorY
        self.priorContextSpatialTileCoverage = priorContextSpatialTileCoverage
        self.priorContextTopologyScore = priorContextTopologyScore
        self.hasPriorContextTopology = hasPriorContextTopology
        self.flowTileGrid = flowTileGrid
        self.priorContextFlowTileGrid = priorContextFlowTileGrid
        self.flowAffineSummary = flowAffineSummary ?? flowTileGrid.robustAffineSummary()
        self.priorContextFlowAffineSummary = priorContextFlowAffineSummary
            ?? priorContextFlowTileGrid.robustAffineSummary()
        self.cheapEdgeWarpFailure = cheapEdgeWarpFailure ?? edgeWarpFailure
        self.cheapChangedTileFraction = cheapChangedTileFraction ?? badTileFraction
        self.cheapEdgeSupport = cheapEdgeSupport ?? edgeSupport
        self.edgeSupport = edgeSupport
        self.regionalEdgeWarpFailure = regionalEdgeWarpFailure
        self.regionalFlowTemporalInnovationSupport = regionalFlowTemporalInnovationSupport
        self.regionalEdgeSupport = regionalEdgeSupport
        self.regionalCoverage = regionalCoverage
        self.edgeBirth = edgeBirth
        self.edgeDeath = edgeDeath
        self.edgeTurnoverCoverage = edgeTurnoverCoverage
        self.regionalTopologyEdgeSupport = regionalTopologyEdgeSupport
        self.regionalTopologyCoverage = regionalTopologyCoverage
        self.regionalTopologyTurnover = regionalTopologyTurnover
        self.regionalTrajectoryEdgeSupport = regionalTrajectoryEdgeSupport
        self.regionalTrajectoryCoverage = regionalTrajectoryCoverage
        self.regionalTrajectoryTurnover = regionalTrajectoryTurnover
        self.trajectoryStrideMedian = trajectoryStrideMedian
        self.trajectoryStrideMAD = trajectoryStrideMAD
        self.trajectoryStrideCoverage = trajectoryStrideCoverage
        self.flowMedianMagnitude = flowMedianMagnitude
        self.flowMagnitudeMAD = flowMagnitudeMAD
    }

    static let zero = Self(
        wasEvaluated: false,
        wasIndependentlyNominated: false,
        nominationMinimumLevel: 11,
        trajectoryContextMinimumLevel: 11,
        edgeWarpFailure: 0,
        badTileFraction: 0,
        flowTemporalInnovationSupport: 0,
        globalVectorDelta: 0,
        edgeSupport: 0
    )

    static let evaluatedZero = Self(
        edgeWarpFailure: 0,
        badTileFraction: 0,
        flowTemporalInnovationSupport: 0,
        globalVectorDelta: 0,
        edgeSupport: 0
    )

    var discontinuityScore: Float {
        let topologyBreak = min(
            edgeWarpFailure / DenseEdgeFlowAnalyzer.topologyFailureThreshold,
            badTileFraction / DenseEdgeFlowAnalyzer.topologyTileThreshold
        )
        let trajectoryBreak = min(
            globalVectorDelta / DenseEdgeFlowAnalyzer.globalVectorDeltaThreshold,
            flowTemporalInnovationSupport / DenseEdgeFlowAnalyzer.temporalSupportThreshold
        )
        let regionalTopologyBreak: Float =
            regionalTopologyEdgeSupport >= DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport
                && regionalTopologyCoverage >= DenseEdgeFlowAnalyzer.minimumRegionalCoverage
            ? regionalEdgeWarpFailure / DenseEdgeFlowAnalyzer.regionalTopologyFailureThreshold
            : 0
        let regionalTrajectoryBreak: Float =
            regionalTrajectoryEdgeSupport >= DenseEdgeFlowAnalyzer.minimumRegionalEdgeSupport
                && regionalTrajectoryCoverage >= DenseEdgeFlowAnalyzer.minimumRegionalCoverage
            ? regionalFlowTemporalInnovationSupport
                / DenseEdgeFlowAnalyzer.regionalTemporalSupportThreshold
            : 0
        return max(
            0,
            min(
                1,
                max(
                    topologyBreak,
                    trajectoryBreak,
                    max(regionalTopologyBreak, regionalTrajectoryBreak)
                )
            )
        )
    }

    var isBoundary: Bool {
        max(edgeSupport, regionalEdgeSupport) >= DenseEdgeFlowAnalyzer.minimumEdgeSupport
            && discontinuityScore >= 1
    }
}

struct DenseEdgeFlowEvidencePatch: Sendable {
    /// Zero identifies the latest decoded adjacent transition, one the pair
    /// immediately before it. Offsets keep patches exact across decoder resets
    /// caused by missing CFR samples.
    let transitionOffsetFromEnd: Int
    let evidence: DenseEdgeFlowEvidence
}

/// Edge-only evidence calculated before the expensive Vision request. It may
/// nominate a pair for verification, but can never publish a boundary.
struct CutCheapEdgeEvidence: Equatable, Sendable {
    let warpFailure: Float
    let changedTileFraction: Float
    let edgeSupport: Float

    var nominationScore: Float {
        guard edgeSupport >= 0.01 else { return 0 }
        return max(warpFailure, changedTileFraction)
    }
}

/// A serial, stateful adjacent-frame stream used by the cut-analysis cascade.
///
/// Input frames must be NV12 and share one orientation. The stream retains a
/// bounded twenty-two-frame 320x180 ring for fixed trajectory-owner context.
/// It is intentionally not `Sendable`; calls are serialized by its lock so
/// Vision never evaluates more than one pair at a time.
final class DenseEdgeFlowAnalyzer {
    static let analysisWidth = 320
    static let analysisHeight = 180

    static let minimumEdgeSupport: Float = 0.025
    static let topologyFailureThreshold: Float = 0.34
    static let topologyTileThreshold: Float = 0.28
    static let globalVectorDeltaThreshold: Float = 0.75
    static let temporalSupportThreshold: Float = 0.42
    static let regionalTopologyFailureThreshold: Float = 0.38
    static let regionalTemporalSupportThreshold: Float = 0.32
    static let minimumRegionalEdgeSupport: Float = 0.035
    static let minimumRegionalCoverage: Float = 0.50

    private static let tileColumns = 16
    private static let tileRows = 9
    private static let edgeThreshold: Float = 0.075
    private static let softTurnoverCoverageScale: Float = 0.35
    private static let temporalVectorDeltaThreshold: Float = 0.64
    private static let visionVectorToPixelScale: Float = 1
    private static let maximumPlausibleFlow: Float = 96
    private static let cheapChangedTileThreshold: Float = 0.24

    private struct FrameState {
        let sequence: UInt64
        let pixelBuffer: CVPixelBuffer
        let edges: [Float]
        let activeRect: ActiveRect
    }

    private struct DownscaledFrame {
        let pixelBuffer: CVPixelBuffer
        let activeRect: ActiveRect
    }

    private struct ActiveRect {
        let minimumX: Int
        let minimumY: Int
        let maximumX: Int
        let maximumY: Int

        var pixelCount: Int {
            max(0, maximumX - minimumX) * max(0, maximumY - minimumY)
        }

        func contains(x: Float, y: Float) -> Bool {
            x >= Float(minimumX) && y >= Float(minimumY)
                && x < Float(maximumX) && y < Float(maximumY)
        }
    }

    private struct FlowField {
        let vectors: [SIMD2<Float>]
        let valid: [Bool]
    }

    private struct EdgeWarpMetrics {
        let failure: Float
        let badTileFraction: Float
        let edgeSupport: Float
        let edgeBirth: Float
        let edgeDeath: Float
        let edgeTurnoverCoverage: Float
        let tileFailure: [Float]
        let tileEdgeSupport: [Int]
        let tileTurnover: [Float]
    }

    private struct TemporalInnovationMetrics {
        let support: Float
        let tileCoverage: Float
        let tileSupport: [Int]
        let tileInnovation: [Float]
        let strideMedian: Float
        let strideMAD: Float
        let strideCoverage: Float
    }

    private struct RegionalMetrics {
        let edgeWarpFailure: Float
        let flowTemporalInnovationSupport: Float
        let edgeSupport: Float
        let coverage: Float
        let topologyEdgeSupport: Float
        let topologyCoverage: Float
        let topologyTurnover: Float
        let trajectoryEdgeSupport: Float
        let trajectoryCoverage: Float
        let trajectoryTurnover: Float
    }

    private struct CachedPairFlow {
        let sourceSequence: UInt64
        let targetSequence: UInt64
        let flow: FlowField
        let globalSummary: GlobalFlowSummary

        var globalVector: SIMD2<Float> { globalSummary.vector }
    }

    private struct GlobalFlowSummary {
        let vector: SIMD2<Float>
        let spatialTileCoverage: Float
        let tileGrid: DenseFlowTileGrid
        let affineSummary: DenseFlowAffineSummary
        let medianMagnitude: Float
        let magnitudeMAD: Float
    }

    private struct FlowNominationDecision {
        let isNominated: Bool
        let minimumLevel: Int
    }

    private enum VisionRequestKind {
        case independentNomination
        case forcedContext

        var tuningKind: CutAnalysisTuningVisionRequestKind {
            switch self {
            case .independentNomination:
                .independentNomination
            case .forcedContext:
                .forcedContext
            }
        }
    }

    private struct ActiveTrajectoryContextOwner {
        let transitionOrdinal: Int
        let minimumLevel: Int
        var remainingPairs: Int
    }

    private struct PendingTrajectoryContextOwner {
        let transitionOrdinal: Int
        let minimumLevel: Int
        let pre: GlobalFlowSummary?
        let current: GlobalFlowSummary
    }

    /// After the owner's forced post proves a physical trajectory impulse,
    /// eighteen further pairs complete t...t+18 plus the last event's post.
    private static let confirmedTrajectoryOwnerLookaheadPairs = 18

    private let lock = NSLock()
    private let pixelBufferPool: CVPixelBufferPool
    private let orientation: CutFrameOrientation
    private let cancellationToken: CutAnalysisCancellationToken?
    private let tuningTelemetry: CutAnalysisTuningTelemetryCollector?
    private var frameRing: [FrameState] = []
    private var cachedPairFlow: CachedPairFlow?
    private var activeTrajectoryContextOwners: [ActiveTrajectoryContextOwner] = []
    private var pendingTrajectoryContextOwner: PendingTrajectoryContextOwner?
    private var recentEvidence: [Int: DenseEdgeFlowEvidence] = [:]
    private var recentPairFlows: [Int: CachedPairFlow] = [:]
    private var trajectoryContextOwnerBands: [Int: [Int: Int]] = [:]
    private var pendingEvidencePatches: [DenseEdgeFlowEvidencePatch] = []
    private var nextFrameSequence: UInt64 = 0
    private var opticalFlowRequestCount = 0

    init(
        orientation: CutFrameOrientation = .up,
        cancellationToken: CutAnalysisCancellationToken? = nil,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector? = nil
    ) throws {
        self.orientation = orientation
        self.cancellationToken = cancellationToken
        self.tuningTelemetry = tuningTelemetry
        pixelBufferPool = try Self.makePixelBufferPool()
    }

    /// Compatibility path: every adjacent pair receives dense-flow evidence.
    func append(pixelBuffer: CVPixelBuffer) throws -> DenseEdgeFlowEvidence? {
        try append(pixelBuffer: pixelBuffer, requiresOpticalFlow: true)
    }

    /// Production cascade. Sobel evidence is calculated for every frame before
    /// the edge-only policy decides whether this exact pair needs Vision.
    func append(
        pixelBuffer: CVPixelBuffer,
        nominator: CutFlowCandidateNominator
    ) throws -> DenseEdgeFlowEvidence? {
        try append(pixelBuffer: pixelBuffer, enablesTrajectoryContext: true) {
            evidence,
            transitionOrdinal in
            let minimumLevel = CutAnalysisLevel.allCases.first { level in
                nominator.atLevel(level).requiresOpticalFlow(
                    edgeEvidence: evidence,
                    transitionOrdinal: transitionOrdinal
                )
            }?.rawValue ?? 11
            return FlowNominationDecision(
                isNominated: nominator.requiresOpticalFlow(
                    edgeEvidence: evidence,
                    transitionOrdinal: transitionOrdinal
                ),
                minimumLevel: minimumLevel
            )
        }
    }

    /// Appends one decoded frame while allowing a cheap detector cascade to
    /// skip Vision. A skipped transition still advances the exact frame ring,
    /// returns `.zero`, and invalidates any non-adjacent cached flow.
    func append(
        pixelBuffer: CVPixelBuffer,
        requiresOpticalFlow: Bool
    ) throws -> DenseEdgeFlowEvidence? {
        try append(
            pixelBuffer: pixelBuffer,
            enablesTrajectoryContext: false
        ) { _, _ in
            FlowNominationDecision(
                isNominated: requiresOpticalFlow,
                minimumLevel: requiresOpticalFlow ? -10 : 11
            )
        }
    }

    private func append(
        pixelBuffer: CVPixelBuffer,
        enablesTrajectoryContext: Bool,
        decision: (CutCheapEdgeEvidence, Int) -> FlowNominationDecision
    ) throws -> DenseEdgeFlowEvidence? {
        lock.lock()
        defer { lock.unlock() }

        do {
            try cancellationToken?.throwIfCancelled()
            return try autoreleasepool {
                let orientationScaleStarted = tuningTelemetry == nil
                    ? 0
                    : ProcessInfo.processInfo.systemUptime
                let downscaled = try downscaledLuma(from: pixelBuffer)
                tuningTelemetry?.recordOrientationScale(
                    seconds: ProcessInfo.processInfo.systemUptime
                        - orientationScaleStarted
                )
                let currentBuffer = downscaled.pixelBuffer
                let sobelStarted = tuningTelemetry == nil
                    ? 0
                    : ProcessInfo.processInfo.systemUptime
                let currentEdges = try makeEdgeMap(from: currentBuffer)
                tuningTelemetry?.recordSobel(
                    seconds: ProcessInfo.processInfo.systemUptime - sobelStarted
                )
                let currentFrame = FrameState(
                    sequence: nextFrameSequence,
                    pixelBuffer: currentBuffer,
                    edges: currentEdges,
                    activeRect: downscaled.activeRect
                )
                nextFrameSequence &+= 1

                guard let previousFrame = frameRing.last else {
                    store(currentFrame)
                    return nil
                }
                let cheapEdgeStarted = tuningTelemetry == nil
                    ? 0
                    : ProcessInfo.processInfo.systemUptime
                let cheapEdgeEvidence = cheapEdgeEvidence(
                    previousEdges: previousFrame.edges,
                    currentEdges: currentEdges,
                    activeRect: previousFrame.activeRect
                )
                tuningTelemetry?.recordCheapEdge(
                    seconds: ProcessInfo.processInfo.systemUptime - cheapEdgeStarted
                )
                let transitionOrdinal = Int(currentFrame.sequence - 1)
                let nomination = decision(
                    cheapEdgeEvidence,
                    transitionOrdinal
                )
                let wasNominated = nomination.isNominated
                if !enablesTrajectoryContext {
                    activeTrajectoryContextOwners.removeAll(keepingCapacity: true)
                    pendingTrajectoryContextOwner = nil
                    trajectoryContextOwnerBands.removeAll(keepingCapacity: true)
                    pendingEvidencePatches.removeAll(keepingCapacity: true)
                }
                let activeForceMinimumLevel = activeTrajectoryContextOwners
                    .map(\.minimumLevel)
                    .min() ?? 11
                let pendingContextMinimumLevel =
                    pendingTrajectoryContextOwner?.minimumLevel ?? 11
                let wasForcedContext = enablesTrajectoryContext
                    && min(
                        activeForceMinimumLevel,
                        pendingContextMinimumLevel
                    ) <= 10
                if enablesTrajectoryContext {
                    for owner in activeTrajectoryContextOwners
                    where owner.remainingPairs > 1 {
                        trajectoryContextOwnerBands[transitionOrdinal, default: [:]][
                            owner.transitionOrdinal
                        ] = owner.minimumLevel
                    }
                }
                var trajectoryContextMinimumLevel = min(
                    wasNominated ? nomination.minimumLevel : 11,
                    contextMinimumLevel(at: transitionOrdinal)
                )
                if enablesTrajectoryContext {
                    for index in activeTrajectoryContextOwners.indices {
                        activeTrajectoryContextOwners[index].remainingPairs -= 1
                    }
                    activeTrajectoryContextOwners.removeAll {
                        $0.remainingPairs == 0
                    }
                }
                let requiresOpticalFlow = wasNominated || wasForcedContext
                guard requiresOpticalFlow else {
                    cachedPairFlow = nil
                    store(currentFrame)
                    guard enablesTrajectoryContext else { return .zero }
                    let evidence = DenseEdgeFlowEvidence(
                        wasEvaluated: false,
                        wasIndependentlyNominated: false,
                        nominationMinimumLevel: nomination.minimumLevel,
                        trajectoryContextMinimumLevel: 11,
                        edgeWarpFailure: 0,
                        badTileFraction: 0,
                        flowTemporalInnovationSupport: 0,
                        globalVectorDelta: 0,
                        cheapEdgeWarpFailure: cheapEdgeEvidence.warpFailure,
                        cheapChangedTileFraction:
                            cheapEdgeEvidence.changedTileFraction,
                        cheapEdgeSupport: cheapEdgeEvidence.edgeSupport,
                        edgeSupport: 0
                    )
                    record(evidence: evidence, at: transitionOrdinal)
                    return evidence
                }

                var previousPair = exactPublishedPreviousPairFlow(
                    endingAt: previousFrame
                )
                var priorContextGlobalFlow: GlobalFlowSummary?
                var priorContextTopologyScore: Float = 0
                var hasPriorContextTopology = false
                if enablesTrajectoryContext,
                   wasNominated,
                   previousPair == nil,
                   frameRing.count >= 2 {
                    let previousPreviousFrame = frameRing[frameRing.count - 2]
                    let hiddenPriorFlow = try generateFlow(
                        from: previousPreviousFrame.pixelBuffer,
                        to: previousFrame.pixelBuffer,
                        kind: .forcedContext
                    )
                    let hiddenPriorGlobalFlow = robustGlobalFlow(
                        in: hiddenPriorFlow,
                        edgeMap: previousPreviousFrame.edges,
                        activeRect: previousPreviousFrame.activeRect
                    )
                    previousPair = CachedPairFlow(
                        sourceSequence: previousPreviousFrame.sequence,
                        targetSequence: previousFrame.sequence,
                        flow: hiddenPriorFlow,
                        globalSummary: hiddenPriorGlobalFlow
                    )
                    if let previousPair {
                        record(pair: previousPair)
                    }
                    priorContextGlobalFlow = hiddenPriorGlobalFlow
                    let hiddenPriorWarp = edgeWarpMetrics(
                        previousEdges: previousPreviousFrame.edges,
                        currentEdges: previousFrame.edges,
                        flow: hiddenPriorFlow,
                        activeRect: previousPreviousFrame.activeRect
                    )
                    priorContextTopologyScore = min(
                        hiddenPriorWarp.failure / Self.topologyFailureThreshold,
                        hiddenPriorWarp.badTileFraction / Self.topologyTileThreshold
                    )
                    hasPriorContextTopology = true
                }

                let currentFlow = try generateFlow(
                    from: previousFrame.pixelBuffer,
                    to: currentBuffer,
                    kind: wasNominated
                        ? .independentNomination
                        : .forcedContext
                )
                let currentGlobalFlow = robustGlobalFlow(
                    in: currentFlow,
                    edgeMap: previousFrame.edges,
                    activeRect: previousFrame.activeRect
                )
                let warp = edgeWarpMetrics(
                    previousEdges: previousFrame.edges,
                    currentEdges: currentEdges,
                    flow: currentFlow,
                    activeRect: previousFrame.activeRect
                )
                let temporal = flowTemporalInnovationMetrics(
                    currentFlow: currentFlow,
                    sourceEdges: previousFrame.edges,
                    activeRect: previousFrame.activeRect,
                    previousFlow: previousPair?.flow,
                    previousGlobalVector: previousPair?.globalVector
                )
                let regional = regionalMetrics(warp: warp, temporal: temporal)
                let globalVectorDelta = previousPair.map {
                    vectorLength(currentGlobalFlow.vector - $0.globalVector)
                } ?? 0

                if enablesTrajectoryContext {
                    if let pendingTrajectoryContextOwner,
                       isProvisionalTrajectoryOwner(
                           pre: pendingTrajectoryContextOwner.pre,
                           current: pendingTrajectoryContextOwner.current,
                           post: currentGlobalFlow
                       ) {
                        trajectoryContextOwnerBands[
                            transitionOrdinal,
                            default: [:]
                        ][pendingTrajectoryContextOwner.transitionOrdinal] =
                            pendingTrajectoryContextOwner.minimumLevel
                        trajectoryContextMinimumLevel = min(
                            trajectoryContextMinimumLevel,
                            pendingTrajectoryContextOwner.minimumLevel
                        )
                        let firstPastTransition = max(
                            0,
                            transitionOrdinal - 19
                        )
                        if firstPastTransition < transitionOrdinal {
                            for transition in firstPastTransition
                                ..< transitionOrdinal {
                                trajectoryContextOwnerBands[
                                    transition,
                                    default: [:]
                                ][pendingTrajectoryContextOwner.transitionOrdinal] =
                                    pendingTrajectoryContextOwner.minimumLevel
                            }
                            pendingEvidencePatches.append(
                                contentsOf: try materializeTrajectoryContext(
                                    from: firstPastTransition,
                                    through: transitionOrdinal - 1,
                                    relativeTo: transitionOrdinal,
                                    decision: decision
                                )
                            )
                        }
                        activeTrajectoryContextOwners.append(
                            ActiveTrajectoryContextOwner(
                                transitionOrdinal:
                                    pendingTrajectoryContextOwner.transitionOrdinal,
                                minimumLevel:
                                    pendingTrajectoryContextOwner.minimumLevel,
                                remainingPairs:
                                    Self.confirmedTrajectoryOwnerLookaheadPairs
                            )
                        )
                    }
                    pendingTrajectoryContextOwner = wasNominated
                        ? PendingTrajectoryContextOwner(
                            transitionOrdinal: transitionOrdinal,
                            minimumLevel: nomination.minimumLevel,
                            pre: previousPair?.globalSummary,
                            current: currentGlobalFlow
                        )
                        : nil
                }

                cachedPairFlow = CachedPairFlow(
                    sourceSequence: previousFrame.sequence,
                    targetSequence: currentFrame.sequence,
                    flow: currentFlow,
                    globalSummary: currentGlobalFlow
                )
                if let cachedPairFlow { record(pair: cachedPairFlow) }
                store(currentFrame)

                let evidence = DenseEdgeFlowEvidence(
                    wasIndependentlyNominated: wasNominated,
                    nominationMinimumLevel: nomination.minimumLevel,
                    trajectoryContextMinimumLevel: trajectoryContextMinimumLevel,
                    edgeWarpFailure: warp.failure,
                    badTileFraction: warp.badTileFraction,
                    flowTemporalInnovationSupport: temporal.support,
                    flowTemporalInnovationTileCoverage: temporal.tileCoverage,
                    globalVectorDelta: globalVectorDelta,
                    globalVectorX: currentGlobalFlow.vector.x,
                    globalVectorY: currentGlobalFlow.vector.y,
                    flowSpatialTileCoverage: currentGlobalFlow.spatialTileCoverage,
                    priorContextGlobalVectorX:
                        priorContextGlobalFlow?.vector.x ?? 0,
                    priorContextGlobalVectorY:
                        priorContextGlobalFlow?.vector.y ?? 0,
                    priorContextSpatialTileCoverage:
                        priorContextGlobalFlow?.spatialTileCoverage ?? 0,
                    priorContextTopologyScore: priorContextTopologyScore,
                    hasPriorContextTopology: hasPriorContextTopology,
                    flowTileGrid: currentGlobalFlow.tileGrid,
                    priorContextFlowTileGrid:
                        priorContextGlobalFlow?.tileGrid ?? .empty,
                    flowAffineSummary: currentGlobalFlow.affineSummary,
                    priorContextFlowAffineSummary:
                        priorContextGlobalFlow?.affineSummary ?? .zero,
                    cheapEdgeWarpFailure: cheapEdgeEvidence.warpFailure,
                    cheapChangedTileFraction:
                        cheapEdgeEvidence.changedTileFraction,
                    cheapEdgeSupport: cheapEdgeEvidence.edgeSupport,
                    edgeSupport: warp.edgeSupport,
                    regionalEdgeWarpFailure: regional.edgeWarpFailure,
                    regionalFlowTemporalInnovationSupport:
                        regional.flowTemporalInnovationSupport,
                    regionalEdgeSupport: regional.edgeSupport,
                    regionalCoverage: regional.coverage,
                    edgeBirth: warp.edgeBirth,
                    edgeDeath: warp.edgeDeath,
                    edgeTurnoverCoverage: warp.edgeTurnoverCoverage,
                    regionalTopologyEdgeSupport: regional.topologyEdgeSupport,
                    regionalTopologyCoverage: regional.topologyCoverage,
                    regionalTopologyTurnover: regional.topologyTurnover,
                    regionalTrajectoryEdgeSupport: regional.trajectoryEdgeSupport,
                    regionalTrajectoryCoverage: regional.trajectoryCoverage,
                    regionalTrajectoryTurnover: regional.trajectoryTurnover,
                    trajectoryStrideMedian: temporal.strideMedian,
                    trajectoryStrideMAD: temporal.strideMAD,
                    trajectoryStrideCoverage: temporal.strideCoverage,
                    flowMedianMagnitude: currentGlobalFlow.medianMagnitude,
                    flowMagnitudeMAD: currentGlobalFlow.magnitudeMAD
                )
                record(evidence: evidence, at: transitionOrdinal)
                return evidence
            }
        } catch {
            resetLocked()
            throw error
        }
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        resetLocked()
    }

    var opticalFlowRequestCountForTesting: Int {
        lock.lock()
        defer { lock.unlock() }
        return opticalFlowRequestCount
    }

    func drainTrajectoryContextPatches() -> [DenseEdgeFlowEvidencePatch] {
        lock.lock()
        defer { lock.unlock() }
        defer { pendingEvidencePatches.removeAll(keepingCapacity: true) }
        return pendingEvidencePatches
    }

    /// Completes an interrupted fixed owner window without changing the public
    /// streaming API. Normal owners acquire t...t+19 forward. If EOF arrives
    /// first, the same twenty-transition window shifts backward and the
    /// returned patches replace exact cache slots before metric construction.
    func finalizeTrajectoryContext(
        nominator: CutFlowCandidateNominator
    ) throws -> [DenseEdgeFlowEvidencePatch] {
        lock.lock()
        defer { lock.unlock() }

        try cancellationToken?.throwIfCancelled()
        guard !activeTrajectoryContextOwners.isEmpty,
              nextFrameSequence >= 2 else {
            return []
        }
        do {
            let latestTransition = Int(nextFrameSequence) - 2
            let firstTransition = max(0, latestTransition - 19)
            let ownerIDs = Set(
                activeTrajectoryContextOwners.map(\.transitionOrdinal)
            )

            for transition in Array(trajectoryContextOwnerBands.keys) {
                var bands = trajectoryContextOwnerBands[transition] ?? [:]
                for ownerID in ownerIDs { bands.removeValue(forKey: ownerID) }
                if bands.isEmpty {
                    trajectoryContextOwnerBands.removeValue(forKey: transition)
                } else {
                    trajectoryContextOwnerBands[transition] = bands
                }
            }
            if firstTransition < latestTransition {
                for owner in activeTrajectoryContextOwners {
                    for transition in firstTransition ..< latestTransition {
                        trajectoryContextOwnerBands[transition, default: [:]][
                            owner.transitionOrdinal
                        ] = owner.minimumLevel
                    }
                }
            }

            let patches = try materializeTrajectoryContext(
                from: firstTransition,
                through: latestTransition,
                relativeTo: latestTransition
            ) { edgeEvidence, transitionOrdinal in
                flowNominationDecision(
                    edgeEvidence: edgeEvidence,
                    transitionOrdinal: transitionOrdinal,
                    nominator: nominator
                )
            }

            activeTrajectoryContextOwners.removeAll(keepingCapacity: true)
            pendingTrajectoryContextOwner = nil
            return patches
        } catch {
            resetLocked()
            throw error
        }
    }

    private func materializeTrajectoryContext(
        from firstTransition: Int,
        through latestTransition: Int,
        relativeTo referenceTransition: Int,
        decision: (CutCheapEdgeEvidence, Int) -> FlowNominationDecision
    ) throws -> [DenseEdgeFlowEvidencePatch] {
        let framesBySequence = Dictionary(
            uniqueKeysWithValues: frameRing.map { (Int($0.sequence), $0) }
        )
        var previousGeneratedPair: CachedPairFlow?
        var hiddenPriorGlobalFlow: GlobalFlowSummary?
        var hiddenPriorTopologyScore: Float = 0
        let firstNeedsFlow = recentEvidence[firstTransition]?.wasEvaluated != true
        let publishedPreExists = firstTransition > 0
            && recentEvidence[firstTransition - 1]?.wasEvaluated == true
        if firstTransition > 0,
           firstNeedsFlow,
           !publishedPreExists,
           let hiddenSource = framesBySequence[firstTransition - 1],
           let hiddenTarget = framesBySequence[firstTransition] {
            let hiddenPair: CachedPairFlow
            if let reusable = recentPairFlows[firstTransition - 1],
               reusable.sourceSequence == hiddenSource.sequence,
               reusable.targetSequence == hiddenTarget.sequence {
                hiddenPair = reusable
            } else {
                let hiddenFlow = try generateFlow(
                    from: hiddenSource.pixelBuffer,
                    to: hiddenTarget.pixelBuffer,
                    kind: .forcedContext
                )
                hiddenPair = CachedPairFlow(
                    sourceSequence: hiddenSource.sequence,
                    targetSequence: hiddenTarget.sequence,
                    flow: hiddenFlow,
                    globalSummary: robustGlobalFlow(
                        in: hiddenFlow,
                        edgeMap: hiddenSource.edges,
                        activeRect: hiddenSource.activeRect
                    )
                )
                record(pair: hiddenPair)
            }
            let hiddenFlow = hiddenPair.flow
            let hiddenGlobalFlow = hiddenPair.globalSummary
            let hiddenWarp = edgeWarpMetrics(
                previousEdges: hiddenSource.edges,
                currentEdges: hiddenTarget.edges,
                flow: hiddenFlow,
                activeRect: hiddenSource.activeRect
            )
            hiddenPriorGlobalFlow = hiddenGlobalFlow
            hiddenPriorTopologyScore = min(
                hiddenWarp.failure / Self.topologyFailureThreshold,
                hiddenWarp.badTileFraction / Self.topologyTileThreshold
            )
            previousGeneratedPair = hiddenPair
        }

        var patches: [DenseEdgeFlowEvidencePatch] = []
        patches.reserveCapacity(latestTransition - firstTransition + 1)
        for transition in firstTransition ... latestTransition {
            try cancellationToken?.throwIfCancelled()
            if var evidence = recentEvidence[transition],
               evidence.wasEvaluated {
                evidence.trajectoryContextMinimumLevel = min(
                    evidence.wasIndependentlyNominated
                        ? evidence.nominationMinimumLevel : 11,
                    contextMinimumLevel(at: transition)
                )
                record(evidence: evidence, at: transition)
                patches.append(
                    DenseEdgeFlowEvidencePatch(
                        transitionOffsetFromEnd:
                            referenceTransition - transition,
                        evidence: evidence
                    )
                )
                previousGeneratedPair = recentPairFlows[transition]
                continue
            }
            guard let previousFrame = framesBySequence[transition],
                  let currentFrame = framesBySequence[transition + 1] else {
                throw CutAnalysisError.decodeFailed(
                    "trajectory context frame ring is incomplete"
                )
            }
            let cheapEdgeStarted = tuningTelemetry == nil
                ? 0
                : ProcessInfo.processInfo.systemUptime
            let cheap = cheapEdgeEvidence(
                previousEdges: previousFrame.edges,
                currentEdges: currentFrame.edges,
                activeRect: previousFrame.activeRect
            )
            tuningTelemetry?.recordCheapEdge(
                seconds: ProcessInfo.processInfo.systemUptime - cheapEdgeStarted
            )
            let nomination = decision(cheap, transition)
            let result = try evaluatedEvidence(
                previousFrame: previousFrame,
                currentFrame: currentFrame,
                previousPair: previousGeneratedPair,
                priorContextGlobalFlow:
                    transition == firstTransition ? hiddenPriorGlobalFlow : nil,
                priorContextTopologyScore:
                    transition == firstTransition ? hiddenPriorTopologyScore : 0,
                hasPriorContextTopology:
                    transition == firstTransition && hiddenPriorGlobalFlow != nil,
                wasIndependentlyNominated: nomination.isNominated,
                nominationMinimumLevel: nomination.minimumLevel,
                trajectoryContextMinimumLevel: min(
                    nomination.isNominated ? nomination.minimumLevel : 11,
                    contextMinimumLevel(at: transition)
                ),
                cheapEdgeEvidence: cheap,
                reusablePair: recentPairFlows[transition]
            )
            previousGeneratedPair = result.pair
            record(pair: result.pair)
            record(evidence: result.evidence, at: transition)
            patches.append(
                DenseEdgeFlowEvidencePatch(
                    transitionOffsetFromEnd: referenceTransition - transition,
                    evidence: result.evidence
                )
            )
        }
        return patches
    }

    private func flowNominationDecision(
        edgeEvidence: CutCheapEdgeEvidence,
        transitionOrdinal: Int,
        nominator: CutFlowCandidateNominator
    ) -> FlowNominationDecision {
        let minimumLevel = CutAnalysisLevel.allCases.first { level in
            nominator.atLevel(level).requiresOpticalFlow(
                edgeEvidence: edgeEvidence,
                transitionOrdinal: transitionOrdinal
            )
        }?.rawValue ?? 11
        return FlowNominationDecision(
            isNominated: nominator.requiresOpticalFlow(
                edgeEvidence: edgeEvidence,
                transitionOrdinal: transitionOrdinal
            ),
            minimumLevel: minimumLevel
        )
    }

    private func evaluatedEvidence(
        previousFrame: FrameState,
        currentFrame: FrameState,
        previousPair: CachedPairFlow?,
        priorContextGlobalFlow: GlobalFlowSummary?,
        priorContextTopologyScore: Float,
        hasPriorContextTopology: Bool,
        wasIndependentlyNominated: Bool,
        nominationMinimumLevel: Int,
        trajectoryContextMinimumLevel: Int,
        cheapEdgeEvidence: CutCheapEdgeEvidence,
        reusablePair: CachedPairFlow? = nil
    ) throws -> (evidence: DenseEdgeFlowEvidence, pair: CachedPairFlow) {
        let pair: CachedPairFlow
        if let reusablePair,
           reusablePair.sourceSequence == previousFrame.sequence,
           reusablePair.targetSequence == currentFrame.sequence {
            pair = reusablePair
        } else {
            let currentFlow = try generateFlow(
                from: previousFrame.pixelBuffer,
                to: currentFrame.pixelBuffer,
                kind: wasIndependentlyNominated
                    ? .independentNomination
                    : .forcedContext
            )
            pair = CachedPairFlow(
                sourceSequence: previousFrame.sequence,
                targetSequence: currentFrame.sequence,
                flow: currentFlow,
                globalSummary: robustGlobalFlow(
                    in: currentFlow,
                    edgeMap: previousFrame.edges,
                    activeRect: previousFrame.activeRect
                )
            )
        }
        let currentFlow = pair.flow
        let currentGlobalFlow = pair.globalSummary
        let warp = edgeWarpMetrics(
            previousEdges: previousFrame.edges,
            currentEdges: currentFrame.edges,
            flow: currentFlow,
            activeRect: previousFrame.activeRect
        )
        let temporal = flowTemporalInnovationMetrics(
            currentFlow: currentFlow,
            sourceEdges: previousFrame.edges,
            activeRect: previousFrame.activeRect,
            previousFlow: previousPair?.flow,
            previousGlobalVector: previousPair?.globalVector
        )
        let regional = regionalMetrics(warp: warp, temporal: temporal)
        let globalVectorDelta = previousPair.map {
            vectorLength(currentGlobalFlow.vector - $0.globalVector)
        } ?? 0
        let evidence = DenseEdgeFlowEvidence(
            wasIndependentlyNominated: wasIndependentlyNominated,
            nominationMinimumLevel: nominationMinimumLevel,
            trajectoryContextMinimumLevel: trajectoryContextMinimumLevel,
            edgeWarpFailure: warp.failure,
            badTileFraction: warp.badTileFraction,
            flowTemporalInnovationSupport: temporal.support,
            flowTemporalInnovationTileCoverage: temporal.tileCoverage,
            globalVectorDelta: globalVectorDelta,
            globalVectorX: currentGlobalFlow.vector.x,
            globalVectorY: currentGlobalFlow.vector.y,
            flowSpatialTileCoverage: currentGlobalFlow.spatialTileCoverage,
            priorContextGlobalVectorX: priorContextGlobalFlow?.vector.x ?? 0,
            priorContextGlobalVectorY: priorContextGlobalFlow?.vector.y ?? 0,
            priorContextSpatialTileCoverage:
                priorContextGlobalFlow?.spatialTileCoverage ?? 0,
            priorContextTopologyScore: priorContextTopologyScore,
            hasPriorContextTopology: hasPriorContextTopology,
            flowTileGrid: currentGlobalFlow.tileGrid,
            priorContextFlowTileGrid: priorContextGlobalFlow?.tileGrid ?? .empty,
            flowAffineSummary: currentGlobalFlow.affineSummary,
            priorContextFlowAffineSummary:
                priorContextGlobalFlow?.affineSummary ?? .zero,
            cheapEdgeWarpFailure: cheapEdgeEvidence.warpFailure,
            cheapChangedTileFraction: cheapEdgeEvidence.changedTileFraction,
            cheapEdgeSupport: cheapEdgeEvidence.edgeSupport,
            edgeSupport: warp.edgeSupport,
            regionalEdgeWarpFailure: regional.edgeWarpFailure,
            regionalFlowTemporalInnovationSupport:
                regional.flowTemporalInnovationSupport,
            regionalEdgeSupport: regional.edgeSupport,
            regionalCoverage: regional.coverage,
            edgeBirth: warp.edgeBirth,
            edgeDeath: warp.edgeDeath,
            edgeTurnoverCoverage: warp.edgeTurnoverCoverage,
            regionalTopologyEdgeSupport: regional.topologyEdgeSupport,
            regionalTopologyCoverage: regional.topologyCoverage,
            regionalTopologyTurnover: regional.topologyTurnover,
            regionalTrajectoryEdgeSupport: regional.trajectoryEdgeSupport,
            regionalTrajectoryCoverage: regional.trajectoryCoverage,
            regionalTrajectoryTurnover: regional.trajectoryTurnover,
            trajectoryStrideMedian: temporal.strideMedian,
            trajectoryStrideMAD: temporal.strideMAD,
            trajectoryStrideCoverage: temporal.strideCoverage,
            flowMedianMagnitude: currentGlobalFlow.medianMagnitude,
            flowMagnitudeMAD: currentGlobalFlow.magnitudeMAD
        )
        return (evidence, pair)
    }

    private func resetLocked() {
        frameRing.removeAll(keepingCapacity: true)
        cachedPairFlow = nil
        activeTrajectoryContextOwners.removeAll(keepingCapacity: true)
        pendingTrajectoryContextOwner = nil
        recentEvidence.removeAll(keepingCapacity: true)
        recentPairFlows.removeAll(keepingCapacity: true)
        trajectoryContextOwnerBands.removeAll(keepingCapacity: true)
        pendingEvidencePatches.removeAll(keepingCapacity: true)
        nextFrameSequence = 0
        opticalFlowRequestCount = 0
    }

    private func store(_ frame: FrameState) {
        frameRing.append(frame)
        // Twenty transitions plus the hidden pre-pair require twenty-two
        // analysis frames when an owner reaches EOF before its forward context
        // completes. This bounded ring is about two megabytes at 320x180.
        if frameRing.count > 22 {
            frameRing.removeFirst(frameRing.count - 22)
            if let firstRetained = frameRing.first {
                let earliestRetainedTransition = Int(firstRetained.sequence)
                recentEvidence = recentEvidence.filter {
                    $0.key >= earliestRetainedTransition
                }
                recentPairFlows = recentPairFlows.filter {
                    $0.key >= earliestRetainedTransition
                }
                trajectoryContextOwnerBands = trajectoryContextOwnerBands.filter {
                    $0.key >= earliestRetainedTransition
                }
            }
        }
        tuningTelemetry?.recordScratchBytes(estimatedRetainedScratchBytesLocked())
    }

    private func estimatedRetainedScratchBytesLocked() -> UInt64 {
        var bytes: UInt64 = 0
        for frame in frameRing {
            bytes += UInt64(CVPixelBufferGetDataSize(frame.pixelBuffer))
            bytes += UInt64(frame.edges.count * MemoryLayout<Float>.stride)
        }
        for pair in recentPairFlows.values {
            bytes += UInt64(
                pair.flow.vectors.count * MemoryLayout<SIMD2<Float>>.stride
            )
            bytes += UInt64(pair.flow.valid.count * MemoryLayout<Bool>.stride)
        }
        return bytes
    }

    private func contextMinimumLevel(at transitionOrdinal: Int) -> Int {
        trajectoryContextOwnerBands[transitionOrdinal]?.values.min() ?? 11
    }

    private func record(
        evidence: DenseEdgeFlowEvidence,
        at transitionOrdinal: Int
    ) {
        recentEvidence[transitionOrdinal] = evidence
    }

    private func record(pair: CachedPairFlow) {
        recentPairFlows[Int(pair.sourceSequence)] = pair
    }

    private func exactPublishedPreviousPairFlow(endingAt previousFrame: FrameState)
        -> CachedPairFlow? {
        guard frameRing.count >= 2 else { return nil }
        let previousPreviousFrame = frameRing[frameRing.count - 2]
        if let cachedPairFlow,
           cachedPairFlow.sourceSequence == previousPreviousFrame.sequence,
           cachedPairFlow.targetSequence == previousFrame.sequence {
            return cachedPairFlow
        }
        // Never calculate a skipped pair as hidden history for the current
        // transition. Doing so would spend Vision work without publishing the
        // prior pair's evidence at its exact frame. A current pair after a gap
        // therefore has topology evidence but no fabricated temporal baseline.
        return nil
    }

    private func isProvisionalTrajectoryOwner(
        pre: GlobalFlowSummary?,
        current: GlobalFlowSummary,
        post: GlobalFlowSummary
    ) -> Bool {
        guard let pre,
              pre.spatialTileCoverage >= 0.50,
              current.spatialTileCoverage >= 0.50,
              post.spatialTileCoverage >= 0.50 else {
            return false
        }
        let activeTileCount = max(
            pre.tileGrid.activeTileCount,
            current.tileGrid.activeTileCount,
            post.tileGrid.activeTileCount
        )
        guard activeTileCount > 0 else { return false }
        var tileScores: [Double] = []
        tileScores.reserveCapacity(DenseFlowTileGrid.tileCount)
        for tile in 0 ..< DenseFlowTileGrid.tileCount {
            guard let previous = pre.tileGrid.vector(at: tile),
                  let owner = current.tileGrid.vector(at: tile),
                  let next = post.tileGrid.vector(at: tile) else {
                continue
            }
            let residual = hypot(
                owner.x - (previous.x + next.x) * 0.5,
                owner.y - (previous.y + next.y) * 0.5
            )
            let plateau = hypot(next.x - previous.x, next.y - previous.y)
            tileScores.append(max(0, residual - 0.5 * plateau))
        }
        let requiredTiles = Int(ceil(Double(activeTileCount) * 0.50))
        guard tileScores.count >= requiredTiles else { return false }
        tileScores.sort(by: >)
        let consensusScore = tileScores[requiredTiles - 1]

        let midpoint = (pre.vector + post.vector) * 0.5
        let residual = current.vector - midpoint
        let plateau = post.vector - pre.vector
        let globalScore = max(
            0,
            hypot(Double(residual.x), Double(residual.y))
                - 0.5 * hypot(Double(plateau.x), Double(plateau.y))
        )
        let affineScore = provisionalAffineTrajectoryImpulse(
            pre: pre.affineSummary,
            current: current.affineSummary,
            post: post.affineSummary
        )
        return min(max(globalScore, affineScore), consensusScore) >= 0.27
    }

    private func provisionalAffineTrajectoryImpulse(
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
                let previous = pre.vector(at: position)
                let owner = current.vector(at: position)
                let next = post.vector(at: position)
                let residual = owner - (previous + next) * 0.5
                let plateau = next - previous
                residualEnergy += residual.x * residual.x
                    + residual.y * residual.y
                plateauEnergy += plateau.x * plateau.x
                    + plateau.y * plateau.y
            }
        }
        let count = Double(DenseFlowTileGrid.tileCount)
        return max(
            0,
            sqrt(residualEnergy / count)
                - 0.5 * sqrt(plateauEnergy / count)
        )
    }

    private func generateFlow(
        from source: CVPixelBuffer,
        to target: CVPixelBuffer,
        kind: VisionRequestKind
    ) throws -> FlowField {
        try cancellationToken?.throwIfCancelled()
        let requestStarted = tuningTelemetry == nil
            ? 0
            : ProcessInfo.processInfo.systemUptime
        var backgroundCPUStarted: CutAnalysisCancellationToken.BackgroundCPUUsageSnapshot?
        let flowResult: Result<FlowField, Error>
        do {
            defer {
                tuningTelemetry?.recordVisionRequest(
                    kind: kind.tuningKind,
                    seconds: ProcessInfo.processInfo.systemUptime - requestStarted
                )
            }
            flowResult = Result {
                try Self.performWithBackgroundSafeRetry(
                    cancellationToken: cancellationToken
                ) { backgroundSafe in
                    if backgroundSafe {
                        backgroundCPUStarted = cancellationToken?.backgroundCPUUsageSnapshot()
                    }
                    return try performAndReadFlow(
                        from: source,
                        to: target,
                        backgroundSafe: backgroundSafe
                    )
                }
            }
        }
        try cancellationToken?.paceBackgroundCPU(after: backgroundCPUStarted)
        try cancellationToken?.throwIfCancelled()
        let flow = try flowResult.get()
        let liveFlowBytes = UInt64(
            flow.vectors.count * MemoryLayout<SIMD2<Float>>.stride
                + flow.valid.count * MemoryLayout<Bool>.stride
        )
        tuningTelemetry?.recordScratchBytes(
            estimatedRetainedScratchBytesLocked() + liveFlowBytes
        )
        return flow
    }

    private func performAndReadFlow(
        from source: CVPixelBuffer,
        to target: CVPixelBuffer,
        backgroundSafe: Bool
    ) throws -> FlowField {
        let request = Self.makeRequest(
            targetedCVPixelBuffer: target,
            backgroundSafe: backgroundSafe
        )
        let handler = VNImageRequestHandler(
            cvPixelBuffer: source,
            orientation: .up,
            options: [:]
        )
        opticalFlowRequestCount += 1
        try handler.perform([request])
        guard let observation = request.results?.first else {
            throw CutAnalysisError.decodeFailed(
                "dense optical flow returned no observation for an adjacent frame pair"
            )
        }
        return try readFlow(from: observation.pixelBuffer)
    }

    static func performWithBackgroundSafeRetry<Result>(
        cancellationToken: CutAnalysisCancellationToken?,
        operation: (Bool) throws -> Result
    ) throws -> Result {
        let initiallyPrefersBackgroundSafeCompute =
            cancellationToken?.prefersBackgroundSafeCompute == true
        do {
            return try operation(initiallyPrefersBackgroundSafeCompute)
        } catch {
            guard !initiallyPrefersBackgroundSafeCompute,
                  cancellationToken?.prefersBackgroundSafeCompute == true else {
                throw normalizedVisionFailure(error)
            }
            try cancellationToken?.throwIfCancelled()
            do {
                return try operation(true)
            } catch {
                throw normalizedVisionFailure(error)
            }
        }
    }

    static func makeRequest(
        targetedCVPixelBuffer: CVPixelBuffer,
        backgroundSafe: Bool = false
    ) -> VNGenerateOpticalFlowRequest {
        let request = VNGenerateOpticalFlowRequest(
            targetedCVPixelBuffer: targetedCVPixelBuffer
        )
        request.revision = VNGenerateOpticalFlowRequestRevision1
        request.computationAccuracy = .low
        request.outputPixelFormat = kCVPixelFormatType_TwoComponent32Float
        request.usesCPUOnly = backgroundSafe
        request.preferBackgroundProcessing = backgroundSafe
        return request
    }

    private static func visionFailureDescription(_ error: Error) -> String {
        let error = error as NSError
        return "dense optical flow request failed (\(error.domain) \(error.code)): \(error.localizedDescription)"
    }

    private static func normalizedVisionFailure(_ error: Error) -> CutAnalysisError {
        if let error = error as? CutAnalysisError {
            return error
        }
        return .decodeFailed(visionFailureDescription(error))
    }

    private static func makePixelBufferPool() throws -> CVPixelBufferPool {
        let poolAttributes: [CFString: Any] = [
            kCVPixelBufferPoolMinimumBufferCountKey: 3,
        ]
        let pixelAttributes: [CFString: Any] = [
            kCVPixelBufferWidthKey: analysisWidth,
            kCVPixelBufferHeightKey: analysisHeight,
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_OneComponent8,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        var pool: CVPixelBufferPool?
        let status = CVPixelBufferPoolCreate(
            kCFAllocatorDefault,
            poolAttributes as CFDictionary,
            pixelAttributes as CFDictionary,
            &pool
        )
        guard status == kCVReturnSuccess, let pool else {
            throw CutAnalysisError.decodeFailed(
                "dense-edge-flow pixel-buffer pool creation failed (\(status))"
            )
        }
        return pool
    }

    private func downscaledLuma(from source: CVPixelBuffer) throws -> DownscaledFrame {
        let pixelFormat = CVPixelBufferGetPixelFormatType(source)
        guard pixelFormat == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
                || pixelFormat == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
              CVPixelBufferGetPlaneCount(source) >= 2 else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }

        var destination: CVPixelBuffer?
        let allocationStatus = CVPixelBufferPoolCreatePixelBuffer(
            kCFAllocatorDefault,
            pixelBufferPool,
            &destination
        )
        guard allocationStatus == kCVReturnSuccess, let destination else {
            throw CutAnalysisError.decodeFailed(
                "dense-edge-flow pixel-buffer allocation failed (\(allocationStatus))"
            )
        }

        let sourceLock = CVPixelBufferLockBaseAddress(source, .readOnly)
        guard sourceLock == kCVReturnSuccess else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }
        defer { CVPixelBufferUnlockBaseAddress(source, .readOnly) }

        let destinationLock = CVPixelBufferLockBaseAddress(destination, [])
        guard destinationLock == kCVReturnSuccess else {
            throw CutAnalysisError.decodeFailed(
                "dense-edge-flow analysis buffer could not be locked"
            )
        }
        defer { CVPixelBufferUnlockBaseAddress(destination, []) }

        guard let sourceBase = CVPixelBufferGetBaseAddressOfPlane(source, 0),
              let destinationBase = CVPixelBufferGetBaseAddress(destination) else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }

        let sourceWidth = CVPixelBufferGetWidthOfPlane(source, 0)
        let sourceHeight = CVPixelBufferGetHeightOfPlane(source, 0)
        let displayWidth = orientation.swapsAxes ? sourceHeight : sourceWidth
        let displayHeight = orientation.swapsAxes ? sourceWidth : sourceHeight
        let fitScale = min(
            Double(Self.analysisWidth) / Double(displayWidth),
            Double(Self.analysisHeight) / Double(displayHeight)
        )
        let fittedWidth = max(
            1,
            min(Self.analysisWidth, Int((Double(displayWidth) * fitScale).rounded()))
        )
        let fittedHeight = max(
            1,
            min(Self.analysisHeight, Int((Double(displayHeight) * fitScale).rounded()))
        )
        let scaledRawWidth = orientation.swapsAxes ? fittedHeight : fittedWidth
        let scaledRawHeight = orientation.swapsAxes ? fittedWidth : fittedHeight

        var sourceImage = vImage_Buffer(
            data: sourceBase,
            height: vImagePixelCount(sourceHeight),
            width: vImagePixelCount(sourceWidth),
            rowBytes: CVPixelBufferGetBytesPerRowOfPlane(source, 0)
        )
        var scaledRaw = Array(
            repeating: pixelFormat == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                ? UInt8.zero : UInt8(16),
            count: scaledRawWidth * scaledRawHeight
        )
        let scaleError = scaledRaw.withUnsafeMutableBytes { bytes -> vImage_Error in
            var scaledImage = vImage_Buffer(
                data: bytes.baseAddress!,
                height: vImagePixelCount(scaledRawHeight),
                width: vImagePixelCount(scaledRawWidth),
                rowBytes: scaledRawWidth
            )
            return vImageScale_Planar8(
                &sourceImage,
                &scaledImage,
                nil,
                vImage_Flags(kvImageHighQualityResampling)
            )
        }
        guard scaleError == kvImageNoError else {
            throw CutAnalysisError.decodeFailed(
                "dense-edge-flow luma scaling failed (\(scaleError))"
            )
        }

        let background = pixelFormat == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            ? UInt8.zero : UInt8(16)
        let destinationRowBytes = CVPixelBufferGetBytesPerRow(destination)
        memset(
            destinationBase,
            Int32(background),
            destinationRowBytes * Self.analysisHeight
        )
        let offsetX = (Self.analysisWidth - fittedWidth) / 2
        let offsetY = (Self.analysisHeight - fittedHeight) / 2
        let destinationRegionBase = destinationBase
            .advanced(by: offsetY * destinationRowBytes + offsetX)
        var destinationImage = vImage_Buffer(
            data: destinationRegionBase,
            height: vImagePixelCount(fittedHeight),
            width: vImagePixelCount(fittedWidth),
            rowBytes: destinationRowBytes
        )
        let rotationConstant: UInt8 = switch orientation {
        case .up: UInt8(kRotate0DegreesClockwise)
        case .right: UInt8(kRotate90DegreesClockwise)
        case .down: UInt8(kRotate180DegreesClockwise)
        case .left: UInt8(kRotate90DegreesCounterClockwise)
        }
        let rotationError = scaledRaw.withUnsafeMutableBytes { bytes -> vImage_Error in
            var scaledImage = vImage_Buffer(
                data: bytes.baseAddress!,
                height: vImagePixelCount(scaledRawHeight),
                width: vImagePixelCount(scaledRawWidth),
                rowBytes: scaledRawWidth
            )
            return vImageRotate90_Planar8(
                &scaledImage,
                &destinationImage,
                rotationConstant,
                background,
                vImage_Flags(kvImageNoFlags)
            )
        }
        guard rotationError == kvImageNoError else {
            throw CutAnalysisError.decodeFailed(
                "dense-edge-flow orientation normalization failed (\(rotationError))"
            )
        }
        // Exclude the static letterbox and its one-pixel artificial edge from
        // all flow-edge denominators. Portrait footage therefore receives the
        // same active-content normalization as landscape footage.
        let activeRect = ActiveRect(
            minimumX: max(1, offsetX + 1),
            minimumY: max(1, offsetY + 1),
            maximumX: min(Self.analysisWidth - 1, offsetX + fittedWidth - 1),
            maximumY: min(Self.analysisHeight - 1, offsetY + fittedHeight - 1)
        )
        return DownscaledFrame(pixelBuffer: destination, activeRect: activeRect)
    }

    private func makeEdgeMap(from pixelBuffer: CVPixelBuffer) throws -> [Float] {
        let lockStatus = CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        guard lockStatus == kCVReturnSuccess,
              let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let count = Self.analysisWidth * Self.analysisHeight
        var normalized = Array(repeating: Float.zero, count: count)
        var gradientX = Array(repeating: Float.zero, count: count)
        var gradientY = Array(repeating: Float.zero, count: count)
        var sourceImage = vImage_Buffer(
            data: baseAddress,
            height: vImagePixelCount(Self.analysisHeight),
            width: vImagePixelCount(Self.analysisWidth),
            rowBytes: CVPixelBufferGetBytesPerRow(pixelBuffer)
        )

        let conversionError = normalized.withUnsafeMutableBytes { outputBytes -> vImage_Error in
            var output = vImage_Buffer(
                data: outputBytes.baseAddress!,
                height: vImagePixelCount(Self.analysisHeight),
                width: vImagePixelCount(Self.analysisWidth),
                rowBytes: Self.analysisWidth * MemoryLayout<Float>.stride
            )
            return vImageConvert_Planar8toPlanarF(
                &sourceImage,
                &output,
                1,
                0,
                vImage_Flags(kvImageNoFlags)
            )
        }
        guard conversionError == kvImageNoError else {
            throw CutAnalysisError.decodeFailed(
                "dense-edge-flow luma conversion failed (\(conversionError))"
            )
        }

        let horizontal: [Float] = [-1, 0, 1, -2, 0, 2, -1, 0, 1]
        let vertical: [Float] = [-1, -2, -1, 0, 0, 0, 1, 2, 1]
        let convolutionError = normalized.withUnsafeMutableBytes { inputBytes -> vImage_Error in
            var input = vImage_Buffer(
                data: inputBytes.baseAddress!,
                height: vImagePixelCount(Self.analysisHeight),
                width: vImagePixelCount(Self.analysisWidth),
                rowBytes: Self.analysisWidth * MemoryLayout<Float>.stride
            )
            return gradientX.withUnsafeMutableBytes { xBytes -> vImage_Error in
                var xOutput = vImage_Buffer(
                    data: xBytes.baseAddress!,
                    height: vImagePixelCount(Self.analysisHeight),
                    width: vImagePixelCount(Self.analysisWidth),
                    rowBytes: Self.analysisWidth * MemoryLayout<Float>.stride
                )
                let xError = horizontal.withUnsafeBufferPointer { kernel in
                    vImageConvolve_PlanarF(
                        &input,
                        &xOutput,
                        nil,
                        0,
                        0,
                        kernel.baseAddress!,
                        3,
                        3,
                        0,
                        vImage_Flags(kvImageEdgeExtend)
                    )
                }
                guard xError == kvImageNoError else { return xError }
                return gradientY.withUnsafeMutableBytes { yBytes -> vImage_Error in
                    var yOutput = vImage_Buffer(
                        data: yBytes.baseAddress!,
                        height: vImagePixelCount(Self.analysisHeight),
                        width: vImagePixelCount(Self.analysisWidth),
                        rowBytes: Self.analysisWidth * MemoryLayout<Float>.stride
                    )
                    return vertical.withUnsafeBufferPointer { kernel in
                        vImageConvolve_PlanarF(
                            &input,
                            &yOutput,
                            nil,
                            0,
                            0,
                            kernel.baseAddress!,
                            3,
                            3,
                            0,
                            vImage_Flags(kvImageEdgeExtend)
                        )
                    }
                }
            }
        }
        guard convolutionError == kvImageNoError else {
            throw CutAnalysisError.decodeFailed(
                "dense-edge-flow Sobel filtering failed (\(convolutionError))"
            )
        }

        return zip(gradientX, gradientY).map { x, y in
            min(1, hypotf(x, y) * 0.25)
        }
    }

    private func cheapEdgeEvidence(
        previousEdges: [Float],
        currentEdges: [Float],
        activeRect: ActiveRect
    ) -> CutCheapEdgeEvidence {
        let tileCount = Self.tileColumns * Self.tileRows
        var tileFailure = Array(repeating: Float.zero, count: tileCount)
        var tileWeight = Array(repeating: Float.zero, count: tileCount)
        var supportedPixels = 0
        var weightedFailure: Float = 0
        var totalWeight: Float = 0

        // Remove a global edge-gain pulse before measuring topology turnover.
        // This remains deliberately translation-unaware: coherent motion may
        // nominate Vision, but only dense edge-flow can publish a boundary.
        var crossEnergy: Float = 0
        var previousEnergy: Float = 0
        for y in activeRect.minimumY ..< activeRect.maximumY {
            for x in activeRect.minimumX ..< activeRect.maximumX {
                let index = y * Self.analysisWidth + x
                let previous = previousEdges[index]
                let current = currentEdges[index]
                guard max(previous, current) >= Self.edgeThreshold else { continue }
                crossEnergy += previous * current
                previousEnergy += previous * previous
            }
        }
        let gain = previousEnergy > 0.0001 && crossEnergy > 0.0001
            ? max(0.4, min(2.5, crossEnergy / previousEnergy))
            : 1

        for y in activeRect.minimumY ..< activeRect.maximumY {
            for x in activeRect.minimumX ..< activeRect.maximumX {
                let index = y * Self.analysisWidth + x
                let previous = previousEdges[index]
                let current = min(1, currentEdges[index] / gain)
                let weight = max(previous, current)
                guard weight >= Self.edgeThreshold else { continue }
                let failure = min(1, abs(previous - current) / max(0.12, weight))
                weightedFailure += failure * weight
                totalWeight += weight
                supportedPixels += 1
                let tileX = min(Self.tileColumns - 1, x * Self.tileColumns / Self.analysisWidth)
                let tileY = min(Self.tileRows - 1, y * Self.tileRows / Self.analysisHeight)
                let tile = tileY * Self.tileColumns + tileX
                tileFailure[tile] += failure * weight
                tileWeight[tile] += weight
            }
        }

        let activeTiles = activeTileIndices(in: activeRect)
        let changedTiles = activeTiles.reduce(into: 0) { count, tile in
            guard tileWeight[tile] > 0.5 else { return }
            if tileFailure[tile] / tileWeight[tile]
                >= Self.cheapChangedTileThreshold {
                count += 1
            }
        }
        return CutCheapEdgeEvidence(
            warpFailure: totalWeight > 0 ? weightedFailure / totalWeight : 0,
            changedTileFraction: Float(changedTiles) / Float(max(1, activeTiles.count)),
            edgeSupport: Float(supportedPixels) / Float(max(1, activeRect.pixelCount))
        )
    }

    private func activeTileIndices(in rect: ActiveRect) -> [Int] {
        var result: [Int] = []
        result.reserveCapacity(Self.tileColumns * Self.tileRows)
        for tileY in 0 ..< Self.tileRows {
            let minimumY = tileY * Self.analysisHeight / Self.tileRows
            let maximumY = (tileY + 1) * Self.analysisHeight / Self.tileRows
            guard maximumY > rect.minimumY, minimumY < rect.maximumY else { continue }
            for tileX in 0 ..< Self.tileColumns {
                let minimumX = tileX * Self.analysisWidth / Self.tileColumns
                let maximumX = (tileX + 1) * Self.analysisWidth / Self.tileColumns
                guard maximumX > rect.minimumX, minimumX < rect.maximumX else { continue }
                result.append(tileY * Self.tileColumns + tileX)
            }
        }
        return result
    }

    private func readFlow(from pixelBuffer: CVPixelBuffer) throws -> FlowField {
        guard CVPixelBufferGetPixelFormatType(pixelBuffer)
                == kCVPixelFormatType_TwoComponent32Float,
              CVPixelBufferGetWidth(pixelBuffer) == Self.analysisWidth,
              CVPixelBufferGetHeight(pixelBuffer) == Self.analysisHeight else {
            throw CutAnalysisError.decodeFailed(
                "Vision returned an unexpected dense optical-flow layout"
            )
        }
        let lockStatus = CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        guard lockStatus == kCVReturnSuccess,
              let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw CutAnalysisError.decodeFailed(
                "Vision optical-flow output could not be read"
            )
        }
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        var vectors = Array(
            repeating: SIMD2<Float>(repeating: 0),
            count: Self.analysisWidth * Self.analysisHeight
        )
        var valid = Array(repeating: false, count: vectors.count)
        let rowBytes = CVPixelBufferGetBytesPerRow(pixelBuffer)
        for y in 0 ..< Self.analysisHeight {
            let row = baseAddress
                .advanced(by: y * rowBytes)
                .assumingMemoryBound(to: Float.self)
            for x in 0 ..< Self.analysisWidth {
                // Normalize the low-accuracy field to the analysis lattice's
                // pixel coordinates. This calibrated scale is protected by the
                // one- and six-pixel translation regression tests; it is not a
                // boundary score.
                let vector = SIMD2(row[x * 2], row[x * 2 + 1])
                    * Self.visionVectorToPixelScale
                let length = vectorLength(vector)
                let index = y * Self.analysisWidth + x
                if vector.x.isFinite, vector.y.isFinite,
                   length <= Self.maximumPlausibleFlow {
                    vectors[index] = vector
                    valid[index] = true
                }
            }
        }
        return FlowField(vectors: vectors, valid: valid)
    }

    private func edgeWarpMetrics(
        previousEdges: [Float],
        currentEdges: [Float],
        flow: FlowField,
        activeRect: ActiveRect
    ) -> EdgeWarpMetrics {
        // Vision reports a directional field, but its observation is sampled on
        // the destination lattice. Evaluate the two equivalent sampling
        // conventions once for the whole field and retain the globally coherent
        // warp. Per-pixel sign selection would incorrectly explain a hard cut.
        let positive = directionalEdgeWarpMetrics(
            previousEdges: previousEdges,
            currentEdges: currentEdges,
            flow: flow,
            activeRect: activeRect,
            direction: 1
        )
        let negative = directionalEdgeWarpMetrics(
            previousEdges: previousEdges,
            currentEdges: currentEdges,
            flow: flow,
            activeRect: activeRect,
            direction: -1
        )
        return positive.failure <= negative.failure ? positive : negative
    }

    private func directionalEdgeWarpMetrics(
        previousEdges: [Float],
        currentEdges: [Float],
        flow: FlowField,
        activeRect: ActiveRect,
        direction: Float
    ) -> EdgeWarpMetrics {
        let tileCount = Self.tileColumns * Self.tileRows
        var tileWeightedFailure = Array(repeating: Float.zero, count: tileCount)
        var tileWeight = Array(repeating: Float.zero, count: tileCount)
        var tileSupport = Array(repeating: 0, count: tileCount)
        var tileEdgeBirth = Array(repeating: Float.zero, count: tileCount)
        var tileEdgeDeath = Array(repeating: Float.zero, count: tileCount)
        var weightedFailure: Float = 0
        var totalWeight: Float = 0
        var supportedPixels = 0
        var edgeBirth: Float = 0
        var edgeDeath: Float = 0
        // One warped bilinear sample per pixel feeds both the gain fit and the
        // failure accumulation. Both passes keep their original pixel order,
        // so every floating-point sum is unchanged.
        let warpedEdges = warpedEdgeSamples(
            currentEdges: currentEdges,
            flow: flow,
            activeRect: activeRect,
            direction: direction
        )
        let currentEdgeGain = edgeGainNormalization(
            previousEdges: previousEdges,
            warpedEdges: warpedEdges,
            activeRect: activeRect
        )

        for y in activeRect.minimumY ..< activeRect.maximumY {
            for x in activeRect.minimumX ..< activeRect.maximumX {
                let index = y * Self.analysisWidth + x
                let currentEdge = warpedEdges[index]
                guard !currentEdge.isNaN else { continue }

                let previousEdge = previousEdges[index]
                let normalizedCurrentEdge = min(1, currentEdge / currentEdgeGain)
                let weight = max(previousEdge, normalizedCurrentEdge)
                guard weight >= Self.edgeThreshold else { continue }
                let mismatch = abs(previousEdge - normalizedCurrentEdge) / max(0.12, weight)
                let boundedMismatch = min(1, mismatch)
                weightedFailure += weight * boundedMismatch
                totalWeight += weight
                supportedPixels += 1

                let tileX = min(Self.tileColumns - 1, x * Self.tileColumns / Self.analysisWidth)
                let tileY = min(Self.tileRows - 1, y * Self.tileRows / Self.analysisHeight)
                let tile = tileY * Self.tileColumns + tileX
                tileWeightedFailure[tile] += weight * boundedMismatch
                tileWeight[tile] += weight
                tileSupport[tile] += 1

                let birth = max(0, normalizedCurrentEdge - previousEdge)
                let death = max(0, previousEdge - normalizedCurrentEdge)
                edgeBirth += birth
                edgeDeath += death
                tileEdgeBirth[tile] += birth
                tileEdgeDeath[tile] += death
            }
        }

        let minimumTileSupport = 12
        var badTiles = 0
        var softTurnoverCoverage: Float = 0
        var tileFailure = Array(repeating: Float.zero, count: tileCount)
        var tileTurnover = Array(repeating: Float.zero, count: tileCount)
        let activeTiles = activeTileIndices(in: activeRect)
        for tile in activeTiles where tileSupport[tile] >= minimumTileSupport {
            let failure = tileWeightedFailure[tile] / max(0.0001, tileWeight[tile])
            tileFailure[tile] = failure
            if failure >= Self.topologyFailureThreshold { badTiles += 1 }
            let turnover = (tileEdgeBirth[tile] + tileEdgeDeath[tile])
                / max(0.0001, tileWeight[tile])
            tileTurnover[tile] = turnover
            softTurnoverCoverage += min(1, turnover / Self.softTurnoverCoverageScale)
        }
        return EdgeWarpMetrics(
            failure: totalWeight > 0 ? weightedFailure / totalWeight : 0,
            badTileFraction: Float(badTiles) / Float(max(1, activeTiles.count)),
            edgeSupport: Float(supportedPixels) / Float(max(1, activeRect.pixelCount)),
            edgeBirth: edgeBirth / max(0.0001, totalWeight),
            edgeDeath: edgeDeath / max(0.0001, totalWeight),
            edgeTurnoverCoverage: softTurnoverCoverage / Float(max(1, activeTiles.count)),
            tileFailure: tileFailure,
            tileEdgeSupport: tileSupport,
            tileTurnover: tileTurnover
        )
    }

    /// Sobel magnitudes scale with a global exposure gain. A flow-warped least-
    /// squares scale keeps a gain-only pulse from masquerading as edge birth or
    /// death; the clamp retains materially different edge distributions.
    /// Warped current-edge samples on the previous-frame lattice; NaN marks a
    /// pixel without a valid in-rectangle sample (edge maps are finite).
    private func warpedEdgeSamples(
        currentEdges: [Float],
        flow: FlowField,
        activeRect: ActiveRect,
        direction: Float
    ) -> [Float] {
        var samples = Array(
            repeating: Float.nan,
            count: Self.analysisWidth * Self.analysisHeight
        )
        for y in activeRect.minimumY ..< activeRect.maximumY {
            for x in activeRect.minimumX ..< activeRect.maximumX {
                let index = y * Self.analysisWidth + x
                guard flow.valid[index] else { continue }
                let vector = flow.vectors[index]
                let warpedX = Float(x) + vector.x * direction
                let warpedY = Float(y) + vector.y * direction
                guard activeRect.contains(x: warpedX, y: warpedY),
                      let currentEdge = bilinearSample(
                    currentEdges,
                    x: warpedX,
                    y: warpedY
                ) else { continue }
                samples[index] = currentEdge
            }
        }
        return samples
    }

    private func edgeGainNormalization(
        previousEdges: [Float],
        warpedEdges: [Float],
        activeRect: ActiveRect
    ) -> Float {
        var crossEnergy: Float = 0
        var previousEnergy: Float = 0
        for y in activeRect.minimumY ..< activeRect.maximumY {
            for x in activeRect.minimumX ..< activeRect.maximumX {
                let index = y * Self.analysisWidth + x
                let currentEdge = warpedEdges[index]
                guard !currentEdge.isNaN else { continue }
                let previousEdge = previousEdges[index]
                guard max(previousEdge, currentEdge) >= Self.edgeThreshold else { continue }
                crossEnergy += previousEdge * currentEdge
                previousEnergy += previousEdge * previousEdge
            }
        }
        guard previousEnergy > 0.0001, crossEnergy > 0.0001 else { return 1 }
        return max(0.4, min(2.5, crossEnergy / previousEnergy))
    }

    private func robustGlobalFlow(
        in flow: FlowField,
        edgeMap: [Float],
        activeRect: ActiveRect
    ) -> GlobalFlowSummary {
        var horizontal: [Float] = []
        var vertical: [Float] = []
        var magnitudes: [Float] = []
        var tileSupport = Array(
            repeating: 0,
            count: Self.tileColumns * Self.tileRows
        )
        var tileHorizontal = Array(
            repeating: [Float](),
            count: Self.tileColumns * Self.tileRows
        )
        var tileVertical = tileHorizontal
        horizontal.reserveCapacity(Self.analysisWidth * Self.analysisHeight / 8)
        vertical.reserveCapacity(horizontal.capacity)
        magnitudes.reserveCapacity(horizontal.capacity)
        for y in stride(from: activeRect.minimumY, to: activeRect.maximumY, by: 2) {
            for x in stride(from: activeRect.minimumX, to: activeRect.maximumX, by: 2) {
                let index = y * Self.analysisWidth + x
                guard flow.valid[index], edgeMap[index] >= Self.edgeThreshold else { continue }
                horizontal.append(flow.vectors[index].x)
                vertical.append(flow.vectors[index].y)
                magnitudes.append(vectorLength(flow.vectors[index]))
                let tileX = min(
                    Self.tileColumns - 1,
                    x * Self.tileColumns / Self.analysisWidth
                )
                let tileY = min(
                    Self.tileRows - 1,
                    y * Self.tileRows / Self.analysisHeight
                )
                let tileIndex = tileY * Self.tileColumns + tileX
                tileSupport[tileIndex] += 1
                tileHorizontal[tileIndex].append(flow.vectors[index].x)
                tileVertical[tileIndex].append(flow.vectors[index].y)
            }
        }
        let activeTiles = activeTileIndices(in: activeRect)
        guard !horizontal.isEmpty else {
            let tileGrid = DenseFlowTileGrid(
                vectors: Array(repeating: nil, count: DenseFlowTileGrid.tileCount),
                activeTileCount: activeTiles.count
            )
            return GlobalFlowSummary(
                vector: SIMD2(repeating: 0),
                spatialTileCoverage: 0,
                tileGrid: tileGrid,
                affineSummary: .zero,
                medianMagnitude: 0,
                magnitudeMAD: 0
            )
        }
        let vector = SIMD2(median(horizontal), median(vertical))
        let medianMagnitude = median(magnitudes)
        let supportedTiles = activeTiles.filter { tileSupport[$0] >= 3 }.count
        let tileVectors: [SIMD2<Float>?] = tileSupport.indices.map { index in
            guard tileSupport[index] >= 3 else { return nil }
            return SIMD2(
                median(tileHorizontal[index]),
                median(tileVertical[index])
            )
        }
        let tileGrid = DenseFlowTileGrid(
            vectors: tileVectors,
            activeTileCount: activeTiles.count
        )
        return GlobalFlowSummary(
            vector: vector,
            spatialTileCoverage: Float(supportedTiles) / Float(max(1, activeTiles.count)),
            tileGrid: tileGrid,
            affineSummary: tileGrid.robustAffineSummary(),
            medianMagnitude: medianMagnitude,
            magnitudeMAD: median(magnitudes.map { abs($0 - medianMagnitude) })
        )
    }

    private func flowTemporalInnovationMetrics(
        currentFlow: FlowField,
        sourceEdges: [Float],
        activeRect: ActiveRect,
        previousFlow: FlowField?,
        previousGlobalVector: SIMD2<Float>?
    ) -> TemporalInnovationMetrics {
        let tileCount = Self.tileColumns * Self.tileRows
        guard let previousFlow, let previousGlobalVector else {
            return TemporalInnovationMetrics(
                support: 0,
                tileCoverage: 0,
                tileSupport: Array(repeating: 0, count: tileCount),
                tileInnovation: Array(repeating: 0, count: tileCount),
                strideMedian: 0,
                strideMAD: 0,
                strideCoverage: 0
            )
        }
        var supported = 0
        var innovative = 0
        var tileSupport = Array(repeating: 0, count: tileCount)
        var tileInnovative = Array(repeating: 0, count: tileCount)
        var strideRatios: [Float] = []
        strideRatios.reserveCapacity(Self.analysisWidth * Self.analysisHeight / 8)
        for y in activeRect.minimumY ..< activeRect.maximumY {
            for x in activeRect.minimumX ..< activeRect.maximumX {
                let index = y * Self.analysisWidth + x
                guard currentFlow.valid[index], sourceEdges[index] >= Self.edgeThreshold else {
                    continue
                }
                let previousX = Float(x) - previousGlobalVector.x
                let previousY = Float(y) - previousGlobalVector.y
                guard activeRect.contains(x: previousX, y: previousY),
                      let oldVector = bilinearSample(
                        previousFlow,
                        x: previousX,
                        y: previousY
                      ) else {
                    continue
                }
                supported += 1
                let tileX = min(Self.tileColumns - 1, x * Self.tileColumns / Self.analysisWidth)
                let tileY = min(Self.tileRows - 1, y * Self.tileRows / Self.analysisHeight)
                let tile = tileY * Self.tileColumns + tileX
                tileSupport[tile] += 1
                let currentVector = currentFlow.vectors[index]
                if vectorLength(currentVector - oldVector)
                    >= Self.temporalVectorDeltaThreshold {
                    innovative += 1
                    tileInnovative[tile] += 1
                }
                let oldMagnitude = vectorLength(oldVector)
                let currentMagnitude = vectorLength(currentVector)
                if oldMagnitude >= 0.15, currentMagnitude >= 0.15 {
                    let projection = currentVector.x * oldVector.x
                        + currentVector.y * oldVector.y
                    let cosine = projection / max(0.0001, oldMagnitude * currentMagnitude)
                    if cosine >= 0.75 {
                        strideRatios.append(
                            max(0.05, min(64, projection / max(0.0225, oldMagnitude * oldMagnitude)))
                        )
                    }
                }
            }
        }
        let tileInnovation = zip(tileInnovative, tileSupport).map { innovative, supported in
            supported > 0 ? Float(innovative) / Float(supported) : 0
        }
        let activeTemporalTiles = tileSupport.filter { $0 >= 12 }.count
        let innovativeTemporalTiles = zip(tileInnovation, tileSupport).filter {
            $0.1 >= 12 && $0.0 >= Self.temporalSupportThreshold
        }.count
        let strideMedian = median(strideRatios)
        let strideMAD = median(strideRatios.map { abs($0 - strideMedian) })
        return TemporalInnovationMetrics(
            support: supported > 0 ? Float(innovative) / Float(supported) : 0,
            tileCoverage: Float(innovativeTemporalTiles) / Float(max(1, activeTemporalTiles)),
            tileSupport: tileSupport,
            tileInnovation: tileInnovation,
            strideMedian: strideMedian,
            strideMAD: strideMAD,
            strideCoverage: Float(strideRatios.count) / Float(max(1, supported))
        )
    }

    /// Selects one compact 2x2 or 3x3 tile window, then reports both topology
    /// and trajectory evidence from that same location. Only scalar summaries
    /// leave the stream; full tile maps and flow arrays remain frame-local.
    private func regionalMetrics(
        warp: EdgeWarpMetrics,
        temporal: TemporalInnovationMetrics
    ) -> RegionalMetrics {
        let tilePixelCount = (Self.analysisWidth / Self.tileColumns)
            * (Self.analysisHeight / Self.tileRows)
        var bestTopologyFailure: Float = 0
        var bestTopologySupport: Float = 0
        var bestTopologyCoverage: Float = 0
        var bestTopologyTurnover: Float = 0
        var bestTopologyQuality: Float = 0
        var bestTrajectoryInnovation: Float = 0
        var bestTrajectorySupport: Float = 0
        var bestTrajectoryCoverage: Float = 0
        var bestTrajectoryTurnover: Float = 0
        var bestTrajectoryQuality: Float = 0

        for size in 2 ... 3 {
            for tileY in 0 ... Self.tileRows - size {
                for tileX in 0 ... Self.tileColumns - size {
                    var weightedFailure: Float = 0
                    var failureWeight = 0
                    var weightedInnovation: Float = 0
                    var innovationWeight = 0
                    var weightedTurnover: Float = 0
                    var turnoverWeight = 0
                    var topologyEvidenceTiles = 0
                    var trajectoryEvidenceTiles = 0

                    for offsetY in 0 ..< size {
                        for offsetX in 0 ..< size {
                            let tile = (tileY + offsetY) * Self.tileColumns
                                + tileX + offsetX
                            let edgeCount = warp.tileEdgeSupport[tile]
                            let temporalCount = temporal.tileSupport[tile]
                            if edgeCount >= 12 {
                                weightedFailure += warp.tileFailure[tile] * Float(edgeCount)
                                failureWeight += edgeCount
                                weightedTurnover += warp.tileTurnover[tile] * Float(edgeCount)
                                turnoverWeight += edgeCount
                                if warp.tileFailure[tile]
                                    >= Self.regionalTopologyFailureThreshold * 0.5 {
                                    topologyEvidenceTiles += 1
                                }
                            }
                            if temporalCount >= 12 {
                                weightedInnovation += temporal.tileInnovation[tile]
                                    * Float(temporalCount)
                                innovationWeight += temporalCount
                                if temporal.tileInnovation[tile]
                                    >= Self.regionalTemporalSupportThreshold * 0.5 {
                                    trajectoryEvidenceTiles += 1
                                }
                            }
                        }
                    }
                    let cellCount = size * size
                    if failureWeight > 0 {
                        let failure = weightedFailure / Float(failureWeight)
                        let support = Float(failureWeight)
                            / Float(cellCount * tilePixelCount)
                        let coverage = Float(topologyEvidenceTiles) / Float(cellCount)
                        let quality = failure / Self.regionalTopologyFailureThreshold
                            * min(1, support / Self.minimumRegionalEdgeSupport)
                            * (0.5 + coverage * 0.5)
                        if quality > bestTopologyQuality {
                            bestTopologyQuality = quality
                            bestTopologyFailure = failure
                            bestTopologySupport = support
                            bestTopologyCoverage = coverage
                            bestTopologyTurnover = turnoverWeight > 0
                                ? weightedTurnover / Float(turnoverWeight)
                                : 0
                        }
                    }
                    if innovationWeight > 0 {
                        let innovation = weightedInnovation / Float(innovationWeight)
                        let support = Float(innovationWeight)
                            / Float(cellCount * tilePixelCount)
                        let coverage = Float(trajectoryEvidenceTiles) / Float(cellCount)
                        let quality = innovation / Self.regionalTemporalSupportThreshold
                            * min(1, support / Self.minimumRegionalEdgeSupport)
                            * (0.5 + coverage * 0.5)
                        if quality > bestTrajectoryQuality {
                            bestTrajectoryQuality = quality
                            bestTrajectoryInnovation = innovation
                            bestTrajectorySupport = support
                            bestTrajectoryCoverage = coverage
                            bestTrajectoryTurnover = turnoverWeight > 0
                                ? weightedTurnover / Float(turnoverWeight)
                                : 0
                        }
                    }
                }
            }
        }
        return RegionalMetrics(
            edgeWarpFailure: bestTopologyFailure,
            flowTemporalInnovationSupport: bestTrajectoryInnovation,
            edgeSupport: max(bestTopologySupport, bestTrajectorySupport),
            coverage: max(bestTopologyCoverage, bestTrajectoryCoverage),
            topologyEdgeSupport: bestTopologySupport,
            topologyCoverage: bestTopologyCoverage,
            topologyTurnover: bestTopologyTurnover,
            trajectoryEdgeSupport: bestTrajectorySupport,
            trajectoryCoverage: bestTrajectoryCoverage,
            trajectoryTurnover: bestTrajectoryTurnover
        )
    }

    private func bilinearSample(_ values: [Float], x: Float, y: Float) -> Float? {
        guard x >= 0, y >= 0,
              x < Float(Self.analysisWidth - 1),
              y < Float(Self.analysisHeight - 1) else { return nil }
        let x0 = Int(x)
        let y0 = Int(y)
        let x1 = x0 + 1
        let y1 = y0 + 1
        let fractionX = x - Float(x0)
        let fractionY = y - Float(y0)
        let top = values[y0 * Self.analysisWidth + x0] * (1 - fractionX)
            + values[y0 * Self.analysisWidth + x1] * fractionX
        let bottom = values[y1 * Self.analysisWidth + x0] * (1 - fractionX)
            + values[y1 * Self.analysisWidth + x1] * fractionX
        return top * (1 - fractionY) + bottom * fractionY
    }

    private func bilinearSample(_ flow: FlowField, x: Float, y: Float) -> SIMD2<Float>? {
        guard x >= 0, y >= 0,
              x < Float(Self.analysisWidth - 1),
              y < Float(Self.analysisHeight - 1) else { return nil }
        let x0 = Int(x)
        let y0 = Int(y)
        let x1 = x0 + 1
        let y1 = y0 + 1
        // Four scalar indices: the former per-sample index array allocated on
        // every call. The arithmetic and its order are unchanged.
        let topLeft = y0 * Self.analysisWidth + x0
        let topRight = y0 * Self.analysisWidth + x1
        let bottomLeft = y1 * Self.analysisWidth + x0
        let bottomRight = y1 * Self.analysisWidth + x1
        guard flow.valid[topLeft], flow.valid[topRight],
              flow.valid[bottomLeft], flow.valid[bottomRight] else { return nil }
        let fractionX = x - Float(x0)
        let fractionY = y - Float(y0)
        let top = flow.vectors[topLeft] * (1 - fractionX)
            + flow.vectors[topRight] * fractionX
        let bottom = flow.vectors[bottomLeft] * (1 - fractionX)
            + flow.vectors[bottomRight] * fractionX
        return top * (1 - fractionY) + bottom * fractionY
    }

    private func vectorLength(_ vector: SIMD2<Float>) -> Float {
        hypotf(vector.x, vector.y)
    }

    /// Exact median. Selection returns the same order statistics a full sort
    /// would, so the value is bit-identical while avoiding an O(n log n) sort.
    private func median(_ values: [Float]) -> Float {
        guard !values.isEmpty else { return 0 }
        var buffer = values
        let middle = buffer.count / 2
        let upper = Self.selectOrderStatistic(&buffer, rank: middle)
        if buffer.count.isMultiple(of: 2) {
            var lower = buffer[0]
            for index in 1 ..< middle where buffer[index] > lower {
                lower = buffer[index]
            }
            return (lower + upper) * 0.5
        }
        return upper
    }

    /// Quickselect. On return `values[rank]` is the rank-th smallest element
    /// and every element before it is less than or equal. The three-way
    /// partition keeps runs of equal values linear: a two-way partition was
    /// quadratic when most samples were equal (identical or static frames
    /// produce all-zero flow), which made a static pair cost seconds.
    static func selectOrderStatistic(_ values: inout [Float], rank: Int) -> Float {
        var low = 0
        var high = values.count - 1
        values.withUnsafeMutableBufferPointer { buffer in
            while low < high {
                let middle = low + (high - low) / 2
                // Median-of-three pivot, moved to `high`.
                if buffer[middle] < buffer[low] { buffer.swapAt(middle, low) }
                if buffer[high] < buffer[low] { buffer.swapAt(high, low) }
                if buffer[middle] < buffer[high] { buffer.swapAt(middle, high) }
                let pivot = buffer[high]
                // [low, lessEnd) < pivot, [lessEnd, greaterStart) == pivot,
                // [greaterStart, high] > pivot.
                var lessEnd = low
                var index = low
                var greaterStart = high + 1
                while index < greaterStart {
                    let value = buffer[index]
                    if value < pivot {
                        buffer.swapAt(index, lessEnd)
                        lessEnd += 1
                        index += 1
                    } else if value > pivot {
                        greaterStart -= 1
                        buffer.swapAt(index, greaterStart)
                    } else {
                        index += 1
                    }
                }
                if rank < lessEnd {
                    high = lessEnd - 1
                } else if rank >= greaterStart {
                    low = greaterStart
                } else {
                    return
                }
            }
        }
        return values[rank]
    }
}
