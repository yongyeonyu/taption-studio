@preconcurrency import AVFoundation
import Foundation
import TaptionSubtitlePolicy
import Testing
import UIKit
@testable import Taption

struct WhisperRecognitionSkeletonTests {
    @Test func modelExpansionGateRequiresMediumManifestDownloadProofAndSmallProofForLarge() throws {
        let checksum = String(repeating: "a", count: 64)
        let manifest = WhisperRecognitionModelManifest(
            schemaVersion: 1,
            issuer: "Taption",
            manifestID: "medium-manifest-v1",
            generatedAt: Date(timeIntervalSince1970: 1_000),
            entries: [
                WhisperRecognitionModelManifestEntry(
                    modelID: .mediumMultilingual,
                    runtimeVariant: "openai_whisper-medium",
                    modelRepository: "argmaxinc/whisperkit-coreml",
                    checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
                    expectedChecksum: checksum,
                    expectedByteCount: 4096,
                    archiveFilename: "openai_whisper-medium.taptionmodel",
                    downloadPath: "whisper/medium/openai_whisper-medium.taptionmodel",
                    downloadsExecutableCode: false
                )
            ]
        )
        let downloadProof = WhisperRecognitionModelDownloadProof(
            modelID: .mediumMultilingual,
            manifestID: manifest.manifestID,
            expectedChecksum: checksum,
            actualChecksum: checksum,
            expectedByteCount: 4096,
            actualByteCount: 4096,
            downloadedFromTaptionManifest: true,
            downloadRetryCount: 1,
            downloadDurationSeconds: 2.5,
            resolvedLocalPath: "/ApplicationSupport/WhisperModels/Medium/openai_whisper-medium"
        )
        let smallProof = WhisperRecognitionSmallPipelineProof(
            modelID: .smallMultilingual,
            sameClipProofPath: "/tmp/taption-heydealer-first180s.mp4",
            baselineProofRunID: "20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof",
            completed: true,
            checksumVerified: true,
            subtitleCount: 65,
            elapsedSeconds: 24.442721962928772
        )

        let missingMedium = WhisperRecognitionModelExpansionGate.decision(for: .mediumMultilingual)
        let mediumWithoutDownload = WhisperRecognitionModelExpansionGate.decision(
            for: .mediumMultilingual,
            manifest: manifest
        )
        let medium = WhisperRecognitionModelExpansionGate.decision(
            for: .mediumMultilingual,
            manifest: manifest,
            downloadProof: downloadProof
        )
        let largeWithoutSmall = WhisperRecognitionModelExpansionGate.decision(for: .largeMultilingual)
        let large = WhisperRecognitionModelExpansionGate.decision(
            for: .largeMultilingual,
            smallProof: smallProof
        )

        #expect(missingMedium.reason == "medium_catalog_manifest_pinned")
        #expect(missingMedium.isDownloadEnabled)
        #expect(!mediumWithoutDownload.isDownloadEnabled)
        #expect(mediumWithoutDownload.reason == "medium_download_proof_missing")
        #expect(medium.isExpansionEligible)
        #expect(medium.isDownloadEnabled)
        #expect(medium.reason == "medium_manifest_checksum_download_proof_passed")
        #expect(medium.requiredProofFields.isEmpty)
        #expect(largeWithoutSmall.reason == "large_requires_small_pipeline_proof")
        #expect(large.isExpansionEligible)
        #expect(!large.isDownloadEnabled)
        #expect(large.reason == "large_small_pipeline_proof_passed_runtime_download_deferred")
        _ = try JSONEncoder().encode([medium, large])
    }

    @Test func modelExpansionGateAcceptsTaptionManifestOnlyWhenChecksumAndByteCountMatch() throws {
        let modelDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionWhisperManifestProof-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: modelDirectory) }
        try FileManager.default.createDirectory(
            at: modelDirectory.appendingPathComponent("TextDecoder.mlmodelc", isDirectory: true),
            withIntermediateDirectories: true
        )
        try Data("decoder".utf8).write(
            to: modelDirectory
                .appendingPathComponent("TextDecoder.mlmodelc", isDirectory: true)
                .appendingPathComponent("model.mil", isDirectory: false)
        )
        try Data("{\"model\":\"medium\"}".utf8).write(
            to: modelDirectory.appendingPathComponent("config.json", isDirectory: false)
        )

        let checksum = try WhisperRecognitionModelChecksum.digest(for: modelDirectory)
        let byteCount = try WhisperRecognitionModelChecksum.byteCount(for: modelDirectory)
        let manifest = WhisperRecognitionModelManifest(
            schemaVersion: 1,
            issuer: "Taption",
            manifestID: "medium-manifest-local-proof-v1",
            generatedAt: Date(timeIntervalSince1970: 3_000),
            entries: [
                WhisperRecognitionModelManifestEntry(
                    modelID: .mediumMultilingual,
                    runtimeVariant: "openai_whisper-medium",
                    modelRepository: "argmaxinc/whisperkit-coreml",
                    checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
                    expectedChecksum: checksum,
                    expectedByteCount: byteCount,
                    archiveFilename: "openai_whisper-medium.taptionmodel",
                    downloadPath: "whisper/medium/openai_whisper-medium.taptionmodel",
                    downloadsExecutableCode: false
                )
            ]
        )
        let acceptedProof = WhisperRecognitionModelDownloadProof(
            modelID: .mediumMultilingual,
            manifestID: manifest.manifestID,
            expectedChecksum: checksum,
            actualChecksum: checksum,
            expectedByteCount: byteCount,
            actualByteCount: byteCount,
            downloadedFromTaptionManifest: true,
            downloadRetryCount: 0,
            downloadDurationSeconds: 0.25,
            resolvedLocalPath: modelDirectory.path
        )
        let byteCountMismatchProof = WhisperRecognitionModelDownloadProof(
            modelID: .mediumMultilingual,
            manifestID: manifest.manifestID,
            expectedChecksum: checksum,
            actualChecksum: checksum,
            expectedByteCount: byteCount,
            actualByteCount: byteCount + 1,
            downloadedFromTaptionManifest: true,
            downloadRetryCount: 0,
            downloadDurationSeconds: 0.25,
            resolvedLocalPath: modelDirectory.path
        )

        let entry = try #require(manifest.entry(for: .mediumMultilingual))
        let acceptedDecision = WhisperRecognitionModelExpansionGate.decision(
            for: .mediumMultilingual,
            manifest: manifest,
            downloadProof: acceptedProof
        )
        let mismatchDecision = WhisperRecognitionModelExpansionGate.decision(
            for: .mediumMultilingual,
            manifest: manifest,
            downloadProof: byteCountMismatchProof
        )

        #expect(manifest.isTaptionControlled)
        #expect(entry.isStructurallyValid)
        #expect(checksum.count == 64)
        #expect(byteCount > 0)
        #expect(acceptedProof.isAccepted)
        #expect(acceptedDecision.isDownloadEnabled)
        #expect(acceptedDecision.reason == "medium_manifest_checksum_download_proof_passed")
        #expect(!byteCountMismatchProof.isAccepted)
        #expect(!mismatchDecision.isDownloadEnabled)
        #expect(mismatchDecision.reason == "medium_download_proof_missing")
    }

    @Test func modelChecksumNormalizesPrivateVarAliasBeforeRelativePathHashing() throws {
        let directoryURL = URL(fileURLWithPath: "/var/mobile/Containers/Data/model", isDirectory: true)
        let fileURL = URL(fileURLWithPath: "/private/var/mobile/Containers/Data/model/TextDecoder.mlmodelc/model.mil")

        #expect(
            try WhisperRecognitionModelChecksum.relativePath(for: fileURL, under: directoryURL)
                == "TextDecoder.mlmodelc/model.mil"
        )
    }

    @Test func speakerIDMapperNormalizesLocalRecognitionIDsToPresentationSlots() {
        #expect(WhisperRecognitionSpeakerIDMapper.normalizedSpeakerID("speaker_00") == "00")
        #expect(WhisperRecognitionSpeakerIDMapper.normalizedSpeakerID("speaker_01") == "01")
        #expect(WhisperRecognitionSpeakerIDMapper.normalizedSpeakerID("spk-2") == "02")
        #expect(WhisperRecognitionSpeakerIDMapper.normalizedSpeakerID("S3") == "02")
        #expect(WhisperRecognitionSpeakerIDMapper.normalizedSpeakerID("speaker_99") == nil)
        #expect(WhisperRecognitionSpeakerIDMapper.normalizedSpeakerID("external-cloud-speaker") == nil)
    }

    @Test func draftTimelineFinalizedSegmentsCarrySpeakerIDsIntoExistingPresentation() {
        var controller = WhisperRecognitionDraftTimelineController()
        _ = controller.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: UUID(),
            windowID: UUID(),
            start: 0,
            end: 2,
            text: "speaker one line",
            speakerID: "speaker_00",
            isStable: true,
            sequence: 1
        ))
        _ = controller.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: UUID(),
            windowID: UUID(),
            start: 2.2,
            end: 4,
            text: "speaker two line",
            speakerID: "speaker_01",
            isStable: true,
            sequence: 2
        ))

        let segments = controller.finalizedSegments(sourceLabel: "Whisper Speaker Proof")

        #expect(segments.map(\.speaker) == ["00", "01"])
        #expect(SpeakerPresentation.slotIfKnown(for: segments[0].speaker)?.shortLabel == "S1")
        #expect(SpeakerPresentation.slotIfKnown(for: segments[1].speaker)?.colorHex == "#75C76B")
    }

    @Test func progressiveSnapshotsCarryCumulativeWordAndTokenEvidence() {
        let jobID = UUID()
        let first = WhisperRecognitionProgressiveWindow(
            id: UUID(),
            timeRange: RecognitionTimeRange(start: 0, end: 2),
            sequence: 1
        )
        let second = WhisperRecognitionProgressiveWindow(
            id: UUID(),
            timeRange: RecognitionTimeRange(start: 2, end: 4),
            sequence: 2
        )
        var coordinator = WhisperRecognitionProgressiveDraftCoordinator()
        _ = coordinator.startWindow(first, jobID: jobID)
        coordinator.applyWordTimings([
            SubtitleWordTiming(
                text: " 첫",
                tokenIDs: [10],
                start: 0.5,
                end: 1,
                probability: 0.9
            )
        ])
        let firstSnapshot = coordinator.completeWindow(first, jobID: jobID)
        _ = coordinator.startWindow(second, jobID: jobID)
        coordinator.applyWordTimings([
            SubtitleWordTiming(
                text: " 번째",
                tokenIDs: [20, 21],
                start: 2.5,
                end: 3,
                probability: 0.8
            )
        ])
        let finalSnapshot = coordinator.completeWindow(second, jobID: jobID)

        #expect(firstSnapshot.wordTimings.map(\.text) == [" 첫"])
        #expect(finalSnapshot.wordTimings.map(\.text) == [" 첫", " 번째"])
        #expect(finalSnapshot.wordTimings.map(\.tokenIDs) == [[10], [20, 21]])
    }

    @Test func subtitlePackagingPreservesRecognitionSpeakerIDAcrossSplitRows() {
        let packet = RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: UUID(),
            windowID: UUID(),
            start: 0,
            end: 6,
            text: "first speaker keeps the same local id when this long sentence is split",
            speakerID: "speaker_00",
            isStable: true,
            sequence: 1
        )

        let packaged = WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: [packet])

        #expect(packaged.count > 1)
        #expect(packaged.allSatisfy { $0.speakerID == "speaker_00" })
    }

    @Test func modelStoreTracksDownloadDeleteAndRedownloadPlan() async {
        let store = WhisperRecognitionModelStore(clock: { Date(timeIntervalSince1970: 10) })
        let modelID = WhisperRecognitionModelID.smallMultilingual

        #expect(await store.record(for: modelID).state == .missing)
        await store.markDownloading(modelID)
        #expect(await store.record(for: modelID).state == .downloading)
        await store.markInstalled(
            modelID,
            localURL: URL(fileURLWithPath: "/tmp/small.mlmodelc"),
            checksum: "abc"
        )
        let installed = await store.record(for: modelID)
        #expect(installed.state == .installed)
        #expect(installed.checksum == "abc")
        #expect(installed.checksumSource == WhisperRecognitionModelChecksumSource.artifactDigest)
        await store.markInstalled(
            modelID,
            localURL: URL(fileURLWithPath: "/tmp/small.mlmodelc"),
            checksum: "abc",
            checksumSource: WhisperRecognitionModelChecksumSource.cachedInstallInfo
        )
        #expect(await store.record(for: modelID).checksumSource == WhisperRecognitionModelChecksumSource.cachedInstallInfo)

        let plan = await store.downloadPlan(for: modelID)
        #expect(plan.requiresChecksumVerification)
        #expect(plan.storesInAppContainer)
        #expect(!plan.downloadsExecutableCode)

        await store.delete(modelID)
        #expect(await store.record(for: modelID).state == .missing)
    }

    @Test func runtimePersistsInstallInfoForLaterChecksumCacheReuse() throws {
        let descriptor = try #require(WhisperRecognitionModelCatalog.descriptor(for: .largeMultilingual))
        let modelFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionWhisperInstallInfo-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent(descriptor.runtimeVariant, isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: modelFolder.deletingLastPathComponent())
        }
        try FileManager.default.createDirectory(at: modelFolder, withIntermediateDirectories: true)
        let checksum = String(repeating: "b", count: 64)

        #expect(
            WhisperKitRecognitionRuntime.reusableInstallInfoChecksum(
                descriptor: descriptor,
                modelFolder: modelFolder
            ) == nil
        )
        let installInfo = WhisperKitRecognitionRuntime.writeInstallInfoForDownloadedModel(
            descriptor: descriptor,
            modelFolder: modelFolder,
            checksum: checksum
        )

        #expect(installInfo.modelID == descriptor.id)
        #expect(installInfo.runtimeVariant == descriptor.runtimeVariant)
        #expect(installInfo.modelRepository == descriptor.modelRepository)
        #expect(installInfo.availableVersion == descriptor.availableVersion)
        #expect(installInfo.checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm)
        #expect(installInfo.checksumSource == WhisperRecognitionModelChecksumSource.artifactDigest)
        #expect(installInfo.installedByteCount == nil)
        #expect(installInfo.localPathTail == modelFolder.lastPathComponent)
        #expect(installInfo.localPathCategory == WhisperRecognitionModelLocalPathCategory.appContainerOther)
        #expect(
            WhisperKitRecognitionRuntime.reusableInstallInfoChecksum(
                descriptor: descriptor,
                modelFolder: modelFolder
            ) == checksum
        )
    }

    @Test func modelInstallInfoDecodesLegacyMetadataWithoutNewFields() throws {
        let payload = """
        {
          "modelID": "small_multilingual",
          "runtimeVariant": "openai_whisper-small",
          "modelRepository": "argmaxinc/whisperkit-coreml",
          "installedVersion": "openai_whisper-small",
          "availableVersion": "openai_whisper-small",
          "checksum": "\(String(repeating: "a", count: 64))",
          "installedAtISO8601": "2026-07-01T00:00:00Z",
          "localPathTail": "openai_whisper-small"
        }
        """

        let installInfo = try JSONDecoder().decode(
            WhisperRecognitionModelInstallInfo.self,
            from: Data(payload.utf8)
        )

        #expect(installInfo.modelID == .smallMultilingual)
        #expect(installInfo.checksumAlgorithm == nil)
        #expect(installInfo.checksumSource == nil)
        #expect(installInfo.installedByteCount == nil)
        #expect(installInfo.localPathCategory == nil)
    }

    @Test func languageResolverUsesRequestedThenSystemThenFallback() {
        let requested = WhisperRecognitionLanguageResolver.resolve(
            requestedLocaleIdentifier: "ko-KR",
            systemLocaleIdentifier: "en-US"
        )
        let system = WhisperRecognitionLanguageResolver.resolve(
            requestedLocaleIdentifier: "  ",
            systemLocaleIdentifier: "ja-JP"
        )
        let fallback = WhisperRecognitionLanguageResolver.resolve(
            requestedLocaleIdentifier: "ru-RU",
            systemLocaleIdentifier: "zz-ZZ"
        )

        #expect(requested.resolvedLocaleIdentifier == "ko-KR")
        #expect(requested.source == "requested")
        #expect(system.resolvedLocaleIdentifier == "ja-JP")
        #expect(system.source == "system")
        #expect(fallback.resolvedLocaleIdentifier == "en-US")
        #expect(fallback.source == "fallback")
    }

    @Test func servicePlanUsesImmutablePacketsAndApplySpeechCommitEntryPoint() throws {
        let service = WhisperRecognitionService()
        let request = WhisperRecognitionRequest(
            mediaURL: URL(fileURLWithPath: "/tmp/heydealer.mp4"),
            recognitionAudioURL: nil,
            duration: 180,
            backendID: .whisperKit,
            modelID: .smallMultilingual,
            requestedLocaleIdentifier: "ko-KR",
            preprocessingMode: .denoisePlusClearVoice
        )

        let plan = try service.makeJobPlan(request: request, systemLocaleIdentifier: "en-US")

        #expect(plan.backend.id == .whisperKit)
        #expect(plan.model.id == .smallMultilingual)
        #expect(plan.language.resolvedLocaleIdentifier == "ko-KR")
        #expect(plan.audioPlan.outputSampleRate == 16_000)
        #expect(!plan.audioPlan.modifiesSourceMedia)
        #expect(!plan.audioPlan.modifiesPlaybackAudio)
        #expect(plan.audioExtractionRequired)
        #expect(plan.firstProofMaximumDuration == 60)
        #expect(plan.emitsImmutablePackets)
        #expect(plan.commitEntryPoint == "applySpeechAutoCaptionSegments")
    }

    @Test func firstThreeMinuteNASMediaSimulationBuildsJobPlanWhenProvided() throws {
        guard let mediaPath = ProcessInfo.processInfo.environment["TAPTION_WHISPER_SIMULATION_MEDIA_PATH"],
              !mediaPath.isEmpty
        else {
            return
        }
        let mediaURL = URL(fileURLWithPath: mediaPath)
        #expect(FileManager.default.fileExists(atPath: mediaURL.path))

        let service = WhisperRecognitionService()
        let request = WhisperRecognitionRequest(
            mediaURL: mediaURL,
            recognitionAudioURL: nil,
            duration: 180,
            backendID: .whisperKit,
            modelID: .smallMultilingual,
            requestedLocaleIdentifier: "ko-KR",
            preprocessingMode: .denoisePlusClearVoice
        )

        let plan = try service.makeJobPlan(request: request, systemLocaleIdentifier: "en-US")

        #expect(request.duration == 180)
        #expect(plan.backend.id == .whisperKit)
        #expect(plan.model.id == .smallMultilingual)
        #expect(plan.model.runtimeVariant == "openai_whisper-small")
        #expect(plan.model.modelRepository == "argmaxinc/whisperkit-coreml")
        #expect(plan.audioExtractionRequired)
        #expect(plan.audioPlan.outputSampleRate == 16_000)
        #expect(plan.audioPlan.channelCount == 1)
        #expect(plan.audioPlan.settings.targetSpeechRMSDBFS == -21)
        #expect(plan.audioPlan.settings.maxGainDB == 9)
        #expect(plan.audioPlan.settings.peakCeilingDBFS == -1)
        #expect(plan.commitEntryPoint == "applySpeechAutoCaptionSegments")
    }

    @Test func firstThreeMinuteNASMediaSimulationBuildsBackendSpikeReportsWhenProvided() throws {
        guard let mediaPath = ProcessInfo.processInfo.environment["TAPTION_WHISPER_SIMULATION_MEDIA_PATH"],
              !mediaPath.isEmpty
        else {
            return
        }
        let mediaURL = URL(fileURLWithPath: mediaPath)
        #expect(FileManager.default.fileExists(atPath: mediaURL.path))

        let reports = WhisperRecognitionBackendSpikeCatalog.reports(
            sameClipProofPath: mediaURL.path,
            baselineProofRunID: "20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof"
        )

        #expect(reports.count == WhisperRecognitionBackendCatalog.descriptors.count)
        #expect(reports.allSatisfy { $0.sameClipProofPath == mediaURL.path })
        #expect(reports.contains { $0.backendID == .appleSpeechAnalyzer && $0.readiness == .requiresOSDeviceSpike })
        #expect(reports.contains { $0.backendID == .appleSFSpeechOnDevice && $0.readiness == .requiresOnDeviceLocaleProof })
        #expect(reports.contains { $0.backendID == .whisperCpp && $0.readiness == .requiresNativeIntegration })
        #expect(reports.contains { $0.backendID == .picovoice && $0.readiness == .requiresCommercialApproval })
    }

    @Test func firstThreeMinuteNASMediaSimulationBuildsEnsemblePlanAndArtifactsWhenProvided() throws {
        guard let mediaPath = ProcessInfo.processInfo.environment["TAPTION_WHISPER_SIMULATION_MEDIA_PATH"],
              !mediaPath.isEmpty
        else {
            return
        }
        let mediaURL = URL(fileURLWithPath: mediaPath)
        #expect(FileManager.default.fileExists(atPath: mediaURL.path))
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
            batteryLevel: 0.88,
            internalBetaEnabled: true,
            benchmarkProofAvailable: true,
            connectedDeviceResourceProofAvailable: true
        )
        let outputDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("taption-heydealer-ensemble-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let rows = [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0,
                end: 4,
                text: "HeyDealer recognition simulation",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]

        let result = try WhisperRecognitionEnsembleArtifactWriter.write(
            input: WhisperRecognitionEnsembleArtifactInput(
                plan: plan,
                stt1Rows: rows,
                stt2Rows: rows,
                vadRanges: [RecognitionTimeRange(start: 0, end: 4)],
                finalRows: rows,
                selectedSources: [.stt1],
                mediaDuration: 180,
                batteryLevelAtStart: 0.88,
                thermalStateAtStart: "nominal",
                memoryBytesPeakSTT1: nil,
                memoryBytesPeakSTT2: nil,
                stt1ElapsedSeconds: nil,
                stt2ElapsedSeconds: nil,
                vadElapsedSeconds: nil
            ),
            projectDirectory: outputDirectory
        )

        #expect(plan.gateDecision.isAllowed)
        #expect(result.recognitionDirectory.lastPathComponent == "Recognition")
        #expect(result.manifest.mediaDuration == 180)
        #expect(try String(contentsOf: result.manifestURL, encoding: .utf8).contains("\"staggeredExecution\""))
        #expect(mediaURL.lastPathComponent == URL(fileURLWithPath: mediaPath).lastPathComponent)
    }

    @Test func firstThreeMinuteNASMediaSimulationBuildsModelExpansionProofWhenProvided() throws {
        guard let mediaPath = ProcessInfo.processInfo.environment["TAPTION_WHISPER_SIMULATION_MEDIA_PATH"],
              !mediaPath.isEmpty
        else {
            return
        }
        let mediaURL = URL(fileURLWithPath: mediaPath)
        #expect(FileManager.default.fileExists(atPath: mediaURL.path))
        let checksum = String(repeating: "b", count: 64)
        let manifest = WhisperRecognitionModelManifest(
            schemaVersion: 1,
            issuer: "Taption",
            manifestID: "medium-manifest-heydealer-v1",
            generatedAt: Date(timeIntervalSince1970: 2_000),
            entries: [
                WhisperRecognitionModelManifestEntry(
                    modelID: .mediumMultilingual,
                    runtimeVariant: "openai_whisper-medium",
                    modelRepository: "argmaxinc/whisperkit-coreml",
                    checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
                    expectedChecksum: checksum,
                    expectedByteCount: 8192,
                    archiveFilename: "openai_whisper-medium.taptionmodel",
                    downloadPath: "whisper/medium/openai_whisper-medium.taptionmodel",
                    downloadsExecutableCode: false
                )
            ]
        )
        let downloadProof = WhisperRecognitionModelDownloadProof(
            modelID: .mediumMultilingual,
            manifestID: manifest.manifestID,
            expectedChecksum: checksum,
            actualChecksum: checksum,
            expectedByteCount: 8192,
            actualByteCount: 8192,
            downloadedFromTaptionManifest: true,
            downloadRetryCount: 1,
            downloadDurationSeconds: 3.25,
            resolvedLocalPath: "/ApplicationSupport/WhisperModels/Medium/openai_whisper-medium"
        )
        let smallProof = WhisperRecognitionSmallPipelineProof(
            modelID: .smallMultilingual,
            sameClipProofPath: mediaURL.path,
            baselineProofRunID: "20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof",
            completed: true,
            checksumVerified: true,
            subtitleCount: 65,
            elapsedSeconds: 24.442721962928772
        )

        let mediumDecision = WhisperRecognitionModelExpansionGate.decision(
            for: .mediumMultilingual,
            manifest: manifest,
            downloadProof: downloadProof,
            smallProof: smallProof
        )
        let largeDecision = WhisperRecognitionModelExpansionGate.decision(
            for: .largeMultilingual,
            smallProof: smallProof
        )

        #expect(mediumDecision.isDownloadEnabled)
        #expect(mediumDecision.reason == "medium_manifest_checksum_download_proof_passed")
        #expect(largeDecision.isExpansionEligible)
        #expect(!largeDecision.isDownloadEnabled)
        #expect(smallProof.sameClipProofPath == mediaURL.path)
        _ = try JSONEncoder().encode([mediumDecision, largeDecision])
    }

    @Test func firstThreeMinuteNASMediaSimulationBuildsSpeakerMappingProofWhenProvided() throws {
        guard let mediaPath = ProcessInfo.processInfo.environment["TAPTION_WHISPER_SIMULATION_MEDIA_PATH"],
              !mediaPath.isEmpty
        else {
            return
        }
        let mediaURL = URL(fileURLWithPath: mediaPath)
        #expect(FileManager.default.fileExists(atPath: mediaURL.path))
        var controller = WhisperRecognitionDraftTimelineController()
        _ = controller.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: UUID(),
            windowID: UUID(),
            start: 0,
            end: 4,
            text: "HeyDealer speaker one",
            speakerID: "speaker_00",
            isStable: true,
            sequence: 1
        ))
        _ = controller.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: UUID(),
            windowID: UUID(),
            start: 4.2,
            end: 8,
            text: "HeyDealer speaker two",
            speakerID: "speaker_01",
            isStable: true,
            sequence: 2
        ))

        let segments = controller.finalizedSegments(sourceLabel: "Whisper Speaker Proof")
        let firstSlot = try #require(SpeakerPresentation.slotIfKnown(for: segments.first?.speaker))
        let secondSlot = try #require(SpeakerPresentation.slotIfKnown(for: segments.last?.speaker))

        #expect(mediaURL.path == mediaPath)
        #expect(segments.count == 2)
        #expect(firstSlot.name == "Speaker 1")
        #expect(secondSlot.name == "Speaker 2")
        #expect(secondSlot.colorHex == "#75C76B")
    }

    @Test func firstThreeMinuteNASMediaSimulationBuildsWindowStrategyPlansWhenProvided() throws {
        guard let mediaPath = ProcessInfo.processInfo.environment["TAPTION_WHISPER_SIMULATION_MEDIA_PATH"],
              !mediaPath.isEmpty
        else {
            return
        }
        let mediaURL = URL(fileURLWithPath: mediaPath)
        #expect(FileManager.default.fileExists(atPath: mediaURL.path))

        let profile = WhisperRecognitionPerformanceProfile.balancedFirstProof
        let whole = WhisperRecognitionProgressivePlanner.plan(
            duration: 180,
            windowDuration: 180,
            performanceProfile: profile,
            windowStrategy: .wholeFile
        )
        let window180 = WhisperRecognitionProgressivePlanner.plan(
            duration: 180,
            windowDuration: 180,
            performanceProfile: profile,
            windowStrategy: .window180Seconds
        )
        let window600 = WhisperRecognitionProgressivePlanner.plan(
            duration: 180,
            windowDuration: 600,
            performanceProfile: profile,
            windowStrategy: .window600Seconds
        )
        let adaptive = WhisperRecognitionProgressivePlanner.plan(
            duration: 180,
            windowDuration: 180,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow
        )

        #expect(whole.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 180)
        ])
        #expect(window180.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 5),
            RecognitionTimeRange(start: 5, end: 180)
        ])
        #expect(window600.windows.map(\.timeRange) == window180.windows.map(\.timeRange))
        #expect(adaptive.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 5),
            RecognitionTimeRange(start: 5, end: 45),
            RecognitionTimeRange(start: 45, end: 90),
            RecognitionTimeRange(start: 90, end: 135),
            RecognitionTimeRange(start: 135, end: 180)
        ])
        #expect(adaptive.windows.count < 7)
        #expect(adaptive.firstStableWindowDuration == 5)
        #expect(adaptive.effectiveWindowDuration == 45)
    }

    @Test func audioPreprocessingAppliesConservativeClearVoiceToTemporaryAudio() async throws {
        let outputDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionWhisperPreprocessing-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        let sourceURL = outputDirectory.appendingPathComponent("synthetic-low-voice.caf")
        try Self.writeSyntheticVoiceFixture(to: sourceURL, amplitude: 0.012)

        let extractor = WhisperRecognitionMediaAudioExtractor()
        let result = try await extractor.extractAudio(
            request: WhisperRecognitionAudioExtractionRequest(
                sourceMediaURL: sourceURL,
                outputDirectory: outputDirectory,
                maximumDuration: 1,
                preprocessingMode: .denoisePlusClearVoice
            )
        )

        #expect(result.rawAudioURL != result.audioURL)
        #expect(result.temporaryAudioURLs.count == 2)
        #expect(FileManager.default.fileExists(atPath: result.rawAudioURL.path))
        #expect(FileManager.default.fileExists(atPath: result.audioURL.path))
        #expect(result.preprocessingMetrics.mode == .denoisePlusClearVoice)
        #expect(result.preprocessingMetrics.denoiseApplied)
        #expect(result.preprocessingMetrics.clearVoiceApplied)
        #expect(result.preprocessingMetrics.appliedGainDB > 0)
        #expect(result.preprocessingMetrics.outputRMSDBFS > result.preprocessingMetrics.inputRMSDBFS)
        #expect(result.preprocessingMetrics.outputPeakDBFS <= result.preprocessingMetrics.peakCeilingDBFS + 0.1)
        #expect(result.preprocessingMetrics.processedAudioChanged)
    }

    @Test func audioExtractorReadsAVMutableCompositionAudioSource() async throws {
        let outputDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionWhisperCompositionAudio-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        let sourceURL = outputDirectory.appendingPathComponent("synthetic-composition-source.caf")
        try Self.writeSyntheticVoiceFixture(to: sourceURL, amplitude: 0.018)

        let asset = AVURLAsset(url: sourceURL)
        let sourceTrack = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let sourceDuration = try await asset.load(.duration)
        let composition = AVMutableComposition()
        let compositionTrack = try #require(
            composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        )
        try compositionTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: sourceDuration),
            of: sourceTrack,
            at: .zero
        )

        let extractor = WhisperRecognitionMediaAudioExtractor()
        let result = try await extractor.extractAudio(
            request: WhisperRecognitionAudioAssetExtractionRequest(
                sourceAsset: composition,
                sourceMediaURL: URL(string: "taption-nle://multisource-composition/test")!,
                outputDirectory: outputDirectory,
                maximumDuration: 1,
                preprocessingMode: .filterOff
            )
        )

        #expect(result.sourceMediaURL.scheme == "taption-nle")
        #expect(result.requestedDuration == 1)
        #expect(result.sourceStartTime == 0)
        #expect(result.outputFileType == "caf")
        #expect(result.outputSampleRate == 16_000)
        #expect(result.channelCount == 1)
        #expect(FileManager.default.fileExists(atPath: result.audioURL.path))
    }

    @Test func firstThreeMinuteNASMediaSimulationExtractsRecognitionAudioWhenProvided() async throws {
        guard let mediaPath = ProcessInfo.processInfo.environment["TAPTION_WHISPER_SIMULATION_MEDIA_PATH"],
              !mediaPath.isEmpty
        else {
            return
        }
        let mediaURL = URL(fileURLWithPath: mediaPath)
        #expect(FileManager.default.fileExists(atPath: mediaURL.path))

        let outputDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionWhisperSimulation-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let extractor = WhisperRecognitionMediaAudioExtractor()
        let result = try await extractor.extractAudio(
            request: WhisperRecognitionAudioExtractionRequest(
                sourceMediaURL: mediaURL,
                outputDirectory: outputDirectory,
                maximumDuration: 180
            )
        )
        let byteCount = try #require(
            FileManager.default.attributesOfItem(atPath: result.audioURL.path)[.size] as? NSNumber
        ).intValue

        #expect(result.requestedDuration == 180)
        #expect(result.sourceStartTime == 0)
        #expect(result.outputFileType == "caf")
        #expect(result.outputSampleRate == 16_000)
        #expect(result.channelCount == 1)
        #expect(result.rawAudioURL != result.audioURL)
        #expect(result.preprocessingMetrics.mode == .denoisePlusClearVoice)
        #expect(result.preprocessingMetrics.denoiseApplied)
        #expect(result.preprocessingMetrics.clearVoiceApplied)
        #expect(result.preprocessingMetrics.outputPeakDBFS <= result.preprocessingMetrics.peakCeilingDBFS + 0.1)
        #expect(byteCount > 0)
    }

    @Test func smallModelRuntimeRehearsalDownloadsLoadsDeletesAndRedownloadsWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["TAPTION_WHISPER_RUNTIME_REHEARSAL"] == "1" else {
            return
        }
        let downloadBase = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionWhisperRuntime-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: downloadBase) }
        let runtime = WhisperKitRecognitionRuntime()

        let firstInstall = try await runtime.downloadSmallModel(downloadBase: downloadBase)
        let firstURL = try #require(firstInstall.localURL)
        #expect(firstInstall.state == .installed)
        #expect(firstInstall.modelID == .smallMultilingual)
        #expect(firstInstall.checksum?.count == 64)
        _ = try await runtime.loadSmallModel(from: firstURL)

        try await runtime.deleteSmallModelArtifact(firstInstall)
        #expect(!FileManager.default.fileExists(atPath: firstURL.path))

        let secondInstall = try await runtime.downloadSmallModel(downloadBase: downloadBase)
        let secondURL = try #require(secondInstall.localURL)
        #expect(secondInstall.state == .installed)
        #expect(secondInstall.modelID == .smallMultilingual)
        #expect(secondInstall.checksum?.count == 64)
        #expect(FileManager.default.fileExists(atPath: secondURL.path))
    }

    @Test func progressiveRuntimeRehearsalPublishesStableWindowsWhenEnabled() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["TAPTION_WHISPER_PROGRESSIVE_RUNTIME_REHEARSAL"] == "1",
              let mediaPath = environment["TAPTION_WHISPER_SIMULATION_MEDIA_PATH"],
              !mediaPath.isEmpty
        else {
            return
        }
        let mediaURL = URL(fileURLWithPath: mediaPath)
        #expect(FileManager.default.fileExists(atPath: mediaURL.path))
        let downloadBase = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionWhisperProgressiveRuntime-\(UUID().uuidString)", isDirectory: true)
        let scratchDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionWhisperProgressiveScratch-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: downloadBase)
            try? FileManager.default.removeItem(at: scratchDirectory)
        }
        let runtime = WhisperKitRecognitionRuntime()
        let install = try await runtime.downloadSmallModel(downloadBase: downloadBase)
        let modelURL = try #require(install.localURL)
        var snapshots: [WhisperRecognitionProgressiveSnapshotPacket] = []

        let stream = await runtime.transcribeSmallModelMediaProgressively(
            mediaURL: mediaURL,
            modelFolder: modelURL,
            scratchDirectory: scratchDirectory,
            duration: 180,
            windowDuration: 180,
            localeIdentifier: "ko-KR",
            decoderLanguageCode: "ko",
            performanceProfile: .balancedFirstProof,
            windowStrategy: .adaptiveWindow
        )
        for try await snapshot in stream {
            snapshots.append(snapshot)
        }

        #expect(snapshots.count == 5)
        #expect(snapshots.map(\.windowRange) == [
            RecognitionTimeRange(start: 0, end: 5),
            RecognitionTimeRange(start: 5, end: 45),
            RecognitionTimeRange(start: 45, end: 90),
            RecognitionTimeRange(start: 90, end: 135),
            RecognitionTimeRange(start: 135, end: 180)
        ])
        #expect(snapshots.last?.windowStrategyID == .adaptiveWindow)
        #expect(snapshots.last?.plannedWindowCount == 5)
        #expect(snapshots.last?.effectiveWindowDuration == 45)
        #expect(snapshots.last?.isFinal == true)
        #expect(snapshots.last?.progress.isComplete == true)
        #expect(snapshots.last?.snapshot.generatedThrough == 180)
        #expect(snapshots.contains { !$0.snapshot.rows.isEmpty })
        #expect(snapshots.allSatisfy { snapshot in
            snapshot.snapshot.rows
                .filter { $0.end <= snapshot.windowRange.end }
                .allSatisfy { $0.state == .stableDraft || $0.state == .userEdited }
        })
    }

    @Test func draftTimelineProtectsUserEditedRowsFromLaterRecognition() {
        let jobID = UUID()
        let windowID = UUID()
        let rowID = UUID()
        var controller = WhisperRecognitionDraftTimelineController()
        let first = RecognitionDraftSubtitlePacket(
            id: rowID,
            jobID: jobID,
            windowID: windowID,
            start: 0,
            end: 1.2,
            text: "first",
            isStable: true,
            sequence: 1
        )
        _ = controller.applyDraftPacket(first)
        controller.markUserEdited(rowID: rowID, text: "edited")
        let later = RecognitionDraftSubtitlePacket(
            id: rowID,
            jobID: jobID,
            windowID: windowID,
            start: 0,
            end: 1.4,
            text: "overwrite",
            isStable: true,
            sequence: 2
        )

        let snapshot = controller.applyDraftPacket(later)

        #expect(snapshot.rows.count == 1)
        #expect(snapshot.rows[0].text == "edited")
        #expect(snapshot.rows[0].state == .userEdited)
        #expect(snapshot.dirtyRanges.isEmpty)
    }

    @Test func draftTimelineSuppressesNewIDPacketsThatOverlapUserEditedRows() {
        let jobID = UUID()
        let windowID = UUID()
        var controller = WhisperRecognitionDraftTimelineController()
        let protectedID = UUID()
        _ = controller.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: protectedID,
            jobID: jobID,
            windowID: windowID,
            start: 10,
            end: 14,
            text: "machine draft",
            isStable: true,
            sequence: 1
        ))
        controller.markUserEdited(rowID: protectedID, text: "owner edit")

        let snapshot = controller.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: jobID,
            windowID: windowID,
            start: 11,
            end: 13,
            text: "new id overwrite",
            isStable: true,
            sequence: 2
        ))

        #expect(snapshot.rows.count == 1)
        #expect(snapshot.rows[0].id == protectedID)
        #expect(snapshot.rows[0].text == "owner edit")
        #expect(snapshot.rows[0].state == .userEdited)
        #expect(snapshot.dirtyRanges.isEmpty)
    }

    @Test func finalizedSegmentsExcludeUnstableRecognizingRows() {
        let jobID = UUID()
        let windowID = UUID()
        var controller = WhisperRecognitionDraftTimelineController()
        _ = controller.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: jobID,
            windowID: windowID,
            start: 0,
            end: 2,
            text: "unstable",
            isStable: false,
            sequence: 1
        ))
        _ = controller.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: jobID,
            windowID: windowID,
            start: 2,
            end: 4,
            text: "stable",
            isStable: true,
            sequence: 2
        ))

        let segments = controller.finalizedSegments(sourceLabel: "WhisperKit")

        #expect(segments.count == 1)
        #expect(segments[0].text == "stable")
    }

    @Test func stableRangeEvictsStaleRecognizingRowsThroughGeneratedMarker() {
        let jobID = UUID()
        let windowID = UUID()
        var controller = WhisperRecognitionDraftTimelineController()
        _ = controller.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: jobID,
            windowID: windowID,
            start: 0,
            end: 4,
            text: "stale",
            isStable: false,
            sequence: 1
        ))
        _ = controller.applyStableRange(RecognitionStableRangePacket(
            jobID: jobID,
            timeRange: RecognitionTimeRange(start: 5, end: 10),
            generatedThrough: 10,
            sequence: 2
        ))

        #expect(controller.rows.isEmpty)
    }

    @Test func progressivePlanSplitsWindowsAndKeepsEditorInteractive() {
        let jobID = UUID()
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 15,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let plan = WhisperRecognitionProgressivePlanner.plan(
            jobID: jobID,
            duration: 75,
            windowDuration: 180,
            performanceProfile: profile,
            windowStrategy: .window180Seconds
        )

        #expect(plan.jobID == jobID)
        #expect(plan.windowStrategyID == .window180Seconds)
        #expect(plan.effectiveWindowDuration == 75)
        #expect(plan.firstStableWindowDuration == 15)
        #expect(plan.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 15),
            RecognitionTimeRange(start: 15, end: 75)
        ])
        #expect(plan.publishMinimumInterval == 0.25)
        #expect(plan.allowsInteractivePlaybackDuringRecognition)
        #expect(plan.protectsUserEditedRows)
    }

    @Test func progressivePlanCoversWindowStrategyCandidates() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 15,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let whole = WhisperRecognitionProgressivePlanner.plan(
            duration: 1_200,
            windowDuration: 180,
            performanceProfile: profile,
            windowStrategy: .wholeFile
        )
        let window180 = WhisperRecognitionProgressivePlanner.plan(
            duration: 1_200,
            windowDuration: 180,
            performanceProfile: profile,
            windowStrategy: .window180Seconds
        )
        let window600 = WhisperRecognitionProgressivePlanner.plan(
            duration: 1_200,
            windowDuration: 600,
            performanceProfile: profile,
            windowStrategy: .window600Seconds
        )
        let adaptive = WhisperRecognitionProgressivePlanner.plan(
            duration: 1_200,
            windowDuration: 180,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow
        )

        #expect(whole.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 1_200)
        ])
        #expect(whole.firstStableWindowDuration == nil)
        #expect(window180.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 15),
            RecognitionTimeRange(start: 15, end: 180),
            RecognitionTimeRange(start: 180, end: 360),
            RecognitionTimeRange(start: 360, end: 540),
            RecognitionTimeRange(start: 540, end: 720),
            RecognitionTimeRange(start: 720, end: 900),
            RecognitionTimeRange(start: 900, end: 1_080),
            RecognitionTimeRange(start: 1_080, end: 1_200)
        ])
        #expect(window600.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 15),
            RecognitionTimeRange(start: 15, end: 600),
            RecognitionTimeRange(start: 600, end: 1_200)
        ])
        #expect(adaptive.windowStrategyID == .adaptiveWindow)
        #expect(adaptive.effectiveWindowDuration == 180)
        #expect(adaptive.windows.prefix(4).map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 15),
            RecognitionTimeRange(start: 15, end: 180),
            RecognitionTimeRange(start: 180, end: 360),
            RecognitionTimeRange(start: 360, end: 540)
        ])
        #expect(adaptive.windows.last?.timeRange == RecognitionTimeRange(start: 1_080, end: 1_200))
        #expect(adaptive.windows.allSatisfy { $0.timeRange.duration <= 180 })
        #expect(WhisperRecognitionWindowStrategyID.normalized("window-180s") == .window180Seconds)
    }

    @Test func adaptiveWindowPublishesFastFirstWindowForShortHighTierMedia() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 3,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 180,
            windowDuration: 180,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow
        )

        #expect(plan.windowStrategyID == .adaptiveWindow)
        #expect(plan.effectiveWindowDuration == 30)
        #expect(plan.firstStableWindowDuration == 3)
        #expect(plan.windows.prefix(4).map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 3),
            RecognitionTimeRange(start: 3, end: 30),
            RecognitionTimeRange(start: 30, end: 60),
            RecognitionTimeRange(start: 60, end: 90)
        ])
        #expect(plan.windows.last?.timeRange == RecognitionTimeRange(start: 150, end: 180))
        #expect(plan.windows.allSatisfy { $0.timeRange.duration <= 30 })
    }

    @Test func adaptiveWindowUsesTinyFirstWindowForSixtySecondHighTierProof() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 60,
            firstStableWindowDuration: 3,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 60,
            windowDuration: 180,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow
        )

        #expect(plan.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 3),
            RecognitionTimeRange(start: 3, end: 30),
            RecognitionTimeRange(start: 30, end: 60)
        ])
        #expect(plan.firstStableWindowDuration == 3)
        #expect(plan.effectiveWindowDuration == 30)
    }

    @Test func vadSpeechRangesDriveProgressiveWindowsAndSkipSilence() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 5,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 120,
            windowDuration: 30,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 10, end: 20),
                RecognitionTimeRange(start: 20.5, end: 25),
                RecognitionTimeRange(start: 70, end: 72)
            ]
        )

        let roundedWindows = plan.windows.map { window in
            RecognitionTimeRange(
                start: (window.timeRange.start * 100).rounded() / 100,
                end: (window.timeRange.end * 100).rounded() / 100
            )
        }

        #expect(plan.effectiveWindowDuration == 30)
        #expect(roundedWindows == [
            RecognitionTimeRange(start: 8.75, end: 26.25),
            RecognitionTimeRange(start: 68.5, end: 73.5)
        ])
        #expect(plan.windows.map(\.sequence) == [1, 2])
    }

    @Test func vadSpeechRangesExpandShortWindowsToFirstStableDuration() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 8,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 60,
            windowDuration: 30,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 0.5),
                RecognitionTimeRange(start: 55.0, end: 55.4)
            ]
        )

        let roundedWindows = plan.windows.map { window in
            RecognitionTimeRange(
                start: (window.timeRange.start * 100).rounded() / 100,
                end: (window.timeRange.end * 100).rounded() / 100
            )
        }

        #expect(roundedWindows == [
            RecognitionTimeRange(start: 0, end: 8),
            RecognitionTimeRange(start: 51.2, end: 59.2)
        ])
    }

    @Test func emptyVADSpeechRangesFallbackToDurationWindowPlan() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 5,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 65,
            windowDuration: 30,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: []
        )

        #expect(plan.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 5),
            RecognitionTimeRange(start: 5, end: 30),
            RecognitionTimeRange(start: 30, end: 60),
            RecognitionTimeRange(start: 60, end: 65)
        ])
    }

    @Test func vadWindowPolicyDefaultMatchesOverlapMerge() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 5,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )
        let ranges = [
            RecognitionTimeRange(start: 10, end: 20),
            RecognitionTimeRange(start: 20.5, end: 25),
            RecognitionTimeRange(start: 70, end: 72)
        ]

        let defaultPlan = WhisperRecognitionProgressivePlanner.plan(
            duration: 120,
            windowDuration: 30,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: ranges
        )
        let explicitPlan = WhisperRecognitionProgressivePlanner.plan(
            duration: 120,
            windowDuration: 30,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: ranges,
            vadWindowPolicy: .overlapMerge
        )

        #expect(defaultPlan.vadWindowPolicy == .overlapMerge)
        #expect(defaultPlan.windows.map(\.timeRange) == explicitPlan.windows.map(\.timeRange))
    }

    @Test func disabledVADWindowPolicyFallsBackToDurationWindowsEvenWhenRangesExist() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 5,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 65,
            windowDuration: 30,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 10, end: 20),
                RecognitionTimeRange(start: 20.5, end: 25),
                RecognitionTimeRange(start: 70, end: 72)
            ],
            vadWindowPolicy: .disabled
        )

        #expect(plan.vadWindowPolicy == .disabled)
        #expect(plan.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 5),
            RecognitionTimeRange(start: 5, end: 30),
            RecognitionTimeRange(start: 30, end: 60),
            RecognitionTimeRange(start: 60, end: 65)
        ])
    }

    @Test func rawVADWindowPolicyUsesUnpaddedUnmergedRanges() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 5,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 120,
            windowDuration: 30,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 10, end: 20),
                RecognitionTimeRange(start: 20.5, end: 25),
                RecognitionTimeRange(start: 70, end: 72)
            ],
            vadWindowPolicy: .raw
        )

        #expect(plan.vadWindowPolicy == .raw)
        #expect(plan.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 10, end: 20),
            RecognitionTimeRange(start: 20.5, end: 25),
            RecognitionTimeRange(start: 70, end: 72)
        ])
    }

    @Test func rawVADWindowPolicyChunksLongRangesWithoutMerging() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 5,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )

        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 120,
            windowDuration: 30,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 10, end: 80),
                RecognitionTimeRange(start: 85, end: 90)
            ],
            vadWindowPolicy: .raw
        )

        #expect(plan.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 10, end: 40),
            RecognitionTimeRange(start: 40, end: 70),
            RecognitionTimeRange(start: 70, end: 80),
            RecognitionTimeRange(start: 85, end: 90)
        ])
    }

    @Test func rawVADWindowPolicyPacksPathologicalFragmentsWithoutPaddingOrDurationFallback() {
        let profile = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 180,
            firstStableWindowDuration: 5,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )
        let ranges = (0..<60).map {
            let start = Double($0) * 5
            return RecognitionTimeRange(start: start, end: start + 1)
        }

        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 300,
            windowDuration: 30,
            performanceProfile: profile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: ranges,
            vadWindowPolicy: .raw
        )

        #expect(plan.vadWindowPolicy == .raw)
        #expect(plan.effectiveWindowDuration == 30)
        #expect(plan.windows.count == 10)
        #expect(plan.windows.count < ranges.count)
        #expect(plan.windows.allSatisfy { $0.timeRange.end - $0.timeRange.start <= plan.effectiveWindowDuration })
        #expect(plan.windows.map(\.sequence) == Array(1...10))
        #expect(plan.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 26),
            RecognitionTimeRange(start: 30, end: 56),
            RecognitionTimeRange(start: 60, end: 86),
            RecognitionTimeRange(start: 90, end: 116),
            RecognitionTimeRange(start: 120, end: 146),
            RecognitionTimeRange(start: 150, end: 176),
            RecognitionTimeRange(start: 180, end: 206),
            RecognitionTimeRange(start: 210, end: 236),
            RecognitionTimeRange(start: 240, end: 266),
            RecognitionTimeRange(start: 270, end: 296)
        ])
    }

    @Test func progressiveCoordinatorStabilizesCompletedWindowOnly() {
        let jobID = UUID()
        let firstWindow = WhisperRecognitionProgressiveWindow(
            id: UUID(),
            timeRange: RecognitionTimeRange(start: 0, end: 30),
            sequence: 1
        )
        let secondWindow = WhisperRecognitionProgressiveWindow(
            id: UUID(),
            timeRange: RecognitionTimeRange(start: 30, end: 60),
            sequence: 2
        )
        var coordinator = WhisperRecognitionProgressiveDraftCoordinator()

        let firstWindowPacket = coordinator.startWindow(firstWindow, jobID: jobID)
        let firstRow = RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: jobID,
            windowID: firstWindow.id,
            start: 1,
            end: 3,
            text: "first window draft",
            isStable: false,
            sequence: 1
        )
        _ = coordinator.applyDraftPacket(firstRow)
        _ = coordinator.startWindow(secondWindow, jobID: jobID)
        let secondRow = RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: jobID,
            windowID: secondWindow.id,
            start: 31,
            end: 33,
            text: "second window draft",
            isStable: false,
            sequence: 2
        )
        _ = coordinator.applyDraftPacket(secondRow)

        let snapshot = coordinator.completeWindow(firstWindow, jobID: jobID)

        #expect(firstWindowPacket.stage == .recognizing)
        #expect(coordinator.completedWindowIDs == Set([firstWindow.id]))
        #expect(snapshot.generatedThrough == 30)
        #expect(snapshot.rows.count == 2)
        #expect(snapshot.rows[0].state == .stableDraft)
        #expect(snapshot.rows[1].state == .recognizing)
        #expect(snapshot.dirtyRanges == [
            WhisperRecognitionDirtyRange(start: 0, end: 30)
        ])
    }

    @Test func progressiveCoordinatorPreservesEditedRowsWhenWindowCompletesAndLateDraftArrives() {
        let jobID = UUID()
        let window = WhisperRecognitionProgressiveWindow(
            id: UUID(),
            timeRange: RecognitionTimeRange(start: 0, end: 30),
            sequence: 1
        )
        let rowID = UUID()
        var coordinator = WhisperRecognitionProgressiveDraftCoordinator()
        _ = coordinator.startWindow(window, jobID: jobID)
        _ = coordinator.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: rowID,
            jobID: jobID,
            windowID: window.id,
            start: 4,
            end: 6,
            text: "machine draft",
            isStable: false,
            sequence: 1
        ))
        coordinator.markUserEdited(rowID: rowID, text: "owner edit")
        let stableSnapshot = coordinator.completeWindow(window, jobID: jobID)
        let lateSnapshot = coordinator.applyDraftPacket(RecognitionDraftSubtitlePacket(
            id: rowID,
            jobID: jobID,
            windowID: window.id,
            start: 4,
            end: 6,
            text: "late overwrite",
            isStable: true,
            sequence: 2
        ))

        #expect(stableSnapshot.rows[0].text == "owner edit")
        #expect(stableSnapshot.rows[0].state == .userEdited)
        #expect(lateSnapshot.rows[0].text == "owner edit")
        #expect(lateSnapshot.rows[0].state == .userEdited)
        #expect(lateSnapshot.dirtyRanges.isEmpty)
    }

    @Test func estimateStoreKeepsMostRecentHundredReports() {
        var store = WhisperRecognitionEstimateStore()
        for index in 0..<101 {
            store.record(WhisperRecognitionTimingReport(
                backendID: .whisperKit,
                modelID: .smallMultilingual,
                audioDuration: 10,
                realTimeFactor: Double(index + 1),
                fixedStageCost: 1,
                createdAt: Date(timeIntervalSince1970: Double(index))
            ))
        }

        let estimate = store.estimate(
            backendID: .whisperKit,
            modelID: .smallMultilingual,
            audioDuration: 2
        )

        #expect(store.reports.count == 100)
        #expect(store.reports.first?.realTimeFactor == 2)
        #expect(estimate?.latestEstimate == 203)
    }

    @Test func progressControllerIsMonotonicAndDoesNotCompleteBeforeAssembly() {
        var controller = WhisperRecognitionProgressController()

        let first = controller.update(stage: .recognizing, completedDuration: 60, totalDuration: 180)
        let regression = controller.update(stage: .recognizing, completedDuration: 30, totalDuration: 180)
        let almost = controller.update(stage: .packaging, completedDuration: 999, totalDuration: 1_000)
        let complete = controller.update(stage: .packaging, completedDuration: 180, totalDuration: 180, assemblySucceeded: true)

        #expect(first.fraction > 0)
        #expect(regression.fraction == first.fraction)
        #expect(almost.fraction < 1)
        #expect(!almost.isComplete)
        #expect(complete.fraction == 1)
        #expect(complete.isComplete)
    }

    @Test func performanceProfileBalancesWhisperSpeedWithEditorResponsiveness() {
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
        let constrainedProfile = DeviceResourceManager.currentProfile(
            processInfo: WhisperStubProcessInfo(
                physicalMemory: 4_000_000_000,
                processorCount: 6,
                activeProcessorCount: 4,
                lowPowerModeEnabled: true,
                thermalState: .serious
            ),
            device: WhisperStubDevice(idiom: .pad, systemVersion: "18.0")
        )

        let high = WhisperRecognitionPerformanceProfile.firstProof(for: highProfile)
        let highSmallLong = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: highProfile,
            modelID: .smallMultilingual,
            duration: 1_200
        )
        let highMediumShort = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: highProfile,
            modelID: .mediumMultilingual,
            duration: 60
        )
        let highMediumLong = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: highProfile,
            modelID: .mediumMultilingual,
            duration: 1_200
        )
        let highLargeLong = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: highProfile,
            modelID: .largeMultilingual,
            duration: 1_200
        )
        let constrained = WhisperRecognitionPerformanceProfile.firstProof(for: constrainedProfile)

        #expect(high.transcriptionWorkerCount == 4)
        #expect(high.stagePublishMinimumInterval == 0.25)
        #expect(high.deviceTier == .high)
        #expect(highSmallLong.transcriptionWorkerCount == 4)
        #expect(highSmallLong.deviceTier == .high)
        #expect(highMediumShort.transcriptionWorkerCount == 4)
        #expect(highMediumShort.deviceTier == .high)
        #expect(highMediumLong.transcriptionWorkerCount == 2)
        #expect(highMediumLong.deviceTier == .medium)
        #expect(highMediumLong.stagePublishMinimumInterval == 0.35)
        #expect(highLargeLong.transcriptionWorkerCount == 4)
        #expect(highLargeLong.deviceTier == .high)
        #expect(highLargeLong.stagePublishMinimumInterval == 0.25)
        #expect(constrained.transcriptionWorkerCount == 1)
        #expect(constrained.stagePublishMinimumInterval == 0.5)
        #expect(high.firstProofClipLimit == 60)
        #expect(high.firstStableWindowDuration == 2)
        #expect(constrained.firstStableWindowDuration == 8)
        #expect(high.keepsPlaybackLaneIndependent)
        #expect(high.batchesDraftSubtitlePublishes)
    }

    @Test func resourceGovernorPrioritizesEveryInteractionAndPressureSignalOverMaximumPerformance() {
        let base = WhisperRecognitionPerformanceProfile(
            deviceTier: .high,
            transcriptionWorkerCount: 4,
            stagePublishMinimumInterval: 0.25,
            firstProofClipLimit: 60,
            firstStableWindowDuration: 8,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: false
        )

        let medium = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .mediumMultilingual,
            playbackActive: true,
            editActive: false
        )
        let large = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .largeMultilingual,
            playbackActive: false,
            editActive: true
        )
        let small = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .smallMultilingual,
            playbackActive: false,
            editActive: true
        )
        let smallPlayback = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .smallMultilingual,
            playbackActive: true,
            editActive: false
        )
        let idleLarge = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .largeMultilingual,
            playbackActive: false,
            editActive: false
        )
        let memoryPressureSmall = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .smallMultilingual,
            playbackActive: false,
            editActive: false,
            memoryPressureStage: "warning"
        )
        let interactiveCriticalLarge = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .largeMultilingual,
            playbackActive: false,
            editActive: true,
            memoryPressureStage: "critical"
        )
        let concurrentMaximum = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .mediumMultilingual,
            playbackActive: true,
            editActive: true,
            memoryPressureStage: "warning",
            prefersMaximumPerformance: true
        )
        let concurrentCritical = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .mediumMultilingual,
            playbackActive: true,
            editActive: true,
            memoryPressureStage: "critical",
            prefersMaximumPerformance: true
        )
        let concurrentNominal = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .mediumMultilingual,
            playbackActive: false,
            editActive: false,
            prefersMaximumPerformance: true
        )
        let thermalMaximum = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .mediumMultilingual,
            playbackActive: false,
            editActive: false,
            thermalState: .fair,
            prefersMaximumPerformance: true
        )
        let lowPowerMaximum = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .mediumMultilingual,
            playbackActive: false,
            editActive: false,
            lowPowerModeEnabled: true,
            prefersMaximumPerformance: true
        )
        let directTouchMaximum = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: base,
            modelID: .mediumMultilingual,
            playbackActive: false,
            editActive: false,
            interactionActive: true,
            prefersMaximumPerformance: true
        )

        #expect(medium.isThrottled)
        #expect(medium.policyID == "interactive_throttle")
        #expect(medium.profile.transcriptionWorkerCount == 1)
        #expect(medium.profile.stagePublishMinimumInterval == 0.45)
        #expect(!medium.profile.batchesDraftSubtitlePublishes)
        #expect(large.isThrottled)
        #expect(large.profile.transcriptionWorkerCount == 1)
        #expect(!large.profile.batchesDraftSubtitlePublishes)
        #expect(small.isThrottled)
        #expect(small.policyID == "interactive_throttle")
        #expect(small.profile.transcriptionWorkerCount == 1)
        #expect(!small.profile.batchesDraftSubtitlePublishes)
        #expect(smallPlayback.isThrottled)
        #expect(smallPlayback.profile.transcriptionWorkerCount == 1)
        #expect(!idleLarge.isThrottled)
        #expect(idleLarge.profile == base)
        #expect(memoryPressureSmall.isThrottled)
        #expect(memoryPressureSmall.policyID == "memory_pressure_throttle")
        #expect(memoryPressureSmall.profile.transcriptionWorkerCount == 1)
        #expect(memoryPressureSmall.profile.stagePublishMinimumInterval == 0.45)
        #expect(!memoryPressureSmall.profile.batchesDraftSubtitlePublishes)
        #expect(interactiveCriticalLarge.isThrottled)
        #expect(interactiveCriticalLarge.policyID == "interactive_throttle")
        #expect(!interactiveCriticalLarge.profile.batchesDraftSubtitlePublishes)
        #expect(concurrentMaximum.isThrottled)
        #expect(concurrentMaximum.policyID == "interactive_throttle")
        #expect(concurrentMaximum.profile.transcriptionWorkerCount == 1)
        #expect(concurrentCritical.isThrottled)
        #expect(concurrentCritical.profile.transcriptionWorkerCount == 1)
        #expect(!concurrentNominal.isThrottled)
        #expect(concurrentNominal.policyID == "foreground_concurrent_max")
        #expect(thermalMaximum.isThrottled)
        #expect(thermalMaximum.policyID == "thermal_throttle")
        #expect(lowPowerMaximum.isThrottled)
        #expect(lowPowerMaximum.policyID == "low_power_throttle")
        #expect(directTouchMaximum.isThrottled)
        #expect(directTouchMaximum.policyID == "interactive_throttle")
    }

    @Test func adaptiveRuntimeProfileRecoversToHardwareTierAfterTransientStressClears() {
        let transientlyConstrainedHighPad = DeviceResourceManager.currentProfile(
            processInfo: WhisperStubProcessInfo(
                physicalMemory: 12_000_000_000,
                processorCount: 10,
                activeProcessorCount: 8,
                lowPowerModeEnabled: true,
                thermalState: .serious
            ),
            device: WhisperStubDevice(idiom: .pad, systemVersion: "18.0")
        )
        let baseline = WhisperRecognitionPerformanceProfile.adaptiveRuntimeProgressiveProof(
            for: transientlyConstrainedHighPad,
            modelID: .smallMultilingual,
            duration: 1_200
        )
        let constrained = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: baseline,
            modelID: .smallMultilingual,
            playbackActive: false,
            editActive: false,
            thermalState: .serious,
            lowPowerModeEnabled: true
        )
        let recovered = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: baseline,
            modelID: .smallMultilingual,
            playbackActive: false,
            editActive: false
        )

        #expect(transientlyConstrainedHighPad.performanceTier == .medium)
        #expect(transientlyConstrainedHighPad.hardwarePerformanceTier == .high)
        #expect(baseline.deviceTier == .high)
        #expect(baseline.transcriptionWorkerCount == 4)
        #expect(constrained.profile.transcriptionWorkerCount == 1)
        #expect(recovered.profile.transcriptionWorkerCount == 4)
    }

    @Test func accuracyFirstLiveDraftPublishingUsesStableUnbatchedProgressiveWindows() {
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
        let proofProfile = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: highProfile,
            modelID: .largeMultilingual,
            duration: 60
        )
        let liveProfile = proofProfile.accuracyFirstLiveDraftPublishing(modelID: .largeMultilingual)
        let plan = WhisperRecognitionProgressivePlanner.plan(
            duration: 12,
            windowDuration: liveProfile.firstStableWindowDuration,
            performanceProfile: liveProfile,
            windowStrategy: .adaptiveWindow
        )

        #expect(proofProfile.batchesDraftSubtitlePublishes)
        #expect(!liveProfile.batchesDraftSubtitlePublishes)
        #expect(liveProfile.transcriptionWorkerCount == proofProfile.transcriptionWorkerCount)
        #expect(liveProfile.firstStableWindowDuration == 8)
        #expect(plan.effectiveWindowDuration == 8)
        #expect(plan.firstStableWindowDuration == nil)
        #expect(plan.windows.map(\.timeRange) == [
            RecognitionTimeRange(start: 0, end: 8),
            RecognitionTimeRange(start: 8, end: 12)
        ])
    }

    @Test func packagingAndDraftTimelineProduceSegmentsForContentViewModelCommitPath() {
        let packet = RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: UUID(),
            windowID: UUID(),
            start: -1,
            end: 9,
            text: "  hello  ",
            isStable: true,
            sequence: 1
        )
        let sanitized = WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: [packet])
        var controller = WhisperRecognitionDraftTimelineController()
        _ = controller.applyDraftPacket(sanitized[0])

        let segments = controller.finalizedSegments(sourceLabel: "WhisperKit Small")

        #expect(sanitized[0].start == 0)
        #expect(sanitized[0].end == WhisperSubtitlePackagingProfile.koreanInitial.hardMaxDurationSec)
        #expect(sanitized[0].text == "hello")
        #expect(segments.count == 1)
        #expect(segments[0].source == "WhisperKit Small")
    }

    @Test func desktopPackagingProfileSplitsWrapsAndCleansOverlaps() {
        let jobID = UUID()
        let firstID = UUID()
        let secondID = UUID()
        let windowID = UUID()
        let longKoreanText = "가나다라마바사아자차카타파하가나다라마바사아자차카타파하가나다라마바사아자차카타파하가나다라마바사아자차카타파하"
        let packets = [
            RecognitionDraftSubtitlePacket(
                id: firstID,
                jobID: jobID,
                windowID: windowID,
                start: 0,
                end: 1.2,
                text: longKoreanText,
                isStable: true,
                sequence: 10
            ),
            RecognitionDraftSubtitlePacket(
                id: secondID,
                jobID: jobID,
                windowID: windowID,
                start: 0.5,
                end: 2,
                text: "  next    subtitle  ",
                isStable: true,
                sequence: 11
            )
        ]

        let sanitized = WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: packets)

        #expect(sanitized.count >= 4)
        #expect(sanitized[0].id == firstID)
        #expect(sanitized.dropLast().contains { $0.id != firstID })
        #expect(sanitized.last?.id == secondID)
        #expect(sanitized.last?.text == "next subtitle")
        for packet in sanitized {
            let duration = packet.end - packet.start
            let displayGlyphCount = packet.text.filter { !$0.isWhitespace }.count
            #expect(duration >= 0.3)
            #expect(duration <= 3.2)
            #expect(Double(displayGlyphCount) / duration <= 10.0001)
            #expect(!packet.text.contains("\n"))
            #expect(!packet.text.contains("\r"))
            #expect(displayGlyphCount <= WhisperSubtitlePackagingProfile.koreanInitial.hardMaxCompactChars)
        }
        for index in sanitized.indices.dropFirst() {
            #expect(sanitized[index].start >= sanitized[index - 1].end)
        }
    }

    @Test func packagingMergesBurstsAndRepairsLongRowsBeforeCommit() {
        let jobID = UUID()
        let windowID = UUID()
        var packets: [RecognitionDraftSubtitlePacket] = []
        for index in 0..<36 {
            packets.append(RecognitionDraftSubtitlePacket(
                id: UUID(),
                jobID: jobID,
                windowID: windowID,
                start: 176.793 + Double(index) * 0.1,
                end: 176.893 + Double(index) * 0.1,
                text: "테스트 버스트 자막 \(index)",
                isStable: true,
                sequence: index + 1
            ))
        }
        packets.append(RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: jobID,
            windowID: windowID,
            start: 180.397,
            end: 303.537,
            text: "다양한 분들이 이미 이 차에 대해서는 바삭하게 리뷰를 다 하셨기 때문에 저는 일단 장거리 테스트를 진행합니다",
            isStable: true,
            sequence: 100
        ))

        let sanitized = WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: packets)

        #expect(sanitized.count < packets.count)
        #expect(sanitized.allSatisfy { $0.end > $0.start })
        #expect(sanitized.allSatisfy { $0.end - $0.start >= 0.3 - 0.001 })
        #expect(sanitized.allSatisfy { $0.end - $0.start <= 3.2 + 0.001 })
        #expect(sanitized.allSatisfy { !$0.text.contains("\n") && !$0.text.contains("\r") })
        for index in sanitized.indices.dropFirst() {
            #expect(sanitized[index].start >= sanitized[index - 1].end)
        }
    }

    @Test func packagingAppliesKoreanLanguageBundleProfileValues() {
        let profile = WhisperSubtitlePackagingProfile.koreanInitial

        #expect(profile.targetCompactChars == 16...20)
        #expect(profile.hardMaxCompactChars == 26)
        #expect(profile.hardMaxDurationSec == 3.2)
        #expect(profile.minDurationSec == 0.3)
        #expect(profile.maxCPS == 10)
        #expect(profile.maxDisplayLines == 1)
        #expect(profile.wordGapBreakSec == 0.65)
        #expect(profile.naturalBreakMinCompactChars == 9)
        #expect(profile.boundaryLexicon?.preferredAfter.isEmpty == false)
    }

    @Test func packagingRemovesOnlySingleTerminalASCIIPeriods() throws {
        let packet = RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: UUID(),
            windowID: UUID(),
            start: 0,
            end: 2,
            text: "버전 1.2.3에서 3.5입니다. 말줄임... 전각。\n끝.",
            isStable: true,
            sequence: 1
        )

        let sanitized = WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: [packet])

        _ = try #require(sanitized.first)
        #expect(sanitized.map(\.text).joined(separator: " ") == "버전 1.2.3에서 3.5입니다. 말줄임... 전각。 끝")
    }

    @Test func packagingRoutesUnsupportedLanguageToGenericWithoutKoreanLexicon() {
        let korean = WhisperSubtitlePackagingProfile.forLanguageTag("ko-KR")
        let generic = WhisperSubtitlePackagingProfile.forLanguageTag("en-US")
        let unknown = WhisperSubtitlePackagingProfile.forLanguageTag("xx-ZZ")

        #expect(korean.targetCompactChars == 16...20)
        #expect(korean.hardMaxCompactChars == 26)
        #expect(korean.boundaryLexicon != nil)
        #expect(generic.targetCompactChars == 24...30)
        #expect(generic.hardMaxCompactChars == 39)
        #expect(generic.naturalBreakMinCompactChars == 14)
        #expect(generic.orphanLineMaxChars == 6)
        #expect(generic.boundaryLexicon == nil)
        #expect(unknown == generic)
    }

    @Test func packagingMergesShortAdjacentRecognitionRowsWithoutCrossingQuestionBoundary() {
        let jobID = UUID()
        let windowID = UUID()
        let rows = [
            RecognitionDraftSubtitlePacket(
                id: UUID(), jobID: jobID, windowID: windowID,
                start: 0, end: 0.2, text: "아주", isStable: true, sequence: 1
            ),
            RecognitionDraftSubtitlePacket(
                id: UUID(), jobID: jobID, windowID: windowID,
                start: 0.3, end: 0.55, text: "짧은 자막", isStable: true, sequence: 2
            ),
            RecognitionDraftSubtitlePacket(
                id: UUID(), jobID: jobID, windowID: windowID,
                start: 0.6, end: 1.0, text: "맞나요?", isStable: true, sequence: 3
            ),
            RecognitionDraftSubtitlePacket(
                id: UUID(), jobID: jobID, windowID: windowID,
                start: 1.1, end: 1.5, text: "다음 답변", isStable: true, sequence: 4
            )
        ]

        let sanitized = WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: rows)

        #expect(sanitized.map(\.text) == ["아주 짧은 자막 맞나요?", "다음 답변"])
    }

    @Test func packagingPrefersLearnedNaturalBreakBeforeLengthFallback() {
        let packet = RecognitionDraftSubtitlePacket(
            id: UUID(),
            jobID: UUID(),
            windowID: UUID(),
            start: 0,
            end: 5,
            text: "이 차는 정말 빠른가요? 다음 도로에서 직접 확인해 보겠습니다",
            isStable: true,
            sequence: 1
        )

        let sanitized = WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: [packet])

        #expect(sanitized.count >= 2)
        #expect(sanitized.first?.text == "이 차는 정말 빠른가요?")
        #expect(sanitized.allSatisfy { $0.text.filter { !$0.isWhitespace }.count <= 24 })
    }

    @Test func desktopProfileBridgeRequiresManifestChecksumAndSourceVersion() {
        let invalid = WhisperDesktopProfileBridge.validate(
            manifest: WhisperDesktopProfilePackManifest(
                schemaVersion: 0,
                sourceVersion: "",
                checksum: "not-a-sha256",
                entries: ["desktop_lora_adapter.bin"]
            )
        )
        let valid = WhisperDesktopProfileBridge.validate(
            manifest: WhisperDesktopProfilePackManifest(
                schemaVersion: 1,
                sourceVersion: "desktop-1",
                checksum: String(repeating: "c", count: 64),
                entries: ["manifest.json", "WhisperSubtitlePackagingProfile.v1.json"]
            )
        )

        #expect(!invalid.isValid)
        #expect(invalid.failures.contains("schema_version"))
        #expect(invalid.failures.contains("source_version"))
        #expect(invalid.failures.contains("checksum"))
        #expect(invalid.failures.contains("manifest_entry"))
        #expect(invalid.failures.contains("profile_entry"))
        #expect(invalid.failures.contains("desktop_runtime_entry"))
        #expect(valid.isValid)
    }

    private static func writeSyntheticVoiceFixture(to url: URL, amplitude: Double) throws {
        let sampleRate = 44_100.0
        let frameCount = AVAudioFrameCount(sampleRate)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: false
        ),
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
            let samples = buffer.floatChannelData?[0]
        else {
            Issue.record("Failed to create synthetic voice fixture.")
            return
        }

        buffer.frameLength = frameCount
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            let carrier = sin(2 * Double.pi * 220 * time)
            let overtone = sin(2 * Double.pi * 440 * time) * 0.35
            let floorNoise = frame.isMultiple(of: 97) ? 0.0008 : 0
            samples[frame] = Float((carrier + overtone) * amplitude + floorNoise)
        }

        let file = try AVAudioFile(
            forWriting: url,
            settings: settings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        try file.write(from: buffer)
    }
}

struct WhisperStubProcessInfo: DeviceResourceProcessInfo {
    let physicalMemory: UInt64
    let processorCount: Int
    let activeProcessorCount: Int
    let lowPowerModeEnabled: Bool
    let thermalState: ProcessInfo.ThermalState
}

struct WhisperStubDevice: DeviceResourceDevice {
    let idiom: UIUserInterfaceIdiom
    let systemVersion: String
}
