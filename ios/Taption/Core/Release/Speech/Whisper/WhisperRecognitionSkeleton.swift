@preconcurrency import AVFoundation
import CryptoKit
import Foundation
import TaptionSpeechPolicy
import TaptionSubtitlePolicy

nonisolated enum RecognitionStage: String, Codable, Sendable {
    case pending
    case modelLoading = "model_loading"
    case audioPreprocessing = "audio_preprocessing"
    case recognizing
    case packaging
    case completed
    case cancelled
    case failed
}

nonisolated struct RecognitionTimeRange: Equatable, Codable, Sendable {
    let start: TimeInterval
    let end: TimeInterval

    var duration: TimeInterval {
        max(0, end - start)
    }
}

nonisolated struct RecognitionStagePacket: Equatable, Sendable {
    let jobID: UUID
    let stage: RecognitionStage
    let progressFraction: Double
    let sequence: Int
}

nonisolated struct RecognitionWindowPacket: Equatable, Sendable {
    let jobID: UUID
    let windowID: UUID
    let timeRange: RecognitionTimeRange
    let stage: RecognitionStage
    let sequence: Int
}

nonisolated struct RecognitionStableRangePacket: Equatable, Sendable {
    let jobID: UUID
    let timeRange: RecognitionTimeRange
    let generatedThrough: TimeInterval
    let sequence: Int
}

nonisolated struct RecognitionDraftSubtitlePacket: Identifiable, Equatable, Sendable {
    let id: UUID
    let jobID: UUID
    let windowID: UUID?
    let start: TimeInterval
    let end: TimeInterval
    let text: String
    let speakerID: String?
    let confidence: Double?
    let isStable: Bool
    let sequence: Int

    init(
        id: UUID,
        jobID: UUID,
        windowID: UUID?,
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        speakerID: String? = nil,
        confidence: Double? = nil,
        isStable: Bool,
        sequence: Int
    ) {
        self.id = id
        self.jobID = jobID
        self.windowID = windowID
        self.start = start
        self.end = end
        self.text = text
        self.speakerID = speakerID
        self.confidence = confidence.map { min(1, max(0, $0)) }
        self.isStable = isStable
        self.sequence = sequence
    }
}
nonisolated struct WhisperRecognitionRequest: Equatable, Sendable {
    let mediaURL: URL
    let recognitionAudioURL: URL?
    let duration: TimeInterval
    let backendID: WhisperRecognitionBackendID
    let modelID: WhisperRecognitionModelID
    let requestedLocaleIdentifier: String?
    let preprocessingMode: WhisperAudioPreprocessingMode
}

nonisolated struct WhisperRecognitionJobPlan: Equatable, Sendable {
    let backend: WhisperRecognitionBackendDescriptor
    let model: WhisperRecognitionModelDescriptor
    let language: WhisperRecognitionLanguageResolution
    let audioPlan: WhisperAudioPreprocessingPlan
    let audioExtractionRequired: Bool
    let firstProofMaximumDuration: TimeInterval?
    let emitsImmutablePackets: Bool
    let commitEntryPoint: String
}

nonisolated enum WhisperRecognitionServiceError: Error, Equatable, Sendable {
    case unknownBackend
    case unknownModel
    case runtimeUnavailable
}

nonisolated struct WhisperRecognitionService {
    func makeJobPlan(
        request: WhisperRecognitionRequest,
        systemLocaleIdentifier: String = Locale.current.identifier
    ) throws -> WhisperRecognitionJobPlan {
        guard let backend = WhisperRecognitionBackendCatalog.descriptor(for: request.backendID) else {
            throw WhisperRecognitionServiceError.unknownBackend
        }
        guard let model = WhisperRecognitionModelCatalog.descriptor(for: request.modelID) else {
            throw WhisperRecognitionServiceError.unknownModel
        }
        return WhisperRecognitionJobPlan(
            backend: backend,
            model: model,
            language: WhisperRecognitionLanguageResolver.resolve(
                requestedLocaleIdentifier: request.requestedLocaleIdentifier,
                systemLocaleIdentifier: systemLocaleIdentifier
            ),
            audioPlan: WhisperAudioPreprocessor.plan(mode: request.preprocessingMode),
            audioExtractionRequired: request.recognitionAudioURL == nil,
            firstProofMaximumDuration: min(
                request.duration,
                WhisperRecognitionPerformanceProfile.balancedFirstProof.firstProofClipLimit
            ),
            emitsImmutablePackets: true,
            commitEntryPoint: "applySpeechAutoCaptionSegments"
        )
    }

    func startRecognition(request: WhisperRecognitionRequest) async throws -> AsyncStream<RecognitionStagePacket> {
        _ = try makeJobPlan(request: request)
        throw WhisperRecognitionServiceError.runtimeUnavailable
    }
}

nonisolated enum WhisperRecognitionEnsembleQualityMode: String, Codable, CaseIterable, Sendable {
    case fast
    case balanced
    case highQuality = "high_quality"
    case desktopLikeInternal = "desktop_like_internal"
}

nonisolated enum WhisperRecognitionEnsembleSelectedSource: String, Codable, Sendable {
    case stt1 = "STT1"
    case stt2 = "STT2"
    case merged = "MERGED"
    case userEdited = "USER_EDITED"
}

nonisolated struct WhisperRecognitionEnsembleGateDecision: Equatable, Codable, Sendable {
    let isAllowed: Bool
    let reason: String
    let warnings: [String]
    let staggeredExecution: Bool
    let laneIndicators: [WhisperRecognitionEnsembleIndicator]
}

nonisolated struct WhisperRecognitionEnsemblePlan: Equatable, Codable, Sendable {
    let qualityMode: WhisperRecognitionEnsembleQualityMode
    let backendID: WhisperRecognitionBackendID
    let stt1ModelID: WhisperRecognitionModelID
    let stt2ModelID: WhisperRecognitionModelID?
    let vadEnabled: Bool
    let windowStrategyID: WhisperRecognitionWindowStrategyID
    let preprocessingMode: WhisperAudioPreprocessingMode
    let gateDecision: WhisperRecognitionEnsembleGateDecision
}

nonisolated struct WhisperRecognitionEnsemblePlanner {
    static func plan(
        qualityMode: WhisperRecognitionEnsembleQualityMode,
        primaryModelID: WhisperRecognitionModelID = .smallMultilingual,
        secondaryModelID: WhisperRecognitionModelID? = nil,
        profile: DeviceResourceProfile,
        batteryLevel: Double? = nil,
        internalBetaEnabled: Bool,
        benchmarkProofAvailable: Bool,
        connectedDeviceResourceProofAvailable: Bool = false,
        stt2RegionalSelection: WhisperRecognitionSTT2SelectionPlanner.Plan? = nil,
        backendReports: [WhisperRecognitionBackendSpikeReport] = WhisperRecognitionBackendSpikeCatalog.reports(
            sameClipProofPath: nil,
            baselineProofRunID: nil
        ),
        windowStrategyID: WhisperRecognitionWindowStrategyID = .defaultStrategy,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice
    ) -> WhisperRecognitionEnsemblePlan {
        let stt2ModelID = resolvedSTT2ModelID(
            qualityMode: qualityMode,
            secondaryModelID: secondaryModelID,
            regionalSelection: stt2RegionalSelection
        )
        let vadEnabled = qualityMode == .highQuality || qualityMode == .desktopLikeInternal
        let decision = gateDecision(
            qualityMode: qualityMode,
            primaryModelID: primaryModelID,
            secondaryModelID: stt2ModelID,
            profile: profile,
            batteryLevel: batteryLevel,
            internalBetaEnabled: internalBetaEnabled,
            benchmarkProofAvailable: benchmarkProofAvailable,
            connectedDeviceResourceProofAvailable: connectedDeviceResourceProofAvailable,
            backendReports: backendReports,
            vadEnabled: vadEnabled
        )
        return WhisperRecognitionEnsemblePlan(
            qualityMode: qualityMode,
            backendID: .whisperKit,
            stt1ModelID: primaryModelID,
            stt2ModelID: stt2ModelID,
            vadEnabled: vadEnabled,
            windowStrategyID: windowStrategyID,
            preprocessingMode: preprocessingMode,
            gateDecision: decision
        )
    }

    private static func resolvedSTT2ModelID(
        qualityMode: WhisperRecognitionEnsembleQualityMode,
        secondaryModelID: WhisperRecognitionModelID?,
        regionalSelection: WhisperRecognitionSTT2SelectionPlanner.Plan?
    ) -> WhisperRecognitionModelID? {
        switch qualityMode {
        case .fast:
            return nil
        case .balanced, .highQuality, .desktopLikeInternal:
            // Prefer an app-language regional STT2 model, but ONLY when the
            // fail-closed selection planner actually accepted a regional slot AND
            // its model maps to a known catalog id. Every slot is fail-closed today,
            // so this stays inert (falls through to the multilingual default) until
            // a regional model is fully proven and enabled — no unproven artifact
            // can leak into selection. (item `high-tier-stt1-stt2-vad-ensemble` #2)
            if let regionalSelection,
               regionalSelection.choice == .regional,
               let regionalModelID = WhisperRecognitionModelID(rawValue: regionalSelection.modelID) {
                return regionalModelID
            }
            return secondaryModelID ?? .smallMultilingual
        }
    }

    private static func gateDecision(
        qualityMode: WhisperRecognitionEnsembleQualityMode,
        primaryModelID: WhisperRecognitionModelID,
        secondaryModelID: WhisperRecognitionModelID?,
        profile: DeviceResourceProfile,
        batteryLevel: Double?,
        internalBetaEnabled: Bool,
        benchmarkProofAvailable: Bool,
        connectedDeviceResourceProofAvailable: Bool,
        backendReports: [WhisperRecognitionBackendSpikeReport],
        vadEnabled: Bool
    ) -> WhisperRecognitionEnsembleGateDecision {
        var warnings: [String] = []
        let stt1Supported = WhisperRecognitionModelCatalog.descriptor(for: primaryModelID)?.isEnabledForFirstProof == true
        let stt2Supported = secondaryModelID.flatMap {
            WhisperRecognitionModelCatalog.descriptor(for: $0)?.isEnabledForFirstProof
        } ?? false
        let primaryBackendReady = backendReports.contains {
            $0.backendID == .whisperKit && $0.releaseCandidateEligible
        }

        if !stt1Supported {
            return blocked(reason: "stt1_model_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if qualityMode == .fast {
            return WhisperRecognitionEnsembleGateDecision(
                isAllowed: true,
                reason: "single_model_fast_path",
                warnings: warnings,
                staggeredExecution: true,
                laneIndicators: [
                    WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .queued),
                    WhisperRecognitionEnsembleIndicator(lane: .stt2, status: .off),
                    WhisperRecognitionEnsembleIndicator(lane: .vad, status: .off)
                ]
            )
        }
        if !internalBetaEnabled {
            return blocked(reason: "internal_beta_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if profile.lowPowerModeEnabled {
            return blocked(reason: "low_power_mode", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if profile.thermalState == .serious || profile.thermalState == .critical {
            return blocked(reason: "thermal_state_\(profile.thermalState.rawValue)", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if let batteryLevel, batteryLevel <= 0.30 {
            return blocked(reason: "battery_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if profile.performanceTier != .high {
            return blocked(reason: "device_tier_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if profile.physicalMemoryBytes < 7_000_000_000 {
            return blocked(reason: "memory_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if !benchmarkProofAvailable || !primaryBackendReady {
            return blocked(reason: "benchmark_proof_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if !connectedDeviceResourceProofAvailable {
            return blocked(
                reason: "connected_device_resource_proof_gate",
                vadEnabled: vadEnabled,
                hasSTT2: secondaryModelID != nil
            )
        }
        if !stt2Supported {
            return blocked(reason: "stt2_model_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if secondaryModelID != nil {
            warnings.append("STT2 may increase heat, battery drain, memory use, and processing time.")
        }
        return WhisperRecognitionEnsembleGateDecision(
            isAllowed: true,
            reason: "eligible_high_tier_staggered_ensemble",
            warnings: warnings,
            staggeredExecution: true,
            laneIndicators: [
                WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .queued),
                WhisperRecognitionEnsembleIndicator(lane: .stt2, status: secondaryModelID == nil ? .off : .queued),
                WhisperRecognitionEnsembleIndicator(lane: .vad, status: vadEnabled ? .queued : .off)
            ]
        )
    }

    private static func blocked(
        reason: String,
        vadEnabled: Bool,
        hasSTT2: Bool
    ) -> WhisperRecognitionEnsembleGateDecision {
        WhisperRecognitionEnsembleGateDecision(
            isAllowed: false,
            reason: reason,
            warnings: [],
            staggeredExecution: true,
            laneIndicators: [
                WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .blocked),
                WhisperRecognitionEnsembleIndicator(lane: .stt2, status: hasSTT2 ? .blocked : .off),
                WhisperRecognitionEnsembleIndicator(lane: .vad, status: vadEnabled ? .blocked : .off)
            ]
        )
    }
}

nonisolated struct WhisperRecognitionEnsembleArtifactInput: Equatable, Sendable {
    let plan: WhisperRecognitionEnsemblePlan
    let stt1Rows: [WhisperRecognitionDraftRow]
    let stt2Rows: [WhisperRecognitionDraftRow]
    let vadRanges: [RecognitionTimeRange]
    let finalRows: [WhisperRecognitionDraftRow]
    let selectedSources: [WhisperRecognitionEnsembleSelectedSource]
    let mediaDuration: TimeInterval
    let batteryLevelAtStart: Double?
    let thermalStateAtStart: String
    let memoryBytesPeakSTT1: Int?
    let memoryBytesPeakSTT2: Int?
    let stt1ElapsedSeconds: TimeInterval?
    let stt2ElapsedSeconds: TimeInterval?
    let vadElapsedSeconds: TimeInterval?
}

nonisolated struct WhisperRecognitionEnsembleAssemblyResult: Equatable, Sendable {
    let finalRows: [WhisperRecognitionDraftRow]
    let selectedSources: [WhisperRecognitionEnsembleSelectedSource]
    let stt2VADAlignmentStatus: String
    let stt2VADAlignmentMaxErrorSeconds: TimeInterval
    let stt2SelectedSourceRatio: Double
}

nonisolated enum WhisperRecognitionEnsembleAssemblyPolicy {
    static let outputPolicy = "stt1_protected_stt2_vad_aligned_patch"
    static let minimumSTTOverlapRatio = 0.60
    static let maxSTT2VADAlignmentErrorSeconds: TimeInterval = 0.12

    static func assemble(
        stt1Rows: [WhisperRecognitionDraftRow],
        stt2Rows: [WhisperRecognitionDraftRow],
        vadRanges: [RecognitionTimeRange],
        minimumSTTOverlapRatio: Double = Self.minimumSTTOverlapRatio,
        maxSTT2VADAlignmentErrorSeconds: TimeInterval = Self.maxSTT2VADAlignmentErrorSeconds
    ) -> WhisperRecognitionEnsembleAssemblyResult {
        let orderedSTT2Rows = stt2Rows.sorted { lhs, rhs in
            if lhs.start == rhs.start { return lhs.end < rhs.end }
            return lhs.start < rhs.start
        }
        let orderedVADRanges = orderedSpeechRanges(vadRanges)
        var selectedSources: [WhisperRecognitionEnsembleSelectedSource] = []
        var stt2VADErrors: [TimeInterval] = []
        let finalRows = stt1Rows.map { stt1Row in
            guard stt1Row.state != .userEdited,
                  let stt2Row = bestAlignedSTT2Row(
                    for: stt1Row,
                    stt2Rows: orderedSTT2Rows,
                    orderedVADRanges: orderedVADRanges,
                    minimumSTTOverlapRatio: minimumSTTOverlapRatio,
                    maxSTT2VADAlignmentErrorSeconds: maxSTT2VADAlignmentErrorSeconds
                  ) else {
                selectedSources.append(stt1Row.state == .userEdited ? .userEdited : .stt1)
                return stt1Row
            }
            selectedSources.append(.stt2)
            stt2VADErrors.append(stt2VADAlignmentError(row: stt2Row, orderedVADRanges: orderedVADRanges))
            return WhisperRecognitionDraftRow(
                id: stt1Row.id,
                start: stt1Row.start,
                end: stt1Row.end,
                text: stt2Row.text,
                speakerID: stt1Row.speakerID ?? stt2Row.speakerID,
                confidence: stt2Row.confidence,
                state: .finalized,
                sourceWindowID: stt1Row.sourceWindowID ?? stt2Row.sourceWindowID
            )
        }
        let stt2VADAlignmentMaxError = stt2VADErrors.max() ?? 0
        let stt2VADAlignmentStatus = stt2VADAlignmentMaxError <= maxSTT2VADAlignmentErrorSeconds ? "ok" : "failed"
        let selectedSTT2Count = selectedSources.filter { $0 == .stt2 }.count
        let stt2SelectedSourceRatio = selectedSources.isEmpty ? 0 : Double(selectedSTT2Count) / Double(selectedSources.count)
        return WhisperRecognitionEnsembleAssemblyResult(
            finalRows: finalRows,
            selectedSources: selectedSources,
            stt2VADAlignmentStatus: stt2VADAlignmentStatus,
            stt2VADAlignmentMaxErrorSeconds: stt2VADAlignmentMaxError,
            stt2SelectedSourceRatio: stt2SelectedSourceRatio
        )
    }

    private static func bestAlignedSTT2Row(
        for stt1Row: WhisperRecognitionDraftRow,
        stt2Rows: [WhisperRecognitionDraftRow],
        orderedVADRanges: [RecognitionTimeRange],
        minimumSTTOverlapRatio: Double,
        maxSTT2VADAlignmentErrorSeconds: TimeInterval
    ) -> WhisperRecognitionDraftRow? {
        let stt1Text = stt1Row.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stt1Text.isEmpty,
              overlapsAny(stt1Row, orderedRanges: orderedVADRanges) else {
            return nil
        }
        var bestRow: WhisperRecognitionDraftRow?
        var bestOverlapRatio = minimumSTTOverlapRatio
        for stt2Row in stt2Rows {
            if stt2Row.end <= stt1Row.start {
                continue
            }
            if stt2Row.start >= stt1Row.end {
                break
            }

            let text = stt2Row.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty,
                  overlapsAny(stt2Row, orderedRanges: orderedVADRanges) else {
                continue
            }
            guard stt2VADAlignmentError(row: stt2Row, orderedVADRanges: orderedVADRanges) <= maxSTT2VADAlignmentErrorSeconds else {
                continue
            }
            let ratio = overlapRatio(stt1Row, stt2Row)
            guard bestRow == nil || ratio > bestOverlapRatio else {
                continue
            }
            bestRow = stt2Row
            bestOverlapRatio = ratio
        }
        return bestRow
    }

    private static func orderedSpeechRanges(_ ranges: [RecognitionTimeRange]) -> [RecognitionTimeRange] {
        ranges
            .filter { $0.end > $0.start }
            .sorted {
                if $0.start == $1.start { return $0.end < $1.end }
                return $0.start < $1.start
            }
    }

    private static func overlapsAny(
        _ row: WhisperRecognitionDraftRow,
        orderedRanges: [RecognitionTimeRange]
    ) -> Bool {
        for range in orderedRanges {
            if range.end <= row.start {
                continue
            }
            if range.start >= row.end {
                return false
            }
            return true
        }
        return false
    }

    private static func overlapRatio(_ lhs: WhisperRecognitionDraftRow, _ rhs: WhisperRecognitionDraftRow) -> Double {
        let intersection = max(0, min(lhs.end, rhs.end) - max(lhs.start, rhs.start))
        let denominator = max(0.001, min(max(0, lhs.end - lhs.start), max(0, rhs.end - rhs.start)))
        return min(1, max(0, intersection / denominator))
    }

    private static func stt2VADAlignmentError(
        row: WhisperRecognitionDraftRow,
        orderedVADRanges: [RecognitionTimeRange]
    ) -> TimeInterval {
        guard !orderedVADRanges.isEmpty else { return .infinity }
        var minimumError = TimeInterval.infinity
        for range in orderedVADRanges {
            if row.start >= range.end {
                minimumError = min(minimumError, row.start - range.end)
                continue
            }
            if row.end <= range.start {
                minimumError = min(minimumError, range.start - row.end)
                break
            }
            let error = max(
                max(0, range.start - row.start),
                max(0, row.end - range.end)
            )
            minimumError = min(minimumError, error)
        }
        return minimumError
    }
}

nonisolated struct WhisperRecognitionEnsembleArtifactManifest: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let ensembleEnabled: Bool
    let qualityMode: WhisperRecognitionEnsembleQualityMode
    let backendID: WhisperRecognitionBackendID
    let stt1ModelID: WhisperRecognitionModelID
    let stt2ModelID: WhisperRecognitionModelID?
    let vadEnabled: Bool
    let windowStrategyID: WhisperRecognitionWindowStrategyID
    let preprocessingMode: WhisperAudioPreprocessingMode
    let staggeredExecution: Bool
    let gateReason: String
    let mediaDuration: TimeInterval
    let batteryLevelAtStart: Double?
    let thermalStateAtStart: String
    let memoryBytesPeakSTT1: Int?
    let memoryBytesPeakSTT2: Int?
    let stt1ElapsedSeconds: TimeInterval?
    let stt2ElapsedSeconds: TimeInterval?
    let vadElapsedSeconds: TimeInterval?
    let selectedSourceCounts: [String: Int]
    let checksums: [String: String]
}

nonisolated struct WhisperRecognitionEnsembleArtifactResult: Equatable, Sendable {
    let recognitionDirectory: URL
    let stt1SRTURL: URL
    let stt2SRTURL: URL
    let vadJSONURL: URL
    let finalSRTURL: URL
    let manifestURL: URL
    let manifest: WhisperRecognitionEnsembleArtifactManifest
}

nonisolated enum WhisperRecognitionEnsembleArtifactWriter {
    static let recognitionDirectoryName = "Recognition"

    static func write(
        input: WhisperRecognitionEnsembleArtifactInput,
        projectDirectory: URL,
        fileManager: FileManager = .default
    ) throws -> WhisperRecognitionEnsembleArtifactResult {
        let recognitionDirectory = projectDirectory.appendingPathComponent(recognitionDirectoryName, isDirectory: true)
        try fileManager.createDirectory(at: recognitionDirectory, withIntermediateDirectories: true)

        let stt1URL = recognitionDirectory.appendingPathComponent("STT1.srt")
        let stt2URL = recognitionDirectory.appendingPathComponent("STT2.srt")
        let vadURL = recognitionDirectory.appendingPathComponent("VAD.json")
        let finalURL = recognitionDirectory.appendingPathComponent("final_assembled.srt")
        let manifestURL = recognitionDirectory.appendingPathComponent("ensemble_manifest.json")

        try srtString(rows: input.stt1Rows).write(to: stt1URL, atomically: true, encoding: .utf8)
        try srtString(rows: input.stt2Rows).write(to: stt2URL, atomically: true, encoding: .utf8)
        try vadData(ranges: input.vadRanges).write(to: vadURL, options: .atomic)
        try srtString(rows: input.finalRows).write(to: finalURL, atomically: true, encoding: .utf8)

        let checksums = try [
            "STT1.srt": sha256Hex(for: stt1URL),
            "STT2.srt": sha256Hex(for: stt2URL),
            "VAD.json": sha256Hex(for: vadURL),
            "final_assembled.srt": sha256Hex(for: finalURL)
        ]
        let manifest = WhisperRecognitionEnsembleArtifactManifest(
            schemaVersion: 1,
            ensembleEnabled: input.plan.gateDecision.isAllowed && input.plan.stt2ModelID != nil,
            qualityMode: input.plan.qualityMode,
            backendID: input.plan.backendID,
            stt1ModelID: input.plan.stt1ModelID,
            stt2ModelID: input.plan.stt2ModelID,
            vadEnabled: input.plan.vadEnabled,
            windowStrategyID: input.plan.windowStrategyID,
            preprocessingMode: input.plan.preprocessingMode,
            staggeredExecution: input.plan.gateDecision.staggeredExecution,
            gateReason: input.plan.gateDecision.reason,
            mediaDuration: input.mediaDuration,
            batteryLevelAtStart: input.batteryLevelAtStart,
            thermalStateAtStart: input.thermalStateAtStart,
            memoryBytesPeakSTT1: input.memoryBytesPeakSTT1,
            memoryBytesPeakSTT2: input.memoryBytesPeakSTT2,
            stt1ElapsedSeconds: input.stt1ElapsedSeconds,
            stt2ElapsedSeconds: input.stt2ElapsedSeconds,
            vadElapsedSeconds: input.vadElapsedSeconds,
            selectedSourceCounts: selectedSourceCounts(input.selectedSources),
            checksums: checksums
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: manifestURL, options: .atomic)

        return WhisperRecognitionEnsembleArtifactResult(
            recognitionDirectory: recognitionDirectory,
            stt1SRTURL: stt1URL,
            stt2SRTURL: stt2URL,
            vadJSONURL: vadURL,
            finalSRTURL: finalURL,
            manifestURL: manifestURL,
            manifest: manifest
        )
    }

    private static func selectedSourceCounts(
        _ sources: [WhisperRecognitionEnsembleSelectedSource]
    ) -> [String: Int] {
        sources.reduce(into: [:]) { counts, source in
            counts[source.rawValue, default: 0] += 1
        }
    }

    private static func vadData(ranges: [RecognitionTimeRange]) throws -> Data {
        let payload = ranges.map { ["start": $0.start, "end": $0.end] }
        return try JSONSerialization.data(
            withJSONObject: ["speech_ranges": payload],
            options: [.prettyPrinted, .sortedKeys]
        )
    }

    private static func srtString(rows: [WhisperRecognitionDraftRow]) -> String {
        rows.enumerated()
            .map { index, row in
                [
                    "\(index + 1)",
                    "\(srtTimestamp(row.start)) --> \(srtTimestamp(row.end))",
                    row.text.trimmingCharacters(in: .whitespacesAndNewlines),
                    ""
                ].joined(separator: "\n")
            }
            .joined(separator: "\n")
    }

    private static func srtTimestamp(_ time: TimeInterval) -> String {
        let milliseconds = max(0, Int((time * 1_000).rounded()))
        let hours = milliseconds / 3_600_000
        let minutes = (milliseconds % 3_600_000) / 60_000
        let seconds = (milliseconds % 60_000) / 1_000
        let millis = milliseconds % 1_000
        return String(
            format: "%02lld:%02lld:%02lld,%03lld",
            Int64(hours),
            Int64(minutes),
            Int64(seconds),
            Int64(millis)
        )
    }

    private static func sha256Hex(for url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// Writes the unmodified recognition lanes as project-local diagnostic
/// derivatives. These files are deliberately outside the canonical subtitle
/// store: reopening a project must never treat them as editable subtitle
/// truth, and a later STT2 pass must not overwrite the STT1 evidence.
nonisolated struct WhisperRecognitionRawSnapshotWriteResult: Equatable, Sendable {
    let stt1URL: URL
    let stt2URL: URL
}

nonisolated enum WhisperRecognitionRawSnapshotWriter {
    static func write(
        stt1Rows: [WhisperRecognitionDraftRow],
        stt2Rows: [WhisperRecognitionDraftRow],
        mediaURL: URL,
        mediaDisplayName: String? = nil,
        projectDirectory: URL,
        fileManager: FileManager = .default
    ) throws -> WhisperRecognitionRawSnapshotWriteResult {
        let stem = safeMediaStem(mediaURL, displayName: mediaDisplayName)
        try fileManager.createDirectory(
            at: projectDirectory,
            withIntermediateDirectories: true
        )
        let stt1URL = projectDirectory.appendingPathComponent("\(stem)_stt1.srt")
        let stt2URL = projectDirectory.appendingPathComponent("\(stem)_stt2.srt")
        try atomicallyReplace(
            data: Data(srtString(rows: stt1Rows).utf8),
            at: stt1URL,
            fileManager: fileManager
        )
        try atomicallyReplace(
            data: Data(srtString(rows: stt2Rows).utf8),
            at: stt2URL,
            fileManager: fileManager
        )
        return WhisperRecognitionRawSnapshotWriteResult(
            stt1URL: stt1URL,
            stt2URL: stt2URL
        )
    }

    private static func srtString(rows: [WhisperRecognitionDraftRow]) -> String {
        rows.enumerated()
            .map { index, row in
                [
                    "\(index + 1)",
                    "\(srtTimestamp(row.start)) --> \(srtTimestamp(row.end))",
                    row.text,
                    ""
                ].joined(separator: "\n")
            }
            .joined(separator: "\n")
    }

    private static func srtTimestamp(_ time: TimeInterval) -> String {
        let scaledMilliseconds = max(0, time.isFinite ? time : 0) * 1_000
        let milliseconds: Int
        if !scaledMilliseconds.isFinite || scaledMilliseconds >= Double(Int.max) {
            milliseconds = Int.max
        } else {
            milliseconds = Int(scaledMilliseconds.rounded())
        }
        let hours = milliseconds / 3_600_000
        let minutes = (milliseconds % 3_600_000) / 60_000
        let seconds = (milliseconds % 60_000) / 1_000
        let millis = milliseconds % 1_000
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, seconds, millis)
    }

    private static func safeMediaStem(_ mediaURL: URL, displayName: String?) -> String {
        let rawStem: String
        if let displayName {
            let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            rawStem = trimmedName.isEmpty
                ? mediaURL.deletingPathExtension().lastPathComponent
                : URL(fileURLWithPath: trimmedName)
                    .deletingPathExtension()
                    .lastPathComponent
        } else {
            rawStem = mediaURL.deletingPathExtension().lastPathComponent
        }
        let invalid = CharacterSet.controlCharacters
            .union(CharacterSet(charactersIn: "/\\:?%*|\"<>"))
        let sanitized = rawStem
            .unicodeScalars
            .map { invalid.contains($0) ? "_" : String($0) }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return sanitized.isEmpty || sanitized == "." || sanitized == ".."
            ? "video"
            : sanitized
    }

    private static func atomicallyReplace(
        data: Data,
        at destinationURL: URL,
        fileManager: FileManager
    ) throws {
        let directoryURL = destinationURL.deletingLastPathComponent()
        let temporaryURL = directoryURL.appendingPathComponent(
            ".\(destinationURL.lastPathComponent).tmp-\(UUID().uuidString)"
        )
        do {
            try data.write(to: temporaryURL, options: [.atomic])
            if fileManager.fileExists(atPath: destinationURL.path) {
                _ = try fileManager.replaceItemAt(
                    destinationURL,
                    withItemAt: temporaryURL,
                    backupItemName: nil,
                    options: .usingNewMetadataOnly
                )
            } else {
                try fileManager.moveItem(at: temporaryURL, to: destinationURL)
            }
        } catch {
            try? fileManager.removeItem(at: temporaryURL)
            throw error
        }
    }
}

nonisolated enum WhisperRecognitionDraftState: String, Codable, Sendable {
    case pending
    case recognizing
    case stableDraft = "stable_draft"
    case userEdited = "user_edited"
    case finalized
    case failedRange = "failed_range"
}

nonisolated struct WhisperRecognitionDraftRow: Identifiable, Equatable, Sendable {
    let id: UUID
    let start: TimeInterval
    let end: TimeInterval
    let text: String
    let speakerID: String?
    let confidence: Double?
    let state: WhisperRecognitionDraftState
    let sourceWindowID: UUID?

    init(
        id: UUID,
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        speakerID: String? = nil,
        confidence: Double? = nil,
        state: WhisperRecognitionDraftState,
        sourceWindowID: UUID?
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.text = text
        self.speakerID = speakerID
        self.confidence = confidence.map { min(1, max(0, $0)) }
        self.state = state
        self.sourceWindowID = sourceWindowID
    }
}

nonisolated enum WhisperRecognitionSpeakerIDMapper {
    static func normalizedSpeakerID(_ rawSpeakerID: String?) -> String? {
        guard let rawSpeakerID else { return nil }
        let trimmed = rawSpeakerID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowercased = trimmed.lowercased()
        let isSeparatorBasedLocalID = lowercased.contains("_") || lowercased.contains("-")
        if isSeparatorBasedLocalID {
            let digits = lowercased.filter(\.isNumber)
            if let zeroBasedIndex = Int(digits),
               SpeakerPresentation.slots.indices.contains(zeroBasedIndex) {
                return SpeakerPresentation.slots[zeroBasedIndex].id
            }
        }
        return SpeakerPresentation.normalizedID(rawSpeakerID)
    }
}

nonisolated struct WhisperRecognitionDirtyRange: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval
}

nonisolated struct WhisperRecognitionDraftTimelineSnapshot: Equatable, Sendable {
    let rows: [WhisperRecognitionDraftRow]
    let dirtyRanges: [WhisperRecognitionDirtyRange]
    let generatedThrough: TimeInterval?
    /// Cumulative raw decoder word evidence through `generatedThrough`.
    let wordTimings: [SubtitleWordTiming]

    init(
        rows: [WhisperRecognitionDraftRow],
        dirtyRanges: [WhisperRecognitionDirtyRange],
        generatedThrough: TimeInterval?,
        wordTimings: [SubtitleWordTiming] = []
    ) {
        self.rows = rows
        self.dirtyRanges = dirtyRanges
        self.generatedThrough = generatedThrough
        self.wordTimings = wordTimings
    }
}

nonisolated struct WhisperRecognitionProgressiveWindow: Identifiable, Equatable, Sendable {
    let id: UUID
    let timeRange: RecognitionTimeRange
    let sequence: Int
}

/// One decoder invocation.
///
/// Publish cadence and decode context are different problems and this type is
/// where they are separated. `publishRange` is the stretch of media this decode
/// window *owns* — it abuts its neighbours exactly, so every recognized cue has
/// exactly one owner and the merge can never duplicate or lose one.
/// `decodeRange` is the audio actually handed to the decoder: `publishRange`
/// widened by the hysteresis overlap on both sides, so a sentence sitting on a
/// publish boundary is decoded once with the audio on both sides of it present.
///
/// Cues recognized inside the overlap bands but outside `publishRange` are
/// discarded by the owner rule above; they exist only to give the decoder
/// context. The trailing band additionally covers WhisperKit's own
/// `DecodingOptions.windowClipTime` (1.0s by default), which stops its internal
/// seek loop short of the clip end to suppress end-of-clip hallucinations.
nonisolated struct WhisperRecognitionDecodeWindow: Identifiable, Equatable, Sendable {
    let id: UUID
    let sequence: Int
    let decodeRange: RecognitionTimeRange
    let publishRange: RecognitionTimeRange
    /// Publish windows fully inside `publishRange`, in order.
    let publishWindows: [WhisperRecognitionProgressiveWindow]

    var leadingOverlap: TimeInterval {
        max(0, publishRange.start - decodeRange.start)
    }

    var trailingOverlap: TimeInterval {
        max(0, decodeRange.end - publishRange.end)
    }

    /// True when this decode window covers more than one publish window, i.e.
    /// the decoder is seeing context the publish cadence alone would not give it.
    var aggregatesPublishWindows: Bool {
        publishWindows.count > 1
    }

    /// Whether a cue recognized at `time` belongs to this window. Half-open so
    /// abutting owners never both claim the same instant; the final window keeps
    /// its closing edge.
    func owns(midpoint: TimeInterval, isFinal: Bool) -> Bool {
        guard midpoint >= publishRange.start else { return false }
        return isFinal ? midpoint <= publishRange.end : midpoint < publishRange.end
    }
}

nonisolated enum WhisperRecognitionVADWindowPolicyID: String, CaseIterable, Codable, Sendable {
    case disabled
    case raw
    case overlapMerge = "overlap_merge"

    static let productionDefault: Self = .overlapMerge

    static func normalized(_ rawValue: String?) -> Self? {
        guard let rawValue else { return nil }
        let value = rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
        switch value {
        case "disabled", "no_vad", "baseline_no_vad_windows", "fixed_windows", "duration_windows":
            return .disabled
        case "raw", "enabled_raw", "vad_raw", "vad_raw_windows":
            return .raw
        case "overlap_merge", "enabled_overlap_merge", "vad_overlap_merge", "vad_overlap_merge_windows",
             "vad_windows_with_overlap_merge", "enabled":
            return .overlapMerge
        default:
            return nil
        }
    }
}

nonisolated struct WhisperRecognitionProgressivePlan: Equatable, Sendable {
    let jobID: UUID
    let windowStrategyID: WhisperRecognitionWindowStrategyID
    let vadWindowPolicy: WhisperRecognitionVADWindowPolicyID
    let effectiveWindowDuration: TimeInterval
    let firstStableWindowDuration: TimeInterval?
    let windows: [WhisperRecognitionProgressiveWindow]
    let publishMinimumInterval: TimeInterval
    let allowsInteractivePlaybackDuringRecognition: Bool
    let protectsUserEditedRows: Bool
    /// One entry per decoder invocation. Always covers exactly the same media as
    /// `windows`; for every non-aggregating strategy it is 1:1 with `windows`
    /// and carries no overlap, so those paths are unchanged by construction.
    let decodeWindows: [WhisperRecognitionDecodeWindow]
    /// Target acoustic length of one decode window, before the overlap bands.
    let decodeWindowDuration: TimeInterval
    /// Hysteresis band added to each side of a decode window.
    let decodeOverlapDuration: TimeInterval

    /// True when at least one decoder invocation covers several publish windows.
    var usesAggregatedDecodeContext: Bool {
        windowStrategyID.aggregatesDecodeContext
            && decodeWindows.contains { $0.aggregatesPublishWindows }
    }

    init(
        jobID: UUID,
        windowStrategyID: WhisperRecognitionWindowStrategyID,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID,
        effectiveWindowDuration: TimeInterval,
        firstStableWindowDuration: TimeInterval?,
        windows: [WhisperRecognitionProgressiveWindow],
        publishMinimumInterval: TimeInterval,
        allowsInteractivePlaybackDuringRecognition: Bool,
        protectsUserEditedRows: Bool,
        decodeWindows: [WhisperRecognitionDecodeWindow]? = nil,
        decodeWindowDuration: TimeInterval? = nil,
        decodeOverlapDuration: TimeInterval = 0
    ) {
        self.jobID = jobID
        self.windowStrategyID = windowStrategyID
        self.vadWindowPolicy = vadWindowPolicy
        self.effectiveWindowDuration = effectiveWindowDuration
        self.firstStableWindowDuration = firstStableWindowDuration
        self.windows = windows
        self.publishMinimumInterval = publishMinimumInterval
        self.allowsInteractivePlaybackDuringRecognition = allowsInteractivePlaybackDuringRecognition
        self.protectsUserEditedRows = protectsUserEditedRows
        self.decodeWindows = decodeWindows
            ?? WhisperRecognitionProgressivePlanner.oneDecodeWindowPerPublishWindow(windows)
        self.decodeWindowDuration = decodeWindowDuration ?? effectiveWindowDuration
        self.decodeOverlapDuration = max(0, decodeOverlapDuration)
    }
}

nonisolated struct WhisperRecognitionProgressiveRuntimeMetrics: Equatable, Sendable {
    let audioExtractionElapsed: TimeInterval
    let clipAudioCacheElapsed: TimeInterval
    let usesClipAudioCache: Bool
    let vadElapsed: TimeInterval
    let transcriptionElapsed: TimeInterval
    let packagingElapsed: TimeInterval
    let windowElapsed: TimeInterval
    let batchWindowCount: Int
    let whisperAudioLoadingElapsed: TimeInterval?
    let whisperLogmelElapsed: TimeInterval?
    let whisperEncodingElapsed: TimeInterval?
    let whisperDecodingLoopElapsed: TimeInterval?
    let whisperDecodingWindowingElapsed: TimeInterval?
    let whisperFullPipelineElapsed: TimeInterval?
    let whisperRealTimeFactor: Double?
    /// WhisperKit decode-loop counters for the decoder invocation behind this
    /// snapshot, so a device log can separate "the decoder never ran" from "the
    /// decoder ran and found nothing".
    ///
    /// `whisperEncodingRunCount` is one per 30s acoustic window actually fed to
    /// the encoder, which is the cheapest proof that the audio slice reached the
    /// decoder at full length. `whisperDecodingLoopCount` counts decoder forward
    /// passes: when it collapses to roughly
    /// `whisperEncodingRunCount × (temperature fallbacks + 1)` every window
    /// aborted at its first token, which is the 658 zero-cue signature.
    let whisperEncodingRunCount: Int?
    let whisperDecodingLoopCount: Int?
    let whisperDecodingFallbackCount: Int?
    /// Acoustic seconds WhisperKit reported receiving. Compare against
    /// `decodeWindowDuration`: a large gap means the slice handed to the decoder
    /// was truncated or empty.
    let whisperInputAudioSeconds: TimeInterval?
    /// Aggregated decode path only. Segments the decoder returned for this
    /// decode window, how many carried no text once trimmed, and how many cues
    /// the publish-range ownership rule rejected.
    ///
    /// These three travel on every publish, including the ones published from
    /// WhisperKit's discovery callback where no `TranscriptionTimings` exist
    /// yet — the exact records the 658 log had nothing in.
    let decodedSegmentCount: Int
    let emptyDecodedSegmentCount: Int
    let discardedOverlapCueCount: Int
    /// Acoustic seconds handed to the decoder for the window that produced this
    /// snapshot, including the hysteresis bands. Equal to the publish window
    /// length on every non-aggregating strategy; the gap between this and
    /// `windowRange.duration` is exactly the decode/publish separation.
    let decodeWindowDuration: TimeInterval
    let decodeOverlapDuration: TimeInterval
    let decodeWindowSequence: Int
    /// Characters of previous-window transcript carried into this decode
    /// window's `<|startofprev|>` prompt. `0` means no context was carried.
    let promptContextCharacterCount: Int
    /// Total prompt tokens (context + R1 glossary) after the shared budget.
    let promptTokenCount: Int
    let resourceGovernorPolicyID: String
    let resourceGovernorThrottled: Bool
    let resourceGovernorWorkerCount: Int
    let resourceGovernorPublishMinimumInterval: TimeInterval
    let resourceGovernorPlaybackActive: Bool
    let resourceGovernorEditActive: Bool
    let resourceGovernorMemoryPressureStage: String

    init(
        audioExtractionElapsed: TimeInterval,
        clipAudioCacheElapsed: TimeInterval = 0,
        usesClipAudioCache: Bool = false,
        vadElapsed: TimeInterval = 0,
        transcriptionElapsed: TimeInterval,
        packagingElapsed: TimeInterval,
        windowElapsed: TimeInterval,
        batchWindowCount: Int = 1,
        whisperAudioLoadingElapsed: TimeInterval? = nil,
        whisperLogmelElapsed: TimeInterval? = nil,
        whisperEncodingElapsed: TimeInterval? = nil,
        whisperDecodingLoopElapsed: TimeInterval? = nil,
        whisperDecodingWindowingElapsed: TimeInterval? = nil,
        whisperFullPipelineElapsed: TimeInterval? = nil,
        whisperRealTimeFactor: Double? = nil,
        whisperEncodingRunCount: Int? = nil,
        whisperDecodingLoopCount: Int? = nil,
        whisperDecodingFallbackCount: Int? = nil,
        whisperInputAudioSeconds: TimeInterval? = nil,
        decodedSegmentCount: Int = 0,
        emptyDecodedSegmentCount: Int = 0,
        discardedOverlapCueCount: Int = 0,
        decodeWindowDuration: TimeInterval = 0,
        decodeOverlapDuration: TimeInterval = 0,
        decodeWindowSequence: Int = 0,
        promptContextCharacterCount: Int = 0,
        promptTokenCount: Int = 0,
        resourceGovernorPolicyID: String = "standard",
        resourceGovernorThrottled: Bool = false,
        resourceGovernorWorkerCount: Int = 0,
        resourceGovernorPublishMinimumInterval: TimeInterval = 0,
        resourceGovernorPlaybackActive: Bool = false,
        resourceGovernorEditActive: Bool = false,
        resourceGovernorMemoryPressureStage: String = "normal"
    ) {
        self.audioExtractionElapsed = audioExtractionElapsed
        self.clipAudioCacheElapsed = max(0, clipAudioCacheElapsed)
        self.usesClipAudioCache = usesClipAudioCache
        self.vadElapsed = max(0, vadElapsed)
        self.transcriptionElapsed = transcriptionElapsed
        self.packagingElapsed = packagingElapsed
        self.windowElapsed = windowElapsed
        self.batchWindowCount = max(1, batchWindowCount)
        self.whisperAudioLoadingElapsed = whisperAudioLoadingElapsed
        self.whisperLogmelElapsed = whisperLogmelElapsed
        self.whisperEncodingElapsed = whisperEncodingElapsed
        self.whisperDecodingLoopElapsed = whisperDecodingLoopElapsed
        self.whisperDecodingWindowingElapsed = whisperDecodingWindowingElapsed
        self.whisperFullPipelineElapsed = whisperFullPipelineElapsed
        self.whisperRealTimeFactor = whisperRealTimeFactor
        self.whisperEncodingRunCount = whisperEncodingRunCount.map { max(0, $0) }
        self.whisperDecodingLoopCount = whisperDecodingLoopCount.map { max(0, $0) }
        self.whisperDecodingFallbackCount = whisperDecodingFallbackCount.map { max(0, $0) }
        self.whisperInputAudioSeconds = whisperInputAudioSeconds.map { max(0, $0) }
        self.decodedSegmentCount = max(0, decodedSegmentCount)
        self.emptyDecodedSegmentCount = max(0, emptyDecodedSegmentCount)
        self.discardedOverlapCueCount = max(0, discardedOverlapCueCount)
        self.decodeWindowDuration = max(0, decodeWindowDuration)
        self.decodeOverlapDuration = max(0, decodeOverlapDuration)
        self.decodeWindowSequence = max(0, decodeWindowSequence)
        self.promptContextCharacterCount = max(0, promptContextCharacterCount)
        self.promptTokenCount = max(0, promptTokenCount)
        self.resourceGovernorPolicyID = resourceGovernorPolicyID
        self.resourceGovernorThrottled = resourceGovernorThrottled
        self.resourceGovernorWorkerCount = max(0, resourceGovernorWorkerCount)
        self.resourceGovernorPublishMinimumInterval = max(0, resourceGovernorPublishMinimumInterval)
        self.resourceGovernorPlaybackActive = resourceGovernorPlaybackActive
        self.resourceGovernorEditActive = resourceGovernorEditActive
        self.resourceGovernorMemoryPressureStage =
            WhisperRecognitionResourceGovernorState.normalizedMemoryPressureStage(
                resourceGovernorMemoryPressureStage
            )
    }
}

nonisolated struct WhisperRecognitionProgressiveSnapshotPacket: Equatable, Sendable {
    let jobID: UUID
    let windowID: UUID
    let windowRange: RecognitionTimeRange
    let snapshot: WhisperRecognitionDraftTimelineSnapshot
    let progress: WhisperRecognitionProgressState
    let sequence: Int
    let isFinal: Bool
    let windowStrategyID: WhisperRecognitionWindowStrategyID
    let vadWindowPolicy: WhisperRecognitionVADWindowPolicyID
    let plannedWindowCount: Int
    let effectiveWindowDuration: TimeInterval
    let resolvedLocaleIdentifier: String
    /// Whisper audio-language evidence. Nil for an explicit language pin or
    /// when detection could not produce a usable language identifier.
    let detectedLocaleIdentifier: String?
    /// Captured at recognition start so a settings change while a long job is
    /// running cannot change which learned timing values finalize its output.
    let dlTimingProfile: SubtitleDLTimingProfile?
    /// Job-scoped VAD evidence captured beside the learned timing profile. The
    /// final timing owner uses consecutive ranges as paired silence evidence;
    /// it must not read mutable waveform/UI state while a progressive job runs.
    let vadSpeechRanges: [RecognitionTimeRange]
    /// `complete` and `empty` are authoritative. Disabled, cancelled,
    /// unavailable and legacy packets materialize `unknown`, never silence.
    let vadAnalysisStatus: String
    /// Optional output from a replaceable, locally executed boundary model.
    /// An empty collection means no verified model result was available; the
    /// final boundary owner must use its deterministic 50:50 VAD-gap midpoint.
    let boundaryDLDecisions: [SubtitleBoundaryDLDecision]
    /// Reopen-safe engine/model evidence produced by this recognition lane.
    /// This is metadata only; recognized text never enters provenance storage.
    let speechAnalysisProvenances: [SpeechAnalysisProvenance]
    let audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
    let runtimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics?

    init(
        jobID: UUID,
        windowID: UUID,
        windowRange: RecognitionTimeRange,
        snapshot: WhisperRecognitionDraftTimelineSnapshot,
        progress: WhisperRecognitionProgressState,
        sequence: Int,
        isFinal: Bool,
        windowStrategyID: WhisperRecognitionWindowStrategyID = .defaultStrategy,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault,
        plannedWindowCount: Int = 0,
        effectiveWindowDuration: TimeInterval = 0,
        resolvedLocaleIdentifier: String = "ko-KR",
        detectedLocaleIdentifier: String? = nil,
        dlTimingProfile: SubtitleDLTimingProfile? = nil,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        vadAnalysisStatus: String = "unknown",
        boundaryDLDecisions: [SubtitleBoundaryDLDecision] = [],
        speechAnalysisProvenances: [SpeechAnalysisProvenance] = [],
        audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics? = nil,
        runtimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics? = nil
    ) {
        self.jobID = jobID
        self.windowID = windowID
        self.windowRange = windowRange
        self.snapshot = snapshot
        self.progress = progress
        self.sequence = sequence
        self.isFinal = isFinal
        self.windowStrategyID = windowStrategyID
        self.vadWindowPolicy = vadWindowPolicy
        self.plannedWindowCount = plannedWindowCount
        self.effectiveWindowDuration = effectiveWindowDuration
        self.resolvedLocaleIdentifier = resolvedLocaleIdentifier
        self.detectedLocaleIdentifier = detectedLocaleIdentifier
        self.dlTimingProfile = dlTimingProfile
        self.vadSpeechRanges = vadSpeechRanges
        self.vadAnalysisStatus = vadAnalysisStatus
        self.boundaryDLDecisions = boundaryDLDecisions
        self.speechAnalysisProvenances = SpeechAnalysisProvenance.normalized(
            speechAnalysisProvenances + boundaryDLDecisions.map(\.provenance)
        )
        self.audioPreprocessingMetrics = audioPreprocessingMetrics
        self.runtimeMetrics = runtimeMetrics
    }
}

nonisolated enum WhisperRecognitionProgressivePlanner {
    static func plan(
        jobID: UUID = UUID(),
        duration: TimeInterval,
        windowDuration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        windowStrategy: WhisperRecognitionWindowStrategyID = .defaultStrategy,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) -> WhisperRecognitionProgressivePlan {
        let clampedDuration = max(0, duration)
        let publishPlanningStrategy = windowStrategy.publishWindowPlanningStrategy
        let clampedWindowDuration = max(
            1,
            windowDuration > 0 ? windowDuration : publishPlanningStrategy.defaultWindowDuration
        )
        let effectiveWindowDuration = effectiveWindowDuration(
            strategy: publishPlanningStrategy,
            duration: clampedDuration,
            requestedWindowDuration: clampedWindowDuration,
            performanceProfile: performanceProfile
        )
        let firstWindowDuration = firstStableWindowDuration(
            strategy: publishPlanningStrategy,
            duration: clampedDuration,
            effectiveWindowDuration: effectiveWindowDuration,
            performanceProfile: performanceProfile
        )
        let windows = progressiveWindows(
            duration: clampedDuration,
            effectiveWindowDuration: effectiveWindowDuration,
            firstWindowDuration: firstWindowDuration,
            vadSpeechRanges: vadSpeechRanges,
            vadWindowPolicy: vadWindowPolicy
        )
        let decodeWindowDuration = decodeWindowDuration(
            strategy: windowStrategy,
            duration: clampedDuration,
            effectiveWindowDuration: effectiveWindowDuration,
            performanceProfile: performanceProfile
        )
        let decodeOverlap = decodeOverlapDuration(
            strategy: windowStrategy,
            decodeWindowDuration: decodeWindowDuration
        )
        let decodeWindows = decodeWindows(
            strategy: windowStrategy,
            publishWindows: windows,
            duration: clampedDuration,
            decodeWindowDuration: decodeWindowDuration,
            overlap: decodeOverlap
        )

        return WhisperRecognitionProgressivePlan(
            jobID: jobID,
            windowStrategyID: windowStrategy,
            vadWindowPolicy: vadWindowPolicy,
            effectiveWindowDuration: effectiveWindowDuration,
            firstStableWindowDuration: firstWindowDuration,
            windows: windows,
            publishMinimumInterval: performanceProfile.stagePublishMinimumInterval,
            allowsInteractivePlaybackDuringRecognition: performanceProfile.keepsPlaybackLaneIndependent,
            protectsUserEditedRows: true,
            decodeWindows: decodeWindows,
            decodeWindowDuration: decodeWindowDuration,
            decodeOverlapDuration: decodeOverlap
        )
    }

    /// Target decode length. `nil`-safe for every strategy: only the aggregating
    /// strategy departs from "one decode per publish window", so every other
    /// strategy reports its publish length and keeps a 1:1 decode plan.
    ///
    /// 180s on high-tier hardware is deliberate and staged, not arbitrary:
    ///   • Whisper's receptive field is 30s, and WhisperKit slides that 30s
    ///     window internally (`TranscribeTask.run`), so 180s restores six full
    ///     receptive fields of sentence context per decoder invocation where the
    ///     8s publish slice previously gave the model 8s of audio padded to 30s
    ///     with silence.
    ///   • It is the first step of the owner's staged instruction (180s now,
    ///     wider only after the probe A/B), and it keeps one decode window's
    ///     16 kHz mono float buffer near 11.5 MB.
    private static func decodeWindowDuration(
        strategy: WhisperRecognitionWindowStrategyID,
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile
    ) -> TimeInterval {
        guard strategy.aggregatesDecodeContext, duration > 0 else {
            return effectiveWindowDuration
        }
        let target = adaptiveLongFormWindowDuration(for: performanceProfile.deviceTier)
        return min(duration, max(effectiveWindowDuration, target))
    }

    /// Hysteresis band on each side of a decode window.
    ///
    /// Must stay above WhisperKit's `DecodingOptions.windowClipTime` (1.0s),
    /// which stops its internal seek loop that far short of the clip end; below
    /// that the trailing second of every decode window would simply be lost.
    /// 3s also covers a spoken clause on either side of a publish boundary,
    /// which is what the decoder needs to finish the sentence it is cut on.
    static let decodeHysteresisOverlapSeconds: TimeInterval = 3

    private static func decodeOverlapDuration(
        strategy: WhisperRecognitionWindowStrategyID,
        decodeWindowDuration: TimeInterval
    ) -> TimeInterval {
        guard strategy.aggregatesDecodeContext, decodeWindowDuration > 0 else { return 0 }
        return max(0, min(decodeHysteresisOverlapSeconds, decodeWindowDuration / 4))
    }

    /// 1:1 decode plan — one decoder invocation per publish window, no overlap.
    /// This is exactly what every strategy did before aggregation existed.
    static func oneDecodeWindowPerPublishWindow(
        _ publishWindows: [WhisperRecognitionProgressiveWindow]
    ) -> [WhisperRecognitionDecodeWindow] {
        publishWindows.enumerated().map { offset, window in
            WhisperRecognitionDecodeWindow(
                id: window.id,
                sequence: offset + 1,
                decodeRange: window.timeRange,
                publishRange: window.timeRange,
                publishWindows: [window]
            )
        }
    }

    /// Largest silence a decode window may swallow while grouping. Above this,
    /// grouping would feed the decoder minutes of VAD-rejected silence, which
    /// costs encoder time and invites silence hallucinations. Matches the
    /// `speechRangeWindows` merge tolerance.
    private static let decodeGroupMaximumInternalGap: TimeInterval = 2.0

    private static func decodeWindows(
        strategy: WhisperRecognitionWindowStrategyID,
        publishWindows: [WhisperRecognitionProgressiveWindow],
        duration: TimeInterval,
        decodeWindowDuration: TimeInterval,
        overlap: TimeInterval
    ) -> [WhisperRecognitionDecodeWindow] {
        guard strategy.aggregatesDecodeContext,
              decodeWindowDuration > 0,
              publishWindows.count > 1 else {
            return oneDecodeWindowPerPublishWindow(publishWindows)
        }

        var groups: [[WhisperRecognitionProgressiveWindow]] = []
        var current: [WhisperRecognitionProgressiveWindow] = []

        for window in publishWindows {
            // The first publish window is the fast-first-paint window; it always
            // decodes alone so the time to the first visible subtitle is
            // unchanged by aggregation.
            if window.sequence == 1 {
                groups.append([window])
                continue
            }
            guard let first = current.first, let last = current.last else {
                current = [window]
                continue
            }
            let wouldExceedTarget = window.timeRange.end - first.timeRange.start > decodeWindowDuration
            let gap = window.timeRange.start - last.timeRange.end
            if wouldExceedTarget || gap > decodeGroupMaximumInternalGap {
                groups.append(current)
                current = [window]
            } else {
                current.append(window)
            }
        }
        if !current.isEmpty {
            groups.append(current)
        }

        return groups.enumerated().compactMap { offset, group in
            guard let first = group.first, let last = group.last else { return nil }
            let publishRange = RecognitionTimeRange(
                start: first.timeRange.start,
                end: last.timeRange.end
            )
            // The first group keeps its exact publish range so the first paint
            // decodes precisely the audio it publishes.
            let leading = offset == 0 ? 0 : overlap
            let decodeRange = RecognitionTimeRange(
                start: max(0, publishRange.start - leading),
                end: min(max(duration, publishRange.end), publishRange.end + overlap)
            )
            return WhisperRecognitionDecodeWindow(
                id: UUID(),
                sequence: offset + 1,
                decodeRange: decodeRange,
                publishRange: publishRange,
                publishWindows: group
            )
        }
    }

    private static func progressiveWindows(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        firstWindowDuration: TimeInterval?,
        vadSpeechRanges: [RecognitionTimeRange],
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID
    ) -> [WhisperRecognitionProgressiveWindow] {
        if vadWindowPolicy != .disabled {
            let speechWindows = speechRangeWindows(
                duration: duration,
                effectiveWindowDuration: effectiveWindowDuration,
                vadSpeechRanges: vadSpeechRanges,
                minimumWindowDuration: firstWindowDuration ?? min(effectiveWindowDuration, 5),
                vadWindowPolicy: vadWindowPolicy
            )
            if !speechWindows.isEmpty {
                return speechWindows
            }
        }

        var windows: [WhisperRecognitionProgressiveWindow] = []
        var start: TimeInterval = 0
        var sequence = 1
        while start < duration {
            let end: TimeInterval
            if sequence == 1, let firstWindowDuration {
                end = min(duration, start + firstWindowDuration)
            } else if let firstWindowDuration,
                      start < effectiveWindowDuration,
                      firstWindowDuration < effectiveWindowDuration {
                end = min(duration, effectiveWindowDuration)
            } else {
                end = min(duration, start + effectiveWindowDuration)
            }
            windows.append(WhisperRecognitionProgressiveWindow(
                id: UUID(),
                timeRange: RecognitionTimeRange(start: start, end: end),
                sequence: sequence
            ))
            sequence += 1
            start = end
        }
        return windows
    }

    private static func speechRangeWindows(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        vadSpeechRanges: [RecognitionTimeRange],
        minimumWindowDuration: TimeInterval,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault,
        padding: TimeInterval = 1.25,
        mergeGapTolerance: TimeInterval = 2.0
    ) -> [WhisperRecognitionProgressiveWindow] {
        guard duration > 0, effectiveWindowDuration > 0 else { return [] }
        if vadWindowPolicy == .raw {
            return rawSpeechRangeWindows(
                duration: duration,
                effectiveWindowDuration: effectiveWindowDuration,
                vadSpeechRanges: vadSpeechRanges
            )
        }
        var normalizedRanges: [RecognitionTimeRange] = []
        normalizedRanges.reserveCapacity(vadSpeechRanges.count)
        for range in vadSpeechRanges {
            let start = max(0, min(duration, range.start - padding))
            let end = max(0, min(duration, range.end + padding))
            if end > start {
                normalizedRanges.append(RecognitionTimeRange(start: start, end: end))
            }
        }
        normalizedRanges.sort { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }
        guard !normalizedRanges.isEmpty else { return [] }

        var merged: [RecognitionTimeRange] = []
        for range in normalizedRanges {
            guard let last = merged.last else {
                merged.append(range)
                continue
            }
            if range.start - last.end <= mergeGapTolerance {
                merged[merged.count - 1] = RecognitionTimeRange(
                    start: last.start,
                    end: max(last.end, range.end)
                )
            } else {
                merged.append(range)
            }
        }

        let speechWindowMinimumDuration = min(
            effectiveWindowDuration,
            max(1, minimumWindowDuration)
        )
        let expandedRanges = mergeSpeechRanges(
            merged.map {
                expandedSpeechRange(
                    $0,
                    duration: duration,
                    minimumDuration: speechWindowMinimumDuration
                )
            },
            gapTolerance: 0
        )

        var windows: [WhisperRecognitionProgressiveWindow] = []
        var sequence = 1
        for range in expandedRanges {
            var start = range.start
            while start < range.end {
                var end = min(range.end, start + effectiveWindowDuration)
                if range.end - end > 0, range.end - end < speechWindowMinimumDuration {
                    end = range.end
                }
                windows.append(WhisperRecognitionProgressiveWindow(
                    id: UUID(),
                    timeRange: RecognitionTimeRange(start: start, end: end),
                    sequence: sequence
                ))
                sequence += 1
                start = end
            }
        }
        return windows
    }

    private static func rawSpeechRangeWindows(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        vadSpeechRanges: [RecognitionTimeRange]
    ) -> [WhisperRecognitionProgressiveWindow] {
        guard duration > 0, effectiveWindowDuration > 0 else { return [] }
        var normalizedRanges: [RecognitionTimeRange] = []
        normalizedRanges.reserveCapacity(vadSpeechRanges.count)
        for range in vadSpeechRanges {
            let start = max(0, min(duration, range.start))
            let end = max(0, min(duration, range.end))
            if end > start {
                normalizedRanges.append(RecognitionTimeRange(start: start, end: end))
            }
        }
        normalizedRanges.sort { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }

        if rawSpeechRangeWindowCount(
            normalizedRanges,
            effectiveWindowDuration: effectiveWindowDuration
        ) > pathologicalRawWindowLimit(
            duration: duration,
            effectiveWindowDuration: effectiveWindowDuration
        ) {
            return packedRawSpeechRangeWindows(
                normalizedRanges,
                effectiveWindowDuration: effectiveWindowDuration
            )
        }

        var windows: [WhisperRecognitionProgressiveWindow] = []
        var sequence = 1
        for range in normalizedRanges {
            var start = range.start
            while start < range.end {
                let end = min(range.end, start + effectiveWindowDuration)
                windows.append(WhisperRecognitionProgressiveWindow(
                    id: UUID(),
                    timeRange: RecognitionTimeRange(start: start, end: end),
                    sequence: sequence
                ))
                sequence += 1
                start = end
            }
        }
        return windows
    }

    private static func rawSpeechRangeWindowCount(
        _ ranges: [RecognitionTimeRange],
        effectiveWindowDuration: TimeInterval
    ) -> Int {
        ranges.reduce(0) { count, range in
            let duration = max(0, range.end - range.start)
            guard duration > 0 else { return count }
            return count + Int(ceil(duration / max(1, effectiveWindowDuration)))
        }
    }

    private static func pathologicalRawWindowLimit(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval
    ) -> Int {
        let durationWindowCount = Int(ceil(duration / max(1, effectiveWindowDuration)))
        return max(24, durationWindowCount * 4)
    }

    private static func packedRawSpeechRangeWindows(
        _ ranges: [RecognitionTimeRange],
        effectiveWindowDuration: TimeInterval
    ) -> [WhisperRecognitionProgressiveWindow] {
        var packedRanges: [RecognitionTimeRange] = []
        var currentStart: TimeInterval?
        var currentEnd: TimeInterval?

        func flushCurrentRange() {
            guard let start = currentStart, let end = currentEnd, end > start else {
                currentStart = nil
                currentEnd = nil
                return
            }
            packedRanges.append(RecognitionTimeRange(start: start, end: end))
            currentStart = nil
            currentEnd = nil
        }

        for range in ranges {
            var start = range.start
            while start < range.end {
                let end = min(range.end, start + effectiveWindowDuration)
                if let current = currentStart, end - current <= effectiveWindowDuration {
                    currentEnd = max(currentEnd ?? end, end)
                } else {
                    flushCurrentRange()
                    currentStart = start
                    currentEnd = end
                }
                start = end
            }
        }
        flushCurrentRange()

        return packedRanges.enumerated().map { index, range in
            WhisperRecognitionProgressiveWindow(
                id: UUID(),
                timeRange: range,
                sequence: index + 1
            )
        }
    }

    private static func mergeSpeechRanges(
        _ ranges: [RecognitionTimeRange],
        gapTolerance: TimeInterval
    ) -> [RecognitionTimeRange] {
        var merged: [RecognitionTimeRange] = []
        for range in ranges.sorted(by: { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }) {
            guard range.end > range.start else { continue }
            guard let last = merged.last else {
                merged.append(range)
                continue
            }
            if range.start - last.end <= gapTolerance {
                merged[merged.count - 1] = RecognitionTimeRange(
                    start: last.start,
                    end: max(last.end, range.end)
                )
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    private static func expandedSpeechRange(
        _ range: RecognitionTimeRange,
        duration: TimeInterval,
        minimumDuration: TimeInterval
    ) -> RecognitionTimeRange {
        let targetDuration = min(duration, max(0, minimumDuration))
        guard targetDuration > 0 else { return range }
        var start = max(0, min(duration, range.start))
        var end = max(start, min(duration, range.end))
        guard end - start < targetDuration else {
            return RecognitionTimeRange(start: start, end: end)
        }

        let halfDeficit = (targetDuration - (end - start)) / 2
        start = max(0, start - halfDeficit)
        end = min(duration, end + halfDeficit)
        let remainingDeficit = targetDuration - (end - start)
        if remainingDeficit > 0 {
            if start <= 0 {
                end = min(duration, end + remainingDeficit)
            } else if end >= duration {
                start = max(0, start - remainingDeficit)
            }
        }
        return RecognitionTimeRange(start: start, end: end)
    }

    private static func effectiveWindowDuration(
        strategy: WhisperRecognitionWindowStrategyID,
        duration: TimeInterval,
        requestedWindowDuration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile
    ) -> TimeInterval {
        guard duration > 0 else { return 0 }
        switch strategy {
        case .wholeFile:
            return duration
        case .window180Seconds:
            return min(duration, 180)
        case .window600Seconds:
            return min(duration, 600)
        // The aggregating strategy plans publish windows exactly like
        // `adaptiveWindow` (callers pass `publishWindowPlanningStrategy`, so
        // this arm is only reached if a caller asks directly).
        case .adaptiveWindow, .aggregatedContextWindow:
            let requested = min(duration, max(1, requestedWindowDuration))
            if duration > requested {
                return min(requested, adaptiveLongFormWindowDuration(for: performanceProfile.deviceTier))
            }
            return min(
                duration,
                min(
                    max(1, requestedWindowDuration),
                    adaptiveLiveDraftWindowDuration(for: performanceProfile.deviceTier)
                )
            )
        }
    }

    private static func adaptiveLongFormWindowDuration(for tier: DevicePerformanceTier) -> TimeInterval {
        switch tier {
        case .high:
            return 180
        case .medium:
            return 120
        case .low:
            return 60
        }
    }

    private static func adaptiveLiveDraftWindowDuration(for tier: DevicePerformanceTier) -> TimeInterval {
        switch tier {
        case .high:
            return 30
        case .medium:
            return 45
        case .low:
            return 60
        }
    }

    private static func firstStableWindowDuration(
        strategy: WhisperRecognitionWindowStrategyID,
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile
    ) -> TimeInterval? {
        guard duration > 0, strategy != .wholeFile else { return nil }
        let firstStable = max(1, performanceProfile.firstStableWindowDuration)
        guard firstStable < effectiveWindowDuration else { return nil }
        return min(duration, firstStable)
    }
}

/// Pure merge rules for the aggregated decode path.
///
/// A decode window is wider than what it publishes, so two things have to be
/// decided without any I/O in the loop: which recognized cues this window owns,
/// and which publish windows are finished once the decoder has reached a given
/// media time. Both are here so they can be proved by unit test instead of
/// inspected in a device log.
nonisolated enum WhisperRecognitionAggregatedDecodePolicy {
    nonisolated struct OwnershipResult: Equatable, Sendable {
        let owned: [RecognitionDraftSubtitlePacket]
        /// Cues recognized only to give the decoder context — they belong to a
        /// neighbouring window and are dropped here. This is what keeps the
        /// hysteresis band from producing duplicates.
        let discardedOverlapCueCount: Int
        /// Latest media time the decoder demonstrably reached.
        let decodedThrough: TimeInterval?
    }

    static func ownership(
        of packets: [RecognitionDraftSubtitlePacket],
        decodeWindow: WhisperRecognitionDecodeWindow,
        isFinalDecodeWindow: Bool
    ) -> OwnershipResult {
        var owned: [RecognitionDraftSubtitlePacket] = []
        owned.reserveCapacity(packets.count)
        var discarded = 0
        var decodedThrough: TimeInterval?
        for packet in packets {
            let end = max(packet.start, packet.end)
            decodedThrough = max(decodedThrough ?? end, end)
            let midpoint = packet.start + (end - packet.start) / 2
            if decodeWindow.owns(midpoint: midpoint, isFinal: isFinalDecodeWindow) {
                owned.append(packet)
            } else {
                discarded += 1
            }
        }
        return OwnershipResult(
            owned: owned,
            discardedOverlapCueCount: discarded,
            decodedThrough: decodedThrough
        )
    }

    /// Publish windows inside `decodeWindow` whose media is fully decoded at
    /// `decodedThrough` and that have not been completed yet, in order.
    ///
    /// Completing a publish window stabilizes its rows and advances the draft
    /// timeline's `generatedThrough`, which deletes still-`recognizing` rows
    /// behind it — so a window may only be completed after every cue for it has
    /// been ingested.
    static func completablePublishWindows(
        in decodeWindow: WhisperRecognitionDecodeWindow,
        decodedThrough: TimeInterval,
        completedWindowIDs: Set<UUID>
    ) -> [WhisperRecognitionProgressiveWindow] {
        decodeWindow.publishWindows.filter { window in
            !completedWindowIDs.contains(window.id) && window.timeRange.end <= decodedThrough
        }
    }

    /// Fail-open guard for the 660 zero-text defect.
    ///
    /// A prompted decode that returns segments whose text is *entirely* empty is
    /// the exact signature of WhisperKit's timestamp-rules filter self-disabling
    /// on a `<|startofprev|>` prefill (see
    /// `WhisperRecognitionPromptContextPolicy.timestampRulesFilterSelfDisables`).
    /// The decode window is re-run once with no prompt, which is the
    /// configuration the same 660 device run proved decodes correctly.
    ///
    /// Deliberately narrow, because every condition rules out a legitimate
    /// outcome that must not pay for a second decode:
    ///   • no prompt ⇒ the defect cannot apply,
    ///   • zero segments ⇒ silence or a skipped window, not this defect,
    ///   • any non-empty text ⇒ the decoder is working.
    static func shouldRetryWithoutPrompt(
        decodedSegmentCount: Int,
        emptyDecodedSegmentCount: Int,
        hasPromptTokens: Bool
    ) -> Bool {
        guard hasPromptTokens else { return false }
        guard decodedSegmentCount > 0 else { return false }
        return emptyDecodedSegmentCount >= decodedSegmentCount
    }
}

/// A decoded acoustic segment, stripped of every WhisperKit type.
///
/// The aggregated publisher used to take `WhisperKit.TranscriptionSegment`
/// directly, which made it impossible to unit-test: `TaptionTests` does not
/// link WhisperKit. The 660 defect lived precisely in what the publisher does
/// with empty-text segments, so this seam exists to make that path reachable
/// from a focused test. The runtime maps `TranscriptionSegment` into this at
/// the framework boundary and nothing downstream sees WhisperKit again.
nonisolated struct WhisperRecognitionDecodedSegment: Equatable, Sendable {
    /// Seconds relative to the decoded audio slice, not to the media.
    let start: TimeInterval
    let end: TimeInterval
    let text: String
    let averageLogProbability: Double
    let noSpeechProbability: Double
    /// Word timings relative to the same slice, empty when DTW is off.
    let wordTimings: [SubtitleWordTiming]
    /// Non-special tokens in the segment. `0` on a segment whose text is empty
    /// is the 660 signature: the decoder emitted only `<|…|>` control tokens.
    let wordTokenCount: Int

    init(
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        averageLogProbability: Double = 0,
        noSpeechProbability: Double = 0,
        wordTimings: [SubtitleWordTiming] = [],
        wordTokenCount: Int = 0
    ) {
        let safeStart = start.isFinite ? start : 0
        self.start = safeStart
        self.end = end.isFinite ? max(safeStart, end) : safeStart
        self.text = text
        self.averageLogProbability = averageLogProbability.isFinite ? averageLogProbability : 0
        self.noSpeechProbability = noSpeechProbability.isFinite ? noSpeechProbability : 0
        self.wordTimings = wordTimings
        self.wordTokenCount = max(0, wordTokenCount)
    }

    var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// WhisperKit-free view of `TranscriptionTimings` for one decoder invocation.
nonisolated struct WhisperRecognitionDecodeTimings: Equatable, Sendable {
    let audioLoadingElapsed: TimeInterval?
    let logmelElapsed: TimeInterval?
    let encodingElapsed: TimeInterval?
    let decodingLoopElapsed: TimeInterval?
    let decodingWindowingElapsed: TimeInterval?
    let wordTimestampsElapsed: TimeInterval?
    let fullPipelineElapsed: TimeInterval?
    let realTimeFactor: Double?
    let encodingRunCount: Int?
    let decodingLoopCount: Int?
    let decodingFallbackCount: Int?
    let timestampAlignmentRunCount: Int?
    let inputAudioSeconds: TimeInterval?

    init(
        audioLoadingElapsed: TimeInterval? = nil,
        logmelElapsed: TimeInterval? = nil,
        encodingElapsed: TimeInterval? = nil,
        decodingLoopElapsed: TimeInterval? = nil,
        decodingWindowingElapsed: TimeInterval? = nil,
        wordTimestampsElapsed: TimeInterval? = nil,
        fullPipelineElapsed: TimeInterval? = nil,
        realTimeFactor: Double? = nil,
        encodingRunCount: Int? = nil,
        decodingLoopCount: Int? = nil,
        decodingFallbackCount: Int? = nil,
        timestampAlignmentRunCount: Int? = nil,
        inputAudioSeconds: TimeInterval? = nil
    ) {
        self.audioLoadingElapsed = audioLoadingElapsed
        self.logmelElapsed = logmelElapsed
        self.encodingElapsed = encodingElapsed
        self.decodingLoopElapsed = decodingLoopElapsed
        self.decodingWindowingElapsed = decodingWindowingElapsed
        self.wordTimestampsElapsed = wordTimestampsElapsed
        self.fullPipelineElapsed = fullPipelineElapsed
        self.realTimeFactor = realTimeFactor
        self.encodingRunCount = encodingRunCount
        self.decodingLoopCount = decodingLoopCount
        self.decodingFallbackCount = decodingFallbackCount
        self.timestampAlignmentRunCount = timestampAlignmentRunCount
        self.inputAudioSeconds = inputAudioSeconds
    }
}

/// One record per aggregated decode window.
///
/// The 660 log carried WhisperKit's decode counters on exactly **1 of 209**
/// published snapshots, because they only exist once `transcribeWithResults`
/// returns while almost every publish window completes earlier from the
/// discovery callback. Diagnosing a decode-level defect from publish-level
/// records is what forced two device cycles, so the decode window gets its own
/// record with everything needed to judge it.
nonisolated struct WhisperAggregatedDecodeWindowSample: Equatable, Sendable {
    let decodeWindowSequence: Int
    let decodeWindowStart: TimeInterval
    let decodeWindowEnd: TimeInterval
    let publishWindowCount: Int
    let promptTokenCount: Int
    let promptContextCharacterCount: Int
    let timestampRulesFilterActive: Bool
    let promptRetryUsed: Bool
    let decodedSegmentCount: Int
    let emptyDecodedSegmentCount: Int
    let discardedOverlapCueCount: Int
    let firstSegmentWordTokenCount: Int
    let publishedRowCount: Int
    let transcriptionElapsed: TimeInterval
    let whisperEncodingRunCount: Int?
    let whisperDecodingLoopCount: Int?
    let whisperDecodingFallbackCount: Int?
    let whisperInputAudioSeconds: TimeInterval?

    init(
        decodeWindowSequence: Int,
        decodeWindowStart: TimeInterval,
        decodeWindowEnd: TimeInterval,
        publishWindowCount: Int,
        promptTokenCount: Int,
        promptContextCharacterCount: Int,
        timestampRulesFilterActive: Bool,
        promptRetryUsed: Bool,
        decodedSegmentCount: Int,
        emptyDecodedSegmentCount: Int,
        discardedOverlapCueCount: Int,
        firstSegmentWordTokenCount: Int,
        publishedRowCount: Int,
        transcriptionElapsed: TimeInterval,
        whisperEncodingRunCount: Int? = nil,
        whisperDecodingLoopCount: Int? = nil,
        whisperDecodingFallbackCount: Int? = nil,
        whisperInputAudioSeconds: TimeInterval? = nil
    ) {
        self.decodeWindowSequence = max(0, decodeWindowSequence)
        self.decodeWindowStart = max(0, decodeWindowStart)
        self.decodeWindowEnd = max(self.decodeWindowStart, decodeWindowEnd)
        self.publishWindowCount = max(0, publishWindowCount)
        self.promptTokenCount = max(0, promptTokenCount)
        self.promptContextCharacterCount = max(0, promptContextCharacterCount)
        self.timestampRulesFilterActive = timestampRulesFilterActive
        self.promptRetryUsed = promptRetryUsed
        self.decodedSegmentCount = max(0, decodedSegmentCount)
        self.emptyDecodedSegmentCount = max(0, emptyDecodedSegmentCount)
        self.discardedOverlapCueCount = max(0, discardedOverlapCueCount)
        self.firstSegmentWordTokenCount = max(0, firstSegmentWordTokenCount)
        self.publishedRowCount = max(0, publishedRowCount)
        self.transcriptionElapsed = max(0, transcriptionElapsed)
        self.whisperEncodingRunCount = whisperEncodingRunCount.map { max(0, $0) }
        self.whisperDecodingLoopCount = whisperDecodingLoopCount.map { max(0, $0) }
        self.whisperDecodingFallbackCount = whisperDecodingFallbackCount.map { max(0, $0) }
        self.whisperInputAudioSeconds = whisperInputAudioSeconds.flatMap {
            $0.isFinite ? max(0, $0) : nil
        }
    }

    var decodeWindowDuration: TimeInterval {
        decodeWindowEnd - decodeWindowStart
    }

    var nonEmptyDecodedSegmentCount: Int {
        max(0, decodedSegmentCount - emptyDecodedSegmentCount)
    }

    /// The one-field verdict. Three forward passes per acoustic window is the
    /// prefill-abort signature; a healthy decode needs tens of them.
    var decoderLoopsPerEncoderWindow: Double? {
        guard let loops = whisperDecodingLoopCount,
              let encoderRuns = whisperEncodingRunCount,
              encoderRuns > 0 else { return nil }
        return Double(loops) / Double(encoderRuns)
    }

    var automationFields: [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "decode_window_sequence": .int(decodeWindowSequence),
            "decode_window_start_sec": .double(decodeWindowStart),
            "decode_window_end_sec": .double(decodeWindowEnd),
            "decode_window_sec": .double(decodeWindowDuration),
            "publish_window_count": .int(publishWindowCount),
            "prompt_token_count": .int(promptTokenCount),
            "prompt_context_char_count": .int(promptContextCharacterCount),
            "timestamp_rules_filter_active": .bool(timestampRulesFilterActive),
            "prompt_retry_used": .bool(promptRetryUsed),
            "decoded_segment_count": .int(decodedSegmentCount),
            "empty_decoded_segment_count": .int(emptyDecodedSegmentCount),
            "nonempty_decoded_segment_count": .int(nonEmptyDecodedSegmentCount),
            "discarded_overlap_cue_count": .int(discardedOverlapCueCount),
            "first_segment_word_token_count": .int(firstSegmentWordTokenCount),
            "published_row_count": .int(publishedRowCount),
            "transcription_elapsed_sec": .double(transcriptionElapsed),
            "status": .string("ok")
        ]
        if let count = whisperEncodingRunCount {
            fields["whisper_encoding_run_count"] = .int(count)
        }
        if let count = whisperDecodingLoopCount {
            fields["whisper_decoding_loop_count"] = .int(count)
        }
        if let count = whisperDecodingFallbackCount {
            fields["whisper_decoding_fallback_count"] = .int(count)
        }
        if let seconds = whisperInputAudioSeconds {
            fields["whisper_input_audio_sec"] = .double(seconds)
            fields["whisper_input_audio_shortfall_sec"] = .double(
                max(0, decodeWindowDuration - seconds)
            )
        }
        if let ratio = decoderLoopsPerEncoderWindow {
            fields["decoder_loops_per_encoder_window"] = .double(ratio)
        }
        return fields
    }
}

/// Emits one `whisper_aggregated_decode_window_completed` record per decode
/// window. Same shape as `STTWindowAccuracyProbe`: a shared instance whose
/// `emit` closure is injectable so the record is testable without an
/// automation log.
nonisolated final class WhisperAggregatedDecodeWindowProbe: @unchecked Sendable {
    static let shared = WhisperAggregatedDecodeWindowProbe()
    static let event = "whisper_aggregated_decode_window_completed"

    private let emit: @Sendable (String, [String: AutomationLogValue]) -> Void

    init(
        emit: @escaping @Sendable (String, [String: AutomationLogValue]) -> Void = { event, fields in
            AutomationLogger.shared.log(event, fields: fields)
        }
    ) {
        self.emit = emit
    }

    @discardableResult
    func record(
        jobID: UUID,
        modelID: String,
        windowStrategy: String,
        sample: WhisperAggregatedDecodeWindowSample
    ) -> WhisperAggregatedDecodeWindowSample {
        var fields = sample.automationFields
        fields["job_id"] = .string(jobID.uuidString)
        fields["model_id"] = .string(modelID)
        fields["window_strategy"] = .string(windowStrategy)
        emit(Self.event, fields)
        return sample
    }
}

nonisolated struct WhisperRecognitionDraftTimelineController {
    private(set) var rows: [WhisperRecognitionDraftRow] = []
    private(set) var generatedThrough: TimeInterval?

    mutating func applyDraftPacket(_ packet: RecognitionDraftSubtitlePacket) -> WhisperRecognitionDraftTimelineSnapshot {
        let incoming = WhisperRecognitionDraftRow(
            id: packet.id,
            start: packet.start,
            end: packet.end,
            text: packet.text,
            speakerID: WhisperRecognitionSpeakerIDMapper.normalizedSpeakerID(packet.speakerID),
            confidence: packet.confidence,
            state: packet.isStable ? .stableDraft : .recognizing,
            sourceWindowID: packet.windowID
        )

        if let index = rows.firstIndex(where: { $0.id == packet.id }) {
            guard rows[index].state != .userEdited else {
                return snapshot(dirtyRanges: [])
            }
            rows[index] = incoming
        } else {
            guard !rows.contains(where: { $0.state == .userEdited && Self.rangesOverlap($0, incoming) }) else {
                return snapshot(dirtyRanges: [])
            }
            rows.removeAll { row in
                row.state != .userEdited
                    && row.sourceWindowID == incoming.sourceWindowID
                    && Self.rangesOverlap(row, incoming)
            }
            rows.append(incoming)
        }
        rows.sort { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            if lhs.end != rhs.end { return lhs.end < rhs.end }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return snapshot(dirtyRanges: [
            WhisperRecognitionDirtyRange(start: incoming.start, end: incoming.end)
        ])
    }

    mutating func applyStableRange(_ packet: RecognitionStableRangePacket) -> WhisperRecognitionDraftTimelineSnapshot {
        generatedThrough = max(generatedThrough ?? 0, packet.generatedThrough)
        rows = rows.map { row in
            let overlapsStableRange = row.end > packet.timeRange.start && row.start < packet.timeRange.end
            guard row.state != .userEdited,
                  overlapsStableRange else {
                return row
            }
            return WhisperRecognitionDraftRow(
                id: row.id,
                start: row.start,
                end: row.end,
                text: row.text,
                speakerID: row.speakerID,
                confidence: row.confidence,
                state: .stableDraft,
                sourceWindowID: row.sourceWindowID
            )
        }
        rows.removeAll { row in
            row.state == .recognizing && row.end <= (generatedThrough ?? 0)
        }
        return snapshot(dirtyRanges: [
            WhisperRecognitionDirtyRange(start: packet.timeRange.start, end: packet.timeRange.end)
        ])
    }

    mutating func markUserEdited(rowID: UUID, text: String) {
        guard let index = rows.firstIndex(where: { $0.id == rowID }) else { return }
        let row = rows[index]
            rows[index] = WhisperRecognitionDraftRow(
                id: row.id,
                start: row.start,
                end: row.end,
                text: text,
                speakerID: row.speakerID,
                confidence: row.confidence,
                state: .userEdited,
                sourceWindowID: row.sourceWindowID
            )
    }

    func finalizedSegments(sourceLabel: String) -> [SubtitleSegment] {
        rows
            .filter { row in
                switch row.state {
                case .stableDraft, .userEdited, .finalized:
                    return !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                case .pending, .recognizing, .failedRange:
                    return false
                }
            }
            .enumerated()
            .map { offset, row in
                SubtitleSegment(
                    index: offset + 1,
                    start: row.start,
                    end: max(row.start + 0.1, row.end),
                    text: row.text,
                    speaker: row.speakerID,
                    source: sourceLabel
                )
            }
    }

    private func snapshot(dirtyRanges: [WhisperRecognitionDirtyRange]) -> WhisperRecognitionDraftTimelineSnapshot {
        WhisperRecognitionDraftTimelineSnapshot(
            rows: rows,
            dirtyRanges: dirtyRanges,
            generatedThrough: generatedThrough
        )
    }

    private static func rangesOverlap(
        _ lhs: WhisperRecognitionDraftRow,
        _ rhs: WhisperRecognitionDraftRow
    ) -> Bool {
        lhs.end > rhs.start && lhs.start < rhs.end
    }
}

nonisolated struct WhisperRecognitionProgressiveDraftCoordinator {
    private(set) var timeline = WhisperRecognitionDraftTimelineController()
    private(set) var activeWindowID: UUID?
    private(set) var completedWindowIDs: Set<UUID> = []
    private var cumulativeWordTimings: [SubtitleWordTiming] = []

    mutating func startWindow(_ window: WhisperRecognitionProgressiveWindow, jobID: UUID) -> RecognitionWindowPacket {
        activeWindowID = window.id
        return RecognitionWindowPacket(
            jobID: jobID,
            windowID: window.id,
            timeRange: window.timeRange,
            stage: .recognizing,
            sequence: window.sequence
        )
    }

    mutating func applyDraftPacket(_ packet: RecognitionDraftSubtitlePacket) -> WhisperRecognitionDraftTimelineSnapshot {
        timeline.applyDraftPacket(packet)
    }

    mutating func applyWordTimings(_ timings: [SubtitleWordTiming]) {
        guard !timings.isEmpty else { return }
        cumulativeWordTimings.append(contentsOf: timings)
        cumulativeWordTimings = Self.normalizedWordTimings(cumulativeWordTimings)
    }

    mutating func markUserEdited(rowID: UUID, text: String) {
        timeline.markUserEdited(rowID: rowID, text: text)
    }

    mutating func completeWindow(
        _ window: WhisperRecognitionProgressiveWindow,
        jobID: UUID
    ) -> WhisperRecognitionDraftTimelineSnapshot {
        completedWindowIDs.insert(window.id)
        if activeWindowID == window.id {
            activeWindowID = nil
        }
        let snapshot = timeline.applyStableRange(RecognitionStableRangePacket(
            jobID: jobID,
            timeRange: window.timeRange,
            generatedThrough: window.timeRange.end,
            sequence: window.sequence
        ))
        return WhisperRecognitionDraftTimelineSnapshot(
            rows: snapshot.rows,
            dirtyRanges: snapshot.dirtyRanges,
            generatedThrough: snapshot.generatedThrough,
            wordTimings: cumulativeWordTimings
        )
    }

    func finalizedSegments(sourceLabel: String) -> [SubtitleSegment] {
        timeline.finalizedSegments(sourceLabel: sourceLabel)
    }

    private static func normalizedWordTimings(
        _ timings: [SubtitleWordTiming]
    ) -> [SubtitleWordTiming] {
        var result: [SubtitleWordTiming] = []
        for timing in timings.sorted(by: wordTimingPrecedes) where result.last != timing {
            result.append(timing)
        }
        return result
    }

    private static func wordTimingPrecedes(
        _ lhs: SubtitleWordTiming,
        _ rhs: SubtitleWordTiming
    ) -> Bool {
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end < rhs.end }
        if lhs.text != rhs.text { return lhs.text < rhs.text }
        return lhs.tokenIDs.lexicographicallyPrecedes(rhs.tokenIDs)
    }
}

nonisolated struct WhisperRecognitionTimingReport: Equatable, Sendable {
    let backendID: WhisperRecognitionBackendID
    let modelID: WhisperRecognitionModelID
    let audioDuration: TimeInterval
    let realTimeFactor: Double
    let fixedStageCost: TimeInterval
    let createdAt: Date
}

nonisolated struct WhisperRecognitionEstimate: Equatable, Sendable {
    let latestEstimate: TimeInterval
    let historyEstimate: TimeInterval
    let estimatedTotalSec: TimeInterval
}

nonisolated struct WhisperRecognitionEstimateStore {
    private(set) var reports: [WhisperRecognitionTimingReport] = []
    let maximumReportCount: Int

    init(maximumReportCount: Int = 100) {
        self.maximumReportCount = max(1, maximumReportCount)
    }

    mutating func record(_ report: WhisperRecognitionTimingReport) {
        reports.append(report)
        if reports.count > maximumReportCount {
            reports.removeFirst(reports.count - maximumReportCount)
        }
    }

    func estimate(
        backendID: WhisperRecognitionBackendID,
        modelID: WhisperRecognitionModelID,
        audioDuration: TimeInterval
    ) -> WhisperRecognitionEstimate? {
        let matching = reports.filter { $0.backendID == backendID && $0.modelID == modelID }
        guard let latest = matching.last else { return nil }
        let latestEstimate = latest.realTimeFactor * audioDuration + latest.fixedStageCost
        let averageRTF = matching.map(\.realTimeFactor).reduce(0, +) / Double(matching.count)
        let averageFixed = matching.map(\.fixedStageCost).reduce(0, +) / Double(matching.count)
        let historyEstimate = averageRTF * audioDuration + averageFixed
        return WhisperRecognitionEstimate(
            latestEstimate: latestEstimate,
            historyEstimate: historyEstimate,
            estimatedTotalSec: 0.5 * latestEstimate + 0.5 * historyEstimate
        )
    }
}

nonisolated struct WhisperRecognitionProgressState: Equatable, Sendable {
    let stage: RecognitionStage
    let fraction: Double
    let isComplete: Bool
}

nonisolated struct WhisperRecognitionProgressController {
    private(set) var state = WhisperRecognitionProgressState(stage: .pending, fraction: 0, isComplete: false)

    mutating func update(
        stage: RecognitionStage,
        completedDuration: TimeInterval,
        totalDuration: TimeInterval,
        assemblySucceeded: Bool = false
    ) -> WhisperRecognitionProgressState {
        let rawFraction: Double
        if assemblySucceeded {
            rawFraction = 1
        } else if totalDuration > 0 {
            rawFraction = min(0.985, max(0, completedDuration / totalDuration))
        } else {
            rawFraction = state.fraction
        }
        let nextFraction = max(state.fraction, rawFraction)
        state = WhisperRecognitionProgressState(
            stage: assemblySucceeded ? .completed : stage,
            fraction: nextFraction,
            isComplete: assemblySucceeded && nextFraction >= 1
        )
        return state
    }
}

nonisolated struct WhisperSubtitlePackagingProfile: Equatable, Codable, Sendable {
    let targetCompactChars: ClosedRange<Int>
    let hardMaxCompactChars: Int
    let hardMaxDurationSec: TimeInterval
    let minDurationSec: TimeInterval
    let maxCPS: Double
    let maxDisplayLines: Int
    let orphanLineMaxChars: Int
    let wordGapBreakSec: TimeInterval
    let minimumCoverageRatio: Double
    let maximumGapP95Sec: TimeInterval
    let naturalBreakMinCompactChars: Int
    let preferredLineBreakSuffixes: [String]
    let mergeMaximumGapSec: TimeInterval
    let mergeStrongTerminalSuffixes: [String]
    let mergeRespectsHardMaxChars: Bool
    let mergeRespectsHardMaxDuration: Bool
    let maximumGapBridgeSec: TimeInterval
    let boundaryLexicon: LanguageBoundaryLexicon?

    /// Generated from the shared AI Subtitle Studio policy snapshot. No
    /// transcript, audio attachment, model adapter, user path or desktop-repo
    /// runtime dependency is bundled in Taption.
    static let koreanInitial: WhisperSubtitlePackagingProfile = {
        precondition(
            SubtitleLearningPolicyLibrary.isValid,
            "Invalid shared subtitle learning policy snapshot"
        )
        return WhisperSubtitlePackagingProfile(
            targetCompactChars: SubtitleLearningPolicyLibrary.targetCompactCharsMin
                ... SubtitleLearningPolicyLibrary.targetCompactCharsMax,
            hardMaxCompactChars: SubtitleLearningPolicyLibrary.hardMaxCompactChars,
            hardMaxDurationSec: SubtitleLearningPolicyLibrary.hardMaxDurationSec,
            minDurationSec: SubtitleLearningPolicyLibrary.minDurationSec,
            maxCPS: SubtitleLearningPolicyLibrary.maxCPS,
            maxDisplayLines: SubtitleLearningPolicyLibrary.maxDisplayLines,
            orphanLineMaxChars: SubtitleLearningPolicyLibrary.orphanLineMaxChars,
            wordGapBreakSec: SubtitleLearningPolicyLibrary.wordGapBreakSec,
            minimumCoverageRatio: SubtitleLearningPolicyLibrary.minimumCoverageRatio,
            maximumGapP95Sec: SubtitleLearningPolicyLibrary.maximumGapP95Sec,
            naturalBreakMinCompactChars: SubtitleLearningPolicyLibrary.naturalBreakMinCompactChars,
            preferredLineBreakSuffixes: SubtitleLearningPolicyLibrary.preferredLineBreakSuffixes,
            mergeMaximumGapSec: SubtitleLearningPolicyLibrary.mergeMaximumGapSec,
            mergeStrongTerminalSuffixes: SubtitleLearningPolicyLibrary.mergeStrongTerminalSuffixes,
            mergeRespectsHardMaxChars: SubtitleLearningPolicyLibrary.mergeRespectsHardMaxChars,
            mergeRespectsHardMaxDuration: SubtitleLearningPolicyLibrary.mergeRespectsHardMaxDuration,
            maximumGapBridgeSec: SubtitleLearningPolicyLibrary.maximumGapBridgeSec,
            boundaryLexicon: (try? LanguageSubtitlePolicyLibrary.resolve(languageTag: "ko-KR"))?
                .boundaryLexicon
        )
    }()

    static let genericInitial = WhisperSubtitlePackagingProfile(
        targetCompactChars: 24...30,
        hardMaxCompactChars: 39,
        hardMaxDurationSec: 3.2,
        minDurationSec: 0.3,
        maxCPS: 10,
        maxDisplayLines: 1,
        orphanLineMaxChars: 6,
        wordGapBreakSec: 0.65,
        minimumCoverageRatio: 0.985,
        maximumGapP95Sec: 0.12,
        naturalBreakMinCompactChars: 14,
        preferredLineBreakSuffixes: [",", "?", "!", "~"],
        mergeMaximumGapSec: 0.65,
        mergeStrongTerminalSuffixes: ["?", "!", "~"],
        mergeRespectsHardMaxChars: true,
        mergeRespectsHardMaxDuration: true,
        maximumGapBridgeSec: 5,
        boundaryLexicon: nil
    )

    static func forLanguageTag(_ languageTag: String?) -> WhisperSubtitlePackagingProfile {
        guard let policy = try? LanguageSubtitlePolicyLibrary.resolve(languageTag: languageTag) else {
            return .genericInitial
        }
        let packaging = policy.packaging
        return WhisperSubtitlePackagingProfile(
            targetCompactChars: packaging.targetCompactCharsMin...packaging.targetCompactCharsMax,
            hardMaxCompactChars: packaging.hardMaxCompactChars,
            hardMaxDurationSec: packaging.hardMaxDurationSec,
            minDurationSec: packaging.minDurationSec,
            maxCPS: packaging.maxCPS,
            maxDisplayLines: packaging.maxDisplayLines,
            orphanLineMaxChars: packaging.orphanLineMaxChars,
            wordGapBreakSec: packaging.wordGapBreakSec,
            minimumCoverageRatio: policy.selection.minimumCoverageRatio,
            maximumGapP95Sec: policy.selection.maximumGapP95Sec,
            naturalBreakMinCompactChars: policy.lineBreak.naturalBreakMinCompactChars,
            preferredLineBreakSuffixes: policy.lineBreak.preferredSuffixes,
            mergeMaximumGapSec: policy.merge.maximumGapSec,
            mergeStrongTerminalSuffixes: policy.merge.strongTerminalSuffixes,
            mergeRespectsHardMaxChars: policy.merge.respectHardMaxChars,
            mergeRespectsHardMaxDuration: policy.merge.respectHardMaxDuration,
            maximumGapBridgeSec: policy.gapBridge.maximumGapSec,
            boundaryLexicon: policy.boundaryLexicon
        )
    }

    static func autoCaptionProfile(
        forLanguageTag languageTag: String?,
        usesLoRA: Bool
    ) -> WhisperSubtitlePackagingProfile {
        guard usesLoRA,
              let policy = try? LanguageSubtitlePolicyLibrary.resolve(languageTag: languageTag),
              policy.languageSpecificLoRAEnabled,
              policy.loraReleaseEligible,
              policy.loraPolicyID != nil else {
            return .genericInitial
        }
        return forLanguageTag(languageTag)
    }
}

nonisolated enum SubtitleDLGapBridgeDirection: String, Equatable, Sendable {
    case extendPreviousEnd = "extend_previous_end"
}

/// Runtime-ready view of the language DL artifact's `timing` payload. The
/// profile is carried with progressive snapshots so these learned values can be
/// applied at the final editor-publication boundary, after aggregation and
/// immediately before the one exact-cut magnet pass.
nonisolated struct SubtitleDLTimingProfile: Equatable, Sendable {
    let profileID: String
    let policyVersion: String
    let sourceSHA256: String
    let hardMaxDurationMinSec: TimeInterval
    let hardMaxDurationSec: TimeInterval
    let minDurationSec: TimeInterval
    let maxCPS: Double
    let wordGapBreakSec: TimeInterval
    let maximumGapBridgeSec: TimeInterval
    let gapBridgeDirection: SubtitleDLGapBridgeDirection
    let allowsSubtitleStartAdjustment: Bool
    let allowsSubtitleEndAdjustment: Bool
    let allowsSubtitleSpacingAdjustment: Bool
    let immutableCutAlignedEdges: Bool

    var isStructurallyValid: Bool {
        !profileID.isEmpty
            && !policyVersion.isEmpty
            && sourceSHA256.count == 64
            && sourceSHA256.allSatisfy(\.isHexDigit)
            && hardMaxDurationMinSec.isFinite
            && hardMaxDurationMinSec > 0
            && hardMaxDurationSec.isFinite
            && hardMaxDurationSec >= hardMaxDurationMinSec
            && minDurationSec.isFinite
            && minDurationSec > 0
            && minDurationSec <= hardMaxDurationSec
            && maxCPS.isFinite
            && maxCPS > 0
            && wordGapBreakSec.isFinite
            && wordGapBreakSec >= 0
            && maximumGapBridgeSec.isFinite
            && maximumGapBridgeSec >= 0
            && (allowsSubtitleStartAdjustment || allowsSubtitleEndAdjustment)
    }

    static func forLanguageTag(_ languageTag: String?) -> SubtitleDLTimingProfile? {
        guard let resolved = try? LanguageSubtitlePolicyLibrary.resolve(languageTag: languageTag),
              resolved.languageSpecificDLEnabled,
              resolved.dlReleaseEligible,
              let profileID = resolved.dlPolicyID,
              let timing = resolved.dlTiming,
              let gapBridgeDirection = SubtitleDLGapBridgeDirection(
                rawValue: resolved.gapBridge.direction
              ) else {
            return nil
        }
        let adjustments = Set(resolved.dlAllowedAdjustments)
        let profile = SubtitleDLTimingProfile(
            profileID: profileID,
            policyVersion: LanguageSubtitlePolicyLibrary.policyVersion,
            sourceSHA256: LanguageSubtitlePolicyLibrary.bundleSHA256,
            hardMaxDurationMinSec: timing.hardMaxDurationMinSec,
            hardMaxDurationSec: timing.hardMaxDurationSec,
            minDurationSec: timing.minDurationSec,
            maxCPS: timing.maxCPS,
            wordGapBreakSec: timing.wordGapBreakSec,
            maximumGapBridgeSec: resolved.gapBridge.maximumGapSec,
            gapBridgeDirection: gapBridgeDirection,
            allowsSubtitleStartAdjustment: adjustments.contains("subtitle_start"),
            allowsSubtitleEndAdjustment: adjustments.contains("subtitle_end"),
            allowsSubtitleSpacingAdjustment: adjustments.contains("subtitle_spacing"),
            immutableCutAlignedEdges: resolved.timingPriority.immutableCutAlignedEdges
        )
        return profile.isStructurallyValid ? profile : nil
    }
}

nonisolated struct LearnedSubtitlePolicyResolution: Equatable, Sendable {
    let requestedLanguageTag: String
    let hintLanguageTag: String
    let detectedLanguageTag: String?
    let effectiveLanguageTag: String
    let languageResolutionSource: String
    let resolvedLanguage: String
    let requestedLoRA: Bool
    let requestedDL: Bool
    let effectiveLoRA: Bool
    let effectiveDL: Bool
    let loraStatus: String
    let dlStatus: String
    let loraProfileID: String?
    let dlProfileID: String?

    static func resolve(
        languageTag: String?,
        requestedLoRA: Bool,
        requestedDL: Bool
    ) -> LearnedSubtitlePolicyResolution {
        let requestedLanguageTag = languageTag ?? ""
        guard let policy = try? LanguageSubtitlePolicyLibrary.resolve(languageTag: languageTag) else {
            return LearnedSubtitlePolicyResolution(
                requestedLanguageTag: requestedLanguageTag,
                hintLanguageTag: requestedLanguageTag,
                detectedLanguageTag: nil,
                effectiveLanguageTag: requestedLanguageTag,
                languageResolutionSource: "legacy",
                resolvedLanguage: "generic",
                requestedLoRA: requestedLoRA,
                requestedDL: requestedDL,
                effectiveLoRA: false,
                effectiveDL: false,
                loraStatus: requestedLoRA ? "policy_unavailable" : "not_requested",
                dlStatus: requestedDL ? "policy_unavailable" : "not_requested",
                loraProfileID: nil,
                dlProfileID: nil
            )
        }

        let loraAvailable = policy.languageSpecificLoRAEnabled
            && policy.loraReleaseEligible
            && policy.loraPolicyID != nil
        let dlProfile = policy.languageSpecificDLEnabled && policy.dlReleaseEligible
            ? SubtitleDLTimingProfile.forLanguageTag(languageTag)
            : nil
        let effectiveLoRA = requestedLoRA && loraAvailable
        let effectiveDL = requestedDL && dlProfile != nil
        return LearnedSubtitlePolicyResolution(
            requestedLanguageTag: requestedLanguageTag,
            hintLanguageTag: requestedLanguageTag,
            detectedLanguageTag: nil,
            effectiveLanguageTag: requestedLanguageTag,
            languageResolutionSource: "legacy",
            resolvedLanguage: policy.resolvedLanguage,
            requestedLoRA: requestedLoRA,
            requestedDL: requestedDL,
            effectiveLoRA: effectiveLoRA,
            effectiveDL: effectiveDL,
            loraStatus: Self.status(
                requested: requestedLoRA,
                configured: policy.loraPolicyID != nil,
                available: loraAvailable,
                releaseEligible: policy.loraReleaseEligible
            ),
            dlStatus: Self.status(
                requested: requestedDL,
                configured: policy.dlPolicyID != nil,
                available: dlProfile != nil,
                releaseEligible: policy.dlReleaseEligible
            ),
            loraProfileID: policy.loraPolicyID,
            dlProfileID: policy.dlPolicyID
        )
    }

    /// Resolves language evidence before evaluating each learned artifact. The
    /// device language is only a decoder hint in Automatic mode; detected speech
    /// wins, while an explicit project language remains a hard pin.
    static func resolve(
        requestedLanguageTag: String?,
        deviceLanguageHint: String,
        detectedLanguageTag: String?,
        languageIsPinned: Bool,
        requestedLoRA: Bool,
        requestedDL: Bool
    ) -> LearnedSubtitlePolicyResolution {
        if !languageIsPinned, detectedLanguageTag == nil {
            return LearnedSubtitlePolicyResolution(
                requestedLanguageTag: requestedLanguageTag ?? "",
                hintLanguageTag: deviceLanguageHint,
                detectedLanguageTag: nil,
                effectiveLanguageTag: "und",
                languageResolutionSource: "detection_pending",
                resolvedLanguage: "generic",
                requestedLoRA: requestedLoRA,
                requestedDL: requestedDL,
                effectiveLoRA: false,
                effectiveDL: false,
                loraStatus: requestedLoRA ? "pending_language_detection" : "not_requested",
                dlStatus: requestedDL ? "pending_language_detection" : "not_requested",
                loraProfileID: nil,
                dlProfileID: nil
            )
        }
        let language = WhisperRecognitionLanguageResolver.effectiveLanguage(
            requestedLocaleIdentifier: requestedLanguageTag,
            hintLocaleIdentifier: deviceLanguageHint,
            detectedLocaleIdentifier: detectedLanguageTag,
            isPinned: languageIsPinned
        )
        let base = resolve(
            languageTag: language.effectiveLocaleIdentifier,
            requestedLoRA: requestedLoRA,
            requestedDL: requestedDL
        )
        return LearnedSubtitlePolicyResolution(
            requestedLanguageTag: requestedLanguageTag ?? "",
            hintLanguageTag: language.hintLocaleIdentifier,
            detectedLanguageTag: language.detectedLocaleIdentifier,
            effectiveLanguageTag: language.effectiveLocaleIdentifier,
            languageResolutionSource: language.source,
            resolvedLanguage: base.resolvedLanguage,
            requestedLoRA: base.requestedLoRA,
            requestedDL: base.requestedDL,
            effectiveLoRA: base.effectiveLoRA,
            effectiveDL: base.effectiveDL,
            loraStatus: base.loraStatus,
            dlStatus: base.dlStatus,
            loraProfileID: base.loraProfileID,
            dlProfileID: base.dlProfileID
        )
    }

    var packagingProfile: WhisperSubtitlePackagingProfile {
        WhisperSubtitlePackagingProfile.autoCaptionProfile(
            forLanguageTag: effectiveLanguageTag,
            usesLoRA: effectiveLoRA
        )
    }

    var dlTimingProfile: SubtitleDLTimingProfile? {
        effectiveDL ? SubtitleDLTimingProfile.forLanguageTag(effectiveLanguageTag) : nil
    }

    private static func status(
        requested: Bool,
        configured: Bool,
        available: Bool,
        releaseEligible: Bool
    ) -> String {
        guard requested else { return "not_requested" }
        guard configured else { return "no_learned_profile" }
        guard releaseEligible else { return "not_release_eligible" }
        return available ? "applied" : "no_learned_profile"
    }
}

nonisolated enum WhisperSubtitleGapBridgePolicy {
    struct ScopeKey: Hashable {
        let jobID: UUID
        let windowID: UUID?
    }

    /// Applies the learned near-contiguous bridge without changing STT text,
    /// identity, order, next-row start, scope or cut. Only the previous row's
    /// end may advance, and it is capped at the next row's start so overlap
    /// remains zero.
    static func bridgedDrafts(
        _ packets: [RecognitionDraftSubtitlePacket],
        exactCutTimes: [TimeInterval] = [],
        profile: WhisperSubtitlePackagingProfile = .koreanInitial
    ) -> [RecognitionDraftSubtitlePacket] {
        guard packets.count > 1 else { return packets }

        let eligibleScopes = nearContiguousScopes(in: packets, profile: profile)
        guard !eligibleScopes.isEmpty else { return packets }

        var bridged = packets
        for index in bridged.indices.dropLast() {
            let nextIndex = bridged.index(after: index)
            let left = bridged[index]
            let right = bridged[nextIndex]
            let scope = ScopeKey(jobID: left.jobID, windowID: left.windowID)
            guard eligibleScopes.contains(scope),
                  left.jobID == right.jobID,
                  left.windowID == right.windowID else {
                continue
            }
            let gap = right.start - left.end
            guard gap > 0,
                  gap <= profile.maximumGapBridgeSec else {
                continue
            }
            let crossesExactCut = exactCutTimes.contains { cutTime in
                cutTime >= left.end && cutTime < right.start
            }
            guard !crossesExactCut else { continue }
            bridged[index] = RecognitionDraftSubtitlePacket(
                id: left.id,
                jobID: left.jobID,
                windowID: left.windowID,
                start: left.start,
                end: right.start,
                text: left.text,
                speakerID: left.speakerID,
                confidence: left.confidence,
                isStable: left.isStable,
                sequence: left.sequence
            )
        }
        return bridged
    }

    static func nearContiguousScopes(
        in packets: [RecognitionDraftSubtitlePacket],
        profile: WhisperSubtitlePackagingProfile = .koreanInitial
    ) -> Set<ScopeKey> {
        let grouped = Dictionary(grouping: packets) {
            ScopeKey(jobID: $0.jobID, windowID: $0.windowID)
        }
        return Set(grouped.compactMap { scope, rows in
            isNearContiguous(rows, profile: profile) ? scope : nil
        })
    }

    private static func isNearContiguous(
        _ packets: [RecognitionDraftSubtitlePacket],
        profile: WhisperSubtitlePackagingProfile
    ) -> Bool {
        let ordered = packets.sorted { lhs, rhs in
            lhs.start == rhs.start ? lhs.sequence < rhs.sequence : lhs.start < rhs.start
        }
        guard let first = ordered.first,
              let last = ordered.last,
              ordered.count > 1 else {
            return false
        }
        let span = last.end - first.start
        guard span > 0 else { return false }

        var coveredDuration: TimeInterval = 0
        var gaps: [TimeInterval] = []
        var coveredThrough = first.start
        for row in ordered {
            let start = max(coveredThrough, row.start)
            let end = max(start, row.end)
            coveredDuration += end - start
            if row.start > coveredThrough {
                gaps.append(row.start - coveredThrough)
            }
            coveredThrough = max(coveredThrough, row.end)
        }

        let coverageRatio = coveredDuration / span
        let sortedGaps = gaps.sorted()
        let gapP95: TimeInterval
        if sortedGaps.isEmpty {
            gapP95 = 0
        } else {
            let rank = max(0, Int(ceil(Double(sortedGaps.count) * 0.95)) - 1)
            gapP95 = sortedGaps[min(rank, sortedGaps.count - 1)]
        }
        return coverageRatio >= profile.minimumCoverageRatio
            && gapP95 <= profile.maximumGapP95Sec
    }
}

nonisolated enum WhisperSubtitlePackagingPolicy {
    static func sanitizedDrafts(
        from packets: [RecognitionDraftSubtitlePacket],
        profile: WhisperSubtitlePackagingProfile = .koreanInitial,
        extendsForReadability: Bool = true,
        bridgesShortGapsBeforeFinalization: Bool = true,
        exactCutTimes: [TimeInterval] = [],
        timing: SubtitleTimingRefinementContext = .inactive
    ) -> [RecognitionDraftSubtitlePacket] {
        packagedDrafts(
            from: packets,
            profile: profile,
            extendsForReadability: extendsForReadability,
            bridgesShortGapsBeforeFinalization: bridgesShortGapsBeforeFinalization,
            exactCutTimes: exactCutTimes,
            timing: timing
        ).packets
    }

    /// The same packaging pass, but returning the S2/S3 before-after accounting
    /// alongside the cues.
    ///
    /// `timing` defaults to `.inactive`, which reproduces the pre-S2 pipeline
    /// exactly: no linguistic split points, no snapping, no frame quantization
    /// and an all-zero metrics record. Callers opt in by handing over a context
    /// built from `SubtitleTimingPolicyGate.production`.
    static func packagedDrafts(
        from packets: [RecognitionDraftSubtitlePacket],
        profile: WhisperSubtitlePackagingProfile = .koreanInitial,
        extendsForReadability: Bool = true,
        bridgesShortGapsBeforeFinalization: Bool = true,
        exactCutTimes: [TimeInterval] = [],
        timing: SubtitleTimingRefinementContext = .inactive
    ) -> SubtitleTimingRefinementResult {
        let orderedPackets = packets.sorted { lhs, rhs in
            if lhs.start == rhs.start {
                return lhs.sequence < rhs.sequence
            }
            return lhs.start < rhs.start
        }

        var metrics = SubtitleTimingRefinementMetrics()
        metrics.inputCueCount = orderedPackets.count

        let mergedPackets = mergeLearnedShortPackets(
            orderedPackets,
            profile: profile,
            nearContiguousScopes: WhisperSubtitleGapBridgePolicy.nearContiguousScopes(
                in: orderedPackets,
                profile: profile
            ),
            exactCutTimes: exactCutTimes
        )
        metrics.mergedAwayCueCount = max(0, orderedPackets.count - mergedPackets.count)

        // S3 ④ — a sentence the decoder emitted twice in a row. This runs on raw
        // cues, after the L1 short-gap merge (which refuses an identical pair as
        // soon as it crosses the gap window, ends on a strong terminal suffix or
        // would double the character budget) and before the splitter, because a
        // long caption whose own text repeats splits into neighbouring chunks
        // that are legitimately identical. `timing.policy` is `.disabled`
        // whenever `AISS_SUBTITLE_TIMING_POLICY` is off, so the whole rule stays
        // under that one switch.
        let deduplicatedPackets = SubtitleTimingRefinementPipeline.mergedIdenticalAdjacentText(
            mergedPackets,
            profile: profile,
            policy: timing.policy,
            languageTag: timing.languageTag,
            exactCutTimes: exactCutTimes,
            metrics: &metrics
        )

        var packaged: [RecognitionDraftSubtitlePacket] = []
        var previousEnd: TimeInterval = 0

        for packet in deduplicatedPackets {
            let normalizedText = normalizedDisplayText(packet.text)
            guard !normalizedText.isEmpty else { continue }

            // S3-L2: sentence/clause boundaries for this caption, in the same
            // word-index space the splitter walks. `.empty` when the policy has
            // L2 off, which restores the pure L1 character-budget split.
            let boundaries = SubtitleLinguisticBoundaryAnalyzer.boundaries(
                inNormalizedText: normalizedText,
                languageTag: timing.languageTag,
                policy: timing.policy
            )
            let chunking = subtitleTextChunks(
                from: normalizedText,
                profile: profile,
                policy: timing.policy,
                boundaries: boundaries
            )
            guard !chunking.chunks.isEmpty else { continue }
            let textChunks = chunking.chunks
            metrics.splitCueCount += max(0, textChunks.count - 1)
            metrics.linguisticSplitCount += chunking.linguisticBreakCount

            var nextStart = max(max(0, packet.start), previousEnd)
            let rawDuration = max(packet.end - max(0, packet.start), profile.minDurationSec * Double(textChunks.count))
            let durations = subtitleDurations(
                for: textChunks,
                rawDuration: rawDuration,
                profile: profile,
                extendsForReadability: extendsForReadability
            )

            for (splitIndex, chunk) in textChunks.enumerated() {
                let duration = durations.indices.contains(splitIndex) ? durations[splitIndex] : profile.minDurationSec
                let resolvedEnd = max(nextStart + profile.minDurationSec, nextStart + duration)
                packaged.append(RecognitionDraftSubtitlePacket(
                    id: splitIndex == 0 ? packet.id : splitID(for: packet.id, splitIndex: splitIndex),
                    jobID: packet.jobID,
                    windowID: packet.windowID,
                    start: nextStart,
                    end: resolvedEnd,
                    text: displayText(for: chunk, profile: profile),
                    speakerID: packet.speakerID,
                    confidence: packet.confidence,
                    isStable: packet.isStable,
                    sequence: splitSequence(base: packet.sequence, splitIndex: splitIndex)
                ))
                nextStart = resolvedEnd
                previousEnd = resolvedEnd
            }
        }

        // Auto Caption keeps the real decoder/word-aligned gap until the one
        // final boundary owner can apply boundary DL, deterministic 50:50 VAD
        // fallback, and the highest-priority exact-cut finalizer. Legacy and
        // standalone packaging callers retain the former bridge by default.
        let bridged = bridgesShortGapsBeforeFinalization
            ? WhisperSubtitleGapBridgePolicy.bridgedDrafts(
                packaged,
                exactCutTimes: exactCutTimes,
                profile: profile
            )
            : packaged
        return SubtitleTimingRefinementPipeline.refined(
            bridged,
            profile: profile,
            context: timing,
            metrics: metrics
        )
    }

    private static func normalizedDisplayText(_ text: String) -> String {
        normalizedWhitespace(
            LanguageSubtitleSymbolPolicy.stripSentenceFinalASCIIPeriods(text)
        )
    }

    private static func normalizedWhitespace(_ text: String) -> String {
        text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func mergeLearnedShortPackets(
        _ packets: [RecognitionDraftSubtitlePacket],
        profile: WhisperSubtitlePackagingProfile,
        nearContiguousScopes: Set<WhisperSubtitleGapBridgePolicy.ScopeKey>,
        exactCutTimes: [TimeInterval]
    ) -> [RecognitionDraftSubtitlePacket] {
        var merged: [RecognitionDraftSubtitlePacket] = []
        for packet in packets {
            let normalizedText = normalizedDisplayText(packet.text)
            guard !normalizedText.isEmpty else { continue }
            let normalizedPacket = RecognitionDraftSubtitlePacket(
                id: packet.id,
                jobID: packet.jobID,
                windowID: packet.windowID,
                start: packet.start,
                end: packet.end,
                text: normalizedText,
                speakerID: packet.speakerID,
                confidence: packet.confidence,
                isStable: packet.isStable,
                sequence: packet.sequence
            )
            let scope = WhisperSubtitleGapBridgePolicy.ScopeKey(
                jobID: normalizedPacket.jobID,
                windowID: normalizedPacket.windowID
            )
            guard let previous = merged.last,
                  canMerge(
                    previous,
                    normalizedPacket,
                    profile: profile,
                    fragmentsOnly: nearContiguousScopes.contains(scope),
                    exactCutTimes: exactCutTimes
                  ) else {
                merged.append(normalizedPacket)
                continue
            }
            let mergedText = previous.text == normalizedPacket.text
                ? previous.text
                : "\(previous.text) \(normalizedPacket.text)"
            merged[merged.count - 1] = RecognitionDraftSubtitlePacket(
                id: previous.id,
                jobID: previous.jobID,
                windowID: previous.windowID,
                start: previous.start,
                end: max(previous.end, normalizedPacket.end),
                text: mergedText,
                speakerID: previous.speakerID,
                confidence: [previous.confidence, normalizedPacket.confidence]
                    .compactMap { $0 }
                    .min(),
                isStable: previous.isStable && normalizedPacket.isStable,
                sequence: previous.sequence
            )
        }
        return merged
    }

    private static func canMerge(
        _ left: RecognitionDraftSubtitlePacket,
        _ right: RecognitionDraftSubtitlePacket,
        profile: WhisperSubtitlePackagingProfile,
        fragmentsOnly: Bool,
        exactCutTimes: [TimeInterval]
    ) -> Bool {
        guard left.jobID == right.jobID,
              left.windowID == right.windowID,
              left.speakerID == right.speakerID,
              !hasStrongTerminalBoundary(left.text, profile: profile) else {
            return false
        }
        let gap = right.start - left.end
        let isDuplicate = left.text == right.text
        let mergeGapLimit = min(
            profile.wordGapBreakSec,
            profile.mergeMaximumGapSec
        )
        guard (gap >= 0 && gap <= mergeGapLimit)
            || (isDuplicate && right.start <= left.end) else {
            return false
        }
        let crossesExactCut = exactCutTimes.contains { cutTime in
            cutTime >= left.end && cutTime <= right.start
        }
        guard !crossesExactCut else { return false }
        let leftCharacters = compactCharacterCount(left.text)
        let rightCharacters = compactCharacterCount(right.text)
        let mergedCharacters = leftCharacters + rightCharacters
        let mergedDuration = max(left.end, right.end) - left.start
        if profile.mergeRespectsHardMaxDuration,
           mergedDuration > profile.hardMaxDurationSec {
            return false
        }

        let hasDurationFragment = (left.end - left.start) < profile.minDurationSec
            || (right.end - right.start) < profile.minDurationSec
        if fragmentsOnly, !isDuplicate, !hasDurationFragment {
            return false
        }
        let hasMicroSide = hasDurationFragment
            || leftCharacters <= max(2, Int(Double(profile.targetCompactChars.upperBound) * 0.45))
            || rightCharacters <= max(2, Int(Double(profile.targetCompactChars.upperBound) * 0.45))
        let characterLimit = hasMicroSide
            ? profile.hardMaxCompactChars
            : profile.targetCompactChars.upperBound
        return !profile.mergeRespectsHardMaxChars
            || mergedCharacters <= characterLimit
    }

    private static func hasStrongTerminalBoundary(
        _ text: String,
        profile: WhisperSubtitlePackagingProfile
    ) -> Bool {
        guard let last = text.last else { return false }
        return profile.mergeStrongTerminalSuffixes.contains(String(last))
    }

    private static func compactCharacterCount(_ text: String) -> Int {
        text.filter { !$0.isWhitespace }.count
    }

    /// Chunks plus how many of the breaks were chosen by S3-L2 rather than by
    /// the L1 character budget, so the probe can report the L2 contribution.
    struct SubtitleTextChunking: Equatable {
        let chunks: [String]
        let linguisticBreakCount: Int
    }

    private static func subtitleTextChunks(
        from text: String,
        profile: WhisperSubtitlePackagingProfile,
        policy: SubtitleTimingPolicy = .disabled,
        boundaries: SubtitleLinguisticBoundarySet = .empty
    ) -> SubtitleTextChunking {
        let lineMultiplier = max(1, profile.maxDisplayLines)
        return splitText(
            text,
            targetRange: (profile.targetCompactChars.lowerBound * lineMultiplier)...(
                profile.targetCompactChars.upperBound * lineMultiplier
            ),
            hardMaximumCharacters: profile.hardMaxCompactChars * lineMultiplier,
            profile: profile,
            policy: policy,
            boundaries: boundaries
        )
    }

    private static func displayText(
        for text: String,
        profile: WhisperSubtitlePackagingProfile
    ) -> String {
        let maximumLineLength = max(1, profile.hardMaxCompactChars)
        let lineLimit = max(1, profile.maxDisplayLines)
        let splitLines = splitText(text, maximumCharacters: maximumLineLength)
        let lines = (0..<min(lineLimit, splitLines.count)).map { splitLines[$0] }
        return rebalanceOrphanLine(lines, profile: profile).joined(separator: "\n")
    }

    private static func splitText(_ text: String, maximumCharacters: Int) -> [String] {
        let normalized = normalizedWhitespace(text)
        guard !normalized.isEmpty else { return [] }

        var chunks: [String] = []
        var current = ""
        for word in normalized.split(separator: " ").map(String.init) {
            if word.count > maximumCharacters {
                if !current.isEmpty {
                    chunks.append(current)
                    current = ""
                }
                chunks.append(contentsOf: splitLongToken(word, maximumCharacters: maximumCharacters))
                continue
            }

            if current.isEmpty {
                current = word
            } else if compactCharacterCount(current) + compactCharacterCount(word) <= maximumCharacters {
                current += " " + word
            } else {
                chunks.append(current)
                current = word
            }
        }

        if !current.isEmpty {
            chunks.append(current)
        }
        return chunks
    }

    /// Learned packaging split: prefer the target range but allow the current
    /// row to grow to the p90 hard ceiling when breaking early would create a
    /// short orphan. This remains deterministic and runs fully on-device.
    ///
    /// S3-L2 adds one more break reason, evaluated *after* the existing learned
    /// suffix rule and *before* the character budget: a sentence or clause
    /// boundary reported by `SubtitleLinguisticBoundaryAnalyzer`. It can only
    /// choose an earlier break point among positions the L1 rules already allow
    /// (no character is moved, no word order changes, the hard maximum still
    /// wins), so the pinned policy contract "preserve_source_text" /
    /// "preserve_source_order" is untouched. With `boundaries == .empty` this
    /// function is byte-identical to its pre-S3 form.
    private static func splitText(
        _ text: String,
        targetRange: ClosedRange<Int>,
        hardMaximumCharacters: Int,
        profile: WhisperSubtitlePackagingProfile,
        policy: SubtitleTimingPolicy = .disabled,
        boundaries: SubtitleLinguisticBoundarySet = .empty
    ) -> SubtitleTextChunking {
        let normalized = normalizedWhitespace(text)
        guard !normalized.isEmpty else {
            return SubtitleTextChunking(chunks: [], linguisticBreakCount: 0)
        }
        let hardMaximum = max(1, hardMaximumCharacters)
        let preferredMaximum = min(hardMaximum, max(1, targetRange.upperBound))
        let preferredMinimum = min(preferredMaximum, max(1, targetRange.lowerBound))

        let words = normalized.split(separator: " ").map(String.init)
        var chunks: [String] = []
        var current = ""
        var linguisticBreakCount = 0
        for (index, word) in words.enumerated() {
            let wordCharacters = compactCharacterCount(word)
            if wordCharacters > hardMaximum {
                if !current.isEmpty {
                    chunks.append(current)
                    current = ""
                }
                chunks.append(contentsOf: splitLongToken(word, maximumCharacters: hardMaximum))
                continue
            }
            guard !current.isEmpty else {
                current = word
                continue
            }
            let remainingCharacters = words[index...]
                .reduce(0) { $0 + compactCharacterCount($1) }
            if compactCharacterCount(current) >= profile.naturalBreakMinCompactChars,
               hasNaturalBreakSuffix(current, profile: profile),
               remainingCharacters > 4 {
                chunks.append(current)
                current = word
                continue
            }
            if policy.usesLinguisticBoundaries,
               remainingCharacters >= policy.linguisticMinimumTailCompactChars,
               let kind = boundaries.kind(afterWordIndex: index - 1),
               compactCharacterCount(current) >= linguisticMinimumLeadCharacters(
                   for: kind,
                   policy: policy
               ) {
                chunks.append(current)
                current = word
                linguisticBreakCount += 1
                continue
            }
            let candidate = current + " " + word
            let candidateCharacters = compactCharacterCount(candidate)
            if candidateCharacters <= preferredMaximum
                || (compactCharacterCount(current) < preferredMinimum && candidateCharacters <= hardMaximum) {
                current = candidate
            } else {
                chunks.append(current)
                current = word
            }
        }
        if !current.isEmpty {
            chunks.append(current)
        }
        return SubtitleTextChunking(
            chunks: chunks,
            linguisticBreakCount: linguisticBreakCount
        )
    }

    private static func linguisticMinimumLeadCharacters(
        for kind: SubtitleLinguisticBoundarySet.Kind,
        policy: SubtitleTimingPolicy
    ) -> Int {
        switch kind {
        case .sentence:
            return policy.sentenceBoundaryMinimumCompactChars
        case .clause:
            return policy.clauseBoundaryMinimumCompactChars
        }
    }

    private static func hasNaturalBreakSuffix(
        _ text: String,
        profile: WhisperSubtitlePackagingProfile
    ) -> Bool {
        let words = text.split(whereSeparator: \Character.isWhitespace).map(String.init)
        if let lexicon = profile.boundaryLexicon, let lastWord = words.last {
            let lastTwoWords = words.suffix(2).joined(separator: " ")
            if lexicon.preferredContext.contains(where: {
                $0.match == "last_two_eojeol" && lastTwoWords.hasSuffix($0.value)
            }) {
                return true
            }
            if lexicon.avoidAfter.contains(where: { entry in
                entry.match == "exact"
                    ? lastWord == entry.value
                    : lastWord.hasSuffix(entry.value)
            }) {
                return false
            }
            if lexicon.preferredAfter.contains(where: { entry in
                entry.match == "exact"
                    ? lastWord == entry.value
                    : lastWord.hasSuffix(entry.value)
            }) {
                return true
            }
        }
        guard let last = text.last else { return false }
        return profile.preferredLineBreakSuffixes.contains(String(last))
    }

    private static func splitLongToken(_ token: String, maximumCharacters: Int) -> [String] {
        guard maximumCharacters > 0 else { return [token] }
        var chunks: [String] = []
        var current = ""
        for character in token {
            if current.count >= maximumCharacters {
                chunks.append(current)
                current = ""
            }
            current.append(character)
        }
        if !current.isEmpty {
            chunks.append(current)
        }
        return chunks
    }

    private static func rebalanceOrphanLine(
        _ lines: [String],
        profile: WhisperSubtitlePackagingProfile
    ) -> [String] {
        guard lines.count == 2,
              lines[1].count <= profile.orphanLineMaxChars,
              lines[0].count > profile.targetCompactChars.lowerBound
        else {
            return lines
        }

        var firstLine = lines[0]
        var secondLine = lines[1]
        while secondLine.count <= profile.orphanLineMaxChars,
              firstLine.count > profile.targetCompactChars.lowerBound,
              secondLine.count < profile.hardMaxCompactChars,
              let character = firstLine.popLast() {
            secondLine.insert(character, at: secondLine.startIndex)
        }
        return [
            firstLine.trimmingCharacters(in: .whitespaces),
            secondLine.trimmingCharacters(in: .whitespaces)
        ].filter { !$0.isEmpty }
    }

    private static func subtitleDurations(
        for chunks: [String],
        rawDuration: TimeInterval,
        profile: WhisperSubtitlePackagingProfile,
        extendsForReadability: Bool = true
    ) -> [TimeInterval] {
        guard !chunks.isEmpty else { return [] }

        let cappedMaximum = profile.hardMaxDurationSec * Double(chunks.count)
        // extendsForReadability=false keeps recognized timing authoritative:
        // rows are floored at minDurationSec but never stretched past the
        // recognized end by the chars-per-second readability target.
        let baseDurations = chunks.map { chunk in
            extendsForReadability
                ? min(
                    profile.hardMaxDurationSec,
                    max(
                        profile.minDurationSec,
                        Double(compactCharacterCount(chunk)) / max(0.1, profile.maxCPS)
                    )
                )
                : profile.minDurationSec
        }
        let baseTotal = baseDurations.reduce(0, +)
        let targetTotal = min(cappedMaximum, max(rawDuration, baseTotal))
        var durations = baseDurations
        var remaining = max(0, targetTotal - baseTotal)

        while remaining > 0.0001 {
            var distributed = false
            for index in durations.indices where remaining > 0.0001 {
                let capacity = max(0, profile.hardMaxDurationSec - durations[index])
                guard capacity > 0 else { continue }
                let increment = min(capacity, remaining / Double(chunks.count))
                durations[index] += increment
                remaining -= increment
                distributed = true
            }
            if !distributed { break }
        }

        return durations
    }

    private static func splitID(for id: UUID, splitIndex: Int) -> UUID {
        let source = "\(id.uuidString)#\(splitIndex)"
        let digest = SHA256.hash(data: Data(source.utf8))
        let bytes = Array(digest.prefix(16))
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5],
            bytes[6], bytes[7],
            bytes[8], bytes[9],
            bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    private static func splitSequence(base: Int, splitIndex: Int) -> Int {
        guard splitIndex > 0 else { return base }
        let multiplier = 1_000
        if base <= (Int.max - splitIndex) / multiplier {
            return base * multiplier + splitIndex
        }
        return base + splitIndex
    }
}

nonisolated struct WhisperDesktopProfilePackManifest: Equatable, Sendable {
    let schemaVersion: Int
    let sourceVersion: String
    let checksum: String
    let entries: [String]
}

nonisolated struct WhisperDesktopProfileBridgeValidation: Equatable, Sendable {
    let isValid: Bool
    let failures: [String]
}

nonisolated enum WhisperDesktopProfileBridge {
    static func validate(manifest: WhisperDesktopProfilePackManifest) -> WhisperDesktopProfileBridgeValidation {
        var failures: [String] = []
        let normalizedEntries = manifest.entries.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if manifest.schemaVersion <= 0 {
            failures.append("schema_version")
        }
        if manifest.sourceVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            failures.append("source_version")
        }
        if !WhisperRecognitionModelManifestEntry.isSHA256(
            manifest.checksum.trimmingCharacters(in: .whitespacesAndNewlines)
        ) {
            failures.append("checksum")
        }
        if !normalizedEntries.contains("manifest.json") {
            failures.append("manifest_entry")
        }
        if !normalizedEntries.contains("WhisperSubtitlePackagingProfile.v1.json") {
            failures.append("profile_entry")
        }
        if normalizedEntries.contains(where: { entry in
            let lowercased = entry.lowercased()
            return lowercased.contains("lora") || lowercased.contains("llm")
        }) {
            failures.append("desktop_runtime_entry")
        }
        return WhisperDesktopProfileBridgeValidation(isValid: failures.isEmpty, failures: failures)
    }
}
