import Foundation
import Photos
import Testing
@testable import Taption

/// Pause/resume keeps committed chunks, store errors carry catalog copy, and a
/// new export first resolves a finished result that is not in Photos.
@MainActor
@Suite(.serialized)
struct BackgroundBurnedExportPauseAndUnsavedResultTests {
    // MARK: Pause never overwrites a committed chunk

    @Test
    func pauseRacingAChunkCommitKeepsTheCommittedChunkThroughResume() async throws {
        let rootURL = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = Self.makeSnapshot(projectIdentifier: "project:/fixture/pause-race.aiss")
        let range = try #require(BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        ).first)
        let signature = try #require(snapshot.outputConfiguration?.videoFormatSignature)
        let probe = RunnerProbe()

        let coordinator = BackgroundBurnedExportCoordinator(store: store) { job, store, report in
            guard await probe.beginRun() == 1 else {
                await probe.recordResumedChunkCount(job.completedChunks.count)
                throw CancellationError()
            }
            var rendering = job
            rendering.phase = .renderingVideo
            rendering.inFlightRange = range
            try await store.save(rendering)
            // The coordinator now holds the in-flight copy, without the chunk.
            await report(rendering)
            let directory = try await store.jobDirectoryURL(for: job.snapshot.jobID)
            let pendingURL = directory.appendingPathComponent("render-pending-race.mp4")
            try Data("committed chunk".utf8).write(to: pendingURL)
            let committed = try await store.commitChunk(
                temporaryURL: pendingURL,
                job: rendering,
                range: range,
                frameCount: range.frameCount,
                formatSignature: signature
            ).0
            // The user pauses after the commit but before its report arrives.
            await probe.pause(jobID: job.snapshot.jobID)
            try await store.save(committed)
            await report(committed)
            return committed
        }
        probe.coordinator = coordinator

        try await coordinator.start(snapshot: snapshot)
        for _ in 0..<300 where coordinator.job?.phase != .paused || coordinator.isStopping {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(coordinator.job?.phase == .paused)
        #expect(coordinator.isStopping == false)

        let persisted = try await store.loadJob(snapshot.jobID)
        #expect(persisted.completedChunks.count == 1)
        #expect(coordinator.job?.completedChunks.count == 1)
        let chunk = try #require(persisted.completedChunks.first)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let chunkURL = directory.appendingPathComponent(chunk.relativePath)
        #expect(FileManager.default.fileExists(atPath: chunkURL.path))

        await coordinator.resume(jobID: snapshot.jobID)
        for _ in 0..<300 where probe.resumedChunkCount == nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(probe.resumedChunkCount == 1)
        #expect(FileManager.default.fileExists(atPath: chunkURL.path))
        let afterResume = try await store.loadJob(snapshot.jobID)
        #expect(afterResume.completedChunks == persisted.completedChunks)
    }

    @Test
    func stopRecordAdoptsChunksCommittedAfterTheCallerReadTheJob() async throws {
        let rootURL = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = Self.makeSnapshot(projectIdentifier: "project:/fixture/stop-merge.aiss")
        let range = try #require(BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        ).first)
        var job = try await store.createJob(snapshot: snapshot)
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)
        let stale = job
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let pendingURL = directory.appendingPathComponent("render-pending-merge.mp4")
        try Data("chunk".utf8).write(to: pendingURL)
        _ = try await store.commitChunk(
            temporaryURL: pendingURL,
            job: job,
            range: range,
            frameCount: range.frameCount,
            formatSignature: try #require(snapshot.outputConfiguration?.videoFormatSignature)
        )

        var stop = stale
        stop.phase = .paused
        stop.stopReason = .userPaused
        let saved = try await store.saveKeepingCommittedProgress(stop)

        #expect(saved.completedChunks.count == 1)
        #expect(saved.phase == .paused)
        #expect(try await store.loadJob(snapshot.jobID).completedChunks.count == 1)
    }

    // MARK: Store errors carry catalog source copy

    @Test
    func storeErrorsDescribeThemselvesWithCatalogSourceCopy() {
        #expect(
            BackgroundBurnedExportJobStoreError.fileIntegrityFailure.localizedDescription
                == AppUIStrings.backgroundBurnedExportStorageFailedMessage
        )
        #expect(
            BackgroundBurnedExportJobStoreError.unsupportedSchema(9).localizedDescription
                == AppUIStrings.backgroundBurnedExportCheckpointUnavailableMessage
        )
        #expect(
            BackgroundBurnedExportJobStoreError.activeJobAlreadyExists.localizedDescription
                == AppUIStrings.backgroundBurnedExportAlreadyRunningMessage
        )
    }

    @Test
    func damagedChunkRecordsCatalogSourceCopyThatLocalizesToKorean() async throws {
        let rootURL = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = Self.makeSnapshot(projectIdentifier: "project:/fixture/damaged.aiss")
        let range = try #require(BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        ).first)
        var job = try await store.createJob(snapshot: snapshot)
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let pendingURL = directory.appendingPathComponent("render-pending-damaged.mp4")
        try Data("chunk".utf8).write(to: pendingURL)
        let committed = try await store.commitChunk(
            temporaryURL: pendingURL,
            job: job,
            range: range,
            frameCount: range.frameCount,
            formatSignature: try #require(snapshot.outputConfiguration?.videoFormatSignature)
        )
        try Data("damaged".utf8).write(
            to: directory.appendingPathComponent(committed.1.relativePath)
        )

        let validated = try await store.validateCompletedChunks(committed.0).0

        #expect(validated.lastError == AppUIStrings.backgroundBurnedExportChunkIntegrityFailedMessage)
        let korean = AppUILocalization(language: .korean).text(try #require(validated.lastError))
        #expect(korean == "저장된 렌더 지점이 없거나 무결성 검사를 통과하지 못했습니다.")
    }

    // MARK: A new export resolves an unsaved finished result first

    @Test
    func newExportWaitsForChoiceAndSaveToPhotosDeliversTheOldResultFirst() async throws {
        let fixture = try await Self.makeUnsavedCompletedResult(name: "unsaved-save")
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        var startCount = 0

        let deferred = fixture.coordinator.deferNewExportForUnsavedResult { startCount += 1 }

        #expect(deferred)
        #expect(fixture.coordinator.isUnsavedResultPromptPresented)
        #expect(fixture.coordinator.unsavedResultCanSaveToPhotos)
        #expect(startCount == 0)

        await fixture.coordinator.resolveUnsavedResult(.saveToPhotos)

        #expect(fixture.photos.saveCount == 1)
        #expect(fixture.coordinator.job?.photosAssetIdentifier == "photos-asset-1")
        #expect(fixture.coordinator.unsavedCompletedResult == nil)
        #expect(fixture.coordinator.isUnsavedResultPromptPresented == false)
        #expect(startCount == 1)
    }

    @Test
    func deleteRemovesTheUnsavedResultThenStartsTheNewExport() async throws {
        let fixture = try await Self.makeUnsavedCompletedResult(name: "unsaved-delete")
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        var startCount = 0

        #expect(fixture.coordinator.deferNewExportForUnsavedResult { startCount += 1 })
        await fixture.coordinator.resolveUnsavedResult(.delete)

        #expect(fixture.photos.saveCount == 0)
        #expect(fixture.coordinator.job == nil)
        #expect(fixture.coordinator.resultURL == nil)
        #expect(FileManager.default.fileExists(atPath: fixture.outputURL.path) == false)
        #expect(startCount == 1)
    }

    @Test
    func deletingACompletedResultClearsTheStatusChipAndItsFile() async throws {
        let fixture = try await Self.makeUnsavedCompletedResult(name: "chip-delete")
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let jobID = try #require(fixture.coordinator.job?.snapshot.jobID)
        fixture.coordinator.isDetailPresented = true

        await fixture.coordinator.deleteCompletedResult(jobID: jobID)

        #expect(fixture.coordinator.job == nil)
        #expect(fixture.coordinator.resultURL == nil)
        #expect(fixture.coordinator.isDetailPresented == false)
        #expect(FileManager.default.fileExists(atPath: fixture.outputURL.path) == false)
    }

    @Test
    func deletingAnotherJobIDLeavesTheCompletedResult() async throws {
        let fixture = try await Self.makeUnsavedCompletedResult(name: "chip-delete-other")
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }

        await fixture.coordinator.deleteCompletedResult(jobID: UUID())

        #expect(fixture.coordinator.job != nil)
        #expect(fixture.coordinator.resultURL != nil)
        #expect(FileManager.default.fileExists(atPath: fixture.outputURL.path))
    }

    @Test
    func cancelKeepsTheUnsavedResultAndStartsNothing() async throws {
        let fixture = try await Self.makeUnsavedCompletedResult(name: "unsaved-cancel")
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        var startCount = 0

        #expect(fixture.coordinator.deferNewExportForUnsavedResult { startCount += 1 })
        await fixture.coordinator.resolveUnsavedResult(.cancel)

        #expect(startCount == 0)
        #expect(fixture.photos.saveCount == 0)
        #expect(fixture.coordinator.unsavedCompletedResult != nil)
        #expect(FileManager.default.fileExists(atPath: fixture.outputURL.path))
        #expect(fixture.coordinator.isUnsavedResultPromptPresented == false)
    }

    @Test
    func failedPhotosSaveKeepsTheResultAndStartsNothing() async throws {
        let fixture = try await Self.makeUnsavedCompletedResult(name: "unsaved-save-fails")
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        fixture.photos.failSave = true
        var startCount = 0

        #expect(fixture.coordinator.deferNewExportForUnsavedResult { startCount += 1 })
        await fixture.coordinator.resolveUnsavedResult(.saveToPhotos)

        #expect(startCount == 0)
        #expect(fixture.coordinator.job?.phase == .needsUserAction)
        #expect(fixture.coordinator.isDetailPresented)
        #expect(FileManager.default.fileExists(atPath: fixture.outputURL.path))
    }

    @Test
    func resultAlreadyInPhotosNeedsNoDecision() async throws {
        let fixture = try await Self.makeUnsavedCompletedResult(name: "already-saved")
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        #expect(fixture.coordinator.deferNewExportForUnsavedResult {})
        await fixture.coordinator.resolveUnsavedResult(.saveToPhotos)
        var startCount = 0

        let deferred = fixture.coordinator.deferNewExportForUnsavedResult { startCount += 1 }

        #expect(deferred == false)
        #expect(fixture.coordinator.isUnsavedResultPromptPresented == false)
        #expect(startCount == 0)
    }

    // MARK: A finished export does not hold the top-bar chip (BGXPOS1126)

    @Test
    func keptResultChipLeavesAfterItsDetailSheetClosesAndStaysOfferedAtTheNextExport() async throws {
        let fixture = try await Self.makeUnsavedCompletedResult(name: "chip-acknowledge")
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        #expect(fixture.coordinator.showsStatusChip)

        fixture.coordinator.isDetailPresented = true
        #expect(fixture.coordinator.showsStatusChip)
        fixture.coordinator.isDetailPresented = false

        #expect(fixture.coordinator.showsStatusChip == false)
        #expect(fixture.coordinator.unsavedCompletedResult != nil)
        #expect(FileManager.default.fileExists(atPath: fixture.outputURL.path))
        #expect(fixture.coordinator.deferNewExportForUnsavedResult {})
    }

    @Test
    func resultSavedToPhotosShowsNoChip() async throws {
        let fixture = try await Self.makeUnsavedCompletedResult(name: "chip-photos")
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        #expect(fixture.coordinator.deferNewExportForUnsavedResult {})

        await fixture.coordinator.resolveUnsavedResult(.saveToPhotos)

        #expect(fixture.coordinator.job?.phase == .completed)
        #expect(fixture.coordinator.job?.photosAssetIdentifier != nil)
        #expect(fixture.coordinator.resultURL != nil)
        #expect(fixture.coordinator.showsStatusChip == false)
    }

    // MARK: Fixtures

    private struct UnsavedResultFixture {
        let rootURL: URL
        let coordinator: BackgroundBurnedExportCoordinator
        let photos: FakePhotosClient
        let outputURL: URL
    }

    /// A completed job whose output the user kept in FINALiER (not in Photos).
    private static func makeUnsavedCompletedResult(name: String) async throws -> UnsavedResultFixture {
        let rootURL = temporaryDirectory()
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(projectIdentifier: "project:/fixture/\(name).aiss")
        let outputURL = try await createDeliveringOutput(snapshot: snapshot, store: store)
        let photos = FakePhotosClient()
        let coordinator = BackgroundBurnedExportCoordinator(store: store, photosClient: photos)
        await coordinator.recoverPendingJob()
        await coordinator.confirmDelivery(jobID: snapshot.jobID, saveToPhotos: false)
        #expect(coordinator.job?.phase == .completed)
        #expect(coordinator.job?.photosAssetIdentifier == nil)
        #expect(coordinator.unsavedCompletedResult != nil)
        return UnsavedResultFixture(
            rootURL: rootURL,
            coordinator: coordinator,
            photos: photos,
            outputURL: outputURL
        )
    }

    private static func createDeliveringOutput(
        snapshot: BackgroundBurnedExportSnapshot,
        store: BackgroundBurnedExportJobStore
    ) async throws -> URL {
        var job = try await store.createJob(snapshot: snapshot)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let range = try #require(BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        ).first)
        let videoSignature = try #require(snapshot.outputConfiguration?.videoFormatSignature)
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)

        let pendingChunkURL = directory.appendingPathComponent("unsaved-test-chunk.mp4")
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

        let pendingOutputURL = directory.appendingPathComponent("unsaved-test-output.mp4")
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
            try #require(job.outputArtifact),
            jobID: snapshot.jobID
        )
    }

    private static func makeSnapshot(projectIdentifier: String) -> BackgroundBurnedExportSnapshot {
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

    private static func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("background-burned-export-pause-unsaved-\(UUID())")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @MainActor
    private final class RunnerProbe {
        weak var coordinator: BackgroundBurnedExportCoordinator?
        private(set) var runCount = 0
        private(set) var resumedChunkCount: Int?

        func beginRun() -> Int {
            runCount += 1
            return runCount
        }

        func recordResumedChunkCount(_ count: Int) {
            resumedChunkCount = count
        }

        func pause(jobID: UUID) async {
            await coordinator?.pause(jobID: jobID)
        }
    }

    @MainActor
    private final class FakePhotosClient: BackgroundBurnedExportPhotosClient {
        var saveCount = 0
        var failSave = false

        func authorizationStatus(for accessLevel: PHAccessLevel) -> PHAuthorizationStatus {
            .authorized
        }

        func existingVideoAssetIdentifier(localIdentifier: String?, filename: String) -> String? {
            localIdentifier
        }

        func saveVideo(at url: URL) async throws -> String {
            saveCount += 1
            if failSave { throw FakePhotosError.saveFailed }
            return "photos-asset-\(saveCount)"
        }
    }

    private enum FakePhotosError: Error {
        case saveFailed
    }
}
