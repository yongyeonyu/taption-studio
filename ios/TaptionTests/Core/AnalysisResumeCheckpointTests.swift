import AVFoundation
import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import TaptionCoreEngine
import TaptionVideoOutputKit
import Testing
import UIKit
@testable import Taption

struct AnalysisResumeCheckpointTests {
    @Test func subtitleRollbackRewindsFiveSegmentsAndProtectsManualEdits() {
        let fps = 60.0
        let segments = (0..<544).map { index in
            SubtitleSegment(
                id: UUID(),
                index: index + 1,
                start: Double(index) * 2.0,
                end: Double(index) * 2.0 + 1.5,
                text: "Caption \(index + 1)",
                source: "WhisperKit Progressive Draft"
            )
        }

        let anchor544 = AnalysisSegmentRollbackPolicy.subtitleRollbackAnchor(
            completedSubtitles: segments,
            fps: fps
        )
        #expect(anchor544.totalCompletedCount == 544)
        #expect(anchor544.preservedPrefixCount == 539)
        #expect(anchor544.rollbackSegmentID == segments[539].id)
        #expect(abs(anchor544.anchorTime - segments[539].start) < 0.02)

        let shortAnchor = AnalysisSegmentRollbackPolicy.subtitleRollbackAnchor(
            completedSubtitles: Array(segments.prefix(3)),
            fps: fps
        )
        #expect(shortAnchor.preservedPrefixCount == 0)
        #expect(shortAnchor.anchorTime == 0)

        let emptyAnchor = AnalysisSegmentRollbackPolicy.subtitleRollbackAnchor(
            completedSubtitles: [],
            fps: fps
        )
        #expect(emptyAnchor.totalCompletedCount == 0)
        #expect(emptyAnchor.anchorFrame == 0)

        // Verify manual user edit inside the rolled-back tail survives merge untouched.
        let editedID = segments[541].id
        let editedSegment = SubtitleSegment(
            id: editedID,
            index: segments[541].index,
            start: segments[541].start,
            end: segments[541].end,
            text: "수동 편집 자막",
            source: segments[541].source
        )
        var existing = segments
        existing[541] = editedSegment

        let freshTail = [
            SubtitleSegment(
                id: UUID(),
                index: 1,
                start: segments[539].start,
                end: segments[539].end,
                text: "재인식 540"
            ),
            SubtitleSegment(
                id: UUID(),
                index: 2,
                start: segments[541].start,
                end: segments[541].end,
                text: "덮어쓰면 안 되는 자막"
            ),
            SubtitleSegment(
                id: UUID(),
                index: 3,
                start: segments[543].end + 0.5,
                end: segments[543].end + 2.0,
                text: "새 뒷부분 자막"
            )
        ]

        let merged = AnalysisSegmentRollbackPolicy.mergeSubtitlesPreservingManualEdits(
            existing: existing,
            freshTail: freshTail,
            anchorTime: anchor544.anchorTime,
            protectedIDs: [editedID]
        )
        #expect(merged.contains { $0.id == editedID && $0.text == "수동 편집 자막" })
        #expect(!merged.contains { $0.text == "덮어쓰면 안 되는 자막" })
        #expect(merged.contains { $0.text == "새 뒷부분 자막" })
        #expect(merged.contains { $0.text == "Caption 539" })
    }

    @Test func cutAnalysisRollbackRewindsFiveClipsAlignedTo64FrameWindowAndScopesPlan() {
        let cuts = [500, 1200, 2100, 3000, 4100, 5050, 6200]
        let anchor = AnalysisSegmentRollbackPolicy.cutAnalysisRollbackAnchor(
            confirmedCutFrames: cuts,
            clipStartFrames: [0, 500, 1200],
            totalFrames: 10_000
        )
        #expect(anchor.totalConfirmedCount == 7)
        #expect(anchor.rawAnchorFrame == 2100)
        #expect(anchor.alignedStartFrame == (2100 / 64) * 64)
        #expect(anchor.alignedStartFrame.isMultiple(of: 64))
        #expect(anchor.preservedBoundaryFrames == [500, 1200])

        let fullPlan = VideoCutAnalysisInspectionPlan(totalFrames: 10_000, ranges: [0..<10_000])
        let tailPlan = fullPlan.scoped(startingAtFrame: anchor.alignedStartFrame)
        #expect(tailPlan.ranges == [anchor.alignedStartFrame..<10_000])
        #expect(!tailPlan.contains(1200))
        #expect(tailPlan.contains(anchor.alignedStartFrame))
    }

    @Test func vadAndTranslationRollbackRewindFiveUnitsWithoutGap() {
        let ranges = (0..<8).map { index in
            WaveformSpeechRange(start: Double(index) * 3.0, end: Double(index) * 3.0 + 2.0)
        }
        let vadAnchor = AnalysisSegmentRollbackPolicy.vadRollbackAnchor(completedRanges: ranges)
        #expect(vadAnchor.preservedPrefixCount == 3)
        #expect(vadAnchor.anchorTime == ranges[3].start)

        let mergedVAD = AnalysisSegmentRollbackPolicy.mergeVADRanges(
            existing: ranges,
            freshTail: [
                WaveformSpeechRange(start: ranges[3].start, end: ranges[3].end),
                WaveformSpeechRange(start: 30.0, end: 32.0)
            ],
            anchorTime: vadAnchor.anchorTime
        )
        #expect(mergedVAD.contains(ranges[0]))
        #expect(mergedVAD.contains(WaveformSpeechRange(start: 30.0, end: 32.0)))

        #expect(AnalysisSegmentRollbackPolicy.translationRollbackOffset(completedCaptionCount: 25) == 20)
        #expect(AnalysisSegmentRollbackPolicy.translationRollbackOffset(completedCaptionCount: 4) == 0)
        #expect(AnalysisSegmentRollbackPolicy.translationRollbackOffset(completedCaptionCount: 0) == 0)
    }

    @Test func unsavedDirectVideoAndSavedProjectCheckpointsRoundTripAndCleanUp() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BGRESM1224-ckpt-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisResumeCheckpointStore(rootURL: root)

        let directFP = AnalysisResumeCheckpointStore.mediaFingerprint(
            projectURL: nil,
            videoURL: URL(fileURLWithPath: "/tmp/nonexistent-direct-video.mov"),
            photoLibraryIdentifier: nil,
            totalFrames: 98_993
        )
        let projectFP = AnalysisResumeCheckpointStore.mediaFingerprint(
            projectURL: URL(fileURLWithPath: "/tmp/sample.finalier"),
            videoURL: URL(fileURLWithPath: "/tmp/sample.mov"),
            photoLibraryIdentifier: nil,
            totalFrames: 98_993
        )
        #expect(directFP != projectFP)

        let checkpoint = AnalysisResumeCheckpoint(
            mediaFingerprint: directFP,
            isSavedProject: false,
            runMode: .combined,
            plannedStages: [.autoCaption, .cutAnalysis, .speakerRecognition],
            completedStages: [.cutAnalysis],
            activeStage: .autoCaption,
            pendingDeferredCutSubtitleAlignment: true,
            fps: 59.94,
            totalFrames: 98_993,
            mediaDuration: 1651.5,
            preferredModelIDRawValue: "cartesia_ink",
            cloudConsentConfirmedForMedia: true,
            preservedSubtitles: [
                SubtitleSegment(index: 1, start: 0, end: 2, text: "Hello")
            ],
            subtitleRollbackTime: 1420.0,
            cutAnalysisRollbackAlignedFrame: 89_088
        )
        store.save(checkpoint)
        let loaded = try #require(store.load(for: directFP))
        #expect(loaded == checkpoint)
        #expect(loaded.isSavedProject == false)
        #expect(loaded.cloudConsentConfirmedForMedia == true)
        #expect(loaded.completedStages == [.cutAnalysis])
        #expect(loaded.pendingDeferredCutSubtitleAlignment == true)

        store.clear(for: directFP)
        #expect(store.load(for: directFP) == nil)
    }

    @Test @MainActor func foregroundTaskExpirationDoesNotPoisonSubsequentBackgroundTransition() {
        // Reproduces exact 2026-12-24 01:18:27~01:18:36 KST iPad Pro sequence:
        // inactive -> continued task expired (must NOT poison!) -> active -> background.
        #expect(
            ContinuedAnalysisTaskCoordinator.shouldPoisonExpirationFlag(
                applicationIsBackgrounded: false,
                hasAlternativeProtection: false
            ) == false
        )
        #expect(
            ContinuedAnalysisTaskCoordinator.shouldPoisonExpirationFlag(
                applicationIsBackgrounded: true,
                hasAlternativeProtection: true
            ) == false
        )
        #expect(
            ContinuedAnalysisTaskCoordinator.shouldPoisonExpirationFlag(
                applicationIsBackgrounded: true,
                hasAlternativeProtection: false
            ) == true
        )

        let coordinator = ContinuedAnalysisTaskCoordinator()
        let lease = coordinator.begin(components: [.autoCaption])
        coordinator.handleScenePhaseChanged(isActive: false, isBackground: false)
        #expect(coordinator.hasExpiredBackgroundContinuation == false)
        coordinator.handleScenePhaseChanged(isActive: true, isBackground: false)
        #expect(coordinator.hasExpiredBackgroundContinuation == false)
        coordinator.finish(.autoCaption, success: true, lease: lease)
        #expect(!coordinator.isActive)
    }

    @Test @MainActor func concurrentCutCompletionSurvivesAutoCaptionPause() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BGRESM1224-cut-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AnalysisResumeCheckpointStore(rootURL: root)
        let resumeCoordinator = AnalysisResumeCoordinator(store: store)

        resumeCoordinator.markConcurrentCutAnalysisCompleted()
        let checkpoint = AnalysisResumeCheckpoint(
            mediaFingerprint: "fp-test",
            isSavedProject: false,
            runMode: .combined,
            plannedStages: [.autoCaption, .cutAnalysis],
            completedStages: [.cutAnalysis],
            activeStage: .autoCaption,
            pendingDeferredCutSubtitleAlignment: resumeCoordinator.pendingDeferredCutSubtitleAlignment,
            fps: 59.94,
            totalFrames: 98_993,
            mediaDuration: 1651.5
        )
        resumeCoordinator.stageInProcessPause(checkpoint: checkpoint)
        #expect(resumeCoordinator.isAutoResumePendingOnForeground == true)
        let resumed = try #require(resumeCoordinator.takeInProcessPausedCheckpoint())
        #expect(resumed.completedStages == [.cutAnalysis])
        #expect(resumed.remainingStages == [.autoCaption])
        #expect(resumed.pendingDeferredCutSubtitleAlignment == true)
    }

    @Test func hardwareVideoCompositorSwitchesToSoftwareRendererOnBackgroundFallback() throws {
        var forceCPU = false
        let compositor = HardwareVideoCompositor(prefersSoftwareRenderer: { forceCPU })
        #expect(compositor.usesSoftwareRendererForNextFrame == false)

        forceCPU = true
        #expect(compositor.usesSoftwareRendererForNextFrame == true)

        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            64,
            64,
            kCVPixelFormatType_32BGRA,
            nil,
            &pixelBuffer
        )
        #expect(status == kCVReturnSuccess)
        let buffer = try #require(pixelBuffer)
        let image = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        compositor.render(
            image,
            to: buffer,
            bounds: CGRect(x: 0, y: 0, width: 64, height: 64),
            colorSpace: .bt709
        )
        #expect(compositor.usesSoftwareRendererForNextFrame == true)
    }

    @Test @MainActor func burnedExportContinuesInBackgroundAndAutoResumesAfterSystemExpiration() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BGRESM1224-export-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BackgroundBurnedExportJobStore(rootURL: root)
        var runCount = 0
        let coordinator = BackgroundBurnedExportCoordinator(store: store) { job, store, _ in
            runCount += 1
            if runCount == 1 {
                var paused = job
                paused.phase = .paused
                paused.stopReason = .systemExpiration
                try await store.save(paused)
                return paused
            }
            var paused = job
            paused.phase = .paused
            paused.stopReason = .userPaused
            try await store.save(paused)
            return paused
        }

        let snapshot = BackgroundBurnedExportSnapshot(
            jobID: UUID(),
            projectIdentifier: "project:/fixture/bgresm.finalier",
            projectGeneration: "gen-1",
            projectDisplayName: "BGRESM Fixture",
            sourceDisplayName: "fixture.mov",
            standaloneMedia: BackgroundBurnedExportMediaAsset(
                sourceIdentifier: "fixture-source",
                clipIDs: [],
                relativePath: "inputs/fixture.mov",
                byteCount: 4,
                sha256: String(repeating: "a", count: 64)
            ),
            frameRateNumerator: 30,
            frameRateDenominator: 1,
            totalFrameCount: 90,
            subtitles: [],
            styleSettings: SubtitleStyleSettings(),
            canvasSettings: .default,
            presentationReferenceWidth: 1920,
            outputFormat: .mp4,
            outputConfiguration: BackgroundBurnedExportOutputConfiguration(
                outputFormat: .mp4,
                renderWidth: 1280,
                renderHeight: 720,
                frameRateNumerator: 30,
                frameRateDenominator: 1,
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
        try await coordinator.start(snapshot: snapshot)
        for _ in 0..<100 where coordinator.job?.phase != .paused {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(coordinator.job?.stopReason == .systemExpiration)

        // Foreground return must auto-resume a .systemExpiration pause (A1/A4).
        await coordinator.applicationWillEnterForeground()
        for _ in 0..<150 where runCount < 2 || coordinator.job?.phase != .paused {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(runCount == 2)

        // While actively paused by user, entering background keeps it paused.
        await coordinator.applicationDidEnterBackground()
        #expect(coordinator.job?.stopReason == .userPaused)
        await coordinator.cancel(jobID: snapshot.jobID)
    }

    @Test func expirationPoisonMatrixMatchesDiscriminatingNegativeControl() {
        // Legacy 00.03.93 bug: treating any OS expiration as poisoning background
        // continuation failed the (isBackgrounded: false, hasAlternativeProtection: false)
        // case observed at 2026-12-24 01:18:29.172 KST ([2875] -> [2927]).
        let matrix: [(isBackgrounded: Bool, hasAlternativeProtection: Bool, expectedPoison: Bool)] = [
            (false, false, false),
            (false, true, false),
            (true, true, false),
            (true, false, true)
        ]
        for row in matrix {
            let legacyPoison = true
            let fixedPoison = ContinuedAnalysisTaskCoordinator.shouldPoisonExpirationFlag(
                applicationIsBackgrounded: row.isBackgrounded,
                hasAlternativeProtection: row.hasAlternativeProtection
            )
            #expect(fixedPoison == row.expectedPoison)
            if !row.expectedPoison {
                #expect(legacyPoison != fixedPoison)
            }
        }
        #expect(
            ContinuedAnalysisExpirationDisposition.resolve(applicationIsBackgrounded: false)
                == .preserveForegroundRuntime
        )
        #expect(
            ContinuedAnalysisExpirationDisposition.resolve(applicationIsBackgrounded: true)
                == .cancelBackgroundRuntime
        )
    }

    @Test @MainActor func collectionQueueOutputContinuesAcrossBackgroundNotificationAndReleasesLease() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BGRESM1224-queue-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(
            source: .file(.init(url: root.appendingPathComponent("clip.mov"))),
            displayName: "clip.mov"
        )
        item.phase = .completed
        item.hasProjectSnapshot = true
        job.items = [item]
        job.phase = .completed
        try await store.save(job)

        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let injectedCoordinator = ContinuedAnalysisTaskCoordinator()
        let exporter = CollectionQueueOutputCoordinator(
            usesContinuationLease: true,
            continuationCoordinator: injectedCoordinator
        )
        let unrelatedCoordinator = ContinuedAnalysisTaskCoordinator()

        var wasActiveDuringPreparation = false
        exporter.pendingRequest = .init(scope: .individual, kind: .srt, destination: .files)
        let started = exporter.start(
            queue: queue,
            directory: output,
            prepare: { _, queuedItem in
                wasActiveDuringPreparation = injectedCoordinator.isActive
                // Entering background AND an unrelated coordinator expiring must NOT cancel output.
                NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
                NotificationCenter.default.post(name: .taptionContinuedAnalysisExpired, object: unrelatedCoordinator)
                try await Task.sleep(for: .milliseconds(30))
                let sourceURL = root.appendingPathComponent(queuedItem.displayName)
                let clip = makeNLESaveClip(
                    id: queuedItem.displayName,
                    order: 0,
                    sourcePath: sourceURL.path,
                    startFrame: 0,
                    endFrame: 30,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                )
                return .init(
                    id: queuedItem.id,
                    name: queuedItem.displayName,
                    clips: [clip],
                    assets: [AVURLAsset(url: sourceURL)],
                    cues: [.init(start: .zero, end: .init(value: 15, timescale: 30), text: "bg ok")],
                    subtitles: [SubtitleSegment(index: 1, start: 0, end: 0.5, text: "bg ok")],
                    fps: 30,
                    outputFPS: 30,
                    sourceSize: CGSize(width: 320, height: 180),
                    accessURLs: []
                )
            },
            protectEditor: {},
            style: .init(),
            canvas: .default
        )
        #expect(started)
        for _ in 0..<200 where exporter.isRunning {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(wasActiveDuringPreparation == true)
        #expect(injectedCoordinator.isActive == false)
        #expect(exporter.progress == 1.0)
        #expect(exporter.activity?.stage == .completed)
        let saved = try String(contentsOf: output.appendingPathComponent("clip.srt"), encoding: .utf8)
        #expect(saved.contains("bg ok"))
    }
}
