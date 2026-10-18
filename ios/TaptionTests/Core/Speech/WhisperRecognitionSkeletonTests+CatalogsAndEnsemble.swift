@preconcurrency import AVFoundation
import Foundation
import TaptionSpeechPolicy
import Testing
import UIKit
@testable import Taption

extension WhisperRecognitionSkeletonTests {
    @Test func backendCatalogKeepsWhisperKitAsPrimaryOfflineCandidate() {
        let primary = WhisperRecognitionBackendCatalog.primary

        #expect(primary.id == .whisperKit)
        #expect(primary.isPrimaryV1Candidate)
        #expect(primary.networkPolicy == .staticResourceDownload)
        #expect(WhisperRecognitionBackendCatalog.v1RuntimeCandidates.contains { $0.id == .whisperKit })
    }

    @Test func backendMicroSpikeReportsCoverCandidatesWithoutPromotingUnprovedAlternatives() throws {
        let reports = WhisperRecognitionBackendSpikeCatalog.reports(
            sameClipProofPath: "/tmp/taption-heydealer-first180s.mp4",
            baselineProofRunID: "20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof"
        )
        let reportIDs = Set(reports.map(\.backendID))
        let descriptorIDs = Set(WhisperRecognitionBackendCatalog.descriptors.map(\.id))
        let whisperKit = try #require(reports.first { $0.backendID == .whisperKit })
        let alternatives = reports.filter { $0.backendID != .whisperKit }

        #expect(reportIDs == descriptorIDs)
        #expect(whisperKit.currentBuildRunnable)
        #expect(whisperKit.releaseCandidateEligible)
        #expect(whisperKit.readiness == .currentPrimaryProofPassed)
        #expect(whisperKit.sameClipProofPath == "/tmp/taption-heydealer-first180s.mp4")
        #expect(whisperKit.baselineProofRunID == "20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof")
        #expect(alternatives.allSatisfy { !$0.currentBuildRunnable })
        #expect(alternatives.allSatisfy { !$0.releaseCandidateEligible })
        #expect(alternatives.allSatisfy { $0.realDeviceProofStatus == "missing_same_clip_device_proof" })
        #expect(WhisperRecognitionBackendSpikeCatalog.releaseCandidateIDs(
            sameClipProofPath: "/tmp/taption-heydealer-first180s.mp4",
            baselineProofRunID: "20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof"
        ) == [.whisperKit])
        _ = try JSONEncoder().encode(reports)
    }

    @Test func modelCatalogEnablesOnlySmallForFirstProof() {
        let enabled = WhisperRecognitionModelCatalog.descriptors.filter(\.isEnabledForFirstProof)

        #expect(enabled.map(\.id) == [.smallMultilingual])
        #expect(WhisperRecognitionModelCatalog.firstProofModel.requiresChecksum)
        #expect(WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: .smallMultilingual))
        #expect(WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: .mediumMultilingual))
        #expect(WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: .largeMultilingual))
        #expect(WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: .largeV3TurboSTT2))
        #expect(WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)?.hasPinnedArtifactManifest == true)
        #expect(WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)?.expectedByteCount == 1_529_654_233)
        #expect(WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)?.pinnedArtifactMatches(
            checksum: "63ada5372665eb271989af35fab8399503fb3487640f6c9aaf3e95b53ffe6aae",
            byteCount: 1_529_654_233
        ) == true)
        #expect(WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)?.pinnedArtifactMatches(
            checksum: String(repeating: "0", count: 64),
            byteCount: 1_529_654_233
        ) == false)
        #expect(WhisperRecognitionModelCatalog.descriptor(for: .largeMultilingual)?.runtimeVariant == "openai_whisper-large-v3-v20240930_626MB")
        #expect(WhisperRecognitionModelCatalog.descriptor(for: .largeV3TurboSTT2)?.runtimeVariant == "openai_whisper-large-v3-v20240930_turbo_632MB")
        #expect(!WhisperRecognitionModelCatalog.primaryDescriptors.contains { $0.id == .largeV3TurboSTT2 })
    }

    @Test func menuStateKeepsFixedSTT2CandidateMetadataOffByDefault() {
        let state = WhisperRecognitionMenuState()
        let candidate = WhisperRecognitionSTT2Candidate.fixed

        #expect(!state.usesSTT2Candidate)
        // Owner 2026-08-04 item 5: the launch default already owns STT1, so the
        // status window mirrors that instead of reading `off`.
        #expect(state.compactEnsembleStatusText == "STT1 on · STT2 off · VAD on")
        #expect(candidate.sourceModelID == "openai/whisper-large-v3-turbo")
        #expect(candidate.sourceModelCardURL == "https://huggingface.co/openai/whisper-large-v3-turbo")
        #expect(candidate.sourceLicense == "mit")
        #expect(candidate.runtimeModelID == .largeV3TurboSTT2)
        #expect(candidate.runtimeVariant == "openai_whisper-large-v3-v20240930_turbo_632MB")
        #expect(candidate.licenseMetadataStatus == "source_license_mit_checked_2026-06-28_release_review_required")
        #expect(candidate.releaseGate == "internal_selective_only")
    }

    @Test func stt2ValidationCandidateFollowsEveryCatalogModel() throws {
        for descriptor in WhisperRecognitionModelCatalog.descriptors {
            let candidate = try #require(
                WhisperRecognitionSTT2Candidate.validation(for: descriptor.id)
            )
            #expect(candidate.runtimeModelID == descriptor.id)
            #expect(candidate.runtimeVariant == descriptor.runtimeVariant)
            #expect(candidate.modelRepository == descriptor.modelRepository)
        }
    }

    @Test func ensemblePlannerBlocksUnsafeModesAndAllowsHighTierSmallPairWithProof() {
        let highProfile = DeviceResourceManager.currentProfile(
            processInfo: WhisperStubProcessInfo(
                physicalMemory: 12_000_000_000,
                processorCount: 10,
                activeProcessorCount: 8,
                lowPowerModeEnabled: false,
                thermalState: .nominal
            ),
            device: WhisperStubDevice(idiom: .pad, systemVersion: "18.0")
        )
        let thermalProfile = DeviceResourceManager.currentProfile(
            processInfo: WhisperStubProcessInfo(
                physicalMemory: 12_000_000_000,
                processorCount: 10,
                activeProcessorCount: 8,
                lowPowerModeEnabled: false,
                thermalState: .critical
            ),
            device: WhisperStubDevice(idiom: .pad, systemVersion: "18.0")
        )

        let fast = WhisperRecognitionEnsemblePlanner.plan(
            qualityMode: .fast,
            profile: highProfile,
            internalBetaEnabled: false,
            benchmarkProofAvailable: false
        )
        let noBeta = WhisperRecognitionEnsemblePlanner.plan(
            qualityMode: .highQuality,
            profile: highProfile,
            internalBetaEnabled: false,
            benchmarkProofAvailable: true
        )
        let thermalBlocked = WhisperRecognitionEnsemblePlanner.plan(
            qualityMode: .highQuality,
            profile: thermalProfile,
            internalBetaEnabled: true,
            benchmarkProofAvailable: true
        )
        let mediumBlocked = WhisperRecognitionEnsemblePlanner.plan(
            qualityMode: .highQuality,
            secondaryModelID: .mediumMultilingual,
            profile: highProfile,
            internalBetaEnabled: true,
            benchmarkProofAvailable: true,
            connectedDeviceResourceProofAvailable: true
        )
        let resourceProofBlocked = WhisperRecognitionEnsemblePlanner.plan(
            qualityMode: .highQuality,
            secondaryModelID: .smallMultilingual,
            profile: highProfile,
            internalBetaEnabled: true,
            benchmarkProofAvailable: true,
            connectedDeviceResourceProofAvailable: false
        )
        let eligible = WhisperRecognitionEnsemblePlanner.plan(
            qualityMode: .highQuality,
            secondaryModelID: .smallMultilingual,
            profile: highProfile,
            batteryLevel: 0.92,
            internalBetaEnabled: true,
            benchmarkProofAvailable: true,
            connectedDeviceResourceProofAvailable: true
        )

        #expect(fast.gateDecision.isAllowed)
        #expect(fast.stt2ModelID == nil)
        #expect(noBeta.gateDecision.reason == "internal_beta_gate")
        #expect(!thermalBlocked.gateDecision.isAllowed)
        #expect(thermalBlocked.gateDecision.reason.hasPrefix("thermal_state"))
        #expect(!mediumBlocked.gateDecision.isAllowed)
        #expect(mediumBlocked.gateDecision.reason == "stt2_model_gate")
        #expect(!resourceProofBlocked.gateDecision.isAllowed)
        #expect(resourceProofBlocked.gateDecision.reason == "connected_device_resource_proof_gate")
        #expect(eligible.gateDecision.isAllowed)
        #expect(eligible.vadEnabled)
        #expect(eligible.gateDecision.staggeredExecution)
        #expect(eligible.gateDecision.laneIndicators.contains {
            $0.lane == .stt2 && $0.status == .queued
        })
    }

    @Test func ensemblePlannerUsesRegionalSTT2OnlyWhenSelectionAcceptedIt() {
        let highProfile = DeviceResourceManager.currentProfile(
            processInfo: WhisperStubProcessInfo(
                physicalMemory: 12_000_000_000,
                processorCount: 10,
                activeProcessorCount: 8,
                lowPowerModeEnabled: false,
                thermalState: .nominal
            ),
            device: WhisperStubDevice(idiom: .pad, systemVersion: "18.0")
        )

        func plan(with selection: WhisperRecognitionSTT2SelectionPlanner.Plan?) -> WhisperRecognitionEnsemblePlan {
            WhisperRecognitionEnsemblePlanner.plan(
                qualityMode: .highQuality,
                secondaryModelID: .smallMultilingual,
                profile: highProfile,
                batteryLevel: 0.92,
                internalBetaEnabled: true,
                benchmarkProofAvailable: true,
                connectedDeviceResourceProofAvailable: true,
                stt2RegionalSelection: selection
            )
        }

        // No regional selection → the existing secondary model is kept.
        #expect(plan(with: nil).stt2ModelID == .smallMultilingual)
        // Fallback (fail-closed) selection → no regional model leaks in.
        let fallback = WhisperRecognitionSTT2SelectionPlanner.Plan(
            choice: .fallback, modelID: "small_multilingual", slotID: "ko_regional", reason: "not_release_candidate"
        )
        #expect(plan(with: fallback).stt2ModelID == .smallMultilingual)
        // Accepted regional selection whose model id is unknown → falls back safely.
        let unknown = WhisperRecognitionSTT2SelectionPlanner.Plan(
            choice: .regional, modelID: "korean_special_unreleased", slotID: "ko_regional", reason: "accepted"
        )
        #expect(plan(with: unknown).stt2ModelID == .smallMultilingual)
        // Accepted regional selection with a valid catalog id → the ensemble uses it.
        let accepted = WhisperRecognitionSTT2SelectionPlanner.Plan(
            choice: .regional, modelID: "medium_multilingual", slotID: "ko_regional", reason: "accepted"
        )
        #expect(plan(with: accepted).stt2ModelID == .mediumMultilingual)
    }

    @Test func ensembleArtifactWriterCreatesRecognitionFilesAndManifest() throws {
        let profile = DeviceResourceManager.currentProfile(
            processInfo: WhisperStubProcessInfo(
                physicalMemory: 12_000_000_000,
                processorCount: 10,
                activeProcessorCount: 8,
                lowPowerModeEnabled: false,
                thermalState: .nominal
            ),
            device: WhisperStubDevice(idiom: .pad, systemVersion: "18.0")
        )
        let plan = WhisperRecognitionEnsemblePlanner.plan(
            qualityMode: .highQuality,
            secondaryModelID: .smallMultilingual,
            profile: profile,
            batteryLevel: 0.75,
            internalBetaEnabled: true,
            benchmarkProofAvailable: true,
            connectedDeviceResourceProofAvailable: true
        )
        let outputDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("taption-ensemble-artifacts-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let rows = [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0,
                end: 2.5,
                text: "first caption",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 3,
                end: 5,
                text: "second caption",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]

        let result = try WhisperRecognitionEnsembleArtifactWriter.write(
            input: WhisperRecognitionEnsembleArtifactInput(
                plan: plan,
                stt1Rows: rows,
                stt2Rows: rows,
                vadRanges: [RecognitionTimeRange(start: 0, end: 5)],
                finalRows: rows,
                selectedSources: [.stt1, .merged],
                mediaDuration: 180,
                batteryLevelAtStart: 0.75,
                thermalStateAtStart: "nominal",
                memoryBytesPeakSTT1: 220_000_000,
                memoryBytesPeakSTT2: 240_000_000,
                stt1ElapsedSeconds: 12,
                stt2ElapsedSeconds: 14,
                vadElapsedSeconds: 1.2
            ),
            projectDirectory: outputDirectory
        )

        #expect(FileManager.default.fileExists(atPath: result.stt1SRTURL.path))
        #expect(FileManager.default.fileExists(atPath: result.stt2SRTURL.path))
        #expect(FileManager.default.fileExists(atPath: result.vadJSONURL.path))
        #expect(FileManager.default.fileExists(atPath: result.finalSRTURL.path))
        #expect(FileManager.default.fileExists(atPath: result.manifestURL.path))
        #expect(try String(contentsOf: result.finalSRTURL, encoding: .utf8).contains("00:00:03,000 --> 00:00:05,000"))
        let decoded = try JSONDecoder().decode(
            WhisperRecognitionEnsembleArtifactManifest.self,
            from: Data(contentsOf: result.manifestURL)
        )
        #expect(decoded.ensembleEnabled)
        #expect(decoded.staggeredExecution)
        #expect(decoded.selectedSourceCounts["MERGED"] == 1)
        #expect(decoded.checksums.keys.sorted() == ["STT1.srt", "STT2.srt", "VAD.json", "final_assembled.srt"])
    }

    @Test func rawRecognitionSnapshotsUseSafeVideoStemAndReplaceAtomically() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("taption-raw-stt-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory) }
        let mediaURL = URL(fileURLWithPath: "/tmp/camera:take?.mp4")
        let stt1 = WhisperRecognitionDraftRow(
            id: UUID(),
            start: 1.001,
            end: 2.002,
            text: "STT1 baseline",
            state: .stableDraft,
            sourceWindowID: UUID()
        )
        let stt2 = WhisperRecognitionDraftRow(
            id: UUID(),
            start: 3.003,
            end: 4.004,
            text: "STT2 candidate",
            state: .stableDraft,
            sourceWindowID: UUID()
        )

        let first = try WhisperRecognitionRawSnapshotWriter.write(
            stt1Rows: [stt1],
            stt2Rows: [stt2],
            mediaURL: mediaURL,
            projectDirectory: projectDirectory
        )
        #expect(first.stt1URL.lastPathComponent == "camera_take__stt1.srt")
        #expect(first.stt2URL.lastPathComponent == "camera_take__stt2.srt")
        #expect(try String(contentsOf: first.stt1URL, encoding: .utf8).contains("00:00:01,001 --> 00:00:02,002"))
        #expect(try String(contentsOf: first.stt1URL, encoding: .utf8).contains("STT1 baseline"))
        #expect(try String(contentsOf: first.stt2URL, encoding: .utf8).contains("STT2 candidate"))

        let replacement = try WhisperRecognitionRawSnapshotWriter.write(
            stt1Rows: [stt1],
            stt2Rows: [],
            mediaURL: mediaURL,
            projectDirectory: projectDirectory
        )
        #expect(try String(contentsOf: replacement.stt2URL, encoding: .utf8).isEmpty)
        #expect(FileManager.default.fileExists(atPath: replacement.stt1URL.path))

        let photoNamed = try WhisperRecognitionRawSnapshotWriter.write(
            stt1Rows: [stt1],
            stt2Rows: [],
            mediaURL: URL(string: "taption-photos://selected-video/current")!,
            mediaDisplayName: "Photos Clip 01.mp4",
            projectDirectory: projectDirectory
        )
        #expect(photoNamed.stt1URL.lastPathComponent == "Photos Clip 01_stt1.srt")

        let extremeTime = WhisperRecognitionDraftRow(
            id: UUID(),
            start: Double.greatestFiniteMagnitude,
            end: Double.greatestFiniteMagnitude,
            text: "extreme timestamp",
            state: .stableDraft,
            sourceWindowID: nil
        )
        _ = try WhisperRecognitionRawSnapshotWriter.write(
            stt1Rows: [extremeTime],
            stt2Rows: [],
            mediaURL: mediaURL,
            projectDirectory: projectDirectory
        )
    }

    @Test func ensembleAssemblyPolicyUsesAlignedSTT2InsideVADOnly() {
        let rowID = UUID()
        let windowID = UUID()
        let stt1Rows = [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 1,
                end: 3,
                text: "stt one text",
                state: .stableDraft,
                sourceWindowID: windowID
            )
        ]
        let stt2Rows = [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 1.04,
                end: 2.96,
                text: "stt two text",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]

        let result = WhisperRecognitionEnsembleAssemblyPolicy.assemble(
            stt1Rows: stt1Rows,
            stt2Rows: stt2Rows,
            vadRanges: [RecognitionTimeRange(start: 0.8, end: 3.2)]
        )

        #expect(result.finalRows.count == 1)
        #expect(result.finalRows.first?.id == rowID)
        #expect(result.finalRows.first?.text == "stt two text")
        #expect(result.finalRows.first?.state == .finalized)
        #expect(result.selectedSources == [.stt2])
        #expect(result.stt2VADAlignmentStatus == "ok")
        #expect(result.stt2VADAlignmentMaxErrorSeconds <= WhisperRecognitionEnsembleAssemblyPolicy.maxSTT2VADAlignmentErrorSeconds)
        #expect(result.stt2SelectedSourceRatio == 1)
    }

    @Test func ensembleAssemblyPolicyTreatsSortedAndUnsortedVADRangesEquivalently() {
        let rowID = UUID()
        let windowID = UUID()
        let stt1Rows = [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 10,
                end: 12,
                text: "stt one timed text",
                state: .stableDraft,
                sourceWindowID: windowID
            )
        ]
        let stt2Rows = [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 10.04,
                end: 11.96,
                text: "aligned candidate",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]

        let sorted = WhisperRecognitionEnsembleAssemblyPolicy.assemble(
            stt1Rows: stt1Rows,
            stt2Rows: stt2Rows,
            vadRanges: [
                RecognitionTimeRange(start: 0, end: 2),
                RecognitionTimeRange(start: 9.8, end: 12.2),
                RecognitionTimeRange(start: 20, end: 22)
            ]
        )
        let unsorted = WhisperRecognitionEnsembleAssemblyPolicy.assemble(
            stt1Rows: stt1Rows,
            stt2Rows: stt2Rows,
            vadRanges: [
                RecognitionTimeRange(start: 20, end: 22),
                RecognitionTimeRange(start: 9.8, end: 12.2),
                RecognitionTimeRange(start: 0, end: 2)
            ]
        )

        #expect(sorted == unsorted)
        #expect(unsorted.finalRows.first?.text == "aligned candidate")
        #expect(unsorted.selectedSources == [.stt2])
    }

    @Test func ensembleAssemblyPolicyFallsBackToSTT1WhenSTT2RowsAreTimeDisjoint() {
        let rowID = UUID()
        let windowID = UUID()
        let stt1Rows = [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 10,
                end: 12,
                text: "stt one timed text",
                state: .stableDraft,
                sourceWindowID: windowID
            )
        ]
        let stt2Rows = [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0,
                end: 2,
                text: "old unrelated row",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 12.2,
                end: 14,
                text: "future unrelated row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]

        let result = WhisperRecognitionEnsembleAssemblyPolicy.assemble(
            stt1Rows: stt1Rows,
            stt2Rows: stt2Rows,
            vadRanges: [RecognitionTimeRange(start: 9.8, end: 12.2)]
        )

        #expect(result.finalRows.count == 1)
        #expect(result.finalRows.first?.id == rowID)
        #expect(result.finalRows.first?.text == "stt one timed text")
        #expect(result.selectedSources == [.stt1])
        #expect(result.stt2SelectedSourceRatio == 0)
    }

    @Test func ensembleAssemblyPolicySkipsDisjointSTT2RowsAndStillSelectsAlignedCandidate() {
        let rowID = UUID()
        let windowID = UUID()
        let stt1Rows = [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 10,
                end: 12,
                text: "stt one timed text",
                state: .stableDraft,
                sourceWindowID: windowID
            )
        ]
        let stt2Rows = [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0,
                end: 2,
                text: "old unrelated row",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 10.04,
                end: 11.96,
                text: "aligned candidate",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 12.2,
                end: 14,
                text: "future unrelated row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]

        let result = WhisperRecognitionEnsembleAssemblyPolicy.assemble(
            stt1Rows: stt1Rows,
            stt2Rows: stt2Rows,
            vadRanges: [
                RecognitionTimeRange(start: 20, end: 22),
                RecognitionTimeRange(start: 9.8, end: 12.2),
                RecognitionTimeRange(start: 14, end: 14),
                RecognitionTimeRange(start: 0, end: 2)
            ]
        )

        #expect(result.finalRows.count == 1)
        #expect(result.finalRows.first?.id == rowID)
        #expect(result.finalRows.first?.text == "aligned candidate")
        #expect(result.selectedSources == [.stt2])
        #expect(result.stt2SelectedSourceRatio == 1)
    }

    @Test func ensembleAssemblyPolicyIgnoresZeroLengthVADRanges() {
        let rowID = UUID()
        let windowID = UUID()
        let stt1Rows = [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 10,
                end: 12,
                text: "stt one timed text",
                state: .stableDraft,
                sourceWindowID: windowID
            )
        ]
        let stt2Rows = [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 10.04,
                end: 11.96,
                text: "aligned candidate",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]

        let validOnly = WhisperRecognitionEnsembleAssemblyPolicy.assemble(
            stt1Rows: stt1Rows,
            stt2Rows: stt2Rows,
            vadRanges: [RecognitionTimeRange(start: 9.8, end: 12.2)]
        )
        let withZeroLength = WhisperRecognitionEnsembleAssemblyPolicy.assemble(
            stt1Rows: stt1Rows,
            stt2Rows: stt2Rows,
            vadRanges: [
                RecognitionTimeRange(start: 14, end: 14),
                RecognitionTimeRange(start: 9.8, end: 12.2)
            ]
        )

        #expect(validOnly == withZeroLength)
        #expect(withZeroLength.finalRows.first?.text == "aligned candidate")
        #expect(withZeroLength.selectedSources == [.stt2])
    }

    @Test func ensembleAssemblyPolicyProtectsUserEditsAndRejectsMisalignedSTT2() {
        let edited = WhisperRecognitionDraftRow(
            id: UUID(),
            start: 0,
            end: 2,
            text: "owner edit",
            state: .userEdited,
            sourceWindowID: UUID()
        )
        let stable = WhisperRecognitionDraftRow(
            id: UUID(),
            start: 3,
            end: 5,
            text: "stable stt1",
            state: .stableDraft,
            sourceWindowID: UUID()
        )
        let stt2Rows = [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0.02,
                end: 1.98,
                text: "must not overwrite edit",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 3.5,
                end: 5.5,
                text: "too far away",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]

        let result = WhisperRecognitionEnsembleAssemblyPolicy.assemble(
            stt1Rows: [edited, stable],
            stt2Rows: stt2Rows,
            vadRanges: [
                RecognitionTimeRange(start: 0, end: 2),
                RecognitionTimeRange(start: 3, end: 5)
            ]
        )

        #expect(result.finalRows.map(\.text) == ["owner edit", "stable stt1"])
        #expect(result.selectedSources == [.userEdited, .stt1])
        #expect(result.stt2VADAlignmentStatus == "ok")
        #expect(result.stt2VADAlignmentMaxErrorSeconds == 0)
        #expect(result.stt2SelectedSourceRatio == 0)
    }
}
