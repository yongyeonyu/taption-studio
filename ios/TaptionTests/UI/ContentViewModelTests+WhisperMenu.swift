import AVFoundation
import Combine
import CoreGraphics
import Foundation
import TaptionSpeechPolicy
import TaptionSpeechRuntimeKit
import UniformTypeIdentifiers
import Testing
@testable import Taption

private actor WhisperLaunchHydrationTestGate {
    private var hasStarted = false
    private var finishAllowed = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var finishWaiters: [CheckedContinuation<Void, Never>] = []

    func markStartedAndWaitUntilAllowed() async {
        hasStarted = true
        let pendingStartWaiters = startWaiters
        startWaiters.removeAll()
        pendingStartWaiters.forEach { $0.resume() }
        guard !finishAllowed else { return }
        await withCheckedContinuation { continuation in
            finishWaiters.append(continuation)
        }
    }

    func waitUntilStarted() async {
        guard !hasStarted else { return }
        await withCheckedContinuation { continuation in
            startWaiters.append(continuation)
        }
    }

    func allowFinish() {
        finishAllowed = true
        let pendingFinishWaiters = finishWaiters
        finishWaiters.removeAll()
        pendingFinishWaiters.forEach { $0.resume() }
    }
}

@MainActor
extension ContentViewModelTests {
    @Test func whisperLaunchHydrationCoalescesAndRejectsStaleStorageSnapshot() async {
        let restoreGate = WhisperLaunchHydrationTestGate()
        var restoredFixture = ContentViewModel.WhisperMenuRestoredModels()
        restoredFixture.installedModelIDs = [.mediumMultilingual]
        restoredFixture.modelURLsByID[.mediumMultilingual] = FileManager.default.temporaryDirectory
            .appendingPathComponent("stale-medium-model", isDirectory: true)
        let restored = restoredFixture
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDiskInBackground(
            reason: "unit_test",
            thenPrewarmWith: [:],
            restore: {
                await restoreGate.markStartedAndWaitUntilAllowed()
                return restored
            }
        )
        await restoreGate.waitUntilStarted()

        // A repeated appear while the GB-scale scan is active must not start a
        // second digest pass.
        model.hydrateWhisperMenuInstalledModelsFromDiskInBackground(
            reason: "unit_test_repeat",
            thenPrewarmWith: [:],
            restore: { restored }
        )
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restore_skipped"
                && fields["status"] == .string("already_in_flight")
        })

        // Simulate a model install/delete completing while the scan is active.
        // Its live storage state must win over the older detached snapshot.
        model.updateWhisperRecognitionMenuState(
            installedModelIDs: [.smallMultilingual],
            phase: .installed,
            progressFraction: 1,
            detailText: "Small Multilingual installed"
        )
        await restoreGate.allowFinish()
        for _ in 0..<100 where model.whisperMenuLaunchHydrationTask != nil {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }

        #expect(model.whisperMenuLaunchHydrationTask == nil)
        #expect(model.whisperRecognitionMenuState.installedModelIDs == [.smallMultilingual])
        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.mediumMultilingual))
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restore_skipped"
                && fields["status"] == .string("storage_state_changed")
        })
    }

    @Test func whisperPreparationProgressCreepsWithoutRegressingPacketProgress() {
        var progress = ContentViewModel.whisperMenuInitialRecognitionProgress
        for _ in 0..<20 {
            progress = ContentViewModel.nextWhisperMenuPreparationDisplayProgress(current: progress)
        }
        #expect(progress == ContentViewModel.whisperMenuPreparationProgressCeiling)
        #expect(ContentViewModel.whisperMenuRecognitionDisplayProgress(
            reported: 0.10,
            current: progress
        ) == progress)
        #expect(ContentViewModel.whisperMenuRecognitionDisplayProgress(
            reported: 0.42,
            current: progress
        ) == 0.42)

        var stt2PendingProgress = ContentViewModel.whisperMenuInitialRecognitionProgress
        for reported in [0.42, 0.83, 1] {
            let next = ContentViewModel.whisperMenuRecognitionDisplayProgress(
                reported: reported,
                current: stt2PendingProgress,
                stt2Pending: true
            )
            #expect(next.isFinite)
            #expect(next >= stt2PendingProgress)
            #expect(next < 1)
            stt2PendingProgress = next
        }
        #expect(ContentViewModel.whisperMenuRecognitionDisplayProgress(
            reported: Double.nan,
            current: stt2PendingProgress,
            stt2Pending: true
        ).isFinite)
        #expect(ContentViewModel.whisperMenuRecognitionDisplayProgress(
            reported: 1,
            current: stt2PendingProgress
        ) == 1)
    }

    @Test func whisperSTT2CacheClearTargetsOnlyDistinctInstalledArtifact() {
        let primary = URL(fileURLWithPath: "/models/primary/../large")
        let secondary = URL(fileURLWithPath: "/models/turbo")
        let sameSecondary = URL(fileURLWithPath: "/models/large")

        #expect(
            ContentViewModel.whisperSTT2PreparationCacheClearTarget(
                primaryModelURL: primary,
                secondaryModelURL: secondary
            )?.path == secondary.standardizedFileURL.path
        )
        #expect(ContentViewModel.whisperSTT2PreparationCacheClearTarget(
            primaryModelURL: primary,
            secondaryModelURL: sameSecondary
        ) == nil)
        #expect(ContentViewModel.whisperSTT2PreparationCacheClearTarget(
            primaryModelURL: primary,
            secondaryModelURL: nil
        ) == nil)
    }

    /// Owner 2026-07-29: one unified model list; the tap order decides the lane.
    @Test func whisperMenuAssignsSTT1AndSTT2BySelectionOrderAndStartRequiresVideo() throws {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })

        // Owner 2026-08-05: the launch default is resolved from the installed
        // set, so nothing is installed here and an undownloaded Whisper model
        // can never own STT1. The host decides only whether the Apple engine is
        // available, so the expectation is taken from the same policy.
        #expect(
            model.whisperRecognitionMenuState.modelSelectionOrder
                == SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
                    installedModelIDs: [],
                    appleSpeechEnabled: AppleSpeechTranscriberModelAvailability
                        .isEnabledOnCurrentDevice
                )
        )
        #expect(!model.whisperRecognitionMenuState.modelSelectionOrder.contains(.smallMultilingual))
        #expect(model.whisperRecognitionMenuState.stt2ModelID == nil)
        #expect(!model.whisperRecognitionMenuState.usesSTT2Candidate)

        // The slot-order contract below is about ordering, not about the launch
        // default or the install gate, so it starts from an explicit Small STT1
        // pick with both Whisper models present. Installed picks are never
        // rewritten, which keeps the assertions host-independent.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual, .mediumMultilingual]
        )

        // Second pick fills STT2, it does NOT replace STT1.
        model.selectWhisperRecognitionModel(.mediumMultilingual)

        #expect(model.whisperRecognitionMenuState.selectedModelID == .smallMultilingual)
        #expect(model.whisperRecognitionMenuState.stt2ModelID == .mediumMultilingual)
        #expect(model.whisperRecognitionMenuState.usesSTT2Candidate)
        #expect(model.whisperRecognitionMenuState.slot(for: .smallMultilingual) == .stt1)
        #expect(model.whisperRecognitionMenuState.slot(for: .mediumMultilingual) == .stt2)
        #expect(model.whisperRecognitionMenuState.phase == .idle)
        #expect(model.whisperRecognitionMenuState.detailText == "Medium Multilingual · STT2")
        #expect(events.contains("whisper_menu_model_selected"))

        // Both lanes are taken, so a third pick is refused instead of silently
        // displacing a slot.
        model.selectWhisperRecognitionModel(.largeMultilingual)

        #expect(model.whisperRecognitionMenuState.selectedModelID == .smallMultilingual)
        #expect(model.whisperRecognitionMenuState.stt2ModelID == .mediumMultilingual)
        #expect(model.whisperRecognitionMenuState.slot(for: .largeMultilingual) == nil)
        #expect(events.contains("whisper_menu_model_selection_rejected"))

        // Releasing STT1 promotes the STT2 pick into STT1.
        model.selectWhisperRecognitionModel(.smallMultilingual)

        #expect(model.whisperRecognitionMenuState.selectedModelID == .mediumMultilingual)
        #expect(model.whisperRecognitionMenuState.stt2ModelID == nil)
        #expect(model.whisperRecognitionMenuState.detailText == "Small Multilingual cleared")

        model.startWhisperRecognition()

        #expect(model.whisperRecognitionMenuState.phase == .failed)
        #expect(model.whisperRecognitionMenuState.detailText == "Open a video before Auto Caption")
        #expect(events.contains("whisper_menu_action_rejected"))
    }

    @Test func whisperMenuSTT2SelectionPreservesPrimaryModelPrewarm() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .largeMultilingual
        )
        let primaryPrewarmTask = Task<WhisperKitRecognitionPreparationResult?, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
            return nil
        }
        model.whisperModelPrewarmTask = primaryPrewarmTask
        model.whisperModelPrewarmModelID = .largeMultilingual
        model.whisperModelPrewarmModelPath = "/tmp/openai_whisper-large-v3"
        defer {
            primaryPrewarmTask.cancel()
            model.whisperModelPrewarmTask = nil
            model.whisperModelPrewarmModelID = nil
            model.whisperModelPrewarmModelPath = nil
        }

        model.selectWhisperRecognitionModel(.largeV3TurboSTT2)

        #expect(model.whisperRecognitionMenuState.stt1ModelID == .largeMultilingual)
        #expect(model.whisperRecognitionMenuState.stt2ModelID == .largeV3TurboSTT2)
        #expect(model.whisperModelPrewarmModelID == .largeMultilingual)
        #expect(!primaryPrewarmTask.isCancelled)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_stt2_candidate_prewarm_skipped"
                && fields["model_id"] == .string(WhisperRecognitionModelID.largeV3TurboSTT2.rawValue)
        })
        #expect(!recorder.events.contains { event, _ in
            event == "whisper_menu_model_prewarm_cancel_requested"
        })
    }

    /// Owner 2026-07-30 (iPad 668). The device log recorded 6 refusals of
    /// `reason=last_remaining_slot model_id=small_multilingual` with
    /// `stt1_model_id=small_multilingual` unchanged across all 27 selection
    /// events. Replaying that tap through the view model must now clear the
    /// slot and log no rejection at all.
    @Test func tappingTheSelectedSTT1ClearsItAndAutoCaptionThenFailsClosed() throws {
        var rejectionReasons: [String] = []
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append(event)
            guard event == "whisper_menu_model_selection_rejected" else { return }
            if case .string(let reason)? = fields["reason"] {
                rejectionReasons.append(reason)
            } else {
                rejectionReasons.append("unknown")
            }
        })

        // Exactly the 668 starting state: Small owns STT1, STT2 empty. Owner
        // 2026-08-05: the launch default no longer pre-selects an undownloaded
        // model, so this release contract states its starting pick.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )

        #expect(model.whisperRecognitionMenuState.stt1ModelID == .smallMultilingual)
        #expect(model.whisperRecognitionMenuState.stt2ModelID == nil)

        // The tap the owner made six times. It must release, not refuse.
        model.selectWhisperRecognitionModel(.smallMultilingual)

        #expect(rejectionReasons.isEmpty)
        #expect(model.whisperRecognitionMenuState.stt1ModelID == nil)
        #expect(!model.whisperRecognitionMenuState.hasSelectedModel)
        #expect(model.whisperRecognitionMenuState.modelSelectionOrder.isEmpty)
        #expect(model.whisperRecognitionMenuState.slot(for: .smallMultilingual) == nil)
        #expect(model.whisperRecognitionMenuState.detailText == "Small Multilingual cleared")

        // With nothing selected Auto Caption fails closed instead of silently
        // running the launch-default model the user just deselected.
        events.removeAll()
        model.startWhisperRecognition()

        #expect(model.whisperRecognitionMenuState.phase == .failed)
        #expect(
            model.whisperRecognitionMenuState.detailText
                == AppUIStrings.autoCaptionNoModelSelectedStatus
        )
        #expect(events.contains("whisper_menu_action_rejected"))

        // Re-picking assigns STT1 again, so the state is not a dead end.
        model.selectWhisperRecognitionModel(.mediumMultilingual)

        #expect(rejectionReasons.isEmpty)
        #expect(model.whisperRecognitionMenuState.stt1ModelID == .mediumMultilingual)
        #expect(model.whisperRecognitionMenuState.slot(for: .mediumMultilingual) == .stt1)

        // A second pick still takes STT2, and releasing STT1 still promotes it.
        model.selectWhisperRecognitionModel(.largeV3TurboSTT2)
        #expect(model.whisperRecognitionMenuState.stt2ModelID == .largeV3TurboSTT2)
        model.selectWhisperRecognitionModel(.mediumMultilingual)
        #expect(model.whisperRecognitionMenuState.stt1ModelID == .largeV3TurboSTT2)
        #expect(model.whisperRecognitionMenuState.stt2ModelID == nil)
        #expect(rejectionReasons.isEmpty)

        // ...and the very last remaining model can be released too.
        model.selectWhisperRecognitionModel(.largeV3TurboSTT2)
        #expect(!model.whisperRecognitionMenuState.hasSelectedModel)
        #expect(rejectionReasons.isEmpty)
    }

    @Test func whisperMenuHydratesInstalledModelCacheAndVersionInfoFromDisk() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        let legacyModelURL = ContentViewModel.legacyWhisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        try? fileManager.removeItem(at: legacyModelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        defer { try? fileManager.removeItem(at: legacyModelURL) }
        try createCompleteWhisperMenuModelFixture(at: modelURL, fileManager: fileManager)
        let checksum = try WhisperRecognitionModelChecksum.digest(for: modelURL)
        let installInfo = WhisperRecognitionModelInstallInfo(
            modelID: .largeMultilingual,
            runtimeVariant: "openai_whisper-large-v3-v20240930_626MB",
            modelRepository: "argmaxinc/whisperkit-coreml",
            installedVersion: "openai_whisper-large-v3-v20240930_626MB-previous",
            availableVersion: "openai_whisper-large-v3-v20240930_626MB-previous",
            checksum: checksum,
            installedAtISO8601: "2026-07-01T00:00:00Z",
            localPathTail: modelURL.lastPathComponent
        )
        let infoURL = modelURL.appendingPathComponent(
            ContentViewModel.whisperMenuModelInstallInfoFilename,
            isDirectory: false
        )
        try JSONEncoder().encode(installInfo).write(to: infoURL)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "unit_test",
            fileManager: fileManager
        )

        let restoredInfo = try #require(model.whisperRecognitionMenuState.modelInstallInfosByID[.largeMultilingual])
        let expectedByteCount = try WhisperRecognitionModelChecksum.byteCount(
            for: modelURL,
            excludingRelativePaths: [ContentViewModel.whisperMenuModelInstallInfoFilename]
        )
        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.largeMultilingual))
        #expect(restoredInfo.installedVersion == "openai_whisper-large-v3-v20240930_626MB-previous")
        #expect(restoredInfo.availableVersion == "openai_whisper-large-v3-v20240930_626MB")
        #expect(restoredInfo.isUpdateAvailable)
        #expect(restoredInfo.checksum == checksum)
        #expect(restoredInfo.checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm)
        #expect(restoredInfo.checksumSource == WhisperRecognitionModelChecksumSource.artifactDigest)
        #expect(restoredInfo.installedByteCount == expectedByteCount)
        #expect(restoredInfo.localPathCategory == WhisperRecognitionModelLocalPathCategory.applicationSupportWhisperMenu)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restored"
                && fields["restored_model_count"] == .int(1)
                && fields["checksum_verified_model_count"] == .int(1)
        })
    }

    @Test func whisperMenuHydrateRepairsInstallInfoChecksumMismatchWithoutDeletingCompleteDirectory() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        try createCompleteWhisperMenuModelFixture(at: modelURL, fileManager: fileManager)
        let actualChecksum = try WhisperRecognitionModelChecksum.digest(for: modelURL)
        let installInfo = WhisperRecognitionModelInstallInfo(
            modelID: .largeMultilingual,
            runtimeVariant: "openai_whisper-large-v3-v20240930_626MB",
            modelRepository: "argmaxinc/whisperkit-coreml",
            installedVersion: "openai_whisper-large-v3-v20240930_626MB",
            availableVersion: "openai_whisper-large-v3-v20240930_626MB",
            checksum: String(repeating: "0", count: 64),
            installedAtISO8601: "2026-07-01T00:00:00Z",
            localPathTail: modelURL.lastPathComponent
        )
        let infoURL = modelURL.appendingPathComponent(
            ContentViewModel.whisperMenuModelInstallInfoFilename,
            isDirectory: false
        )
        try JSONEncoder().encode(installInfo).write(to: infoURL)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "unit_test",
            fileManager: fileManager
        )

        let restoredInfo = try #require(model.whisperRecognitionMenuState.modelInstallInfosByID[.largeMultilingual])
        let expectedByteCount = try WhisperRecognitionModelChecksum.byteCount(
            for: modelURL,
            excludingRelativePaths: [ContentViewModel.whisperMenuModelInstallInfoFilename]
        )
        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.largeMultilingual))
        #expect(restoredInfo.checksum == actualChecksum)
        #expect(restoredInfo.checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm)
        #expect(restoredInfo.checksumSource == WhisperRecognitionModelChecksumSource.artifactDigest)
        #expect(restoredInfo.installedByteCount == expectedByteCount)
        #expect(restoredInfo.localPathCategory == WhisperRecognitionModelLocalPathCategory.applicationSupportWhisperMenu)
        #expect(fileManager.fileExists(atPath: modelURL.path))
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restored"
                && fields["restored_model_count"] == .int(1)
                && fields["checksum_mismatch_model_count"] == .int(1)
                && fields["checksum_mismatch_model_ids"] == .string(WhisperRecognitionModelID.largeMultilingual.rawValue)
                && fields["checksum_mismatch_repaired_model_count"] == .int(1)
                && fields["checksum_mismatch_repaired_model_ids"] == .string(WhisperRecognitionModelID.largeMultilingual.rawValue)
                && fields["checksum_verified_model_count"] == .int(1)
        })
    }

    @Test func whisperMenuHydrateRejectsSmallDirectoryThatDiffersFromPinnedManifest() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try createCompleteWhisperMenuModelFixture(at: modelURL, fileManager: fileManager)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "unit_test",
            fileManager: fileManager
        )

        #expect(WhisperRecognitionModelCatalog.descriptor(for: .smallMultilingual)?.hasPinnedArtifactManifest == true)
        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.smallMultilingual))
        #expect(model.whisperRecognitionMenuState.modelInstallInfosByID[.smallMultilingual] == nil)
        #expect(ContentViewModel.readWhisperMenuModelInstallInfo(modelURL: modelURL) == nil)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restore_skipped"
                && fields["restored_model_count"] == .int(0)
                && fields["checksum_mismatch_model_ids"] == .string(WhisperRecognitionModelID.smallMultilingual.rawValue)
                && fields["checksum_mismatch_repaired_model_count"] == .int(0)
        })
    }

    @Test func whisperMenuVerifiedInstallInfoAndDownloadCacheRejectDriftedPinnedDirectory() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let smallURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        let largeURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        try createCompleteWhisperMenuModelFixture(at: smallURL, fileManager: fileManager)
        try createCompleteWhisperMenuModelFixture(at: largeURL, fileManager: fileManager)
        let smallChecksum = try WhisperRecognitionModelChecksum.digest(
            for: smallURL,
            excludingRelativePaths: [ContentViewModel.whisperMenuModelInstallInfoFilename]
        )

        // Pinned (Small): a complete directory that is not the pinned artifact.
        #expect(ContentViewModel.verifiedWhisperMenuModelInstallInfo(
            for: .smallMultilingual, modelURL: smallURL, fileManager: fileManager
        ) == nil)
        #expect(!ContentViewModel.whisperMenuModelMatchesPinnedManifest(
            modelID: .smallMultilingual, modelURL: smallURL, checksum: smallChecksum
        ))
        // Discriminating control: an unpinned model is accepted as before.
        #expect(ContentViewModel.verifiedWhisperMenuModelInstallInfo(
            for: .largeMultilingual, modelURL: largeURL, fileManager: fileManager
        ) != nil)
        #expect(ContentViewModel.whisperMenuModelMatchesPinnedManifest(
            modelID: .largeMultilingual, modelURL: largeURL, checksum: "unused"
        ))
    }

    @Test func whisperMenuInstallChecksumRefreshReusesCurrentInstallInfoOnly() throws {
        let modelURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("WhisperInstallChecksumRefresh", isDirectory: true)
            .appendingPathComponent("openai_whisper-small", isDirectory: true)
        let checksum = String(repeating: "a", count: 64)
        let installInfo = ContentViewModel.whisperMenuModelInstallInfo(
            for: .smallMultilingual,
            modelURL: modelURL,
            checksum: checksum,
            installedAtISO8601: "2026-07-04T00:00:00Z"
        )

        #expect(ContentViewModel.reusableWhisperMenuModelInstallInfoChecksum(
            for: .smallMultilingual,
            modelURL: modelURL,
            installInfo: installInfo
        ) == checksum)

        let mismatchedPathInfo = WhisperRecognitionModelInstallInfo(
            modelID: installInfo.modelID,
            runtimeVariant: installInfo.runtimeVariant,
            modelRepository: installInfo.modelRepository,
            installedVersion: installInfo.installedVersion,
            availableVersion: installInfo.availableVersion,
            checksum: installInfo.checksum,
            installedAtISO8601: installInfo.installedAtISO8601,
            localPathTail: "other-folder"
        )
        #expect(ContentViewModel.reusableWhisperMenuModelInstallInfoChecksum(
            for: .smallMultilingual,
            modelURL: modelURL,
            installInfo: mismatchedPathInfo
        ) == nil)

        let mismatchedChecksumSourceInfo = WhisperRecognitionModelInstallInfo(
            modelID: installInfo.modelID,
            runtimeVariant: installInfo.runtimeVariant,
            modelRepository: installInfo.modelRepository,
            installedVersion: installInfo.installedVersion,
            availableVersion: installInfo.availableVersion,
            checksum: installInfo.checksum,
            checksumAlgorithm: installInfo.checksumAlgorithm,
            checksumSource: WhisperRecognitionModelChecksumSource.cachedInstallInfo,
            installedByteCount: installInfo.installedByteCount,
            installedAtISO8601: installInfo.installedAtISO8601,
            localPathTail: installInfo.localPathTail,
            localPathCategory: installInfo.localPathCategory
        )
        #expect(ContentViewModel.reusableWhisperMenuModelInstallInfoChecksum(
            for: .smallMultilingual,
            modelURL: modelURL,
            installInfo: mismatchedChecksumSourceInfo
        ) == nil)

        let emptyChecksumInfo = ContentViewModel.whisperMenuModelInstallInfo(
            for: .smallMultilingual,
            modelURL: modelURL,
            checksum: "",
            installedAtISO8601: "2026-07-04T00:00:00Z"
        )
        #expect(ContentViewModel.reusableWhisperMenuModelInstallInfoChecksum(
            for: .smallMultilingual,
            modelURL: modelURL,
            installInfo: emptyChecksumInfo
        ) == nil)
    }

    @Test func whisperMenuHydratesLegacyModelCacheIntoUserVisibleDocumentsFolder() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        let legacyModelURL = ContentViewModel.legacyWhisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        try? fileManager.removeItem(at: legacyModelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        defer { try? fileManager.removeItem(at: legacyModelURL) }
        try createCompleteWhisperMenuModelFixture(at: legacyModelURL, fileManager: fileManager)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "unit_test",
            fileManager: fileManager
        )

        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.largeMultilingual))
        #expect(fileManager.fileExists(
            atPath: modelURL
                .appendingPathComponent("MelSpectrogram.mlmodelc", isDirectory: true)
                .path
        ))
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restored"
                && fields["migrated_model_count"] == .int(1)
        })
    }

    @Test func whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        let downloadCacheURL = ContentViewModel.whisperMenuModelDownloadCacheDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        try? fileManager.removeItem(at: downloadCacheURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        defer { try? fileManager.removeItem(at: downloadCacheURL) }
        try createCompleteWhisperMenuModelFixture(at: downloadCacheURL, fileManager: fileManager)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "unit_test",
            fileManager: fileManager
        )

        let restoredInfo = try #require(model.whisperRecognitionMenuState.modelInstallInfosByID[.largeMultilingual])
        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.largeMultilingual))
        #expect(
            model.whisperMenuModelURLsByID[.largeMultilingual]?.standardizedFileURL.path
                == modelURL.standardizedFileURL.path
        )
        #expect(ContentViewModel.isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager))
        #expect(!fileManager.fileExists(atPath: downloadCacheURL.path))
        #expect(restoredInfo.localPathTail == modelURL.lastPathComponent)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restored"
                && fields["migrated_model_count"] == .int(1)
                && fields["restored_model_count"] == .int(1)
                && fields["checksum_verified_model_count"] == .int(1)
        })
    }

    @Test func whisperMenuDownloadButtonUsesCompleteLocalCacheWithoutNetworkTask() throws {
        // Large has no pinned manifest, so a synthetic complete directory is a
        // valid local cache. Small and Medium are pinned: see the drift tests.
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        let legacyModelURL = ContentViewModel.legacyWhisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        try? fileManager.removeItem(at: legacyModelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        defer { try? fileManager.removeItem(at: legacyModelURL) }
        try createCompleteWhisperMenuModelFixture(at: modelURL, fileManager: fileManager)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.selectWhisperMenuModelForModelStorageFixture(.largeMultilingual)

        model.downloadSelectedWhisperRecognitionModel(fileManager: fileManager)

        #expect(model.whisperRecognitionMenuState.phase == .installed)
        #expect(model.whisperRecognitionMenuState.installedModelIDs.contains(.largeMultilingual))
        #expect(model.whisperModelDownloadTask == nil)
        let installInfoURL = modelURL.appendingPathComponent(
            ContentViewModel.whisperMenuModelInstallInfoFilename,
            isDirectory: false
        )
        #expect(fileManager.fileExists(atPath: installInfoURL.path))
        let installInfo = try JSONDecoder().decode(
            WhisperRecognitionModelInstallInfo.self,
            from: Data(contentsOf: installInfoURL)
        )
        let expectedChecksum = try WhisperRecognitionModelChecksum.digest(
            for: modelURL,
            excludingRelativePaths: [ContentViewModel.whisperMenuModelInstallInfoFilename]
        )
        let expectedByteCount = try WhisperRecognitionModelChecksum.byteCount(
            for: modelURL,
            excludingRelativePaths: [ContentViewModel.whisperMenuModelInstallInfoFilename]
        )
        #expect(installInfo.checksum == expectedChecksum)
        #expect(installInfo.checksum.count == 64)
        #expect(installInfo.checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm)
        #expect(installInfo.checksumSource == WhisperRecognitionModelChecksumSource.artifactDigest)
        #expect(installInfo.installedByteCount == expectedByteCount)
        // `whisperMenuModelDirectoryURL` is the private Application Support
        // root; Documents is only the legacy read/migration path
        // (docs/project_reference/boundaries/project-storage.md, "Files-visible storage").
        #expect(installInfo.localPathCategory == WhisperRecognitionModelLocalPathCategory.applicationSupportWhisperMenu)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_download_skipped_local_cache"
                && fields["model_id"] == .string(WhisperRecognitionModelID.largeMultilingual.rawValue)
        })
    }

    @Test func mediumDownloadButtonDoesNotReuseADriftedPinnedDirectory() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let mediumURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: mediumURL)
        defer { try? fileManager.removeItem(at: mediumURL) }
        // Complete, but not the pinned Medium artifact.
        try createCompleteWhisperMenuModelFixture(at: mediumURL, fileManager: fileManager)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.selectWhisperMenuModelForModelStorageFixture(.mediumMultilingual)

        model.downloadSelectedWhisperRecognitionModel(fileManager: fileManager)
        defer { model.cancelWhisperRecognitionModelDownload(fileManager: fileManager) }

        #expect(model.whisperRecognitionMenuState.phase != .installed)
        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.mediumMultilingual))
        #expect(!recorder.events.contains { event, _ in
            event == "whisper_menu_model_download_skipped_local_cache"
        })
    }

    @Test func whisperMenuPartialModelDirectoryDoesNotHydrateAsInstalled() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        try fileManager.createDirectory(at: modelURL, withIntermediateDirectories: true)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "unit_test",
            fileManager: fileManager
        )

        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.smallMultilingual))
        #expect(model.whisperRecognitionMenuState.modelInstallInfosByID[.smallMultilingual] == nil)
        #expect(!fileManager.fileExists(atPath: modelURL.path))
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restore_skipped"
                && fields["restored_model_count"] == .int(0)
                && fields["partial_repaired_model_count"] == .int(1)
                && fields["partial_repaired_model_ids"] == .string(WhisperRecognitionModelID.smallMultilingual.rawValue)
        })
    }

    @Test func whisperMenuMelOnlyModelDirectoryDoesNotHydrateAsInstalled() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: modelURL)
        defer { try? fileManager.removeItem(at: modelURL) }
        try fileManager.createDirectory(
            at: modelURL.appendingPathComponent("MelSpectrogram.mlmodelc", isDirectory: true),
            withIntermediateDirectories: true
        )
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "unit_test",
            fileManager: fileManager
        )

        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.largeMultilingual))
        #expect(model.whisperRecognitionMenuState.modelInstallInfosByID[.largeMultilingual] == nil)
        #expect(!fileManager.fileExists(atPath: modelURL.path))
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_model_cache_restore_skipped"
                && fields["restored_model_count"] == .int(0)
                && fields["partial_repaired_model_count"] == .int(1)
                && fields["partial_repaired_model_ids"] == .string(WhisperRecognitionModelID.largeMultilingual.rawValue)
        })
    }

    @Test func whisperMenuRecognitionDurationUsesFullVideoOutsideProofMode() {
        #expect(ContentViewModel.whisperMenuRecognitionDuration(videoDuration: 420, proofClipLimit: 60) == 420.0)
        #expect(ContentViewModel.whisperMenuRecognitionDuration(videoDuration: 60, proofClipLimit: 60) == 60.0)
        #expect(ContentViewModel.whisperMenuRecognitionDuration(videoDuration: 0, proofClipLimit: 60) == 60.0)
    }

    @Test func whisperMenuDefaultShowsAutomaticVADOnInsteadOfOff() {
        let state = WhisperRecognitionMenuState()

        #expect(state.compactEnsembleStatusText == "STT1 on · STT2 off · VAD on")
        #expect(!state.usesSTT2Candidate)
        #expect(state.ensembleIndicators.contains {
            $0.lane == .vad && $0.status == .on
        })
    }

    @Test func whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime() {
        withInternalAdminMode {
            var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
            let model = ContentViewModel(
                previewMode: false,
                appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"]),
                automationLogger: { event, fields in
                    fieldsByEvent[event, default: []].append(fields)
                }
            )

            // Owner 2026-08-05: STT2 rides on an STT1 pick, and the launch
            // default no longer pre-selects an undownloaded model.
            model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
                selectedModelID: .smallMultilingual,
                installedModelIDs: [.smallMultilingual]
            )
            model.setWhisperRecognitionSTT2CandidateEnabled(true)

            #expect(model.whisperRecognitionMenuState.usesSTT2Candidate)
            #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 on · STT2 queued · VAD on")
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_enabled"] == .bool(true))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_model_id"] == .string(WhisperRecognitionModelID.largeV3TurboSTT2.rawValue))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_source_model_card_url"] == .string("https://huggingface.co/openai/whisper-large-v3-turbo"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_model_repository"] == .string("argmaxinc/whisperkit-coreml"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_release_gate"] == .string("internal_selective_only"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_runtime_status"] == .string("gated_not_run"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_candidate_count"] == .int(1))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_coverage_ratio"] == .double(0))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_selected_source_ratio"] == .double(0))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_latency_sec"] == .double(0))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_memory_bytes_peak"] == .int(0))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_cancellation_status"] == .string("not_started"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_prepare_mitigation_policy"] == .string("explicit_queued_ui"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["stt2_prepare_mitigation_status"] == .string("source_ui_queue_only_no_public_exposure"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["recognition_runtime_mode"] == .string("single_whisperkit_progressive"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["vad_candidate_enabled"] == .bool(true))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["vad_runtime_status"] == .string("not_run"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["thermal_state"] != nil)
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["battery_level"] != nil)
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["battery_level_status"] != nil)
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_toggled"]?.last?["battery_state"] != nil)
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_prewarm_skipped"]?.last?["model_id"] == .string(WhisperRecognitionModelID.largeV3TurboSTT2.rawValue))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_prewarm_skipped"]?.last?["reason"] == .string("model_missing"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_prewarm_skipped"]?.last?["stt2_prepare_mitigation_policy"] == .string("sequential_after_stt1"))
            #expect(fieldsByEvent["whisper_menu_stt2_candidate_prewarm_skipped"]?.last?["stt2_prepare_mitigation_status"] == .string("source_internal_stt2_load_deferred_until_stt1_complete"))

            model.setWhisperRecognitionSTT2CandidateEnabled(false)

            #expect(!model.whisperRecognitionMenuState.usesSTT2Candidate)
            #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 on · STT2 off · VAD on")
        }
    }

    /// Paid app, no feature gating (owner 2026-07-29). The second auto-caption
    /// model slot ships to App Store users: the release channel — the channel a
    /// shipped build actually runs on — shows the STT2 controls and accepts the
    /// toggle. This used to assert the exact opposite, which is how the
    /// auto-caption model consolidation ended up invisible to real users. If
    /// STT2 is ever re-gated, this test catches it.
    @Test func whisperMenuShowsSTT2OnAppStoreReleaseChannel() {
        var ignoredFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "release"]),
            automationLogger: { event, fields in
                if event == "whisper_menu_stt2_candidate_toggle_ignored" {
                    ignoredFields.append(fields)
                }
            }
        )

        #expect(model.showsWhisperSTT2CandidateControls)

        // Owner 2026-08-05: STT2 rides on an STT1 pick, and the launch
        // default no longer pre-selects an undownloaded model.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.setWhisperRecognitionSTT2CandidateEnabled(true)

        #expect(model.whisperRecognitionMenuState.usesSTT2Candidate)
        #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 on · STT2 queued · VAD on")
        // No "internal_only" rejection is logged any more — nothing is gated.
        #expect(ignoredFields.isEmpty)
    }

    /// Admin mode is gone (owner 2026-07-29). The internal/dev surface is keyed off
    /// the compile-time channel alone, so an internal-channel build reaches the
    /// STT2 candidate controls *and* the internal build configuration with no
    /// hidden gesture — and a release-channel build reaches neither, by
    /// construction rather than by a resettable runtime flag.
    @Test func whisperMenuShowsSTT2OnInternalChannel() {
        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"])
        )

        #expect(model.internalBuildConfiguration != nil)
        #expect(model.showsWhisperSTT2CandidateControls)

        // Owner 2026-08-05: STT2 rides on an STT1 pick, and the launch
        // default no longer pre-selects an undownloaded model.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.setWhisperRecognitionSTT2CandidateEnabled(true)

        #expect(model.whisperRecognitionMenuState.usesSTT2Candidate)
        #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 on · STT2 queued · VAD on")
    }

    @Test func whisperMenuStartShowsProgressAndVADOnImmediately() {
        var startedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
        })
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/recognition-source.mp4")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 420,
            currentFrame: 0,
            totalFrames: 12_600,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "recognition-source.mp4"
        )

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(model.whisperRecognitionMenuState.progressFraction >= 0.08)
        #expect(model.statusMessage == "Auto Caption starting")
        #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 running · STT2 off · VAD running")
        #expect(startedFields.last?["progress_visible"] == .bool(true))
        #expect(startedFields.last?["duration_sec"] == .double(420))
        #expect(startedFields.last?["duration_policy"] == .string("full_video"))
        #expect(startedFields.last?["recognition_media_source"] == .string("file_url"))
        #expect(startedFields.last?["recognition_runtime_mode"] == .string("single_whisperkit_progressive"))
        #expect(startedFields.last?["whisper_compute_mel"] == .string("cpu_and_neural_engine"))
        #expect(startedFields.last?["whisper_compute_audio_encoder"] == .string("cpu_and_neural_engine"))
        #expect(startedFields.last?["whisper_compute_text_decoder"] == .string("cpu_and_neural_engine"))
        #expect(startedFields.last?["whisper_parallel_worker_count"] != nil)
        #expect(startedFields.last?["whisper_compute_policy_status"] == .string("continued_analysis_background_safe"))
        #expect(startedFields.last?["whisper_compute_uses_gpu"] == .bool(false))
        #expect(startedFields.last?["background_gpu_capability_required"] == .bool(false))
        #expect(startedFields.last?["stt2_candidate_enabled"] == .bool(false))
        #expect(startedFields.last?["stt2_runtime_status"] == .string("not_run"))
        #expect(startedFields.last?["vad_status"] == .string("running"))
        #expect(startedFields.last?["vad_runtime_status"] == .string("pending"))
        #expect(startedFields.last?["battery_level"] != nil)
        #expect(startedFields.last?["battery_level_status"] != nil)
        #expect(startedFields.last?["battery_state"] != nil)
    }

    @Test func whisperContinuedAnalysisComputePolicyAvoidsBackgroundGPU() {
        let mode = WhisperKitRecognitionRuntime.recognitionComputeMode
        let policy = mode.policy

        #expect(mode == .continuedAnalysisSafe)
        #expect(policy.melCompute == "cpu_and_neural_engine")
        #expect(policy.audioEncoderCompute == "cpu_and_neural_engine")
        #expect(policy.textDecoderCompute == "cpu_and_neural_engine")
    }

    @Test func autoCaptionStartsWaveformVADPreflightWhenRangesAreMissing() async throws {
        let mediaURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("auto_caption_vad_preflight.mp4")
        try Data([0, 1, 2, 3]).write(to: mediaURL, options: .atomic)
        defer { try? FileManager.default.removeItem(at: mediaURL) }

        let speechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 1.5, end: 2.0),
        ]
        var startedFields: [[String: AutomationLogValue]] = []
        var preflightFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(
            previewMode: false,
            speechRegionAssetLoader: { request in
                let requestID = request.requestID
                return Task.detached(priority: .utility) {
                    WaveformSpeechRegionLoadResult(
                        requestID: requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: speechRanges,
                            duration: 3,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd",
                            provenance: AudioSpeechRegionExtractor.provenance(
                                sensitivitySettings: .default,
                                noiseSuppressionEnabled: false,
                                sourceFPS: 30
                            )
                        ),
                        elapsedMilliseconds: 5,
                        isCancelled: false
                    )
                }
            },
            automationLogger: { event, fields in
                if event == "whisper_menu_recognition_started" {
                    startedFields.append(fields)
                }
                if event == "whisper_menu_vad_preflight_requested" {
                    preflightFields.append(fields)
                }
            }
        )
        model.selectedVideoURL = mediaURL
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: mediaURL.lastPathComponent
        )

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        await waitForViewModelTasks {
            model.waveformSpeechRanges == speechRanges
        }

        #expect(model.waveformSpeechRanges == speechRanges)
        #expect(preflightFields.last?["vad_preflight_status"] == .string("started"))
        #expect(preflightFields.last?["recognition_media_source"] == .string("file_url"))
        #expect(startedFields.last?["vad_preflight_status"] == .string("started"))
        if case .loaded(_, let rangeCount, let detectorLabel) = model.waveformSpeechRegionLoadState {
            #expect(rangeCount == speechRanges.count)
            #expect(detectorLabel == "WebRTC VAD (BSD)")
        } else {
            Issue.record("Expected Auto Caption VAD preflight to load waveform speech ranges.")
        }
    }

    @Test func whisperVADPlanPrefersLoadedWaveformRangesOverSharedAudioCache() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("waveform_vad_plan_cache_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let mediaURL = root.appendingPathComponent("source.mp4")
        let rawURL = root.appendingPathComponent("raw.caf")
        let processedURL = root.appendingPathComponent("processed.caf")
        try Data([1, 2, 3]).write(to: mediaURL)
        try Data([4, 5, 6]).write(to: rawURL)
        try Data([7, 8, 9]).write(to: processedURL)

        let model = ContentViewModel(previewMode: false)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 1.5, end: 2.0),
        ]
        model.transcriptStore.replace(
            analysis: nil,
            provenances: [
                AudioSpeechRegionExtractor.provenance(
                    sensitivitySettings: .default,
                    noiseSuppressionEnabled: false,
                    sourceFPS: 30
                )
            ]
        )
        let sharedClipAudioCache = WhisperRecognitionSharedClipAudioCache(
            audioResult: WhisperRecognitionAudioExtractionResult(
                sourceMediaURL: mediaURL,
                rawAudioURL: rawURL,
                audioURL: processedURL,
                sourceStartTime: 0,
                requestedDuration: 3,
                outputFileType: "caf",
                outputSampleRate: 16_000,
                channelCount: 1,
                preprocessingMetrics: WhisperRecognitionAudioProcessingMetrics(
                    mode: .denoisePlusClearVoice,
                    denoiseApplied: true,
                    clearVoiceApplied: true,
                    inputRMSDBFS: -30,
                    outputRMSDBFS: -21,
                    inputPeakDBFS: -8,
                    outputPeakDBFS: -4,
                    targetSpeechRMSDBFS: -21,
                    peakCeilingDBFS: -1,
                    noiseGateThresholdDBFS: -45,
                    appliedGainDB: 3,
                    limiterGuardApplied: false,
                    processedAudioChanged: true
                )
            ),
            elapsed: 0.25
        )

        let plan = await model.prepareWhisperRecognitionVADWindowPlan(
            mediaURL: mediaURL,
            duration: 3,
            sharedClipAudioCache: sharedClipAudioCache
        )

        #expect(plan.source == "waveform_loaded_ranges")
        #expect(plan.detectorSource == "waveform_cache")
        #expect(!plan.usesSharedClipAudioCache)
        #expect(plan.sharedClipAudioCacheElapsed == 0)
        #expect(plan.speechRanges == [
            RecognitionTimeRange(start: 0.5, end: 1.0),
            RecognitionTimeRange(start: 1.5, end: 2.0),
        ])
    }

    @Test func whisperVADPlanRerunsLegacyRangesWithoutProvenance() async {
        let loadedRanges = [WaveformSpeechRange(start: 0.75, end: 1.25)]
        let model = ContentViewModel(
            previewMode: false,
            speechRegionLoader: { request in
                Task {
                    WaveformSpeechRegionLoadResult(
                        requestID: request.requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: loadedRanges,
                            duration: 3,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd",
                            provenance: AudioSpeechRegionExtractor.provenance(
                                sensitivitySettings: .default,
                                noiseSuppressionEnabled: false,
                                sourceFPS: 30
                            )
                        ),
                        elapsedMilliseconds: 4,
                        isCancelled: false
                    )
                }
            }
        )
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 0.1, end: 0.2)]
        model.transcriptStore.clear()

        let plan = await model.prepareWhisperRecognitionVADWindowPlan(
            mediaURL: URL(fileURLWithPath: "/tmp/legacy-vad.mov"),
            duration: 3
        )

        #expect(plan.source == "speech_region_loader")
        #expect(plan.runtimeStatus == "complete")
        #expect(plan.speechRanges == [RecognitionTimeRange(start: 0.75, end: 1.25)])
        #expect(plan.provenance?.purpose == "vad_silence_boundaries")
    }

    @Test func whisperVADPlanKeepsDetectorFailureUnavailable() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            speechRegionLoader: { request in
                Task {
                    WaveformSpeechRegionLoadResult(
                        requestID: request.requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: [],
                            duration: 3,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd",
                            failureDescription: "vad_detector_failed"
                        ),
                        elapsedMilliseconds: 4,
                        isCancelled: false
                    )
                }
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        let plan = await model.prepareWhisperRecognitionVADWindowPlan(
            mediaURL: URL(fileURLWithPath: "/tmp/failed-vad.mov"),
            duration: 3
        )

        #expect(plan.runtimeStatus == "unavailable")
        #expect(plan.speechRanges.isEmpty)
        #expect(plan.provenance == nil)
        #expect(plan.failureCategory == "vad_detector_failed")
        #expect(ContentViewModel.whisperRecognitionVADLaneStatus(plan.runtimeStatus) == .failed)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_vad_failed"
                && fields["vad_failure_category"] == .string("vad_detector_failed")
        })
        #expect(!recorder.events.contains { event, _ in
            event == "whisper_menu_vad_completed"
        })
    }

    @Test func waveformSpeechRegionFailureIsNotPublishedAsAuthoritativeEmptyVAD() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let requestID = model.waveformSpeechRegionSession.beginRequest()
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 0.2, end: 0.8)]
        model.waveformVADProjectAssetResolvedCacheKey = "previous-vad"
        let vadProvenance = AudioSpeechRegionExtractor.provenance(
            sensitivitySettings: .default,
            noiseSuppressionEnabled: false,
            sourceFPS: 30
        )
        let transcriptAnalysis = SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: UUID(),
            wordTimings: [],
            vadSpeechRanges: [RecognitionTimeRange(start: 0.2, end: 0.8)],
            vadStatus: "complete",
            subtitleCues: [],
            canonicalFPS: 30,
            totalCanonicalFrames: 90,
            sourceFrameMaps: [],
            provenances: [vadProvenance]
        )
        model.transcriptStore.replace(
            analysis: transcriptAnalysis,
            provenances: [vadProvenance]
        )

        model.applyWaveformSpeechRegionLoadResult(
            WaveformSpeechRegionLoadResult(
                requestID: requestID,
                extraction: AudioSpeechRegionExtractionResult(
                    speechRanges: [],
                    duration: 3,
                    detectorLabel: "WebRTC VAD (BSD)",
                    detectorSource: "webrtc_vad_bsd",
                    failureDescription: "vad_detector_failed"
                ),
                elapsedMilliseconds: 4,
                isCancelled: false
            ),
            filename: "failed-vad.mov"
        )

        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(model.waveformVADProjectAssetResolvedCacheKey == nil)
        let transcriptSnapshot = model.transcriptStore.snapshot
        #expect(!transcriptSnapshot.provenances.contains { $0.purpose == "vad_silence_boundaries" })
        #expect(transcriptSnapshot.analysis == nil)
        #expect(recorder.events.contains { event, fields in
            event == "waveform_speech_region_load_failed"
                && fields["failure_category"] == .string("vad_detector_failed")
                && fields["status"] == .string("failed")
        })
        #expect(!recorder.events.contains { event, _ in
            event == "waveform_speech_region_loaded"
        })
    }

    @Test func whisperRuntimeStatusMapsToTruthfulEnsembleLaneStatus() {
        #expect(ContentViewModel.whisperRecognitionVADLaneStatus("complete") == .complete)
        #expect(ContentViewModel.whisperRecognitionVADLaneStatus("empty") == .complete)
        #expect(ContentViewModel.whisperRecognitionVADLaneStatus("running") == .running)
        #expect(ContentViewModel.whisperRecognitionVADLaneStatus("cancelled") == .failed)
        #expect(ContentViewModel.whisperRecognitionVADLaneStatus("failed") == .failed)
        #expect(ContentViewModel.whisperRecognitionVADLaneStatus("unavailable") == .failed)
        #expect(ContentViewModel.whisperRecognitionVADLaneStatus("disabled") == .off)
        #expect(ContentViewModel.whisperRecognitionVADLaneStatus("unexpected") == .blocked)
    }

    @Test func staleRecognitionAndDownloadFinishesDoNotClearCurrentOwners() {
        let model = ContentViewModel(previewMode: false)

        let oldRecognitionID = model.beginWhisperRecognitionRequest()
        let oldRecognitionTask = Task<Void, Never> {}
        model.whisperUserRecognitionTask = oldRecognitionTask
        let currentRecognitionID = model.beginWhisperRecognitionRequest()
        let currentRecognitionTask = Task<Void, Never> {}
        model.whisperUserRecognitionTask = currentRecognitionTask

        model.finishWhisperRecognitionRequest(oldRecognitionID)
        #expect(model.whisperRecognitionRequestID == currentRecognitionID)
        #expect(model.whisperUserRecognitionTask != nil)
        model.finishWhisperRecognitionRequest(currentRecognitionID)
        #expect(model.whisperRecognitionRequestID == nil)
        #expect(model.whisperUserRecognitionTask == nil)

        let oldDownloadID = model.beginWhisperModelDownloadRequest()
        let oldDownloadTask = Task<Void, Never> {}
        model.whisperModelDownloadTask = oldDownloadTask
        let currentDownloadID = model.beginWhisperModelDownloadRequest()
        let currentDownloadTask = Task<Void, Never> {}
        model.whisperModelDownloadTask = currentDownloadTask

        model.finishWhisperModelDownloadRequest(oldDownloadID)
        #expect(model.whisperModelDownloadRequestID == currentDownloadID)
        #expect(model.whisperModelDownloadTask != nil)
        model.finishWhisperModelDownloadRequest(currentDownloadID)
        #expect(model.whisperModelDownloadRequestID == nil)
        #expect(model.whisperModelDownloadTask == nil)
    }

    @Test func stoppingWithoutARecognitionOwnerDoesNotCancelManualDownloadProgress() {
        let model = ContentViewModel(previewMode: false)
        let progressTask = Task<Void, Never> {}
        model.whisperModelDownloadProgressTask = progressTask
        model.whisperModelDownloadProgressRequestID = nil

        model.stopWhisperRecognition()

        #expect(model.whisperModelDownloadProgressTask != nil)
        model.whisperModelDownloadProgressTask?.cancel()
        model.whisperModelDownloadProgressTask = nil
    }

    @Test func photoLibraryAutoCaptionStartUsesPlayerAssetWhenSelectedVideoURLNil() {
        var startedFields: [[String: AutomationLogValue]] = []
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        let composition = AVMutableComposition()
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: composition))
        model.selectedPhotoLibraryVideoIdentifier = "photos-local-id/L0/001"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 12,
            currentFrame: 0,
            totalFrames: 360,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Camera Roll Clip.mov"
        )

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.selectedVideoURL == nil)
        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(startedFields.last?["media_filename"] == .string("Camera Roll Clip.mov"))
        #expect(startedFields.last?["recognition_media_source"] == .string("photo_library_player_asset"))
        #expect(startedFields.last?["duration_sec"] == .double(12))
        #expect(startedFields.last?["video_loaded_before_recognition"] == .bool(true))
        #expect(!rejectedFields.contains { fields in
            fields["reason"] == .string("missing_video")
        })
    }

    @Test func nleMultisourceAutoCaptionStartUsesPlayerCompositionWhenSelectedVideoURLNil() {
        var startedFields: [[String: AutomationLogValue]] = []
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        let composition = AVMutableComposition()
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: composition))
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLERecognitionClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/First.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            ),
            makeNLERecognitionClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/Second.mov",
                startFrame: 90,
                endFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 48,
                sourceMediaFrameCount: 48,
                fps: 24
            )
        ]
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: ContentViewModel.nleMultisourceWaveformCacheKey(
                clips: model.nleTimelineClips,
                timelineFPS: model.nleTimelinePrimaryFPS
            )
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.selectedVideoURL == nil)
        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(startedFields.last?["media_filename"] == .string("2 clips"))
        #expect(startedFields.last?["recognition_media_source"] == .string("nle_player_asset"))
        #expect(startedFields.last?["video_loaded_before_recognition"] == .bool(true))
        #expect(!rejectedFields.contains { fields in
            fields["reason"] == .string("missing_video")
        })
    }

    @Test func nleFreshResetAutoCaptionStartKeepsSingleClipPlayerComposition() {
        var startedFields: [[String: AutomationLogValue]] = []
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        let composition = AVMutableComposition()
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: composition))
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLERecognitionClip(
                id: "clip_0_reset",
                order: 0,
                sourcePath: "/tmp/Reset.mov",
                startFrame: 0,
                endFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 150,
                sourceMediaFrameCount: 150
            )
        ]
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: ContentViewModel.nleMultisourceWaveformCacheKey(
                clips: model.nleTimelineClips,
                timelineFPS: model.nleTimelinePrimaryFPS
            )
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Reset.mov"
        )
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )

        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.selectedVideoURL == nil)
        #expect(model.nleTimelineClips.count == 1)
        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(startedFields.last?["recognition_media_source"] == .string("nle_player_asset"))
        #expect(!rejectedFields.contains { fields in
            fields["reason"] == .string("missing_video")
        })
    }

    @Test func nleMultisourceAutoCaptionStartPrefersPlayerCompositionOverSelectedVideoURL() {
        var startedFields: [[String: AutomationLogValue]] = []
        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        let composition = AVMutableComposition()
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: composition))
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/First.mov")
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLERecognitionClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/First.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            ),
            makeNLERecognitionClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/Second.mov",
                startFrame: 90,
                endFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 48,
                sourceMediaFrameCount: 48,
                fps: 24
            )
        ]
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: ContentViewModel.nleMultisourceWaveformCacheKey(
                clips: model.nleTimelineClips,
                timelineFPS: model.nleTimelinePrimaryFPS
            )
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        model.startWhisperRecognition()
        defer { model.stopWhisperRecognition() }

        #expect(model.selectedVideoURL?.lastPathComponent == "First.mov")
        #expect(model.whisperRecognitionMenuState.phase == .recognizing)
        #expect(startedFields.last?["media_filename"] == .string("2 clips"))
        #expect(startedFields.last?["recognition_media_source"] == .string("nle_player_asset"))
        #expect(startedFields.last?["duration_sec"] == .double(5))
        #expect(startedFields.last?["video_loaded_before_recognition"] == .bool(true))
        #expect(!rejectedFields.contains { fields in
            fields["reason"] == .string("missing_video")
        })
    }

    @Test func whisperMenuStartLogsFixedSTT2CandidateWhenEnabled() {
        withInternalAdminMode {
            var startedFields: [[String: AutomationLogValue]] = []
            let model = ContentViewModel(
                previewMode: false,
                appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"]),
                automationLogger: { event, fields in
                    if event == "whisper_menu_recognition_started" {
                        startedFields.append(fields)
                    }
                }
            )
            model.selectedVideoURL = URL(fileURLWithPath: "/tmp/recognition-source.mp4")
            model.videoState = VideoPresentationState(
                currentTime: 0,
                duration: 90,
                currentFrame: 0,
                totalFrames: 2_700,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                sourceName: "recognition-source.mp4"
            )

            // Owner 2026-08-05: the launch selection is installed-aware now, so a
            // test of the WhisperKit path states its own installed STT1.
            model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
                selectedModelID: .smallMultilingual,
                installedModelIDs: [.smallMultilingual]
            )
            model.setWhisperRecognitionSTT2CandidateEnabled(true)
            model.startWhisperRecognition()
            defer { model.stopWhisperRecognition() }

            #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 running · STT2 queued · VAD running")
            #expect(startedFields.last?["stt2_candidate_enabled"] == .bool(true))
            #expect(startedFields.last?["stt2_candidate_source_model_id"] == .string("openai/whisper-large-v3-turbo"))
            #expect(startedFields.last?["stt2_candidate_source_license"] == .string("mit"))
            #expect(startedFields.last?["stt2_candidate_model_id"] == .string(WhisperRecognitionModelID.largeV3TurboSTT2.rawValue))
            #expect(startedFields.last?["stt2_candidate_runtime_variant"] == .string("openai_whisper-large-v3-v20240930_turbo_632MB"))
            #expect(startedFields.last?["stt2_license_metadata_status"] == .string("source_license_mit_checked_2026-06-28_release_review_required"))
            #expect(startedFields.last?["stt2_runtime_status"] == .string("not_run"))
            #expect(startedFields.last?["stt2_candidate_count"] == .int(1))
            #expect(startedFields.last?["stt2_coverage_ratio"] == .double(0))
            #expect(startedFields.last?["stt2_selected_source_ratio"] == .double(0))
            #expect(startedFields.last?["stt2_latency_sec"] == .double(0))
            #expect(startedFields.last?["stt2_memory_bytes_peak"] == .int(0))
            #expect(startedFields.last?["stt2_cancellation_status"] == .string("not_started"))
            #expect(startedFields.last?["stt2_prepare_mitigation_policy"] == .string("explicit_queued_ui"))
            #expect(startedFields.last?["stt2_prepare_mitigation_status"] == .string("source_ui_queue_only_no_public_exposure"))
            #expect(startedFields.last?["vad_status"] == .string("running"))
            #expect(startedFields.last?["thermal_state"] != nil)
            #expect(startedFields.last?["battery_level"] != nil)
            #expect(startedFields.last?["battery_level_status"] != nil)
            #expect(startedFields.last?["battery_state"] != nil)
        }
    }

    @Test func whisperMenuIgnoresBusySTT2ToggleWithNotRunDiagnostics() {
        withInternalAdminMode {
            var ignoredFields: [[String: AutomationLogValue]] = []
            let model = ContentViewModel(
                previewMode: false,
                appEnvironment: AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"]),
                automationLogger: { event, fields in
                    if event == "whisper_menu_stt2_candidate_toggle_ignored" {
                        ignoredFields.append(fields)
                    }
                }
            )
            model.selectedVideoURL = URL(fileURLWithPath: "/tmp/recognition-source.mp4")
            model.videoState = VideoPresentationState(
                currentTime: 0,
                duration: 90,
                currentFrame: 0,
                totalFrames: 2_700,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                sourceName: "recognition-source.mp4"
            )

            // Owner 2026-08-05: the launch selection is installed-aware now, so a
            // test of the WhisperKit path states its own installed STT1.
            model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
                selectedModelID: .smallMultilingual,
                installedModelIDs: [.smallMultilingual]
            )
            model.startWhisperRecognition()
            defer { model.stopWhisperRecognition() }
            model.setWhisperRecognitionSTT2CandidateEnabled(true)

            #expect(!model.whisperRecognitionMenuState.usesSTT2Candidate)
            #expect(model.whisperRecognitionMenuState.compactEnsembleStatusText == "STT1 running · STT2 off · VAD running")
            #expect(ignoredFields.last?["requested_stt2_candidate_enabled"] == .bool(true))
            #expect(ignoredFields.last?["current_stt2_candidate_enabled"] == .bool(false))
            #expect(ignoredFields.last?["stt2_candidate_enabled"] == .bool(false))
            #expect(ignoredFields.last?["stt2_candidate_model_id"] == .string(WhisperRecognitionModelID.largeV3TurboSTT2.rawValue))
            #expect(ignoredFields.last?["stt2_runtime_status"] == .string("not_run"))
            #expect(ignoredFields.last?["stt2_candidate_count"] == .int(0))
            #expect(ignoredFields.last?["stt2_cancellation_status"] == .string("not_started"))
            #expect(ignoredFields.last?["recognition_runtime_mode"] == .string("single_whisperkit_progressive"))
            #expect(ignoredFields.last?["vad_candidate_enabled"] == .bool(true))
            #expect(ignoredFields.last?["vad_runtime_status"] == .string("not_run"))
            #expect(ignoredFields.last?["phase"] == .string("recognizing"))
            #expect(ignoredFields.last?["reason"] == .string("busy"))
            #expect(ignoredFields.last?["thermal_state"] != nil)
            #expect(ignoredFields.last?["battery_level"] != nil)
            #expect(ignoredFields.last?["battery_level_status"] != nil)
            #expect(ignoredFields.last?["battery_state"] != nil)
        }
    }

    @Test func whisperProgressiveDraftSegmentsUseRecognizedTranscriptPolicy() {
        let whisperSegment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "recognized",
            source: VoiceInputPlaceholderPolicy.whisperRecognizedTranscriptSource
        )
        let manualSegment = SubtitleSegment(
            index: 2,
            start: 1,
            end: 2,
            text: "manual"
        )

        #expect(VoiceInputPlaceholderPolicy.isRecognizedTranscript(whisperSegment))
        #expect(!VoiceInputPlaceholderPolicy.isRecognizedTranscript(manualSegment))
    }

    @Test func whisperMenuStateExposesCompactEnsembleIndicatorsForSubtitleSideMenu() {
        let state = WhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: 0.42,
            detailText: "Auto Caption 42% · 12 draft rows",
            ensembleIndicators: [
                WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .running),
                WhisperRecognitionEnsembleIndicator(lane: .stt2, status: .queued),
                WhisperRecognitionEnsembleIndicator(lane: .vad, status: .queued)
            ]
        )

        #expect(state.isRecognitionRunning)
        #expect(state.progressFraction == 0.42)
        #expect(state.compactEnsembleStatusText == "STT1 running · STT2 queued · VAD queued")
    }

    @Test func whisperMenuCancelDownloadUpdatesStateAndKeepsRecognitionTaskSeparate() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let partialLargeURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )

        try? fileManager.removeItem(at: partialLargeURL)
        try fileManager.createDirectory(at: partialLargeURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: partialLargeURL) }

        var events: [String] = []
        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append(event)
            fieldsByEvent[event, default: []].append(fields)
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .largeMultilingual,
            phase: .downloading,
            progressFraction: 0.42,
            detailText: "Downloading Large Multilingual"
        )
        model.whisperModelDownloadTask = Task { try? await Task.sleep(nanoseconds: 5_000_000_000) }

        model.cancelWhisperRecognitionModelDownload(fileManager: fileManager)

        #expect(!fileManager.fileExists(atPath: partialLargeURL.path))
        #expect(model.whisperRecognitionMenuState.phase == .cancelled)
        #expect(model.whisperRecognitionMenuState.progressFraction == 0.42)
        #expect(model.whisperRecognitionMenuState.detailText == "Model download cancelled")
        #expect(model.whisperModelDownloadTask == nil)
        #expect(model.whisperUserRecognitionTask == nil)
        #expect(events.contains("whisper_menu_model_download_cancelled"))
        // A cancel reclaims the dead partial tree.
        #expect(events.contains("whisper_menu_model_partial_download_removed"))
        #expect(fieldsByEvent["whisper_menu_model_partial_download_removed"]?.last?["reason"] == .string("download_cancelled"))
        #expect(fieldsByEvent["whisper_menu_model_download_cancelled"]?.last?["resumable_byte_count"] == nil)
    }

    @Test func whisperMenuStoragePressureCleanupRemovesPartialModelArtifacts() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let partialLargeURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual,
            fileManager: fileManager
        )

        try? fileManager.removeItem(at: partialLargeURL)
        try fileManager.createDirectory(at: partialLargeURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: partialLargeURL) }

        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            fieldsByEvent[event, default: []].append(fields)
        })

        let removedCount = model.cleanupWhisperMenuPartialDownload(
            modelID: .largeMultilingual,
            reason: "storage_pressure",
            fileManager: fileManager
        )

        #expect(removedCount == 1)
        #expect(!fileManager.fileExists(atPath: partialLargeURL.path))
        #expect(fieldsByEvent["whisper_menu_model_partial_download_removed"]?.last?["reason"] == .string("storage_pressure"))
        #expect(fieldsByEvent["whisper_menu_model_partial_download_removed"]?.last?["deleted_artifact_count"] == .int(1))
    }

    @Test func whisperMenuDownloadFailureRollbackRemovesPartialModelArtifacts() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let partialSmallURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )

        try? fileManager.removeItem(at: partialSmallURL)
        try fileManager.createDirectory(at: partialSmallURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: partialSmallURL) }
        let existingCandidates = ContentViewModel.whisperMenuModelDeleteCandidateURLs(
            for: .smallMultilingual,
            recordedURL: nil,
            fileManager: fileManager
        ).filter { fileManager.fileExists(atPath: $0.path) }

        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            fieldsByEvent[event, default: []].append(fields)
        })

        let removedCount = model.rollbackWhisperMenuModelDownloadFailure(
            modelID: .smallMultilingual,
            fileManager: fileManager
        )

        #expect(!existingCandidates.isEmpty)
        #expect(removedCount == existingCandidates.count)
        for candidate in existingCandidates {
            #expect(!fileManager.fileExists(atPath: candidate.path))
        }
        #expect(fieldsByEvent["whisper_menu_model_partial_download_removed"]?.last?["reason"] == .string("download_failed"))
        #expect(
            fieldsByEvent["whisper_menu_model_download_rollback_completed"]?
                .last?["removed_artifact_count"] == .int(existingCandidates.count)
        )
        #expect(fieldsByEvent["whisper_menu_model_download_rollback_completed"]?.last?["reason"] == .string("download_failed"))
    }

    @Test func whisperMenuLargeDeleteCandidatesNeverIncludeTheInstalledTurboModel() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let largeURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeMultilingual, fileManager: fileManager)
        let turboURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .largeV3TurboSTT2, fileManager: fileManager)
        try fileManager.createDirectory(at: largeURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: turboURL, withIntermediateDirectories: true)

        let candidates = ContentViewModel.whisperMenuModelDeleteCandidateURLs(
            for: .largeMultilingual, recordedURL: nil, fileManager: fileManager
        ).map { $0.standardizedFileURL.path }

        #expect(candidates.contains(largeURL.standardizedFileURL.path))
        #expect(!candidates.contains(turboURL.standardizedFileURL.path))
    }

    @Test func whisperMenuDeleteRemovesSelectedModelDirectoryOnly() async throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let menuBaseURL = ContentViewModel.whisperMenuModelBaseURL(fileManager: fileManager)
        let smallURL = menuBaseURL.appendingPathComponent("openai_whisper-small", isDirectory: true)
        let mediumURL = menuBaseURL.appendingPathComponent("openai_whisper-medium", isDirectory: true)

        try? fileManager.removeItem(at: menuBaseURL)
        try fileManager.createDirectory(at: smallURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: mediumURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: menuBaseURL) }

        let model = ContentViewModel(previewMode: false)
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual],
            phase: .idle,
            progressFraction: 0,
            detailText: "Small Multilingual downloaded"
        )

        model.deleteSelectedWhisperRecognitionModel(fileManager: fileManager)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(!fileManager.fileExists(atPath: smallURL.path))
        #expect(fileManager.fileExists(atPath: mediumURL.path))
        #expect(fileManager.fileExists(atPath: menuBaseURL.path))
        #expect(model.whisperRecognitionMenuState.installedModelIDs.isEmpty)
    }

    @Test func whisperMenuPrewarmIgnoresPartialModelDirectory() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let partialSmallURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )

        try? fileManager.removeItem(at: partialSmallURL)
        try fileManager.createDirectory(at: partialSmallURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: partialSmallURL) }

        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            fieldsByEvent[event, default: []].append(fields)
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual],
            phase: .idle,
            progressFraction: 0,
            detailText: "Small Multilingual downloaded"
        )

        model.prewarmSelectedWhisperRecognitionModelForMenu(fileManager: fileManager)

        #expect(model.whisperModelPrewarmTask == nil)
        #expect(fieldsByEvent["whisper_menu_model_prewarm_skipped"]?.last?["model_id"] == .string(WhisperRecognitionModelID.smallMultilingual.rawValue))
        #expect(fieldsByEvent["whisper_menu_model_prewarm_skipped"]?.last?["reason"] == .string("model_missing"))
        #expect(fieldsByEvent["whisper_menu_model_prewarm_started"] == nil)
    }

    @Test func whisperMenuEditorReadySkipsAutomaticPrewarmDuringProofLaunches() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let smallURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .smallMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: smallURL)
        try createCompleteWhisperMenuModelFixture(at: smallURL, fileManager: fileManager)
        defer { try? fileManager.removeItem(at: smallURL) }

        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual],
            phase: .idle,
            progressFraction: 1,
            detailText: "Small Multilingual ready"
        )

        model.prewarmSelectedWhisperRecognitionModelForEditorReady(
            environment: ["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF": "1"],
            fileManager: fileManager
        )

        #expect(model.whisperModelPrewarmTask == nil)
        #expect(!events.contains("whisper_menu_model_prewarm_started"))
    }

    @Test func whisperMenuEditorReadyPrewarmIsExplicitlyOptIn() {
        #expect(!ContentViewModel.whisperEditorReadyPrewarmIsEnabled(environment: [:]))
        #expect(ContentViewModel.whisperEditorReadyPrewarmIsEnabled(
            environment: ["TAPTION_ENABLE_WHISPER_EDITOR_READY_PREWARM": "1"]
        ))
        #expect(!ContentViewModel.whisperEditorReadyPrewarmIsEnabled(
            environment: [
                "TAPTION_ENABLE_WHISPER_EDITOR_READY_PREWARM": "1",
                "TAPTION_DISABLE_WHISPER_EDITOR_READY_PREWARM": "1"
            ]
        ))
    }

    @Test func whisperMenuPassivePrewarmIsDisabledOnPhone() {
        #expect(!ContentViewModel.whisperMenuPassivePrewarmIsEnabled(isPhone: true))
        #expect(ContentViewModel.whisperMenuPassivePrewarmIsEnabled(isPhone: false))
    }

    @Test func whisperPassivePrewarmWaitsForEditingAndThermalRecovery() {
        for thermal in [ProcessInfo.ThermalState.nominal, .fair, .serious, .critical] {
            #expect(!ContentViewModel.whisperMenuPassivePrewarmIsEnabled(
                isPhone: false, isInteractionCritical: true, thermalState: thermal
            ))
            #expect(!ContentViewModel.whisperMenuPassivePrewarmIsEnabled(
                isPhone: false, editActive: true, thermalState: thermal
            ))
            // THM018 ladder: only `.critical` holds the prewarm back.
            #expect(ContentViewModel.whisperMenuPassivePrewarmIsEnabled(
                isPhone: false, isInteractionCritical: false, thermalState: thermal
            ) == (thermal != .critical))
        }
    }

    /// STT3PC1206: a recognition run that waits on the passive prewarm must
    /// not inherit the prewarm's optional-work gates.
    @Test func whisperPassivePrewarmRunsForAWaitingRecognitionDespiteItsGates() {
        for thermal in [ProcessInfo.ThermalState.nominal, .fair, .serious, .critical] {
            #expect(ContentViewModel.whisperMenuPassivePrewarmIsEnabled(
                isPhone: false, isInteractionCritical: true, editActive: true,
                thermalState: thermal, recognitionWaiting: true
            ))
        }
        // Phone never runs the passive prewarm; recognition prepares directly.
        #expect(!ContentViewModel.whisperMenuPassivePrewarmIsEnabled(
            isPhone: true, recognitionWaiting: true
        ))
    }

    /// STT3PC1206: progress keeps rising through a long model load and never
    /// reaches the "model prepared" milestone on elapsed time alone.
    @Test func whisperModelPreparationProgressRisesWithTheWaitBelowPrepared() {
        let started = WhisperMenuContinuedPreparationStage.modelPreparationStarted.autoCaptionProgress
        let prepared = WhisperMenuContinuedPreparationStage.modelPrepared.autoCaptionProgress
        let samples: [TimeInterval] = [0, 2, 30, 60, 120, 289, 600, 3_600]
        let progress = samples.map(WhisperMenuContinuedPreparationStage.modelPreparationProgress(elapsed:))

        #expect(progress.first == started)
        #expect(progress == progress.sorted())
        #expect(progress[1] > started && progress[4] > progress[2])
        #expect(progress.allSatisfy { $0 >= started && $0 < prepared })
        // The 289 s cold load seen on the iPad shows more than one visible step.
        #expect(Int((progress[5] * 100).rounded()) > Int((started * 100).rounded()))
        #expect(WhisperMenuContinuedPreparationStage.modelPreparationProgress(elapsed: -5) == started)
        #expect(WhisperMenuContinuedPreparationStage.modelPreparationProgress(elapsed: .nan) == started)
    }

    @Test func whisperContinuedPreparationProgressIsMonotonicAndBounded() {
        let progress = WhisperMenuContinuedPreparationStage.allCases.map(\.autoCaptionProgress)

        #expect(progress == progress.sorted())
        #expect(progress.first == 0.01)
        #expect(progress.last == ContentViewModel.whisperMenuInitialRecognitionProgress)
        #expect(progress.allSatisfy { $0 > 0 && $0 < 1 })
    }

    @Test func whisperMenuDeleteCleansMediumRuntimeArtifacts() async throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let menuBaseURL = ContentViewModel.whisperMenuModelBaseURL(fileManager: fileManager)
        let smallURL = menuBaseURL.appendingPathComponent("openai_whisper-small", isDirectory: true)
        let largeURL = menuBaseURL.appendingPathComponent("openai_whisper-large-v3-v20240930_626MB", isDirectory: true)
        let nestedMediumCacheURL = menuBaseURL
            .appendingPathComponent("models", isDirectory: true)
            .appendingPathComponent("argmaxinc", isDirectory: true)
            .appendingPathComponent("whisperkit-coreml", isDirectory: true)
            .appendingPathComponent(".cache", isDirectory: true)
            .appendingPathComponent("huggingface", isDirectory: true)
            .appendingPathComponent("download", isDirectory: true)
            .appendingPathComponent("openai_whisper-medium", isDirectory: true)
        let mediumURLs = [
            menuBaseURL.appendingPathComponent("openai_whisper-medium", isDirectory: true),
            menuBaseURL.appendingPathComponent("Medium Multilingual", isDirectory: true),
            menuBaseURL.appendingPathComponent("medium_multilingual", isDirectory: true),
            menuBaseURL.appendingPathComponent("openai-whisper-medium-partial", isDirectory: true),
            menuBaseURL
                .appendingPathComponent("openai", isDirectory: true)
                .appendingPathComponent("whisper-medium", isDirectory: true),
            menuBaseURL
                .appendingPathComponent("argmaxinc", isDirectory: true)
                .appendingPathComponent("whisperkit-coreml", isDirectory: true)
                .appendingPathComponent("openai_whisper-medium", isDirectory: true),
            menuBaseURL
                .appendingPathComponent("models", isDirectory: true)
                .appendingPathComponent("argmaxinc", isDirectory: true)
                .appendingPathComponent("whisperkit-coreml", isDirectory: true)
                .appendingPathComponent("openai_whisper-medium", isDirectory: true),
            nestedMediumCacheURL,
            menuBaseURL
                .appendingPathComponent("models--argmaxinc--whisperkit-coreml", isDirectory: true)
                .appendingPathComponent("snapshots", isDirectory: true)
                .appendingPathComponent("openai_whisper-medium", isDirectory: true),
            menuBaseURL.appendingPathComponent("medium.download")
        ]

        try? fileManager.removeItem(at: menuBaseURL)
        try fileManager.createDirectory(at: smallURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: largeURL, withIntermediateDirectories: true)
        for mediumURL in mediumURLs {
            if mediumURL.pathExtension == "download" {
                try fileManager.createDirectory(at: mediumURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                fileManager.createFile(atPath: mediumURL.path, contents: Data("medium".utf8))
            } else {
                try fileManager.createDirectory(at: mediumURL, withIntermediateDirectories: true)
            }
        }
        defer { try? fileManager.removeItem(at: menuBaseURL) }

        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            fieldsByEvent[event, default: []].append(fields)
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            installedModelIDs: [.mediumMultilingual],
            phase: .failed,
            progressFraction: 0,
            detailText: "Medium Multilingual ready"
        )

        model.deleteSelectedWhisperRecognitionModel(fileManager: fileManager)
        try await Task.sleep(nanoseconds: 50_000_000)

        for mediumURL in mediumURLs {
            #expect(!fileManager.fileExists(atPath: mediumURL.path))
        }
        #expect(fileManager.fileExists(atPath: smallURL.path))
        #expect(fileManager.fileExists(atPath: largeURL.path))
        #expect(!model.whisperRecognitionMenuState.installedModelIDs.contains(.mediumMultilingual))
        #expect(model.whisperRecognitionMenuState.phase == .idle)
        #expect(model.whisperRecognitionMenuState.detailText == "Medium Multilingual deleted")
        #expect(fieldsByEvent["whisper_menu_model_delete_started"]?.last?["runtime_download_supported"] == .bool(true))
        if case let .int(deletedArtifactCount) = fieldsByEvent["whisper_menu_model_delete_completed"]?.last?["deleted_artifact_count"] {
            #expect(deletedArtifactCount >= mediumURLs.count)
        } else {
            #expect(Bool(false))
        }
        #expect(fieldsByEvent["whisper_menu_model_delete_completed"]?.last?["pruned_parent_directory_count"] != .int(0))
        #expect(!fileManager.fileExists(atPath: nestedMediumCacheURL.deletingLastPathComponent().path))
    }

    /// Owner (2026-08-05, medium 이어받기 기능 제거): a FAILED attempt leaves
    /// nothing behind — the HuggingFace staging tree is reclaimed with the
    /// partial model tree, and the rollback event no longer reports resume
    /// bytes.
    @Test func whisperMenuDownloadFailureRollbackPurgesStagingToo() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let partialMediumURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        let stagingURL = ContentViewModel.whisperMenuModelDownloadCacheDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        let incompleteURL = stagingURL
            .appendingPathComponent("TextDecoder.mlmodelc", isDirectory: true)
            .appendingPathComponent("weight.bin.etag.incomplete", isDirectory: false)

        try? fileManager.removeItem(at: partialMediumURL)
        try? fileManager.removeItem(at: stagingURL)
        try fileManager.createDirectory(at: partialMediumURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(
            at: incompleteURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 7, count: 64 * 1024).write(to: incompleteURL)
        defer {
            try? fileManager.removeItem(at: partialMediumURL)
            try? fileManager.removeItem(at: stagingURL)
        }

        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            fieldsByEvent[event, default: []].append(fields)
        })

        let removedCount = model.rollbackWhisperMenuModelDownloadFailure(
            modelID: .mediumMultilingual,
            fileManager: fileManager
        )

        #expect(removedCount > 0)
        #expect(!fileManager.fileExists(atPath: incompleteURL.path))
        #expect(!fileManager.fileExists(atPath: partialMediumURL.path))
        #expect(fieldsByEvent["whisper_menu_model_partial_download_preserved"] == nil)
        let removed = try #require(fieldsByEvent["whisper_menu_model_partial_download_removed"]?.last)
        #expect(removed["reason"] == .string("download_failed"))
        let rollback = try #require(fieldsByEvent["whisper_menu_model_download_rollback_completed"]?.last)
        #expect(rollback["removed_artifact_count"] == .int(removedCount))
        #expect(rollback["resumable_byte_count"] == nil)
    }

    /// Owner (2026-08-05, medium 이어받기 기능 제거): the CANCEL button reclaims
    /// the staging tree as well, and a delete afterwards still finds nothing.
    @Test func whisperMenuCancelPurgesStagingAndDeleteAfterwardsLeavesNothing() async throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let partialMediumURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        let stagingURL = ContentViewModel.whisperMenuModelDownloadCacheDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        let incompleteURL = stagingURL.appendingPathComponent("weight.bin.etag.incomplete", isDirectory: false)

        try? fileManager.removeItem(at: partialMediumURL)
        try? fileManager.removeItem(at: stagingURL)
        try fileManager.createDirectory(at: partialMediumURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: true)
        try Data(repeating: 5, count: 64 * 1024).write(to: incompleteURL)
        defer {
            try? fileManager.removeItem(at: partialMediumURL)
            try? fileManager.removeItem(at: stagingURL)
        }

        let model = ContentViewModel(previewMode: false)
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            phase: .downloading,
            progressFraction: 0.5,
            detailText: "Downloading Medium Multilingual"
        )
        model.whisperModelDownloadTask = Task { try? await Task.sleep(nanoseconds: 5_000_000_000) }

        model.cancelWhisperRecognitionModelDownload(fileManager: fileManager)
        // The cancel itself already reclaims the staging tree.
        #expect(!fileManager.fileExists(atPath: incompleteURL.path))

        model.deleteWhisperRecognitionModel(
            .mediumMultilingual,
            fileManager: fileManager
        )
        for _ in 0..<40 where fileManager.fileExists(atPath: partialMediumURL.path) {
            try await Task.sleep(nanoseconds: 50_000_000)
        }

        #expect(!fileManager.fileExists(atPath: incompleteURL.path))
        #expect(!fileManager.fileExists(atPath: stagingURL.path))
        #expect(!fileManager.fileExists(atPath: partialMediumURL.path))
    }

    /// Storage-pressure cleanup ("임시 파일 정리") reclaims the HuggingFace
    /// staging bytes wherever they are left.
    @Test func whisperMenuStoragePressureReclaimPurgesDownloadStaging() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let stagingURL = ContentViewModel.whisperMenuModelDownloadCacheDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        let incompleteURL = stagingURL.appendingPathComponent("weight.bin.etag.incomplete", isDirectory: false)

        try? fileManager.removeItem(at: stagingURL)
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: true)
        try Data(repeating: 9, count: 32 * 1024).write(to: incompleteURL)
        defer { try? fileManager.removeItem(at: stagingURL) }

        let removed = TaptionManagedCacheWorkspace.clearModelDownloadStaging(
            fileManager: fileManager
        )

        #expect(removed.allocatedByteCount > 0)
        #expect(removed.fileCount == 1)
        #expect(!fileManager.fileExists(atPath: incompleteURL.path))
    }

    @Test func whisperMenuModelDownloadSpaceShortfallNamesTheRealPrecondition() {
        let mediumBytes = Int64(1_529_654_233)
        let headroom = ContentViewModel.whisperMenuModelDownloadFreeSpaceHeadroomBytes

        // Enough room: no shortfall.
        #expect(ContentViewModel.whisperMenuModelDownloadSpaceShortfall(
            for: .mediumMultilingual,
            availableByteCount: mediumBytes + headroom
        ) == nil)

        // One byte short: blocked before a multi-gigabyte transfer starts.
        let shortfall = ContentViewModel.whisperMenuModelDownloadSpaceShortfall(
            for: .mediumMultilingual,
            availableByteCount: mediumBytes + headroom - 1
        )
        #expect(shortfall?.requiredByteCount == mediumBytes + headroom)
        #expect(shortfall?.availableByteCount == mediumBytes + headroom - 1)

        // Owner (2026-08-05, medium 이어받기 기능 제거): the whole artifact is
        // always what has to fit — nothing on disk is credited as already
        // downloaded.
        #expect(ContentViewModel.whisperMenuModelDownloadSpaceShortfall(
            for: .mediumMultilingual,
            availableByteCount: headroom + 1_000
        ) != nil)

        // Unknown capacity must never fail closed.
        #expect(ContentViewModel.whisperMenuModelDownloadSpaceShortfall(
            for: .mediumMultilingual,
            availableByteCount: nil
        ) == nil)

        // Models without a pinned artifact size are not preflighted.
        #expect(ContentViewModel.whisperMenuModelDownloadSpaceShortfall(
            for: .largeMultilingual,
            availableByteCount: 0
        ) == nil)

        // Small is pinned, so its download is preflighted like Medium.
        let smallBytes = Int64(486_487_465)
        #expect(ContentViewModel.whisperMenuModelDownloadSpaceShortfall(
            for: .smallMultilingual,
            availableByteCount: smallBytes + headroom
        ) == nil)
        let smallShortfall = ContentViewModel.whisperMenuModelDownloadSpaceShortfall(
            for: .smallMultilingual,
            availableByteCount: smallBytes + headroom - 1
        )
        #expect(smallShortfall?.requiredByteCount == smallBytes + headroom)
        #expect(smallShortfall?.availableByteCount == smallBytes + headroom - 1)
    }

    @Test func whisperMenuDownloadFailureDetailNamesFailureCategory() {
        #expect(ContentViewModel.whisperMenuDownloadErrorIsOutOfSpace(
            CocoaError(.fileWriteOutOfSpace)
        ))
        #expect(ContentViewModel.whisperMenuDownloadErrorIsOutOfSpace(
            NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        ))
        #expect(!ContentViewModel.whisperMenuDownloadErrorIsOutOfSpace(URLError(.timedOut)))

        let interrupted = AppUIStrings.speechModelDownloadInterruptedMessage(model: "Medium Multilingual")
        #expect(interrupted.contains("Medium Multilingual"))
        #expect(!interrupted.contains("{model}"))
        let needsSpace = AppUIStrings.speechModelDownloadNeedsFreeSpaceMessage(
            model: "Medium Multilingual",
            requiredSize: "1.79 GB",
            availableSize: "400 MB"
        )
        #expect(needsSpace.contains("1.79 GB"))
        #expect(needsSpace.contains("400 MB"))
        #expect(!needsSpace.contains("{required}"))
        #expect(!needsSpace.contains("{available}"))
    }

    @Test func whisperMenuMediumCatalogManifestEnablesDownload() throws {
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)
        )
        let decision = WhisperRecognitionModelExpansionGate.decision(for: .mediumMultilingual)

        #expect(descriptor.isRuntimeDownloadSupported)
        #expect(descriptor.hasPinnedArtifactManifest)
        #expect(descriptor.checksum == "63ada5372665eb271989af35fab8399503fb3487640f6c9aaf3e95b53ffe6aae")
        #expect(decision.isExpansionEligible)
        #expect(decision.isDownloadEnabled)
        #expect(decision.reason == "medium_catalog_manifest_pinned")
        #expect(decision.requiredProofFields.isEmpty)
    }

    @Test func mediumInstalledUsableLogSeparatesRuntimeUsabilityFromManifestGate() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let mediumURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: mediumURL)
        try createCompleteWhisperMenuModelFixture(at: mediumURL, fileManager: fileManager)
        defer { try? fileManager.removeItem(at: mediumURL) }

        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            installedModelIDs: [.mediumMultilingual],
            phase: .idle,
            progressFraction: 0,
            detailText: "Medium Multilingual ready"
        )
        model.whisperMenuModelURLsByID[.mediumMultilingual] = mediumURL

        model.startWhisperRecognition()

        #expect(rejectedFields.last?["reason"] == .string("missing_video"))
        #expect(rejectedFields.last?["model_gate_reason"] == .string("installed_usable"))
        #expect(rejectedFields.last?["model_installed_usable"] == .bool(true))
        #expect(rejectedFields.last?["manifest_gate_reason"] == .string("local_model_installed_manifest_not_required"))
        #expect(rejectedFields.last?["manifest_gate_original_reason"] == .string("medium_catalog_manifest_pinned"))
        #expect(rejectedFields.last?["manifest_gate_blocks_current_operation"] == .bool(false))
    }

    @Test func mediumPartialDirectoryReportsArtifactMissingInsteadOfUsable() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        let mediumURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: .mediumMultilingual,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: mediumURL)
        try fileManager.createDirectory(at: mediumURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: mediumURL) }

        var rejectedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_action_rejected" {
                rejectedFields.append(fields)
            }
        })
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            installedModelIDs: [.mediumMultilingual],
            phase: .idle,
            progressFraction: 0,
            detailText: "Medium Multilingual ready"
        )
        model.whisperMenuModelURLsByID[.mediumMultilingual] = mediumURL

        model.startWhisperRecognition()

        #expect(rejectedFields.last?["reason"] == .string("missing_video"))
        #expect(rejectedFields.last?["model_gate_reason"] == .string("installed_artifact_missing"))
        #expect(rejectedFields.last?["model_installed_usable"] == .bool(false))
        #expect(rejectedFields.last?["manifest_gate_reason"] == .string("medium_catalog_manifest_pinned"))
        #expect(rejectedFields.last?["manifest_gate_blocks_current_operation"] == .bool(false))
    }


    // MARK: - Owner batch 2026-08-04: Auto Caption menu items 4 and 5

    @Test func cutGapAlignmentSwitchPersistsAndIsReadOnceWhenARunStarts() {
        let defaults = UserDefaults.standard
        let key = "taption.autoCaption.alignCutsAndGapsOnStart"
        let restore = defaults.object(forKey: key)
        defer {
            if let restore {
                defaults.set(restore, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }

        AutoCaptionSettingsStore.saveCutGapAlignmentEnabled(false)
        #expect(!AutoCaptionSettingsStore.loadCutGapAlignmentEnabled())

        var startedFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_menu_recognition_started" {
                startedFields.append(fields)
            }
        })
        #expect(!model.autoCaptionAlignsCutsAndGapsOnStart)

        model.updateAutoCaptionAlignsCutsAndGapsOnStart(true)

        #expect(model.autoCaptionAlignsCutsAndGapsOnStart)
        #expect(AutoCaptionSettingsStore.loadCutGapAlignmentEnabled())
        // Persisted, not project state: a fresh model reads it back.
        #expect(ContentViewModel(previewMode: false).autoCaptionAlignsCutsAndGapsOnStart)

        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/cut-gap-alignment-source.mp4")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 120,
            currentFrame: 0,
            totalFrames: 3_600,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "cut-gap-alignment-source.mp4"
        )

        // Owner 2026-08-05: the launch selection is installed-aware now, so a
        // test of the WhisperKit path states its own installed STT1.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        // The concurrent cut lane is gated on external power, so this run states
        // its own route. Without it the lane is refused, and the product
        // deliberately disarms the run's alignment flag instead.
        model.startWhisperRecognition(
            powerAuthorization: AutoCaptionPowerRunPolicy.authorization(
                route: .externalPower,
                requestedCutPrecisionStep: model.clipAnalysisPrecisionStep
            )
        )
        defer { model.stopWhisperRecognition() }

        #expect(model.autoCaptionRunAlignsCutsAndGaps)
        #expect(startedFields.last?["cut_gap_alignment_enabled"] == .bool(true))

        // Flipping the switch mid-pass cannot change what the running pass does.
        model.updateAutoCaptionAlignsCutsAndGapsOnStart(false)
        #expect(!model.autoCaptionAlignsCutsAndGapsOnStart)
        #expect(model.autoCaptionRunAlignsCutsAndGaps)
    }

    @Test func selectingAModelUpdatesTheStatusWindowImmediately() {
        let model = ContentViewModel(previewMode: false)

        // Owner 2026-08-05: the launch selection is installed-aware, so this
        // status-window contract states the STT1 pick it is about.
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual, .mediumMultilingual]
        )

        #expect(model.whisperRecognitionMenuState.stt1ModelID == .smallMultilingual)
        #expect(
            model.whisperRecognitionMenuState.compactEnsembleStatusText
                == "STT1 on · STT2 off · VAD on"
        )

        model.selectWhisperRecognitionModel(.mediumMultilingual)
        #expect(
            model.whisperRecognitionMenuState.compactEnsembleStatusText
                == "STT1 on · STT2 queued · VAD on"
        )

        // Releasing STT1 promotes STT2; the window follows the same tap.
        model.selectWhisperRecognitionModel(.smallMultilingual)
        #expect(model.whisperRecognitionMenuState.stt1ModelID == .mediumMultilingual)
        #expect(
            model.whisperRecognitionMenuState.compactEnsembleStatusText
                == "STT1 on · STT2 off · VAD on"
        )

        // Deselecting everything is the only way back to `off`.
        model.selectWhisperRecognitionModel(.mediumMultilingual)
        #expect(!model.whisperRecognitionMenuState.hasSelectedModel)
        #expect(
            model.whisperRecognitionMenuState.compactEnsembleStatusText
                == "STT1 off · STT2 off · VAD on"
        )

        // A finished run's lane result cannot leak into the next selection.
        model.updateWhisperRecognitionMenuState(
            phase: .installed,
            progressFraction: 1,
            detailText: "Auto Caption complete",
            ensembleIndicators: ContentViewModel.whisperMenuEnsembleIndicators(
                stt1: .complete,
                stt2: .complete,
                vad: .complete
            )
        )
        model.selectWhisperRecognitionModel(.largeMultilingual)
        #expect(
            model.whisperRecognitionMenuState.compactEnsembleStatusText
                == "STT1 on · STT2 off · VAD complete"
        )
    }
}
