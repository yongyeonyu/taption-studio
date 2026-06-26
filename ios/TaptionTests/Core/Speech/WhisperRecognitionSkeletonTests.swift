import Foundation
import Testing
import UIKit
@testable import Taption

struct WhisperRecognitionSkeletonTests {
    @Test func backendCatalogKeepsWhisperKitAsPrimaryOfflineCandidate() {
        let primary = WhisperRecognitionBackendCatalog.primary

        #expect(primary.id == .whisperKit)
        #expect(primary.isPrimaryV1Candidate)
        #expect(primary.networkPolicy == .staticResourceDownload)
        #expect(WhisperRecognitionBackendCatalog.v1RuntimeCandidates.contains { $0.id == .whisperKit })
    }

    @Test func modelCatalogEnablesOnlySmallForFirstProof() {
        let enabled = WhisperRecognitionModelCatalog.descriptors.filter(\.isEnabledForFirstProof)

        #expect(enabled.map(\.id) == [.smallMultilingual])
        #expect(WhisperRecognitionModelCatalog.firstProofModel.requiresChecksum)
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

        let plan = await store.downloadPlan(for: modelID)
        #expect(plan.requiresChecksumVerification)
        #expect(plan.storesInAppContainer)
        #expect(!plan.downloadsExecutableCode)

        await store.delete(modelID)
        #expect(await store.record(for: modelID).state == .missing)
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
        #expect(plan.firstProofMaximumDuration == 180)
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
        #expect(plan.commitEntryPoint == "applySpeechAutoCaptionSegments")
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
        #expect(result.outputFileType == "caf")
        #expect(result.outputSampleRate == 16_000)
        #expect(result.channelCount == 1)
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
        let constrained = WhisperRecognitionPerformanceProfile.firstProof(for: constrainedProfile)

        #expect(high.transcriptionWorkerCount == 4)
        #expect(high.stagePublishMinimumInterval == 0.25)
        #expect(constrained.transcriptionWorkerCount == 1)
        #expect(constrained.stagePublishMinimumInterval == 0.5)
        #expect(high.firstProofClipLimit == 180)
        #expect(high.keepsPlaybackLaneIndependent)
        #expect(high.batchesDraftSubtitlePublishes)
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
        #expect(sanitized[0].end == 4.5)
        #expect(sanitized[0].text == "hello")
        #expect(segments.count == 1)
        #expect(segments[0].source == "WhisperKit Small")
    }

    @Test func desktopProfileBridgeRequiresManifestChecksumAndSourceVersion() {
        let invalid = WhisperDesktopProfileBridge.validate(
            manifest: WhisperDesktopProfilePackManifest(
                schemaVersion: 0,
                sourceVersion: "",
                checksum: "",
                entries: []
            )
        )
        let valid = WhisperDesktopProfileBridge.validate(
            manifest: WhisperDesktopProfilePackManifest(
                schemaVersion: 1,
                sourceVersion: "desktop-1",
                checksum: "abc",
                entries: ["manifest.json", "WhisperSubtitlePackagingProfile.v1.json"]
            )
        )

        #expect(!invalid.isValid)
        #expect(invalid.failures.contains("schema_version"))
        #expect(valid.isValid)
    }
}

private struct WhisperStubProcessInfo: DeviceResourceProcessInfo {
    let physicalMemory: UInt64
    let processorCount: Int
    let activeProcessorCount: Int
    let lowPowerModeEnabled: Bool
    let thermalState: ProcessInfo.ThermalState
}

private struct WhisperStubDevice: DeviceResourceDevice {
    let idiom: UIUserInterfaceIdiom
    let systemVersion: String
}
