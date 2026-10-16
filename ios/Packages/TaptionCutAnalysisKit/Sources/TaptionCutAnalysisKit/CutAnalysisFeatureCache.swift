@preconcurrency import AVFoundation
import CoreVideo
import CoreGraphics
import Foundation

struct CutFrameFeature: Sendable {
    let frame: Int
    let presentationSeconds: Double
    let meanLuma: Float
    let edgeEnergy: Float
    let lumaHistogram: [Float]
    let chromaHistogram: [Float]
    let spatialLuma: [Float]
    /// A compact 16:9 detail grid used only by the local/motion/face cascade.
    /// UInt8 keeps the reusable cache bounded while preserving small ROI edits.
    let detailLuma: [UInt8]
    let faceLuma: [UInt8]
    let verificationLumaHistogram: [Float]
    let verificationChromaHistogram: [Float]
    let verificationEdgeEnergy: Float
    let centralSkinRatio: Float
    let subjectCenterX: Float
    let subjectCenterY: Float
    let subjectSpreadX: Float
    let subjectSpreadY: Float
}

public struct CutAnalysisFeatureCache: Sendable {
    public let sourceFPS: Double
    public let totalFrames: Int
    public let durationSeconds: Double
    public let decodeSeconds: TimeInterval
    public let featureExtractionSeconds: TimeInterval
    public let decodedFrameCount: Int
    public let preparedLevel: CutAnalysisLevel?

    let frames: [CutFrameFeature]
    let edgeFlowEvidence: [DenseEdgeFlowEvidence]
    let transitionMetrics: [CutTransitionMetric]

    init(
        sourceFPS: Double,
        totalFrames: Int,
        durationSeconds: Double,
        decodeSeconds: TimeInterval,
        featureExtractionSeconds: TimeInterval,
        preparedLevel: CutAnalysisLevel?,
        frames: [CutFrameFeature],
        edgeFlowEvidence: [DenseEdgeFlowEvidence]? = nil,
        transitionMetrics suppliedTransitionMetrics: [CutTransitionMetric]? = nil
    ) {
        self.sourceFPS = sourceFPS
        self.totalFrames = totalFrames
        self.durationSeconds = durationSeconds
        self.decodeSeconds = decodeSeconds
        self.featureExtractionSeconds = featureExtractionSeconds
        self.preparedLevel = preparedLevel
        decodedFrameCount = frames.count
        self.frames = frames
        let resolvedEdgeFlowEvidence = edgeFlowEvidence
            ?? Array(repeating: .zero, count: max(0, frames.count - 1))
        self.edgeFlowEvidence = resolvedEdgeFlowEvidence
        transitionMetrics = suppliedTransitionMetrics
            ?? CutBoundaryDetector.makeTransitionMetrics(
                for: frames,
                edgeFlowEvidence: resolvedEdgeFlowEvidence
            )
    }

    var estimatedCacheBytes: UInt64 {
        var bytes = UInt64(MemoryLayout<Self>.stride)
        bytes += UInt64(frames.count * MemoryLayout<CutFrameFeature>.stride)
        for frame in frames {
            bytes += UInt64(frame.lumaHistogram.count * MemoryLayout<Float>.stride)
            bytes += UInt64(frame.chromaHistogram.count * MemoryLayout<Float>.stride)
            bytes += UInt64(frame.spatialLuma.count * MemoryLayout<Float>.stride)
            bytes += UInt64(frame.detailLuma.count * MemoryLayout<UInt8>.stride)
            bytes += UInt64(frame.faceLuma.count * MemoryLayout<UInt8>.stride)
            bytes += UInt64(
                frame.verificationLumaHistogram.count * MemoryLayout<Float>.stride
            )
            bytes += UInt64(
                frame.verificationChromaHistogram.count * MemoryLayout<Float>.stride
            )
        }
        bytes += UInt64(
            edgeFlowEvidence.count * MemoryLayout<DenseEdgeFlowEvidence>.stride
        )
        for evidence in edgeFlowEvidence {
            bytes += UInt64(
                evidence.flowTileGrid.components.count * MemoryLayout<Int16>.stride
            )
            bytes += UInt64(
                evidence.priorContextFlowTileGrid.components.count
                    * MemoryLayout<Int16>.stride
            )
        }
        bytes += UInt64(
            transitionMetrics.count * MemoryLayout<CutTransitionMetric>.stride
        )
        return bytes
    }
}

struct CutDecodedFramePending<Value> {
    struct Entry {
        let frame: Int
        let value: Value
        let missingFrameCountBefore: Int
    }

    enum IngestResult {
        case held
        case replaced
        case committed(Entry)
        case ignoredOutOfOrder
    }

    private(set) var pending: Entry?

    mutating func ingest(frame: Int, value: Value) -> IngestResult {
        guard let current = pending else {
            pending = Entry(frame: frame, value: value, missingFrameCountBefore: 0)
            return .held
        }
        guard frame >= current.frame else { return .ignoredOutOfOrder }
        guard frame > current.frame else {
            pending = Entry(
                frame: frame,
                value: value,
                missingFrameCountBefore: current.missingFrameCountBefore
            )
            return .replaced
        }

        pending = Entry(
            frame: frame,
            value: value,
            missingFrameCountBefore: max(0, frame - current.frame - 1)
        )
        return .committed(current)
    }

    mutating func flush() -> Entry? {
        defer { pending = nil }
        return pending
    }
}

enum CutDecodedFrameExtent {
    static func validateAgainstSuppliedTotal(
        frame: Int,
        suppliedTotalFrames: Int?
    ) throws {
        guard let suppliedTotalFrames, frame >= suppliedTotalFrames else { return }
        throw CutAnalysisError.decodeFailed(
            "decoded frame index \(frame) exceeds supplied total frame count "
                + "\(suppliedTotalFrames)"
        )
    }
}

/// Edge-only evidence nominates transitions for the expensive dense-flow
/// verifier. Appearance, face and detail features cannot veto Vision. The
/// threshold and deterministic cadence are nested, so every pair required by a
/// lower level is also required by every higher level.
struct CutFlowCandidateNominator {
    private static let cadenceSlotCount = 64
    private let rank: Int
    private let cadenceAudit: Bool
    private let plusTenEveryPair: Bool
    private let fastTierEdgeThreshold: Float?
    /// Ranks 0...8 are levels -10...-2.
    static let fastTierMaximumRank = 8

    init(
        level: CutAnalysisLevel?,
        options: CutAnalysisEngineOptions = .shipping
    ) {
        rank = (level?.rawValue ?? 10) + 10
        cadenceAudit = options.cadenceAudit
        plusTenEveryPair = options.plusTenEveryPair
        fastTierEdgeThreshold = options.fastTierEdgeThreshold
    }

    private init(
        rank: Int,
        cadenceAudit: Bool,
        plusTenEveryPair: Bool,
        fastTierEdgeThreshold: Float?
    ) {
        self.rank = rank
        self.cadenceAudit = cadenceAudit
        self.plusTenEveryPair = plusTenEveryPair
        self.fastTierEdgeThreshold = fastTierEdgeThreshold
    }

    /// The same policy evaluated at another level, used to find the minimum
    /// level that would have nominated a pair.
    func atLevel(_ level: CutAnalysisLevel) -> Self {
        Self(
            rank: level.rawValue + 10,
            cadenceAudit: cadenceAudit,
            plusTenEveryPair: plusTenEveryPair,
            fastTierEdgeThreshold: fastTierEdgeThreshold
        )
    }

    func requiresOpticalFlow(
        edgeEvidence: CutCheapEdgeEvidence,
        transitionOrdinal: Int
    ) -> Bool {
        // +10 owns micro-jumps and gradual transitions. It deliberately has no
        // candidate shortcut: every adjacent pair reaches Vision.
        if rank == 20, plusTenEveryPair { return true }

        let sensitivity = Float(rank) / 20
        var edgeThreshold = 0.42 - sensitivity * 0.38
        if let fastTierEdgeThreshold, rank <= Self.fastTierMaximumRank {
            edgeThreshold = max(edgeThreshold, fastTierEdgeThreshold)
        }
        let nominatedByEdge = edgeEvidence.nominationScore >= edgeThreshold
        guard cadenceAudit else { return nominatedByEdge }

        // A small deterministic audit sample makes cold work increase with
        // sensitivity even through edge-stable footage. `rank` is the nested
        // budget, therefore cadence pairs are strict subsets across levels.
        let normalizedOrdinal = max(0, transitionOrdinal)
        let cadenceSlot = normalizedOrdinal % Self.cadenceSlotCount
        let cadenceBudget = Int(
            (Double(rank) * Double(Self.cadenceSlotCount) / 20).rounded()
        )
        let nominatedByCadence = cadenceSlot < cadenceBudget
        return nominatedByEdge || nominatedByCadence
    }
}

private struct CutPendingDecodedSample {
    let pixelBuffer: CVPixelBuffer
    let presentationSeconds: Double
}

enum CutAnalysisFeatureDecoder {
    static func decode(
        source: CutAnalysisAssetSource,
        resourcePolicy: CutAnalysisResourcePolicy,
        preparedLevel: CutAnalysisLevel?,
        engineOptions: CutAnalysisEngineOptions = .shipping,
        progress: CutAnalysisProgressHandler?,
        cancellationToken: CutAnalysisCancellationToken,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector? = nil
    ) async throws -> CutAnalysisFeatureCache {
        let readerSetupStarted = tuningTelemetry == nil
            ? 0
            : ProcessInfo.processInfo.systemUptime
        let asset = source.asset
        let suppliedMetadata = source.metadata
        try cancellationToken.throwIfCancelled()
        progress?(CutAnalysisProgress(stage: .preparing, completedUnits: 0, totalUnits: 1))

        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let track = videoTracks.first else {
            throw CutAnalysisError.missingVideoTrack
        }
        let loadedDuration = try await asset.load(.duration)
        let durationSeconds = suppliedMetadata?.durationSeconds ?? CMTimeGetSeconds(loadedDuration)
        let nominalFPS = Double(try await track.load(.nominalFrameRate))
        let sourceFPS = suppliedMetadata?.sourceFPS ?? nominalFPS
        guard sourceFPS.isFinite, sourceFPS > 0 else {
            throw CutAnalysisError.decodeFailed("source FPS is unavailable")
        }
        guard durationSeconds.isFinite, durationSeconds >= 0 else {
            throw CutAnalysisError.decodeFailed("source duration is unavailable")
        }
        let estimatedFrames = try suppliedMetadata?.totalFrames
            ?? estimatedFrameCount(
                durationSeconds: durationSeconds,
                sourceFPS: sourceFPS
            )
        guard estimatedFrames > 0 else {
            throw CutAnalysisError.decodeFailed("total frame count must be positive")
        }
        guard estimatedFrames <= resourcePolicy.maximumCachedFrames else {
            throw CutAnalysisError.resourceLimitExceeded(
                requiredFrames: estimatedFrames,
                maximumFrames: resourcePolicy.maximumCachedFrames
            )
        }

        let preferredTransform = try await track.load(.preferredTransform)
        let orientation = CutFrameOrientation(preferredTransform: preferredTransform)
        let featurePlan = CutFeaturePlan(level: preparedLevel, options: engineOptions)
        let naturalSize = try await track.load(.naturalSize)

        let started = ContinuousClock.now
        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw CutAnalysisError.cannotCreateReader(error.localizedDescription)
        }
        var outputSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String:
                kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ]
        if let decodedSize = Self.decodedSize(
            naturalSize: naturalSize,
            maximumLongSide: engineOptions.decodeMaximumLongSide
        ) {
            outputSettings[kCVPixelBufferWidthKey as String] = decodedSize.width
            outputSettings[kCVPixelBufferHeightKey as String] = decodedSize.height
        }
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: outputSettings
        )
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            throw CutAnalysisError.cannotCreateReader("video-track output was rejected")
        }
        reader.add(output)
        guard reader.startReading() else {
            throw CutAnalysisError.cannotStartReader
        }
        tuningTelemetry?.recordReaderSetup(
            seconds: ProcessInfo.processInfo.systemUptime - readerSetupStarted
        )

        var features: [CutFrameFeature] = []
        features.reserveCapacity(estimatedFrames)
        let denseEdgeFlowAnalyzer = try DenseEdgeFlowAnalyzer(
            orientation: orientation,
            cancellationToken: cancellationToken,
            tuningTelemetry: tuningTelemetry
        )
        var edgeFlowEvidence = Array(
            repeating: DenseEdgeFlowEvidence.zero,
            count: max(0, estimatedFrames - 1)
        )
        let progressStride = max(1, estimatedFrames / 100)
        var firstPresentationSeconds: Double?
        var featureExtractionSeconds: TimeInterval = 0
        var pendingFrames = CutDecodedFramePending<CutPendingDecodedSample>()
        var lastCommittedPixelBuffer: CVPixelBuffer?
        let flowNominator = CutFlowCandidateNominator(
            level: preparedLevel,
            options: engineOptions
        )
        var samplingLayout: CutFrameSamplingLayout?

        func applyFlowPatches(
            _ patches: [DenseEdgeFlowEvidencePatch],
            latestEvidenceIndex: Int
        ) {
            for patch in patches {
                let evidenceIndex = latestEvidenceIndex
                    - patch.transitionOffsetFromEnd
                if edgeFlowEvidence.indices.contains(evidenceIndex) {
                    edgeFlowEvidence[evidenceIndex] = patch.evidence
                }
            }
        }

        func commit(
            _ entry: CutDecodedFramePending<CutPendingDecodedSample>.Entry
        ) throws {
            try cancellationToken.throwIfCancelled()
            let featureStarted = ProcessInfo.processInfo.systemUptime
            let extracted = try CutFrameFeatureExtractor.extract(
                pixelBuffer: entry.value.pixelBuffer,
                frame: entry.frame,
                presentationSeconds: entry.value.presentationSeconds,
                orientation: orientation,
                plan: featurePlan,
                samplingLayout: &samplingLayout,
                tuningTelemetry: tuningTelemetry
            )

            if let last = features.last {
                if entry.missingFrameCountBefore > 0 {
                    // The retained CFR slots have no decoded flow observations.
                    // Re-seed the prior image so an older flow field is never
                    // treated as temporal history for this transition.
                    let patches = try denseEdgeFlowAnalyzer
                        .finalizeTrajectoryContext(nominator: flowNominator)
                    applyFlowPatches(
                        patches,
                        latestEvidenceIndex: last.frame - 1
                    )
                    denseEdgeFlowAnalyzer.reset()
                    if let lastCommittedPixelBuffer {
                        _ = try denseEdgeFlowAnalyzer.append(
                            pixelBuffer: lastCommittedPixelBuffer,
                            requiresOpticalFlow: false
                        )
                    }
                }
                if let evidence = try denseEdgeFlowAnalyzer.append(
                    pixelBuffer: entry.value.pixelBuffer,
                    nominator: flowNominator
                ) {
                    let evidenceIndex = entry.frame - 1
                    if edgeFlowEvidence.indices.contains(evidenceIndex) {
                        edgeFlowEvidence[evidenceIndex] = evidence
                    }
                    applyFlowPatches(
                        denseEdgeFlowAnalyzer.drainTrajectoryContextPatches(),
                        latestEvidenceIndex: evidenceIndex
                    )
                }
                if entry.frame > last.frame + 1 {
                    for missingFrame in (last.frame + 1) ..< entry.frame {
                        features.append(last.reframed(
                            frame: missingFrame,
                            presentationSeconds: Double(missingFrame) / sourceFPS
                        ))
                    }
                }
            } else {
                _ = try denseEdgeFlowAnalyzer.append(
                    pixelBuffer: entry.value.pixelBuffer,
                    requiresOpticalFlow: false
                )
                if entry.frame > 0 {
                    for missingFrame in 0 ..< entry.frame {
                        features.append(extracted.reframed(
                            frame: missingFrame,
                            presentationSeconds: Double(missingFrame) / sourceFPS
                        ))
                    }
                }
            }
            features.append(extracted)
            lastCommittedPixelBuffer = entry.value.pixelBuffer
            featureExtractionSeconds += ProcessInfo.processInfo.systemUptime - featureStarted
        }

        while reader.status == .reading {
            do {
                try cancellationToken.throwIfCancelled()
            } catch {
                reader.cancelReading()
                throw error
            }
            let readerWaitStarted = tuningTelemetry == nil
                ? 0
                : ProcessInfo.processInfo.systemUptime
            let nextSampleBuffer = output.copyNextSampleBuffer()
            tuningTelemetry?.recordReaderWait(
                seconds: ProcessInfo.processInfo.systemUptime - readerWaitStarted
            )
            guard let sampleBuffer = nextSampleBuffer else { break }
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
                reader.cancelReading()
                throw CutAnalysisError.unsupportedPixelBuffer
            }
            let time = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
            let finiteTime = time.isFinite ? time : (firstPresentationSeconds ?? 0)
            if firstPresentationSeconds == nil { firstPresentationSeconds = finiteTime }
            let relativeTime = max(0, finiteTime - (firstPresentationSeconds ?? finiteTime))
            let quantizedFrame = try quantizedFrame(
                relativeTime: relativeTime,
                sourceFPS: sourceFPS
            )
            do {
                try CutDecodedFrameExtent.validateAgainstSuppliedTotal(
                    frame: quantizedFrame,
                    suppliedTotalFrames: suppliedMetadata?.totalFrames
                )
            } catch {
                reader.cancelReading()
                throw error
            }
            guard quantizedFrame < estimatedFrames else { continue }
            let pendingSample = CutPendingDecodedSample(
                pixelBuffer: pixelBuffer,
                presentationSeconds: Double(quantizedFrame) / sourceFPS
            )
            switch pendingFrames.ingest(frame: quantizedFrame, value: pendingSample) {
            case .held, .replaced:
                break
            case let .committed(entry):
                try commit(entry)
            case .ignoredOutOfOrder:
                // AVAssetReader should be in presentation order. Once a later
                // PTS is pending, a late sample cannot replace committed truth.
                continue
            }
            if quantizedFrame % progressStride == 0 {
                progress?(
                    CutAnalysisProgress(
                        stage: .decoding,
                        completedUnits: min(quantizedFrame + 1, estimatedFrames),
                        totalUnits: estimatedFrames
                    )
                )
            }
        }

        if reader.status == .failed {
            throw CutAnalysisError.decodeFailed(reader.error?.localizedDescription ?? "unknown reader error")
        }
        try cancellationToken.throwIfCancelled()
        if let finalEntry = pendingFrames.flush() {
            try commit(finalEntry)
        }
        guard !features.isEmpty else {
            throw CutAnalysisError.decodeFailed("the reader returned zero frames")
        }
        if let latestDecodedFrame = features.last?.frame {
            let patches = try denseEdgeFlowAnalyzer.finalizeTrajectoryContext(
                nominator: flowNominator
            )
            applyFlowPatches(
                patches,
                latestEvidenceIndex: latestDecodedFrame - 1
            )
        }
        try cancellationToken.throwIfCancelled()
        if let last = features.last, features.count < estimatedFrames {
            for frame in features.count ..< estimatedFrames {
                if frame.isMultiple(of: 120) {
                    try cancellationToken.throwIfCancelled()
                }
                features.append(last.reframed(
                    frame: frame,
                    presentationSeconds: Double(frame) / sourceFPS
                ))
            }
        }

        let metricStarted = ProcessInfo.processInfo.systemUptime
        let transitionMetrics = try CutBoundaryDetector.makeTransitionMetrics(
            for: features,
            edgeFlowEvidence: edgeFlowEvidence,
            cancellationToken: cancellationToken
        )
        tuningTelemetry?.recordMetricConstruction(
            seconds: ProcessInfo.processInfo.systemUptime - metricStarted
        )
        try cancellationToken.throwIfCancelled()
        featureExtractionSeconds += ProcessInfo.processInfo.systemUptime - metricStarted
        let elapsed = started.duration(to: .now).seconds
        progress?(
            CutAnalysisProgress(
                stage: .decoding,
                completedUnits: features.count,
                totalUnits: features.count
            )
        )
        try cancellationToken.throwIfCancelled()
        return CutAnalysisFeatureCache(
            sourceFPS: sourceFPS,
            totalFrames: suppliedMetadata?.totalFrames ?? features.count,
            durationSeconds: durationSeconds,
            decodeSeconds: elapsed,
            featureExtractionSeconds: featureExtractionSeconds,
            preparedLevel: preparedLevel,
            frames: features,
            edgeFlowEvidence: edgeFlowEvidence,
            transitionMetrics: transitionMetrics
        )
    }

    /// Reader-side scaling keeps the full-resolution frame inside the decoder
    /// when the source exceeds the requested long side. Dimensions stay even
    /// for 4:2:0 and preserve the encoded aspect ratio.
    static func decodedSize(
        naturalSize: CGSize,
        maximumLongSide: Int?
    ) -> (width: Int, height: Int)? {
        guard let maximumLongSide, maximumLongSide > 0 else { return nil }
        let width = abs(naturalSize.width)
        let height = abs(naturalSize.height)
        let longSide = max(width, height)
        guard width > 0, height > 0, longSide > CGFloat(maximumLongSide) else {
            return nil
        }
        let scale = CGFloat(maximumLongSide) / longSide
        func even(_ value: CGFloat) -> Int {
            max(2, Int((value / 2).rounded()) * 2)
        }
        return (even(width * scale), even(height * scale))
    }

    static func estimatedFrameCount(
        durationSeconds: Double,
        sourceFPS: Double
    ) throws -> Int {
        try boundedFrameIndex(
            durationSeconds * sourceFPS,
            minimum: 1,
            failure: "estimated frame count exceeds the supported integer range"
        )
    }

    static func quantizedFrame(
        relativeTime: Double,
        sourceFPS: Double
    ) throws -> Int {
        try boundedFrameIndex(
            relativeTime * sourceFPS,
            minimum: 0,
            failure: "presentation timestamp exceeds the supported integer range"
        )
    }

    private static func boundedFrameIndex(
        _ value: Double,
        minimum: Int,
        failure: String
    ) throws -> Int {
        let rounded = value.rounded(.toNearestOrAwayFromZero)
        guard rounded.isFinite,
              rounded >= Double(minimum),
              rounded <= Double(Int.max) else {
            throw CutAnalysisError.decodeFailed(failure)
        }
        return max(minimum, Int(rounded))
    }
}

struct CutFeaturePlan {
    let sampleWidth: Int
    let sampleHeight: Int
    let verificationWidth: Int
    let verificationHeight: Int
    let includesChroma: Bool
    let includesDetail: Bool
    let includesMotionTracking: Bool
    let includesSkinCandidate: Bool

    init(
        level: CutAnalysisLevel?,
        options: CutAnalysisEngineOptions = .shipping
    ) {
        let effectiveLevel = level?.rawValue ?? 10
        let costUnits = options.verificationLattice ? effectiveLevel + 11 : 0
        // The target sample count grows linearly at every level. Dimensions keep
        // the 16:9 source aspect, so cold runtime reflects useful feature work
        // instead of an artificial delay or a quadratic pixel budget.
        let maximumVerificationSamples = 256 * 144
        let targetSamples = min(
            maximumVerificationSamples,
            1_024 + (costUnits - 1) * 1_792
        )
        if options.verificationLattice {
            verificationHeight = max(15, Int(sqrt(Double(targetSamples) * 9 / 16).rounded()))
            verificationWidth = max(26, Int((Double(verificationHeight) * 16 / 9).rounded()))
        } else {
            verificationHeight = 0
            verificationWidth = 0
        }
        // Detector scores must not drift when a higher level asks for more
        // work. All cumulative families therefore share one canonical sample
        // lattice; the level-specific lattice is reserved for independent
        // verification evidence.
        sampleHeight = 86
        sampleWidth = 153
        // Global color is required even at low levels to separate palette cuts
        // whose mean luma is similar.
        includesChroma = true
        // The -2 crop/reframe family is the first one that needs tracked face
        // state. Persistent detail first participates in the -1 local family.
        includesDetail = effectiveLevel >= -1
        includesMotionTracking = effectiveLevel >= -2
        includesSkinCandidate = effectiveLevel >= -2
    }
}

enum CutFrameOrientation: Equatable {
    case up
    case right
    case down
    case left

    init(preferredTransform: CGAffineTransform) {
        let a = preferredTransform.a
        let b = preferredTransform.b
        let c = preferredTransform.c
        let d = preferredTransform.d
        if abs(b) > 0.5, abs(c) > 0.5 {
            self = b > 0 ? .right : .left
        } else if a < -0.5, d < -0.5 {
            self = .down
        } else {
            self = .up
        }
    }

    var swapsAxes: Bool {
        switch self {
        case .right, .left: true
        case .up, .down: false
        }
    }

    func sourceCoordinate(
        sampleX: Int,
        sampleY: Int,
        sampleWidth: Int,
        sampleHeight: Int,
        width: Int,
        height: Int
    ) -> (Int, Int) {
        let u = Double(sampleX) / Double(max(1, sampleWidth - 1))
        let v = Double(sampleY) / Double(max(1, sampleHeight - 1))
        let coordinate: (Double, Double) = switch self {
        case .up: (u, v)
        case .right: (v, 1 - u)
        case .down: (1 - u, 1 - v)
        case .left: (1 - v, u)
        }
        return (
            min(width - 1, max(0, Int((coordinate.0 * Double(width - 1)).rounded()))),
            min(height - 1, max(0, Int((coordinate.1 * Double(height - 1)).rounded())))
        )
    }

    func sourceCoordinate(
        normalizedX: Double,
        normalizedY: Double,
        width: Int,
        height: Int
    ) -> (Int, Int) {
        let u = min(1, max(0, normalizedX))
        let v = min(1, max(0, normalizedY))
        let coordinate: (Double, Double) = switch self {
        case .up: (u, v)
        case .right: (v, 1 - u)
        case .down: (1 - u, 1 - v)
        case .left: (1 - v, u)
        }
        return (
            min(width - 1, max(0, Int((coordinate.0 * Double(width - 1)).rounded()))),
            min(height - 1, max(0, Int((coordinate.1 * Double(height - 1)).rounded())))
        )
    }
}

struct CutFrameSamplingLayoutKey: Equatable {
    let pixelFormat: OSType
    let width: Int
    let height: Int
    let uvWidth: Int
    let uvHeight: Int
    let yStride: Int
    let uvStride: Int
    let orientation: CutFrameOrientation
    let sampleWidth: Int
    let sampleHeight: Int
    let verificationWidth: Int
    let verificationHeight: Int
    let includesDetail: Bool
    let includesMotionTracking: Bool
    let includesSkinCandidate: Bool
}

struct CutFrameSamplingLayout {
    let key: CutFrameSamplingLayoutKey
    let canonicalYOffsets: [Int]
    let canonicalUVOffsets: [Int]
    let canonicalSpatialIndices: [UInt8]
    let canonicalDetailIndices: [UInt16]
    let canonicalCentralMask: [Bool]
    let verificationYOffsets: [Int]
    let verificationUVOffsets: [Int]
    let trackingWidth: Int
    let trackingHeight: Int
    let trackingUVOffsets: [Int]
    let trackingEncodedPoints: [Int]

    init(key: CutFrameSamplingLayoutKey) {
        self.key = key
        let canonicalCount = key.sampleWidth * key.sampleHeight
        var resolvedCanonicalYOffsets: [Int] = []
        var resolvedCanonicalUVOffsets: [Int] = []
        var resolvedSpatialIndices: [UInt8] = []
        var resolvedDetailIndices: [UInt16] = []
        var resolvedCentralMask: [Bool] = []
        resolvedCanonicalYOffsets.reserveCapacity(canonicalCount)
        resolvedCanonicalUVOffsets.reserveCapacity(canonicalCount)
        resolvedSpatialIndices.reserveCapacity(canonicalCount)
        if key.includesDetail {
            resolvedDetailIndices.reserveCapacity(canonicalCount)
        }
        resolvedCentralMask.reserveCapacity(canonicalCount)
        for sampleY in 0 ..< key.sampleHeight {
            for sampleX in 0 ..< key.sampleWidth {
                let coordinate = key.orientation.sourceCoordinate(
                    sampleX: sampleX,
                    sampleY: sampleY,
                    sampleWidth: key.sampleWidth,
                    sampleHeight: key.sampleHeight,
                    width: key.width,
                    height: key.height
                )
                resolvedCanonicalYOffsets.append(
                    coordinate.1 * key.yStride + coordinate.0
                )
                let uvX = min(key.uvWidth - 1, coordinate.0 / 2)
                let uvY = min(key.uvHeight - 1, coordinate.1 / 2)
                resolvedCanonicalUVOffsets.append(uvY * key.uvStride + uvX * 2)
                let spatialX = min(
                    CutFrameFeatureExtractor.spatialSide - 1,
                    sampleX * CutFrameFeatureExtractor.spatialSide / key.sampleWidth
                )
                let spatialY = min(
                    CutFrameFeatureExtractor.spatialSide - 1,
                    sampleY * CutFrameFeatureExtractor.spatialSide / key.sampleHeight
                )
                resolvedSpatialIndices.append(
                    UInt8(spatialY * CutFrameFeatureExtractor.spatialSide + spatialX)
                )
                if key.includesDetail {
                    let detailX = min(
                        CutFrameFeatureExtractor.detailWidth - 1,
                        sampleX * CutFrameFeatureExtractor.detailWidth / key.sampleWidth
                    )
                    let detailY = min(
                        CutFrameFeatureExtractor.detailHeight - 1,
                        sampleY * CutFrameFeatureExtractor.detailHeight / key.sampleHeight
                    )
                    resolvedDetailIndices.append(
                        UInt16(detailY * CutFrameFeatureExtractor.detailWidth + detailX)
                    )
                }
                resolvedCentralMask.append(
                    sampleX >= key.sampleWidth / 4
                        && sampleX < key.sampleWidth * 3 / 4
                        && sampleY >= key.sampleHeight / 5
                        && sampleY < key.sampleHeight * 4 / 5
                )
            }
        }
        canonicalYOffsets = resolvedCanonicalYOffsets
        canonicalUVOffsets = resolvedCanonicalUVOffsets
        canonicalSpatialIndices = resolvedSpatialIndices
        canonicalDetailIndices = resolvedDetailIndices
        canonicalCentralMask = resolvedCentralMask

        let verificationCount = key.verificationWidth * key.verificationHeight
        var resolvedVerificationYOffsets: [Int] = []
        var resolvedVerificationUVOffsets: [Int] = []
        resolvedVerificationYOffsets.reserveCapacity(verificationCount)
        resolvedVerificationUVOffsets.reserveCapacity(verificationCount)
        for sampleY in 0 ..< key.verificationHeight {
            for sampleX in 0 ..< key.verificationWidth {
                let coordinate = key.orientation.sourceCoordinate(
                    sampleX: sampleX,
                    sampleY: sampleY,
                    sampleWidth: key.verificationWidth,
                    sampleHeight: key.verificationHeight,
                    width: key.width,
                    height: key.height
                )
                resolvedVerificationYOffsets.append(
                    coordinate.1 * key.yStride + coordinate.0
                )
                let uvX = min(key.uvWidth - 1, coordinate.0 / 2)
                let uvY = min(key.uvHeight - 1, coordinate.1 / 2)
                resolvedVerificationUVOffsets.append(uvY * key.uvStride + uvX * 2)
            }
        }
        verificationYOffsets = resolvedVerificationYOffsets
        verificationUVOffsets = resolvedVerificationUVOffsets

        let resolvedTrackingWidth = key.includesSkinCandidate ? 256 : 128
        let resolvedTrackingHeight = key.includesSkinCandidate ? 144 : 72
        trackingWidth = key.includesMotionTracking ? resolvedTrackingWidth : 0
        trackingHeight = key.includesMotionTracking ? resolvedTrackingHeight : 0
        var resolvedTrackingUVOffsets: [Int] = []
        var resolvedTrackingEncodedPoints: [Int] = []
        if key.includesMotionTracking {
            let trackingCount = resolvedTrackingWidth * resolvedTrackingHeight * 3 / 10
            resolvedTrackingUVOffsets.reserveCapacity(trackingCount)
            resolvedTrackingEncodedPoints.reserveCapacity(trackingCount)
            for y in resolvedTrackingHeight * 9 / 20 ..< resolvedTrackingHeight * 17 / 20 {
                for x in resolvedTrackingWidth / 4 ..< resolvedTrackingWidth * 3 / 4 {
                    let coordinate = key.orientation.sourceCoordinate(
                        sampleX: x,
                        sampleY: y,
                        sampleWidth: resolvedTrackingWidth,
                        sampleHeight: resolvedTrackingHeight,
                        width: key.width,
                        height: key.height
                    )
                    let uvX = min(key.uvWidth - 1, coordinate.0 / 2)
                    let uvY = min(key.uvHeight - 1, coordinate.1 / 2)
                    resolvedTrackingUVOffsets.append(uvY * key.uvStride + uvX * 2)
                    resolvedTrackingEncodedPoints.append(y * resolvedTrackingWidth + x)
                }
            }
        }
        trackingUVOffsets = resolvedTrackingUVOffsets
        trackingEncodedPoints = resolvedTrackingEncodedPoints
    }
}

enum CutFrameFeatureExtractor {
    static let spatialSide = 8
    static let detailWidth = 32
    static let detailHeight = 18
    private static let faceWidth = 48
    private static let faceHeight = 36
    private static let lumaBins = 16
    private static let chromaBinsPerChannel = 8

    static func extract(
        pixelBuffer: CVPixelBuffer,
        frame: Int,
        presentationSeconds: Double,
        orientation: CutFrameOrientation,
        plan: CutFeaturePlan,
        samplingLayout: inout CutFrameSamplingLayout?,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector? = nil
    ) throws -> CutFrameFeature {
        guard CVPixelBufferGetPlaneCount(pixelBuffer) >= 2 else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let yBaseAddress = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0),
              let uvBaseAddress = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 1) else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }
        let width = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let uvWidth = CVPixelBufferGetWidthOfPlane(pixelBuffer, 1)
        let uvHeight = CVPixelBufferGetHeightOfPlane(pixelBuffer, 1)
        guard width > 0, height > 0, uvWidth > 0, uvHeight > 0 else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 1)
        let yBytes = yBaseAddress.assumingMemoryBound(to: UInt8.self)
        let uvBytes = uvBaseAddress.assumingMemoryBound(to: UInt8.self)
        let samplingKey = CutFrameSamplingLayoutKey(
            pixelFormat: CVPixelBufferGetPixelFormatType(pixelBuffer),
            width: width,
            height: height,
            uvWidth: uvWidth,
            uvHeight: uvHeight,
            yStride: yStride,
            uvStride: uvStride,
            orientation: orientation,
            sampleWidth: plan.sampleWidth,
            sampleHeight: plan.sampleHeight,
            verificationWidth: plan.verificationWidth,
            verificationHeight: plan.verificationHeight,
            includesDetail: plan.includesDetail,
            includesMotionTracking: plan.includesMotionTracking,
            includesSkinCandidate: plan.includesSkinCandidate
        )
        if samplingLayout?.key != samplingKey {
            samplingLayout = CutFrameSamplingLayout(key: samplingKey)
        }
        guard let samplingLayout else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }

        var lumaHistogram = Array(repeating: Float.zero, count: lumaBins)
        var chromaHistogram = Array(repeating: Float.zero, count: chromaBinsPerChannel * 2)
        var spatialSums = Array(repeating: Float.zero, count: spatialSide * spatialSide)
        var spatialCounts = Array(repeating: Int.zero, count: spatialSide * spatialSide)
        var detailSums = plan.includesDetail
            ? Array(repeating: Float.zero, count: detailWidth * detailHeight)
            : []
        var detailCounts = plan.includesDetail
            ? Array(repeating: Int.zero, count: detailWidth * detailHeight)
            : []
        var skinPoints: [(x: Int, y: Int)] = []
        var previousRow = Array(repeating: Float.zero, count: plan.sampleWidth)
        var totalLuma: Float = 0
        var totalEdge: Float = 0
        var edgeCount = 0
        var centralSkinSamples = 0
        var centralSamples = 0
        let canonicalStarted = tuningTelemetry == nil
            ? 0
            : ProcessInfo.processInfo.systemUptime

        for sampleY in 0 ..< plan.sampleHeight {
            var previousLuma: Float = 0
            for sampleX in 0 ..< plan.sampleWidth {
                let sampleIndex = sampleY * plan.sampleWidth + sampleX
                let yValue = yBytes[samplingLayout.canonicalYOffsets[sampleIndex]]
                let luma = min(1, max(0, (Float(yValue) - 16) / 219))
                totalLuma += luma
                lumaHistogram[min(lumaBins - 1, Int(luma * Float(lumaBins)))] += 1

                let spatialIndex = Int(
                    samplingLayout.canonicalSpatialIndices[sampleIndex]
                )
                spatialSums[spatialIndex] += luma
                spatialCounts[spatialIndex] += 1
                if plan.includesDetail {
                    let detailIndex = Int(
                        samplingLayout.canonicalDetailIndices[sampleIndex]
                    )
                    detailSums[detailIndex] += luma
                    detailCounts[detailIndex] += 1
                }
                if sampleX > 0 {
                    totalEdge += abs(luma - previousLuma)
                    edgeCount += 1
                }
                if sampleY > 0 {
                    totalEdge += abs(luma - previousRow[sampleX])
                    edgeCount += 1
                }
                previousLuma = luma
                previousRow[sampleX] = luma

                if plan.includesChroma {
                    let uvOffset = samplingLayout.canonicalUVOffsets[sampleIndex]
                    let cb = uvBytes[uvOffset]
                    let cr = uvBytes[uvOffset + 1]
                    chromaHistogram[min(chromaBinsPerChannel - 1, Int(cb) * chromaBinsPerChannel / 256)] += 1
                    chromaHistogram[
                        chromaBinsPerChannel
                            + min(chromaBinsPerChannel - 1, Int(cr) * chromaBinsPerChannel / 256)
                    ] += 1

                    if plan.includesMotionTracking,
                       samplingLayout.canonicalCentralMask[sampleIndex] {
                        centralSamples += 1
                        if (70 ... 130).contains(cb), (130 ... 180).contains(cr), cr > cb {
                            centralSkinSamples += 1
                            skinPoints.append((sampleX, sampleY))
                        }
                    }
                }
            }
        }

        let sampleCount = Float(plan.sampleWidth * plan.sampleHeight)
        for index in lumaHistogram.indices {
            lumaHistogram[index] /= sampleCount
        }
        if plan.includesChroma {
            for index in chromaHistogram.indices {
                // Each channel contributes one sample, so normalize each half to one.
                chromaHistogram[index] /= sampleCount
            }
        }
        let spatialLuma = spatialSums.indices.map { index in
            let count = max(1, spatialCounts[index])
            return spatialSums[index] / Float(count)
        }
        tuningTelemetry?.recordCanonicalExtraction(
            seconds: ProcessInfo.processInfo.systemUptime - canonicalStarted
        )
        let verificationDetailStarted = tuningTelemetry == nil
            ? 0
            : ProcessInfo.processInfo.systemUptime
        let detailLuma: [UInt8] = detailSums.indices.map { index in
            let count = max(1, detailCounts[index])
            let normalized = detailSums[index] / Float(count)
            return UInt8(clamping: Int((normalized * 255).rounded()))
        }
        let trackingGrid = plan.includesMotionTracking
            ? warmForegroundTrackingGrid(
                uvBytes: uvBytes,
                samplingLayout: samplingLayout
            )
            : (width: 0, height: 0, points: [])
        let trackedSubjectPoints = trackedSubjectComponent(
            from: trackingGrid.points,
            sampleWidth: trackingGrid.width,
            sampleHeight: trackingGrid.height
        )
        let subjectGeometry = subjectGeometry(
            skinPoints: trackedSubjectPoints,
            sampleWidth: trackingGrid.width,
            sampleHeight: trackingGrid.height
        )
        let faceLuma = plan.includesSkinCandidate
            ? extractTrackedFaceLuma(
                yBytes: yBytes,
                yStride: yStride,
                width: width,
                height: height,
                orientation: orientation,
                sampleWidth: trackingGrid.width,
                sampleHeight: trackingGrid.height,
                skinPoints: trackedSubjectPoints
            )
            : []
        let verification = verificationEvidence(
            yBytes: yBytes,
            uvBytes: uvBytes,
            samplingLayout: samplingLayout
        )
        tuningTelemetry?.recordVerificationDetail(
            seconds: ProcessInfo.processInfo.systemUptime - verificationDetailStarted
        )
        return CutFrameFeature(
            frame: frame,
            presentationSeconds: presentationSeconds,
            meanLuma: totalLuma / sampleCount,
            edgeEnergy: edgeCount > 0 ? totalEdge / Float(edgeCount) : 0,
            lumaHistogram: lumaHistogram,
            chromaHistogram: chromaHistogram,
            spatialLuma: spatialLuma,
            detailLuma: detailLuma,
            faceLuma: faceLuma,
            verificationLumaHistogram: verification.lumaHistogram,
            verificationChromaHistogram: verification.chromaHistogram,
            verificationEdgeEnergy: verification.edgeEnergy,
            centralSkinRatio: centralSamples > 0
                ? Float(centralSkinSamples) / Float(centralSamples)
                : 0,
            subjectCenterX: subjectGeometry.centerX,
            subjectCenterY: subjectGeometry.centerY,
            subjectSpreadX: subjectGeometry.spreadX,
            subjectSpreadY: subjectGeometry.spreadY
        )
    }

    private struct VerificationEvidence {
        let lumaHistogram: [Float]
        let chromaHistogram: [Float]
        let edgeEnergy: Float
    }

    /// A level-scaled independent lattice used to corroborate global changes.
    /// Its resolution grows linearly with cost units while the canonical
    /// detector lattice remains fixed, so additional work improves confidence
    /// without moving a lower-level boundary.
    private static func verificationEvidence(
        yBytes: UnsafePointer<UInt8>,
        uvBytes: UnsafePointer<UInt8>,
        samplingLayout: CutFrameSamplingLayout
    ) -> VerificationEvidence {
        let sampleWidth = samplingLayout.key.verificationWidth
        let sampleHeight = samplingLayout.key.verificationHeight
        var lumaHistogram = Array(repeating: Float.zero, count: lumaBins)
        var chromaHistogram = Array(repeating: Float.zero, count: chromaBinsPerChannel * 2)
        var previousRow = Array(repeating: Float.zero, count: sampleWidth)
        var edgeTotal: Float = 0
        var edgeCount = 0
        for sampleY in 0 ..< sampleHeight {
            var previousLuma: Float = 0
            for sampleX in 0 ..< sampleWidth {
                let sampleIndex = sampleY * sampleWidth + sampleX
                let luma = min(
                    1,
                    max(
                        0,
                        (Float(yBytes[
                            samplingLayout.verificationYOffsets[sampleIndex]
                        ]) - 16) / 219
                    )
                )
                lumaHistogram[min(lumaBins - 1, Int(luma * Float(lumaBins)))] += 1
                if sampleX > 0 {
                    edgeTotal += abs(luma - previousLuma)
                    edgeCount += 1
                }
                if sampleY > 0 {
                    edgeTotal += abs(luma - previousRow[sampleX])
                    edgeCount += 1
                }
                previousLuma = luma
                previousRow[sampleX] = luma

                let offset = samplingLayout.verificationUVOffsets[sampleIndex]
                let cb = uvBytes[offset]
                let cr = uvBytes[offset + 1]
                chromaHistogram[
                    min(chromaBinsPerChannel - 1, Int(cb) * chromaBinsPerChannel / 256)
                ] += 1
                chromaHistogram[
                    chromaBinsPerChannel
                        + min(chromaBinsPerChannel - 1, Int(cr) * chromaBinsPerChannel / 256)
                ] += 1
            }
        }
        let sampleCount = Float(max(1, sampleWidth * sampleHeight))
        for index in lumaHistogram.indices { lumaHistogram[index] /= sampleCount }
        for index in chromaHistogram.indices { chromaHistogram[index] /= sampleCount }
        return VerificationEvidence(
            lumaHistogram: lumaHistogram,
            chromaHistogram: chromaHistogram,
            edgeEnergy: edgeCount > 0 ? edgeTotal / Float(edgeCount) : 0
        )
    }

    private static func subjectGeometry(
        skinPoints: [(x: Int, y: Int)],
        sampleWidth: Int,
        sampleHeight: Int
    ) -> (centerX: Float, centerY: Float, spreadX: Float, spreadY: Float) {
        guard skinPoints.count >= 2 else { return (0, 0, 0, 0) }
        let count = Float(skinPoints.count)
        let meanX = skinPoints.reduce(Float.zero) { $0 + Float($1.x) } / count
        let meanY = skinPoints.reduce(Float.zero) { $0 + Float($1.y) } / count
        let varianceX = skinPoints.reduce(Float.zero) {
            let delta = Float($1.x) - meanX
            return $0 + delta * delta
        } / count
        let varianceY = skinPoints.reduce(Float.zero) {
            let delta = Float($1.y) - meanY
            return $0 + delta * delta
        } / count
        return (
            meanX / Float(max(1, sampleWidth - 1)),
            meanY / Float(max(1, sampleHeight - 1)),
            sqrt(varianceX) / Float(max(1, sampleWidth - 1)),
            sqrt(varianceY) / Float(max(1, sampleHeight - 1))
        )
    }

    private static func warmForegroundTrackingGrid(
        uvBytes: UnsafePointer<UInt8>,
        samplingLayout: CutFrameSamplingLayout
    ) -> (width: Int, height: Int, points: [(x: Int, y: Int)]) {
        let trackingWidth = samplingLayout.trackingWidth
        let trackingHeight = samplingLayout.trackingHeight
        var points: [(x: Int, y: Int)] = []
        points.reserveCapacity(trackingWidth * trackingHeight / 80)
        for index in samplingLayout.trackingUVOffsets.indices {
            let offset = samplingLayout.trackingUVOffsets[index]
            let cb = uvBytes[offset]
            let cr = uvBytes[offset + 1]
            // Compact warm/saturated components provide a cheap subject
            // anchor. Detection still depends on luma evidence, so the
            // anchor cannot create a boundary by itself.
            if cr >= 174, cb <= 120 {
                let encodedPoint = samplingLayout.trackingEncodedPoints[index]
                points.append((encodedPoint % trackingWidth, encodedPoint / trackingWidth))
            }
        }
        return (trackingWidth, trackingHeight, points)
    }

    static func trackedSubjectComponent(
        from foregroundPoints: [(x: Int, y: Int)],
        sampleWidth: Int,
        sampleHeight: Int
    ) -> [(x: Int, y: Int)] {
        guard !foregroundPoints.isEmpty else { return [] }
        let encoded = Set(foregroundPoints.map { $0.y * sampleWidth + $0.x })
        var remaining = encoded
        var components: [[(x: Int, y: Int)]] = []
        while let seed = remaining.min() {
            remaining.remove(seed)
            var queue = [seed]
            var cursor = 0
            var component: [(x: Int, y: Int)] = []
            while cursor < queue.count {
                let value = queue[cursor]
                cursor += 1
                let x = value % sampleWidth
                let y = value / sampleWidth
                component.append((x, y))
                for deltaY in -1 ... 1 {
                    for deltaX in -1 ... 1 where deltaX != 0 || deltaY != 0 {
                        let neighborX = x + deltaX
                        let neighborY = y + deltaY
                        guard neighborX >= 0, neighborX < sampleWidth,
                              neighborY >= 0, neighborY < sampleHeight else { continue }
                        let neighbor = neighborY * sampleWidth + neighborX
                        if remaining.remove(neighbor) != nil { queue.append(neighbor) }
                    }
                }
            }
            components.append(component)
        }

        let maximumWidth = max(4, sampleWidth / 16)
        let maximumHeight = max(5, sampleHeight / 7)
        return components.compactMap { component -> (points: [(x: Int, y: Int)], score: Double, key: Int)? in
            guard component.count >= 3 else { return nil }
            let xs = component.map(\.x)
            let ys = component.map(\.y)
            guard let minimumX = xs.min(), let maximumX = xs.max(),
                  let minimumY = ys.min(), let maximumY = ys.max() else { return nil }
            let width = maximumX - minimumX + 1
            let height = maximumY - minimumY + 1
            guard width <= maximumWidth, height <= maximumHeight,
                  height >= 4,
                  Double(width) / Double(max(1, height)) >= 0.20,
                  Double(width) / Double(max(1, height)) <= 1.35 else { return nil }
            let centerX = Double(xs.reduce(0, +)) / Double(xs.count)
            let centerY = Double(ys.reduce(0, +)) / Double(ys.count)
            guard centerX >= Double(sampleWidth) * 0.38,
                  centerX <= Double(sampleWidth) * 0.62,
                  centerY >= Double(sampleHeight) * 0.54,
                  centerY <= Double(sampleHeight) * 0.82 else { return nil }
            let centerDistance = abs(centerX / Double(sampleWidth) - 0.5)
            let verticalDistance = abs(centerY / Double(sampleHeight) - 0.69)
            let fill = Double(component.count) / Double(width * height)
            let aspectDistance = abs(Double(width) / Double(height) - 0.55)
            let score = Double(component.count) * fill * 3
                - centerDistance * 12 - verticalDistance * 10 - aspectDistance * 8
            return (component, score, component.map { $0.y * sampleWidth + $0.x }.min() ?? 0)
        }.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.key < $1.key
        }.first?.points ?? []
    }

    private static func extractTrackedFaceLuma(
        yBytes: UnsafePointer<UInt8>,
        yStride: Int,
        width: Int,
        height: Int,
        orientation: CutFrameOrientation,
        sampleWidth: Int,
        sampleHeight: Int,
        skinPoints: [(x: Int, y: Int)]
    ) -> [UInt8] {
        guard skinPoints.count >= 3, let minimumY = skinPoints.map(\.y).min() else {
            return Array(repeating: 0, count: faceWidth * faceHeight)
        }
        let headPoints = skinPoints
        let centerX = Double(headPoints.reduce(0) { $0 + $1.x }) / Double(headPoints.count)
        // The tracked component is the subject's saturated torso. The face is
        // immediately above its top edge, which keeps the crop stable while the
        // person walks or the camera moves.
        let centerY = Double(minimumY) - Double(sampleHeight) * 0.022
        let cropWidth = max(8.0, Double(sampleWidth) / 16.0)
        let cropHeight = max(7.0, Double(sampleHeight) / 12.0)
        var output: [UInt8] = []
        output.reserveCapacity(faceWidth * faceHeight)
        for faceY in 0 ..< faceHeight {
            let v = (Double(faceY) + 0.5) / Double(faceHeight) - 0.5
            let normalizedY = (centerY + v * cropHeight) / Double(max(1, sampleHeight - 1))
            for faceX in 0 ..< faceWidth {
                let u = (Double(faceX) + 0.5) / Double(faceWidth) - 0.5
                let normalizedX = (centerX + u * cropWidth) / Double(max(1, sampleWidth - 1))
                let coordinate = orientation.sourceCoordinate(
                    normalizedX: normalizedX,
                    normalizedY: normalizedY,
                    width: width,
                    height: height
                )
                var lumaTotal = 0
                var lumaCount = 0
                for offsetY in -1 ... 0 {
                    let sourceY = min(height - 1, max(0, coordinate.1 + offsetY))
                    for offsetX in -1 ... 0 {
                        let sourceX = min(width - 1, max(0, coordinate.0 + offsetX))
                        lumaTotal += Int(yBytes[sourceY * yStride + sourceX])
                        lumaCount += 1
                    }
                }
                output.append(UInt8(clamping: lumaTotal / max(1, lumaCount)))
            }
        }
        return output
    }
}

private extension CutFrameFeature {
    func reframed(frame: Int, presentationSeconds: Double) -> Self {
        Self(
            frame: frame,
            presentationSeconds: presentationSeconds,
            meanLuma: meanLuma,
            edgeEnergy: edgeEnergy,
            lumaHistogram: lumaHistogram,
            chromaHistogram: chromaHistogram,
            spatialLuma: spatialLuma,
            detailLuma: detailLuma,
            faceLuma: faceLuma,
            verificationLumaHistogram: verificationLumaHistogram,
            verificationChromaHistogram: verificationChromaHistogram,
            verificationEdgeEnergy: verificationEdgeEnergy,
            centralSkinRatio: centralSkinRatio,
            subjectCenterX: subjectCenterX,
            subjectCenterY: subjectCenterY,
            subjectSpreadX: subjectSpreadX,
            subjectSpreadY: subjectSpreadY
        )
    }
}

private extension Duration {
    var seconds: TimeInterval {
        let components = self.components
        return Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
