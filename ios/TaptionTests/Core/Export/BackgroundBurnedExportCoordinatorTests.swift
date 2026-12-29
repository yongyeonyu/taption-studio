import Foundation
import Photos
import XCTest
@testable import Taption

@MainActor
final class BackgroundBurnedExportCoordinatorTests: XCTestCase {
    func testPreparationReservesOnlyItsProjectAndCancellationReleasesReservation() {
        let coordinator = BackgroundBurnedExportCoordinator(
            store: BackgroundBurnedExportJobStore(rootURL: temporaryDirectory())
        )

        XCTAssertTrue(coordinator.beginSnapshotPreparation(
            projectIdentifier: "project:/fixture/locked.aiss",
            projectDisplayName: "Locked"
        ))
        XCTAssertTrue(coordinator.isProjectLocked("project:/fixture/locked.aiss"))
        XCTAssertFalse(coordinator.isProjectLocked("project:/fixture/other.aiss"))

        coordinator.finishSnapshotPreparation()

        XCTAssertFalse(coordinator.isProjectLocked("project:/fixture/locked.aiss"))
    }

    func testSingleActiveJobKeepsItsProjectLockedUntilCancellation() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let coordinator = BackgroundBurnedExportCoordinator(store: store) { job, store, _ in
            var paused = job
            paused.phase = .paused
            paused.stopReason = .userPaused
            try await store.save(paused)
            return paused
        }
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/locked.aiss")

        try await coordinator.start(snapshot: snapshot)
        for _ in 0..<100 where coordinator.job?.phase != .paused {
            try await Task.sleep(nanoseconds: 10_000_000)
        }

        XCTAssertEqual(coordinator.job?.phase, .paused)
        XCTAssertTrue(coordinator.isProjectLocked("project:/fixture/locked.aiss"))
        XCTAssertFalse(coordinator.isProjectLocked("project:/fixture/other.aiss"))
        do {
            try await coordinator.start(snapshot: makeSnapshot(
                projectIdentifier: "project:/fixture/other.aiss"
            ))
            XCTFail("A second export must not enter the active slot.")
        } catch {
            XCTAssertEqual(error as? BackgroundBurnedExportCoordinatorError, .jobAlreadyActive)
        }

        await coordinator.cancel(jobID: snapshot.jobID)
        // A paused phase can be visible before the final store write returns.
        // Cancellation keeps the lock until that task has acknowledged it.
        for _ in 0..<200 where coordinator.job != nil || coordinator.isStopping {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNil(coordinator.job)
        XCTAssertFalse(coordinator.isStopping)
        XCTAssertFalse(coordinator.isProjectLocked("project:/fixture/locked.aiss"))
    }

    func testBackgroundingKeepsAUserPauseAndDoesNotAutoResumeOnReturn() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let coordinator = BackgroundBurnedExportCoordinator(store: store) { job, store, _ in
            var paused = job
            paused.phase = .paused
            paused.stopReason = .userPaused
            try await store.save(paused)
            return paused
        }
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/user-pause.aiss")
        try await coordinator.start(snapshot: snapshot)
        for _ in 0..<100 where coordinator.job?.phase != .paused {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(coordinator.job?.stopReason, .userPaused)

        await coordinator.applicationDidEnterBackground()
        await coordinator.applicationWillEnterForeground()

        XCTAssertEqual(coordinator.job?.phase, .paused)
        XCTAssertEqual(coordinator.job?.stopReason, .userPaused)
        await coordinator.cancel(jobID: snapshot.jobID)
    }

    func testConcurrentResumesStartOneRunThatKeepsOwningTheJob() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let calls = CallCounter()
        let coordinator = BackgroundBurnedExportCoordinator(store: store) { job, store, report in
            let call = await calls.next()
            var paused = job
            paused.phase = .paused
            paused.stopReason = .userPaused
            if call > 1 {
                try await Task.sleep(nanoseconds: 150_000_000)
                var update = job
                update.phaseProgress = 0.5
                await report(update)
            }
            try await store.save(paused)
            return paused
        }
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/double-resume.aiss")
        try await coordinator.start(snapshot: snapshot)
        for _ in 0..<100 where coordinator.job?.phase != .paused {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(coordinator.job?.phase, .paused)

        async let first: Void = coordinator.resume(jobID: snapshot.jobID)
        async let second: Void = coordinator.resume(jobID: snapshot.jobID)
        _ = await (first, second)
        for _ in 0..<200 where coordinator.job?.phase != .paused {
            try await Task.sleep(nanoseconds: 10_000_000)
        }

        // A stale second resume used to leave the old generation in place, so
        // the run was never recognised and the job stayed rendering forever.
        XCTAssertEqual(coordinator.job?.phase, .paused)
        let count = await calls.value
        XCTAssertEqual(count, 2)
        await coordinator.cancel(jobID: snapshot.jobID)
    }

    func testPhotosDeliverySuccessPersistsAssetIdentifier() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/photos-success.aiss")
        let outputURL = try await createDeliveringOutput(snapshot: snapshot, store: store)
        let photos = FakePhotosClient()
        let coordinator = BackgroundBurnedExportCoordinator(store: store, photosClient: photos)

        await coordinator.recoverPendingJob()
        XCTAssertEqual(coordinator.job?.phase, .needsUserAction)

        await coordinator.confirmDelivery(jobID: snapshot.jobID, saveToPhotos: true)

        XCTAssertEqual(coordinator.job?.phase, .completed)
        XCTAssertEqual(coordinator.job?.photosAssetIdentifier, "photos-asset-1")
        XCTAssertEqual(photos.saveCount, 1)
        XCTAssertEqual(coordinator.resultURL, outputURL)
        XCTAssertEqual(coordinator.job?.displayPercent, 100)
        XCTAssertEqual(coordinator.savedVideoMessage,
                       AppUIStrings.videoWithSubtitlesExportSavedToPhotosMessage(outputURL.lastPathComponent))
        coordinator.isDetailPresented = true
        coordinator.isDetailPresented = false
        XCTAssertNotNil(coordinator.savedVideoMessage)
        coordinator.acknowledgeSavedVideo()
        XCTAssertNil(coordinator.savedVideoMessage)
    }

    func testPhotosDeliverySuccessRemovesIntermediateArtifacts() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/photos-cleanup.aiss")
        let outputURL = try await createDeliveringOutput(snapshot: snapshot, store: store)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let chunksURL = directory.appendingPathComponent("chunks", isDirectory: true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: chunksURL.path))
        let coordinator = BackgroundBurnedExportCoordinator(store: store, photosClient: FakePhotosClient())

        await coordinator.recoverPendingJob()
        await coordinator.confirmDelivery(jobID: snapshot.jobID, saveToPhotos: true)

        XCTAssertEqual(coordinator.job?.phase, .completed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: chunksURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
    }

    func testPauseDuringPhotosSaveStillRecordsDeliveryAndNeverSavesTwice() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/photos-pause.aiss")
        _ = try await createDeliveringOutput(snapshot: snapshot, store: store)
        let photos = FakePhotosClient()
        let coordinator = BackgroundBurnedExportCoordinator(store: store, photosClient: photos)
        photos.onSave = { [weak coordinator] in
            await coordinator?.pause(jobID: snapshot.jobID)
            XCTAssertEqual(coordinator?.job?.phase, .paused)
            // A resume while the save is still running must not start a run.
            await coordinator?.resume(jobID: snapshot.jobID)
        }

        await coordinator.recoverPendingJob()
        await coordinator.confirmDelivery(jobID: snapshot.jobID, saveToPhotos: true)

        XCTAssertEqual(coordinator.job?.phase, .completed)
        XCTAssertEqual(coordinator.job?.photosAssetIdentifier, "photos-asset-1")
        XCTAssertFalse(coordinator.isStopping)
        let persisted = try await store.loadJob(snapshot.jobID)
        XCTAssertEqual(persisted.phase, .completed)
        XCTAssertEqual(persisted.photosAssetIdentifier, "photos-asset-1")

        await coordinator.resume(jobID: snapshot.jobID)
        XCTAssertEqual(coordinator.job?.phase, .completed)
        XCTAssertEqual(photos.saveCount, 1)
    }

    func testPhotosSaveFailureKeepsOutputAvailableForManualExport() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/photos-failure.aiss")
        let outputURL = try await createDeliveringOutput(snapshot: snapshot, store: store)
        let photos = FakePhotosClient()
        photos.failSave = true
        let coordinator = BackgroundBurnedExportCoordinator(store: store, photosClient: photos)

        await coordinator.recoverPendingJob()
        await coordinator.confirmDelivery(jobID: snapshot.jobID, saveToPhotos: true)

        XCTAssertEqual(coordinator.job?.phase, .needsUserAction)
        XCTAssertNil(coordinator.savedVideoMessage)
        XCTAssertEqual(photos.saveCount, 1)
        XCTAssertEqual(coordinator.resultURL, outputURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
    }

    func testPhotosPermissionDenialDoesNotDiscardOutputOrCallSave() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/photos-denied.aiss")
        let outputURL = try await createDeliveringOutput(snapshot: snapshot, store: store)
        let photos = FakePhotosClient()
        photos.addOnlyStatus = .denied
        photos.readWriteStatus = .denied
        let coordinator = BackgroundBurnedExportCoordinator(store: store, photosClient: photos)

        await coordinator.recoverPendingJob()
        await coordinator.confirmDelivery(jobID: snapshot.jobID, saveToPhotos: true)

        XCTAssertEqual(coordinator.job?.phase, .needsUserAction)
        XCTAssertEqual(photos.saveCount, 0)
        XCTAssertEqual(coordinator.resultURL, outputURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
    }

    func testAmbiguousPhotosSaveRecoversExistingAssetWithoutSavingAgain() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/photos-recovery.aiss")
        let outputURL = try await createDeliveringOutput(snapshot: snapshot, store: store)
        let photos = FakePhotosClient()
        photos.existingAssetIdentifier = "photos-asset-recovered"
        let coordinator = BackgroundBurnedExportCoordinator(store: store, photosClient: photos)

        await coordinator.recoverPendingJob()

        XCTAssertEqual(coordinator.job?.phase, .completed)
        XCTAssertEqual(coordinator.job?.photosAssetIdentifier, "photos-asset-recovered")
        XCTAssertEqual(photos.saveCount, 0)
        XCTAssertEqual(photos.existingLookupFilename, outputURL.lastPathComponent)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
    }

    func testCancelCancelsRunningJobImmediatelyAndNeverResurrects() async throws {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/zombie-cancel.aiss")
        let started = expectation(description: "runner started")
        let cancelled = expectation(description: "runner observed cancellation")

        let coordinator = BackgroundBurnedExportCoordinator(store: store) { job, _, _ in
            started.fulfill()
            do {
                try await Task.sleep(nanoseconds: 10_000_000_000)
                return job
            } catch is CancellationError {
                cancelled.fulfill()
                throw CancellationError()
            }
        }
        try await coordinator.start(snapshot: snapshot)
        await fulfillment(of: [started], timeout: 2)

        await coordinator.cancelActiveExport()
        await fulfillment(of: [cancelled], timeout: 2)

        for _ in 0..<200 where coordinator.job != nil || coordinator.isStopping {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNil(coordinator.job)
        XCTAssertFalse(coordinator.isStopping)
        XCTAssertFalse(coordinator.isMinimizedToBackgroundChip)

        let freshCoordinator = BackgroundBurnedExportCoordinator(
            store: BackgroundBurnedExportJobStore(rootURL: rootURL)
        )
        await freshCoordinator.recoverPendingJob()
        XCTAssertNil(freshCoordinator.job, "Cancelled job must not resurrect on recovery.")
    }

    func testMinimizeToBackgroundChipAndCancelDuringSnapshotPreparation() async {
        let rootURL = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let coordinator = BackgroundBurnedExportCoordinator(
            store: BackgroundBurnedExportJobStore(rootURL: rootURL)
        )

        XCTAssertTrue(
            BackgroundBurnedExportCoordinator.publishedKeyPathsForPrewarm()
                .contains(\BackgroundBurnedExportCoordinator.isMinimizedToBackgroundChip)
        )

        XCTAssertTrue(coordinator.beginSnapshotPreparation(
            projectIdentifier: "project:/fixture/bg-prep.aiss",
            projectDisplayName: "BG Prep"
        ))
        coordinator.minimizeToBackgroundChip()
        XCTAssertTrue(coordinator.isMinimizedToBackgroundChip)
        XCTAssertTrue(coordinator.showsStatusChip)

        await coordinator.cancelActiveExport()
        XCTAssertFalse(coordinator.isPreparingSnapshot)
        XCTAssertFalse(coordinator.isStopping)
        XCTAssertFalse(coordinator.isMinimizedToBackgroundChip)
        XCTAssertFalse(coordinator.showsStatusChip)
    }

    private func createDeliveringOutput(
        snapshot: BackgroundBurnedExportSnapshot,
        store: BackgroundBurnedExportJobStore
    ) async throws -> URL {
        var job = try await store.createJob(snapshot: snapshot)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let range = try XCTUnwrap(BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        ).first)
        let videoSignature = try XCTUnwrap(snapshot.outputConfiguration?.videoFormatSignature)
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)

        let pendingChunkURL = directory.appendingPathComponent("photos-test-chunk.mp4")
        try Data("chunk fixture".utf8).write(to: pendingChunkURL)
        job = try await store.commitChunk(
            temporaryURL: pendingChunkURL,
            job: job,
            range: range,
            frameCount: range.frameCount,
            formatSignature: videoSignature
        ).0
        job.phase = .processingAudio
        try await store.save(job)
        job = try await store.markAudioStageComplete(job)
        job.phase = .assembling
        try await store.save(job)

        let pendingOutputURL = directory.appendingPathComponent("photos-test-output.mp4")
        try Data("assembled output fixture".utf8).write(to: pendingOutputURL)
        job = try await store.commitArtifact(
            temporaryURL: pendingOutputURL,
            job: job,
            kind: .output,
            formatSignature: videoSignature
        ).0
        job.phase = .delivering
        job.deliveryNeedsUserConfirmation = true
        try await store.save(job)
        return try await store.resolveArtifactURL(
            try XCTUnwrap(job.outputArtifact),
            jobID: snapshot.jobID
        )
    }

    private func makeSnapshot(projectIdentifier: String) -> BackgroundBurnedExportSnapshot {
        BackgroundBurnedExportSnapshot(
            jobID: UUID(),
            projectIdentifier: projectIdentifier,
            projectGeneration: "generation-1",
            projectDisplayName: "Fixture",
            sourceDisplayName: "fixture.mov",
            standaloneMedia: BackgroundBurnedExportMediaAsset(
                sourceIdentifier: "fixture-source",
                clipIDs: [],
                relativePath: "inputs/fixture.mov",
                byteCount: 4,
                sha256: String(repeating: "a", count: 64)
            ),
            frameRateNumerator: 60_000,
            frameRateDenominator: 1_001,
            totalFrameCount: 8,
            subtitles: [],
            styleSettings: SubtitleStyleSettings(),
            canvasSettings: .default,
            presentationReferenceWidth: 1_024,
            outputFormat: .mp4,
            outputConfiguration: BackgroundBurnedExportOutputConfiguration(
                outputFormat: .mp4,
                renderWidth: 1_280,
                renderHeight: 720,
                frameRateNumerator: 60_000,
                frameRateDenominator: 1_001,
                videoCodecIdentifier: "h264",
                profileIdentifier: "H264_Main_AutoLevel",
                bitDepth: 8,
                colorSpaceIdentifier: "bt709",
                videoAverageBitRate: 4_000_000,
                performanceModeIdentifier: "fast_hardware",
                av1PresetIdentifier: nil,
                av1RateControlIdentifier: nil,
                av1ColorMetadata: nil,
                audioCodecIdentifier: "aac",
                audioSampleRate: 48_000,
                audioChannelCount: 2,
                audioBitRate: 192_000
            ),
            renderResources: .init()
        )
    }

    private func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("background-burned-export-coordinator-\(UUID())")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @MainActor
    private final class FakePhotosClient: BackgroundBurnedExportPhotosClient {
        var addOnlyStatus: PHAuthorizationStatus = .authorized
        var readWriteStatus: PHAuthorizationStatus = .authorized
        var existingAssetIdentifier: String?
        var existingLookupFilename: String?
        var saveCount = 0
        var failSave = false
        var onSave: (() async -> Void)?

        func authorizationStatus(for accessLevel: PHAccessLevel) -> PHAuthorizationStatus {
            switch accessLevel {
            case .addOnly: addOnlyStatus
            case .readWrite: readWriteStatus
            @unknown default: .denied
            }
        }

        func existingVideoAssetIdentifier(localIdentifier: String?, filename: String) -> String? {
            existingLookupFilename = filename
            return existingAssetIdentifier ?? localIdentifier
        }

        func saveVideo(at url: URL) async throws -> String {
            saveCount += 1
            if failSave { throw FakePhotosError.saveFailed }
            await onSave?()
            return "photos-asset-1"
        }
    }

    private enum FakePhotosError: Error {
        case saveFailed
    }
}

private actor CallCounter {
    private(set) var value = 0
    func next() -> Int { value += 1; return value }
}

