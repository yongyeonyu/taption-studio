import CryptoKit
import Darwin
import Foundation
import XCTest
@testable import Taption

final class BackgroundBurnedExportJobStoreTests: XCTestCase {
    func testRationalFrameChunksStayContiguousForLongFractionalRateTimeline() {
        let ranges = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: 74_944,
            frameRateNumerator: 60_000,
            frameRateDenominator: 1_001
        )

        XCTAssertEqual(ranges.first, .init(startFrame: 0, endFrame: 599))
        XCTAssertEqual(ranges.last?.endFrame, 74_944)
        XCTAssertEqual(ranges.reduce(0) { $0 + $1.frameCount }, 74_944)
        XCTAssertTrue(zip(ranges, ranges.dropFirst()).allSatisfy { pair in
            pair.0.endFrame == pair.1.startFrame
        })
        XCTAssertTrue(ranges.allSatisfy { $0.frameCount > 0 && $0.frameCount <= 599 })
    }

    func testStorePreservesImmutableStyleWidthAndAllowsOnlyOneActiveJob() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(
            referenceWidth: 1_366,
            subtitles: [
                SubtitleSegment(
                    index: 0,
                    start: 0,
                    end: 1,
                    text: "speaker line",
                    speaker: "S1",
                    speakerLineAssignments: ["S1"]
                )
            ],
            styleSettings: SubtitleStyleSettings(fontSize: 58)
        )

        let created = try await store.createJob(snapshot: snapshot)
        let reopened = try await store.loadJob(snapshot.jobID)
        XCTAssertEqual(reopened.snapshot.presentationReferenceWidth, 1_366)
        XCTAssertEqual(reopened.snapshot.styleSettings.fontSize, 58)
        XCTAssertEqual(reopened.snapshot.subtitles, snapshot.subtitles)
        XCTAssertEqual(reopened.snapshot.outputConfiguration, snapshot.outputConfiguration)
        XCTAssertEqual(reopened.snapshot.renderResources, snapshot.renderResources)
        XCTAssertEqual(reopened.executionGeneration, created.executionGeneration)

        do {
            _ = try await store.createJob(snapshot: makeSnapshot())
            XCTFail("A second active job must be rejected.")
        } catch {
            XCTAssertEqual(error as? BackgroundBurnedExportJobStoreError, .activeJobAlreadyExists)
        }

        var completed = reopened
        completed.phase = .completed
        try await store.save(completed)
        _ = try await store.createJob(snapshot: makeSnapshot())
    }

    func testVersionTwoSnapshotReadsWithLoudnessNormalizationDisabled() throws {
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(makeSnapshot())) as? [String: Any]
        )
        object["schemaVersion"] = 2
        object.removeValue(forKey: "loudnessNormalization")
        let migrated = try JSONDecoder().decode(
            BackgroundBurnedExportSnapshot.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        XCTAssertTrue(migrated.isValid())
        XCTAssertEqual(migrated.schemaVersion, 2)
        XCTAssertNil(migrated.loudnessNormalization)
    }

    func testLoudnessCorrectionStateAllowsOnlyOnePersistableCorrection() {
        let settings = BackgroundBurnedExportLoudnessSettings(
            enabled: true,
            targetLUFS: -16,
            maximumTruePeakDBTP: -1,
            inputIdentifier: String(repeating: "a", count: 64)
        )
        var job = BackgroundBurnedExportJob(snapshot: makeSnapshot(loudnessSettings: settings))
        XCTAssertTrue(job.loudnessStateIsValid)
        job.loudnessCorrectionCount = 1
        job.correctiveGainDB = -0.5
        XCTAssertTrue(job.loudnessStateIsValid)
        job.loudnessCorrectionCount = 2
        XCTAssertFalse(job.loudnessStateIsValid)
    }

    func testStagingDirectoryReservesSingleSlotAndIsDiscardedAfterInterruptedPreparation() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let stagingURL = try await store.createStagingDirectory(jobID: UUID())

        do {
            _ = try await store.createStagingDirectory(jobID: UUID())
            XCTFail("Only one export may stage inputs at a time.")
        } catch {
            XCTAssertEqual(error as? BackgroundBurnedExportJobStoreError, .activeJobAlreadyExists)
        }

        try await store.discardIncompleteStagingDirectories()
        XCTAssertFalse(FileManager.default.fileExists(atPath: stagingURL.path))
        _ = try await store.createJob(snapshot: makeSnapshot())
    }

    func testStagedInputChecksumIsCheckedBeforeRender() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let jobID = UUID()
        let stagingURL = try await store.createStagingDirectory(jobID: jobID)
        let sourceURL = rootURL.appendingPathComponent("source.mov")
        try Data([1, 2, 3, 4]).write(to: sourceURL)
        let media = try await store.copyInput(
            from: sourceURL,
            jobID: jobID,
            sourceIdentifier: "fixture",
            clipIDs: []
        )
        let snapshot = makeSnapshot(jobID: jobID, standaloneMedia: media)
        _ = try await store.createJob(snapshot: snapshot)
        try await store.validateInputFiles(for: snapshot)

        try Data([4, 3, 2, 1]).write(to: media.fileURL(in: stagingURL))
        do {
            try await store.validateInputFiles(for: snapshot)
            XCTFail("Changed source bytes must invalidate the recovery input.")
        } catch {
            XCTAssertEqual(error as? BackgroundBurnedExportJobStoreError, .fileIntegrityFailure)
        }
    }

    func testPinnedRenderResourcesSurviveReloadAndRejectChangedBytes() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let jobID = UUID()
        _ = try await store.createStagingDirectory(jobID: jobID)
        let inputURL = rootURL.appendingPathComponent("source.mov")
        try Data([1, 2, 3, 4]).write(to: inputURL)
        let media = try await store.copyInput(
            from: inputURL,
            jobID: jobID,
            sourceIdentifier: "fixture-source",
            clipIDs: []
        )
        let sourceURL = rootURL.appendingPathComponent("avatar-fixture.png")
        try Data([0x89, 0x50, 0x4e, 0x47]).write(to: sourceURL)
        let pinnedFile = try await store.copyRenderResource(
            from: sourceURL,
            jobID: jobID,
            relativePath: "render-resources/avatars/avatar-fixture.png"
        )
        let resources = BackgroundBurnedExportRenderResourcesSnapshot(
            legacyAvatars: [
                BackgroundBurnedExportPinnedLegacyAvatar(
                    assetID: "fixture",
                    file: pinnedFile
                )
            ]
        )
        let snapshot = makeSnapshot(
            jobID: jobID,
            standaloneMedia: media,
            renderResources: resources
        )
        _ = try await store.createJob(snapshot: snapshot)
        let reopened = try await store.loadJob(jobID)
        XCTAssertEqual(reopened.snapshot.outputConfiguration, snapshot.outputConfiguration)
        XCTAssertEqual(reopened.snapshot.renderResources, resources)
        try await store.validateInputFiles(for: reopened.snapshot)

        let directory = try await store.jobDirectoryURL(for: jobID)
        try Data([0x00]).write(to: pinnedFile.fileURL(in: directory))
        do {
            try await store.validateInputFiles(for: reopened.snapshot)
            XCTFail("Changed render resources must invalidate the recovery snapshot.")
        } catch {
            XCTAssertEqual(error as? BackgroundBurnedExportJobStoreError, .fileIntegrityFailure)
        }
    }

    func testRenderResourceSnapshotRejectsUnsafeRelativePath() {
        let unsafeFile = BackgroundBurnedExportFileAsset(
            relativePath: "render-resources/../outside.png",
            byteCount: 1,
            sha256: String(repeating: "a", count: 64)
        )
        let snapshot = makeSnapshot(
            renderResources: BackgroundBurnedExportRenderResourcesSnapshot(
                legacyAvatars: [
                    BackgroundBurnedExportPinnedLegacyAvatar(
                        assetID: "fixture",
                        file: unsafeFile
                    )
                ]
            )
        )

        XCTAssertFalse(unsafeFile.isValid)
        XCTAssertFalse(snapshot.isValid())
    }

    func testChunkIsPublishedBeforeItsManifestReferenceAndCorruptionRollsBackFromThatRange() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(totalFrameCount: 1_000)
        var initialJob = try await store.createJob(snapshot: snapshot)
        let firstRange = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )[0]
        initialJob.phase = .renderingVideo
        initialJob.inFlightRange = firstRange
        try await store.save(initialJob)
        let jobDirectory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let temporaryURL = jobDirectory.appendingPathComponent("pending.mov")
        try Data([1, 2, 3, 4]).write(to: temporaryURL)

        let committed = try await store.commitChunk(
            temporaryURL: temporaryURL,
            job: initialJob,
            range: firstRange,
            frameCount: firstRange.frameCount,
            formatSignature: "hevc-1920x1080-10bit"
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: temporaryURL.path))
        XCTAssertEqual(committed.0.completedChunks, [committed.1])
        let persisted = try await store.loadJob(snapshot.jobID)
        XCTAssertEqual(persisted.completedFrameCount, 599)

        let chunkURL = jobDirectory.appendingPathComponent(committed.1.relativePath)
        try Data([9, 9, 9, 9]).write(to: chunkURL)
        let validated = try await store.validateCompletedChunks(committed.0)
        XCTAssertEqual(validated.1, 0)
        XCTAssertTrue(validated.0.completedChunks.isEmpty)
        XCTAssertEqual(validated.0.phase, .renderingVideo)
        XCTAssertFalse(FileManager.default.fileExists(atPath: chunkURL.path))
    }

    func testCanonicalChunksResumeFromTheNextPlannedRange() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(totalFrameCount: 1_000)
        var job = try await store.createJob(snapshot: snapshot)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let ranges = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )

        for range in ranges.prefix(2) {
            job.phase = .renderingVideo
            job.inFlightRange = range
            try await store.save(job)
            let temporaryURL = directory.appendingPathComponent("pending-\(range.startFrame).mov")
            try Data([UInt8(range.startFrame % 255 + 1)]).write(to: temporaryURL)
            job = try await store.commitChunk(
                temporaryURL: temporaryURL,
                job: job,
                range: range,
                frameCount: range.frameCount,
                formatSignature: "hevc-1920x1080-10bit"
            ).0
        }

        let reopened = try await store.loadJob(snapshot.jobID)
        let validated = try await store.validateCompletedChunks(reopened)
        XCTAssertEqual(validated.1, ranges[1].endFrame)
        XCTAssertEqual(validated.0.completedChunks.map(\.range), Array(ranges.prefix(2)))
    }

    func testAudioArtifactHashIsVerifiedBeforeReuse() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot()
        var job = try await store.createJob(snapshot: snapshot)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let videoRange = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )[0]
        job.phase = .renderingVideo
        job.inFlightRange = videoRange
        try await store.save(job)
        let videoPendingURL = directory.appendingPathComponent("video-pending.mov")
        try Data([5, 6, 7, 8]).write(to: videoPendingURL)
        job = try await store.commitChunk(
            temporaryURL: videoPendingURL,
            job: job,
            range: videoRange,
            frameCount: videoRange.frameCount,
            formatSignature: "hevc-1920x1080-10bit"
        ).0
        job.phase = .processingAudio
        job.inFlightRange = nil
        try await store.save(job)
        let pendingURL = directory.appendingPathComponent("audio-pending.m4a")
        try Data([1, 2, 3, 4]).write(to: pendingURL)
        let committed = try await store.commitArtifact(
            temporaryURL: pendingURL,
            job: job,
            kind: .audio,
            formatSignature: "continuous-aac-m4a-v1"
        )
        XCTAssertTrue(committed.0.audioStageComplete)
        let artifact = try XCTUnwrap(committed.0.audioArtifact)
        _ = try await store.resolveArtifactURL(artifact, jobID: snapshot.jobID)

        let artifactURL = directory.appendingPathComponent(artifact.relativePath)
        try Data([9, 9, 9, 9]).write(to: artifactURL)
        let validated = try await store.validateCompletedChunks(committed.0)
        XCTAssertNil(validated.0.audioArtifact)
        XCTAssertFalse(validated.0.audioStageComplete)
        XCTAssertFalse(FileManager.default.fileExists(atPath: artifactURL.path))
        let persisted = try await store.loadJob(snapshot.jobID)
        XCTAssertNil(persisted.audioArtifact)
    }

    func testCheckpointManifestRejectsUnsafeRelativePath() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(totalFrameCount: 8)
        var job = try await store.createJob(snapshot: snapshot)
        let range = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )[0]
        job.completedChunks = [
            BackgroundBurnedExportChunk(
                range: range,
                relativePath: "chunks/../job.json",
                frameCount: range.frameCount,
                formatSignature: "hevc",
                byteCount: 1,
                sha256: String(repeating: "a", count: 64)
            )
        ]

        do {
            try await store.save(job)
            XCTFail("Checkpoint paths must stay within their artifact directories.")
        } catch {
            XCTAssertEqual(error as? BackgroundBurnedExportJobStoreError, .invalidManifest)
        }
    }

    func testUnsafeCheckpointPathRollsBackWithoutDeletingTheJobManifest() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(totalFrameCount: 8)
        var job = try await store.createJob(snapshot: snapshot)
        let range = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )[0]
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let pendingURL = directory.appendingPathComponent("pending.mov")
        try Data([1, 2, 3]).write(to: pendingURL)
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)
        job = try await store.commitChunk(
            temporaryURL: pendingURL,
            job: job,
            range: range,
            frameCount: range.frameCount,
            formatSignature: "hevc"
        ).0
        let orphanedChunk = try XCTUnwrap(job.completedChunks.first?.relativePath)
        let damagedChunk = BackgroundBurnedExportChunk(
            range: range,
            relativePath: "chunks/../job.json",
            frameCount: range.frameCount,
            formatSignature: "hevc",
            byteCount: 1,
            sha256: String(repeating: "a", count: 64)
        )
        job.completedChunks = [damagedChunk]
        try JSONEncoder().encode(job).write(
            to: directory.appendingPathComponent("job.json"),
            options: .atomic
        )

        let loaded = try await store.loadJob(snapshot.jobID)
        let validated = try await store.validateCompletedChunks(loaded)

        XCTAssertTrue(validated.0.completedChunks.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent("job.json").path
        ))
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent(orphanedChunk).path
        ))
        let recovered = try await store.loadJob(snapshot.jobID)
        XCTAssertTrue(recovered.completedChunks.isEmpty)
    }

    func testManifestHashMismatchRollsBackFromTheFirstInvalidRange() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(totalFrameCount: 1_000)
        var job = try await store.createJob(snapshot: snapshot)
        let range = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )[0]
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let pendingURL = directory.appendingPathComponent("pending.mov")
        try Data([1, 2, 3]).write(to: pendingURL)
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)
        job = try await store.commitChunk(
            temporaryURL: pendingURL,
            job: job,
            range: range,
            frameCount: range.frameCount,
            formatSignature: "hevc"
        ).0
        let committed = try XCTUnwrap(job.completedChunks.first)
        job.completedChunks[0] = BackgroundBurnedExportChunk(
            range: committed.range,
            relativePath: committed.relativePath,
            frameCount: committed.frameCount,
            formatSignature: committed.formatSignature,
            byteCount: committed.byteCount,
            sha256: String(repeating: "a", count: 64)
        )
        try JSONEncoder().encode(job).write(
            to: directory.appendingPathComponent("job.json"),
            options: .atomic
        )

        let loaded = try await store.loadJob(snapshot.jobID)
        let validated = try await store.validateCompletedChunks(loaded)

        XCTAssertTrue(validated.0.completedChunks.isEmpty)
        XCTAssertEqual(validated.1, 0)
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent(committed.relativePath).path
        ))
    }

    func testRecoveryRemovesUnreferencedArtifactsAndPendingFiles() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot()
        let job = try await store.createJob(snapshot: snapshot)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let paths = [
            "chunks/orphan.mp4",
            "audio/orphan.m4a",
            "output/orphan.mp4",
            "render-pending-interrupted.mp4",
            "audio-pending-interrupted.m4a",
            "output-pending-interrupted.mp4"
        ]
        for path in paths {
            let fileURL = directory.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data([1]).write(to: fileURL)
        }

        _ = try await store.validateCompletedChunks(job)

        XCTAssertTrue(paths.allSatisfy {
            !FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path)
        })
    }

    func testAudioStageCannotCompleteBeforeEnteringAudioPhase() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(totalFrameCount: 8)
        var job = try await store.createJob(snapshot: snapshot)
        let range = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )[0]
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let chunkURL = directory.appendingPathComponent("video-pending.mov")
        try Data([1, 2, 3]).write(to: chunkURL)
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)
        job = try await store.commitChunk(
            temporaryURL: chunkURL,
            job: job,
            range: range,
            frameCount: range.frameCount,
            formatSignature: "hevc"
        ).0
        job.phase = .assembling
        try await store.save(job)

        do {
            _ = try await store.markAudioStageComplete(job)
            XCTFail("The audio stage can only complete while processing audio.")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testCompletedDeliveryCleanupKeepsOutputAndRemovesIntermediateFiles() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(totalFrameCount: 8)
        var job = try await store.createJob(snapshot: snapshot)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let inputMedia = try XCTUnwrap(snapshot.standaloneMedia)
        let inputURL = inputMedia.fileURL(in: directory)
        try FileManager.default.createDirectory(
            at: inputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data([7]).write(to: inputURL)

        let range = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )[0]
        let chunkURL = directory.appendingPathComponent("video-pending.mov")
        try Data([1, 2, 3]).write(to: chunkURL)
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)
        job = try await store.commitChunk(
            temporaryURL: chunkURL,
            job: job,
            range: range,
            frameCount: range.frameCount,
            formatSignature: "hevc"
        ).0
        job.phase = .processingAudio
        try await store.save(job)
        job = try await store.markAudioStageComplete(job)
        job.phase = .assembling
        try await store.save(job)
        let pendingOutputURL = directory.appendingPathComponent("output-pending.mp4")
        try Data([4, 5, 6]).write(to: pendingOutputURL)
        job = try await store.commitArtifact(
            temporaryURL: pendingOutputURL,
            job: job,
            kind: .output,
            formatSignature: "mp4-hevc"
        ).0
        job.phase = .completed
        try await store.save(job)

        let chunkPath = try XCTUnwrap(job.completedChunks.first?.relativePath)
        let outputArtifact = try XCTUnwrap(job.outputArtifact)
        let outputURL = directory.appendingPathComponent(outputArtifact.relativePath)
        try await store.removeIntermediateArtifacts(for: snapshot.jobID)

        XCTAssertFalse(FileManager.default.fileExists(atPath: inputURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent(chunkPath).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
        let completed = try await store.loadMostRecentCompletedResult()
        XCTAssertNotNil(completed)
    }

    func testNewJobRemovesOlderPhotosConfirmedJobAndKeepsUnconfirmedResult() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let now = Date()

        let deliveredSnapshot = makeSnapshot(createdAt: now.addingTimeInterval(-300))
        var delivered = try await store.createJob(snapshot: deliveredSnapshot)
        delivered.phase = .completed
        delivered.photosAssetIdentifier = "photos-asset-delivered"
        try await store.save(delivered)

        let keptSnapshot = makeSnapshot(createdAt: now.addingTimeInterval(-200))
        var kept = try await store.createJob(snapshot: keptSnapshot)
        kept.phase = .completed
        try await store.save(kept)

        let unconfirmedSnapshot = makeSnapshot(createdAt: now.addingTimeInterval(-100))
        var unconfirmed = try await store.createJob(snapshot: unconfirmedSnapshot)
        unconfirmed.phase = .completed
        unconfirmed.photosAssetIdentifier = "photos-asset-uncertain"
        unconfirmed.deliveryNeedsUserConfirmation = true
        try await store.save(unconfirmed)

        let deliveredDirectory = try await store.jobDirectoryURL(for: deliveredSnapshot.jobID)
        let keptDirectory = try await store.jobDirectoryURL(for: keptSnapshot.jobID)
        let unconfirmedDirectory = try await store.jobDirectoryURL(for: unconfirmedSnapshot.jobID)
        // Creating the second and third jobs already pruned the first one.
        XCTAssertFalse(FileManager.default.fileExists(atPath: deliveredDirectory.path))

        let activeSnapshot = makeSnapshot(createdAt: now)
        _ = try await store.createJob(snapshot: activeSnapshot)
        let activeDirectory = try await store.jobDirectoryURL(for: activeSnapshot.jobID)

        // Never saved to Photos, or delivery still undecided: the only copy stays.
        XCTAssertTrue(FileManager.default.fileExists(atPath: keptDirectory.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unconfirmedDirectory.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: activeDirectory.path))
        let removedAgain = try await store.removeDeliveredJobs(
            createdBefore: .distantFuture,
            keeping: activeSnapshot.jobID
        )
        XCTAssertEqual(removedAgain, [])
    }

    func testCommitRejectsGapOrDuplicateFrameRange() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(totalFrameCount: 8)
        let job = try await store.createJob(snapshot: snapshot)
        let jobDirectory = try await store.jobDirectoryURL(for: snapshot.jobID)
        let temporaryURL = jobDirectory.appendingPathComponent("gap.mov")
        try Data([1]).write(to: temporaryURL)

        do {
            _ = try await store.commitChunk(
                temporaryURL: temporaryURL,
                job: job,
                range: .init(startFrame: 1, endFrame: 5),
                frameCount: 4,
                formatSignature: "hevc"
            )
            XCTFail("A non-contiguous range must not become a checkpoint.")
        } catch {
            XCTAssertEqual(error as? BackgroundBurnedExportJobStoreError, .invalidChunk)
        }
    }

    func testRecoveryPolicyPreservesUserPauseAndMakesAmbiguousExpirationManual() {
        XCTAssertEqual(
            BackgroundBurnedExportRecoveryPolicy.action(
                phase: .paused,
                stopReason: .userPaused,
                deliveryNeedsUserConfirmation: false
            ),
            .keepPaused
        )
        XCTAssertEqual(
            BackgroundBurnedExportRecoveryPolicy.action(
                phase: .renderingVideo,
                stopReason: .userPaused,
                deliveryNeedsUserConfirmation: false
            ),
            .keepPaused
        )
        XCTAssertEqual(
            BackgroundBurnedExportRecoveryPolicy.action(
                phase: .recoveryRequired,
                stopReason: .systemExpiration,
                deliveryNeedsUserConfirmation: false
            ),
            .requireResume
        )
        XCTAssertEqual(
            BackgroundBurnedExportRecoveryPolicy.action(
                phase: .renderingVideo,
                stopReason: nil,
                deliveryNeedsUserConfirmation: false
            ),
            .resumeAutomatically
        )
        XCTAssertEqual(
            BackgroundBurnedExportRecoveryPolicy.action(
                phase: .delivering,
                stopReason: nil,
                deliveryNeedsUserConfirmation: true
            ),
            .resolveDelivery
        )
    }

    func testManifestRebasingMovesStoredClipPathsIntoTheCurrentContainer() {
        let jobID = UUID()
        let directory = URL(fileURLWithPath: "/private/var/mobile/Containers/Data/Application/NEW/Library/Application Support/BackgroundBurnedExports/\(jobID.uuidString.lowercased())", isDirectory: true)
        let id = jobID.uuidString.lowercased()
        let escaped = #"{"a":"file:\/\/\/private\/var\/OLD\/BackgroundBurnedExports\/\#(id)\/inputs\/a.mov","b":"file:///private/var/OLD2/BackgroundBurnedExports/\#(id)/inputs/b.mov","c":"https://example.com/\#(id)"}"#
        let rebased = BackgroundBurnedExportJobStore.manifestDataRebasingJobDirectory(
            Data(escaped.utf8), jobID: jobID, directory: directory
        )
        // The tail after the job id keeps its JSON `\/` escaping, which decodes
        // to the same URL; compare without it.
        let text = (rebased.flatMap { String(data: $0, encoding: .utf8) } ?? "")
            .replacingOccurrences(of: "\\", with: "")
        XCTAssertFalse(text.contains("OLD"))
        XCTAssertTrue(text.contains("/Containers/Data/Application/NEW/Library/Application%20Support/BackgroundBurnedExports/\(id)/inputs/a.mov"))
        XCTAssertTrue(text.contains("/NEW/Library/Application%20Support/BackgroundBurnedExports/\(id)/inputs/b.mov"))
        // Discriminating control: a non-file URL is left alone, and a manifest
        // with nothing to rebase is reported as unchanged.
        XCTAssertTrue(text.contains("https://example.com/\(id)"))
        XCTAssertNil(BackgroundBurnedExportJobStore.manifestDataRebasingJobDirectory(
            Data(#"{"a":"https://example.com/x"}"#.utf8), jobID: jobID, directory: directory
        ))
    }

    func testUnreadableActiveJobIsRemovedSoItCannotBlockLaterExports() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let brokenID = UUID()
        let brokenDirectory = rootURL.appendingPathComponent(brokenID.uuidString.lowercased(), isDirectory: true)
        try FileManager.default.createDirectory(at: brokenDirectory, withIntermediateDirectories: true)
        try Data(#"{"snapshot":{"jobID":"\#(brokenID.uuidString)"}}"#.utf8)
            .write(to: brokenDirectory.appendingPathComponent("job.json"))
        do {
            _ = try await store.createStagingDirectory(jobID: UUID())
            XCTFail("An unreadable active job still occupies the single slot.")
        } catch {
            XCTAssertEqual(error as? BackgroundBurnedExportJobStoreError, .activeJobAlreadyExists)
        }

        let active = try await store.loadActiveJob()

        XCTAssertNil(active)
        XCTAssertFalse(FileManager.default.fileExists(atPath: brokenDirectory.path))
        _ = try await store.createStagingDirectory(jobID: UUID())
    }

    func testUnreadableManifestIsNotRemovedAsInvalid() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let jobID = UUID()
        let directory = rootURL.appendingPathComponent(jobID.uuidString.lowercased(), isDirectory: true)
        // `job.json` exists but cannot be read as a file (a directory stands in
        // for locked or unavailable storage): the job must stay on disk.
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent("job.json", isDirectory: true),
            withIntermediateDirectories: true
        )

        do {
            _ = try await store.loadJob(jobID)
            XCTFail("A manifest that cannot be read must not load as a job.")
        } catch {
            XCTAssertEqual(error as? BackgroundBurnedExportJobStoreError, .unavailable)
        }
        let active = try await store.loadActiveJob()
        XCTAssertNil(active)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))
    }

    func testSHA256MatchesCryptoKitOracleAcrossMultiChunkEmptyUnicodeAndMutatedFiles() throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let byteCount = 2_621_577 // > 2.5 MiB and non-multiple of 1 MiB
        var bytes = [UInt8](repeating: 0, count: byteCount)
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        for index in 0..<byteCount {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            bytes[index] = UInt8(truncatingIfNeeded: state >> 56)
        }
        let payload = Data(bytes)
        let multiChunkURL = rootURL.appendingPathComponent("multi-chunk.mov")
        try payload.write(to: multiChunkURL)

        let expectedDigest = Self.cryptoKitSHA256Hex(payload)
        XCTAssertEqual(try BackgroundBurnedExportJobStore.sha256(of: multiChunkURL), expectedDigest)

        // Discriminating negative control: mutate 1 byte past the 2 MiB boundary.
        var mutatedPayload = payload
        mutatedPayload[2_200_013] ^= 0xFF
        let mutatedURL = rootURL.appendingPathComponent("multi-chunk-mutated.mov")
        try mutatedPayload.write(to: mutatedURL)
        let mutatedDigest = try BackgroundBurnedExportJobStore.sha256(of: mutatedURL)
        XCTAssertNotEqual(mutatedDigest, expectedDigest)
        XCTAssertEqual(mutatedDigest, Self.cryptoKitSHA256Hex(mutatedPayload))

        let emptyURL = rootURL.appendingPathComponent("empty.bin")
        try Data().write(to: emptyURL)
        XCTAssertEqual(
            try BackgroundBurnedExportJobStore.sha256(of: emptyURL),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )

        let unicodeURL = rootURL.appendingPathComponent("영상 테스트 740.mov")
        try payload.prefix(128_003).write(to: unicodeURL)
        XCTAssertEqual(
            try BackgroundBurnedExportJobStore.sha256(of: unicodeURL),
            Self.cryptoKitSHA256Hex(Data(payload.prefix(128_003)))
        )

        let missingURL = rootURL.appendingPathComponent("missing.mov")
        XCTAssertThrowsError(try BackgroundBurnedExportJobStore.sha256(of: missingURL))
    }

    func testSHA256KeepsProcessFootprintBoundedAcross64MBStreamingHash() throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let fileURL = rootURL.appendingPathComponent("large-64mb.mov")
        let chunkSize = 1_048_576
        var chunk = Data(count: chunkSize)
        chunk.withUnsafeMutableBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            for i in 0..<chunkSize {
                base[i] = UInt8(truncatingIfNeeded: i &* 37 &+ 11)
            }
        }
        let tail = Data((0..<137).map { UInt8(truncatingIfNeeded: $0 &* 13 &+ 5) })
        FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        let writer = try FileHandle(forWritingTo: fileURL)
        for _ in 0..<64 {
            try autoreleasepool {
                try writer.write(contentsOf: chunk)
            }
        }
        try writer.write(contentsOf: tail)
        try writer.close()

        var digest = ""
        var footprintDeltaBytes: Int64 = 0
        try autoreleasepool {
            let before = try Self.currentPhysicalFootprintBytes()
            digest = try BackgroundBurnedExportJobStore.sha256(of: fileURL)
            let after = try Self.currentPhysicalFootprintBytes()
            footprintDeltaBytes = Int64(after) - Int64(before)
        }

        XCTAssertEqual(digest.count, 64)
        XCTAssertTrue(digest.allSatisfy { $0.isHexDigit && !$0.isUppercase })
        XCTAssertLessThan(
            footprintDeltaBytes,
            32 * 1_048_576,
            "Streaming SHA-256 retained \(footprintDeltaBytes) bytes inside one autoreleasepool (limit 32 MiB)."
        )
    }

    func testCopyInputWithMoveSourceMovesFileWithoutLeavingDuplicate() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let jobID = UUID()
        let stagingURL = try await store.createStagingDirectory(jobID: jobID)

        let materializedPayload = Data((0..<1_100_007).map { UInt8(truncatingIfNeeded: $0 &* 29 &+ 3) })
        let materializedURL = stagingURL.appendingPathComponent("photos-materialized.mov")
        try materializedPayload.write(to: materializedURL)

        let movedMedia = try await store.copyInput(
            from: materializedURL,
            jobID: jobID,
            sourceIdentifier: "photos-asset",
            clipIDs: ["clip-1"],
            moveSource: true
        )
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: materializedURL.path),
            "moveSource: true must move the materialized file rather than leaving a duplicate behind."
        )
        let movedDestinationURL = movedMedia.fileURL(in: stagingURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: movedDestinationURL.path))
        XCTAssertEqual(movedMedia.byteCount, Int64(materializedPayload.count))
        XCTAssertEqual(movedMedia.sha256, Self.cryptoKitSHA256Hex(materializedPayload))

        let externalPayload = Data([10, 20, 30, 40, 50])
        let externalURL = rootURL.appendingPathComponent("external-source.mov")
        try externalPayload.write(to: externalURL)
        let copiedMedia = try await store.copyInput(
            from: externalURL,
            jobID: jobID,
            sourceIdentifier: "external-asset",
            clipIDs: ["clip-2"]
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: externalURL.path))
        XCTAssertEqual(copiedMedia.byteCount, Int64(externalPayload.count))
        XCTAssertEqual(copiedMedia.sha256, Self.cryptoKitSHA256Hex(externalPayload))
    }

    func testReclaimIntermediateStorageAfterOutputCommitFreesDiskAndPreservesDeliveryValidation() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let jobID = UUID()
        let stagingURL = try await store.createStagingDirectory(jobID: jobID)

        let sourceURL = rootURL.appendingPathComponent("source.mov")
        let sourceData = Data(repeating: 0x11, count: 65_536)
        try sourceData.write(to: sourceURL)
        let media = try await store.copyInput(
            from: sourceURL,
            jobID: jobID,
            sourceIdentifier: "fixture-source",
            clipIDs: [],
            moveSource: true
        )
        let snapshot = makeSnapshot(jobID: jobID, totalFrameCount: 8, standaloneMedia: media)
        var job = try await store.createJob(snapshot: snapshot)
        let range = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )[0]
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)

        let pendingChunkURL = stagingURL.appendingPathComponent("chunk-pending.mov")
        try Data(repeating: 0x22, count: 16_384).write(to: pendingChunkURL)
        job = try await store.commitChunk(
            temporaryURL: pendingChunkURL,
            job: job,
            range: range,
            frameCount: range.frameCount,
            formatSignature: "hevc-1280x720"
        ).0

        job.phase = .processingAudio
        job.inFlightRange = nil
        try await store.save(job)
        let pendingAudioURL = stagingURL.appendingPathComponent("audio-pending.m4a")
        try Data(repeating: 0x33, count: 8_192).write(to: pendingAudioURL)
        job = try await store.commitArtifact(
            temporaryURL: pendingAudioURL,
            job: job,
            kind: .audio,
            formatSignature: "continuous-aac-m4a-v1"
        ).0

        // Negative control: must refuse to delete intermediates before output is committed.
        do {
            _ = try await store.reclaimIntermediateStorageAfterOutputCommit(for: jobID)
            XCTFail("Intermediates must not be reclaimed before output artifact commit.")
        } catch {
            // Expected refusal.
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: stagingURL.appendingPathComponent("inputs").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: stagingURL.appendingPathComponent("chunks").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: stagingURL.appendingPathComponent("audio").path))

        job.phase = .assembling
        try await store.save(job)
        let pendingOutputURL = stagingURL.appendingPathComponent("output-pending.mp4")
        try Data(repeating: 0x44, count: 24_576).write(to: pendingOutputURL)
        let committedOutput = try await store.commitArtifact(
            temporaryURL: pendingOutputURL,
            job: job,
            kind: .output,
            formatSignature: "hevc-1280x720"
        )
        job = committedOutput.0
        job.phase = .delivering
        try await store.save(job)

        let reclaimed = try await store.reclaimIntermediateStorageAfterOutputCommit(for: jobID)
        XCTAssertEqual(reclaimed, Int64(65_536 + 16_384 + 8_192))
        XCTAssertFalse(FileManager.default.fileExists(atPath: stagingURL.appendingPathComponent("inputs").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: stagingURL.appendingPathComponent("chunks").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: stagingURL.appendingPathComponent("audio").path))
        let outputURL = try await store.resolveArtifactURL(committedOutput.1, jobID: jobID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))

        let validated = try await store.validateCompletedChunks(job)
        XCTAssertEqual(validated.1, snapshot.totalFrameCount)
        XCTAssertEqual(validated.0.outputArtifact, committedOutput.1)
    }

    func testReclaimStagedInputsDeletesOnlyInputsDirectory() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let jobID = UUID()
        let stagingURL = try await store.createStagingDirectory(jobID: jobID)

        let sourceURL = rootURL.appendingPathComponent("source.mov")
        try Data(repeating: 0x55, count: 12_345).write(to: sourceURL)
        let media = try await store.copyInput(
            from: sourceURL,
            jobID: jobID,
            sourceIdentifier: "fixture-source",
            clipIDs: [],
            moveSource: true
        )
        let snapshot = makeSnapshot(jobID: jobID, totalFrameCount: 8, standaloneMedia: media)
        var job = try await store.createJob(snapshot: snapshot)
        let range = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )[0]
        job.phase = .renderingVideo
        job.inFlightRange = range
        try await store.save(job)
        let pendingChunkURL = stagingURL.appendingPathComponent("chunk-pending.mov")
        try Data(repeating: 0x66, count: 4_096).write(to: pendingChunkURL)
        job = try await store.commitChunk(
            temporaryURL: pendingChunkURL,
            job: job,
            range: range,
            frameCount: range.frameCount,
            formatSignature: "hevc-1280x720"
        ).0

        let reclaimed = try await store.reclaimStagedInputs(for: jobID)
        XCTAssertEqual(reclaimed, 12_345)
        XCTAssertFalse(FileManager.default.fileExists(atPath: stagingURL.appendingPathComponent("inputs").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: stagingURL.appendingPathComponent("chunks").path))
    }

    func testRequiredFreeSpaceAfterStagingAccountsForReclaimedInputsAndFormatsError() {
        let margin = ContentViewModel.backgroundBurnedExportStorageSafetyMarginBytes
        XCTAssertEqual(
            ContentViewModel.backgroundBurnedExportRequiredFreeSpaceAfterStaging(
                estimatedOutputByteCount: 10_100_000_000,
                stagedInputByteCount: 10_170_301_903,
                loudnessNormalizationEnabled: false
            ),
            10_100_000_000 + margin
        )
        XCTAssertEqual(
            ContentViewModel.backgroundBurnedExportRequiredFreeSpaceAfterStaging(
                estimatedOutputByteCount: 5_000_000_000,
                stagedInputByteCount: 1_000_000_000,
                loudnessNormalizationEnabled: false
            ),
            9_000_000_000 + margin
        )
        XCTAssertEqual(
            ContentViewModel.backgroundBurnedExportRequiredFreeSpaceAfterStaging(
                estimatedOutputByteCount: 10_100_000_000,
                stagedInputByteCount: 10_170_301_903,
                loudnessNormalizationEnabled: true
            ),
            20_200_000_000 + margin
        )

        let requiredBytes: Int64 = 10_368_435_456
        let availableBytes: Int64 = 6_442_450_944
        let requiredText = BackgroundBurnedExportRuntimeError.formattedByteCount(requiredBytes)
        let availableText = BackgroundBurnedExportRuntimeError.formattedByteCount(availableBytes)
        let error = BackgroundBurnedExportRuntimeError.insufficientStorage(
            requiredBytes: requiredBytes,
            availableBytes: availableBytes
        )
        let englishDescription = error.errorDescription ?? ""
        XCTAssertTrue(englishDescription.contains(requiredText), englishDescription)
        XCTAssertTrue(englishDescription.contains(availableText), englishDescription)

        let localizedKorean = AppUILocalization(language: .korean).text(englishDescription)
        XCTAssertTrue(localizedKorean.contains("저장 공간이 부족합니다"), localizedKorean)
        XCTAssertTrue(localizedKorean.contains(requiredText), localizedKorean)
        XCTAssertTrue(localizedKorean.contains(availableText), localizedKorean)
    }

    func testSHA256ThrowsCancellationErrorPromptlyWhenTaskIsCancelled() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let fileURL = rootURL.appendingPathComponent("cancel-24mb.mov")
        let chunk = Data(repeating: 0xAB, count: 1_048_576)
        FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        let writer = try FileHandle(forWritingTo: fileURL)
        for _ in 0..<24 {
            try writer.write(contentsOf: chunk)
        }
        try writer.close()

        let task = Task<String, Error> {
            withUnsafeCurrentTask { $0?.cancel() }
            return try BackgroundBurnedExportJobStore.sha256(of: fileURL)
        }
        do {
            _ = try await task.value
            XCTFail("sha256(of:) must abort with CancellationError when the task is cancelled.")
        } catch is CancellationError {
            // Expected.
        }
    }

    func testCancelledTombstonePreventsZombieResurrectionAcrossStoreReload() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let snapshot = makeSnapshot(totalFrameCount: 8)
        var job = try await store.createJob(snapshot: snapshot)
        job.phase = .renderingVideo
        try await store.save(job)
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))

        // Synchronous, actor-free cancel mark without deleting the directory first.
        store.markJobCancelledImmediately(snapshot.jobID)

        // Simulate app reboot / fresh store instance.
        let reloadedStore = BackgroundBurnedExportJobStore(rootURL: rootURL)
        let resurrected = try await reloadedStore.loadActiveJob()
        XCTAssertNil(resurrected, "A job marked .cancelled must never resurrect after reboot.")
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: directory.path),
            "loadActiveJob() must remove a tombstoned job directory."
        )
    }

    private static func cryptoKitSHA256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func currentPhysicalFootprintBytes() throws -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPointer in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPointer, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            throw NSError(domain: "BackgroundBurnedExportJobStoreTests", code: Int(result))
        }
        return UInt64(info.phys_footprint)
    }

    private func makeSnapshot(
        jobID: UUID = UUID(),
        totalFrameCount: Int = 8,
        referenceWidth: Double = 1_024,
        subtitles: [SubtitleSegment] = [],
        styleSettings: SubtitleStyleSettings = SubtitleStyleSettings(),
        standaloneMedia: BackgroundBurnedExportMediaAsset? = nil,
        renderResources: BackgroundBurnedExportRenderResourcesSnapshot = .init(),
        loudnessSettings: BackgroundBurnedExportLoudnessSettings? = nil,
        createdAt: Date = Date()
    ) -> BackgroundBurnedExportSnapshot {
        BackgroundBurnedExportSnapshot(
            jobID: jobID,
            projectIdentifier: "project:/fixture",
            projectGeneration: "generation-1",
            projectDisplayName: "Fixture",
            sourceDisplayName: "fixture.mov",
            standaloneMedia: standaloneMedia ?? BackgroundBurnedExportMediaAsset(
                sourceIdentifier: "fixture-source",
                clipIDs: [],
                relativePath: "inputs/fixture.mov",
                byteCount: 4,
                sha256: String(repeating: "a", count: 64)
            ),
            frameRateNumerator: 60_000,
            frameRateDenominator: 1_001,
            totalFrameCount: totalFrameCount,
            subtitles: subtitles,
            styleSettings: styleSettings,
            canvasSettings: .default,
            presentationReferenceWidth: referenceWidth,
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
            renderResources: renderResources,
            loudnessNormalization: loudnessSettings,
            createdAt: createdAt
        )
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("background-burned-export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
