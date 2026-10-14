import AVFoundation
import Combine
import CoreGraphics
import Foundation
import TaptionSpeechRuntimeKit
import UniformTypeIdentifiers
import Testing
@testable import Taption

@MainActor
extension ContentViewModelTests {
    @Test func whisperProgressiveSilenceUsesActualSubsecondFrameCount() throws {
        for fps in [24.0, 30.0, 30_000.0 / 1001, 60_000.0 / 1001] {
            for frames in [1, 2, Int(fps) - 1] {
                let duration = Double(frames) / fps
                let model = ContentViewModel(previewMode: false)
                model.videoState = VideoPresentationState(currentTime: 0, duration: duration,
                    currentFrame: 0, totalFrames: frames, fps: fps, resolution: .zero, sourceName: "short-silence.mov")
                model.installWhisperProgressivePlaceholderTimeline(duration: duration,
                    reason: "one-frame-test", startedUptime: nil)
                try #require(model.subtitles.count == 1)
                #expect(model.subtitles[0].isGap)
                #expect(model.subtitles[0].start == 0)
                #expect(Int((model.subtitles[0].end * fps).rounded()) == frames)
                #expect(abs((model.whisperProgressiveRecognitionDuration ?? 0) - duration) < 0.0000001)
            }
        }
    }

    @Test func whisperProgressiveSnapshotKeepsOneFrameLeadingInteriorAndTrailingSilence() throws {
        for fps in [30.0, 60_000.0 / 1001] {
            let model = ContentViewModel(previewMode: false)
            model.videoState = VideoPresentationState(currentTime: 0, duration: 10 / fps,
                currentFrame: 0, totalFrames: 10, fps: fps, resolution: .zero, sourceName: "short-cues.mov")
            model.installWhisperProgressivePlaceholderTimeline(duration: 10 / fps,
                reason: "one-frame-test", startedUptime: nil)
            model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
                WhisperRecognitionDraftRow(id: UUID(), start: 1 / fps, end: 4 / fps,
                    text: "First", state: .stableDraft, sourceWindowID: UUID()),
                WhisperRecognitionDraftRow(id: UUID(), start: 5 / fps, end: 9 / fps,
                    text: "Second", state: .stableDraft, sourceWindowID: UUID())
            ]))
            let gaps = model.subtitles.filter(\.isGap)
            #expect(gaps.map { Int(($0.start * fps).rounded()) } == [0, 4, 9])
            #expect(gaps.map { Int(($0.end * fps).rounded()) } == [1, 5, 10])
            #expect(model.subtitles.filter { !$0.isGap }.map(\.text) == ["First", "Second"])
        }
    }

    @Test func whisperRecognitionDurationDoesNotPadKnownShortMediaToOneSecond() {
        for fps in [24.0, 30.0, 30_000.0 / 1001, 60_000.0 / 1001] {
            let duration = 1 / fps
            #expect(ContentViewModel.whisperMenuRecognitionDuration(
                videoDuration: duration, proofClipLimit: 60) == duration)
        }
        #expect(ContentViewModel.whisperMenuRecognitionDuration(videoDuration: 0, proofClipLimit: 60) == 60)
    }

    @Test func finalAutoCaptionClosesCutSilenceBeyondInteractiveMagnet() throws {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 10, currentFrame: 0, totalFrames: 300,
            fps: 30, resolution: CGSize(width: 640, height: 360), sourceName: "cut-gap.mov"
        )
        model.timelineCutBoundaryCandidates = .exact(frames: [75], totalFrames: 300)
        model.autoCaptionRunAlignsCutsAndGaps = true
        let leftID = UUID()
        let rightID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(id: leftID, start: 0, end: 1, text: "left",
                state: .stableDraft, sourceWindowID: UUID()),
            WhisperRecognitionDraftRow(id: rightID, start: 4, end: 6, text: "right",
                state: .stableDraft, sourceWindowID: UUID())
        ], isFinal: true))
        let left = try #require(model.subtitles.first { $0.id == leftID })
        let right = try #require(model.subtitles.first { $0.id == rightID })
        #expect(FrameClockSync.segmentFrameRange(for: left, fps: 30).upperBound == 75)
        #expect(FrameClockSync.segmentFrameRange(for: right, fps: 30).lowerBound == 75)
        #expect(!model.subtitles.contains { $0.isGap && $0.start < 4 && $0.end > 1 })
        #expect(left.text == "left" && right.text == "right")
    }

    @Test func projectTransitionCancelsProgressiveProofAndClearsDeferredState() {
        let model = ContentViewModel(previewMode: false)
        let packet = makeWhisperProgressiveSnapshotPacket(
            rows: [
                WhisperRecognitionDraftRow(
                    id: UUID(),
                    start: 0,
                    end: 1,
                    text: "old project",
                    state: .stableDraft,
                    sourceWindowID: UUID()
                )
            ]
        )
        let proofTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        let sourceRecognitionTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        let deviceProofTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        let prewarmTask = Task<WhisperKitRecognitionPreparationResult?, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
            return nil
        }
        let appOwnedDownloadTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        model.whisperProgressiveProofTask = proofTask
        model.sourceSubtitleRecognitionRequestID = UUID()
        model.sourceSubtitleRecognitionTask = sourceRecognitionTask
        model.whisperDeviceProofTask = deviceProofTask
        model.whisperModelPrewarmModelID = .smallMultilingual
        model.whisperModelPrewarmModelPath = "/tmp/old-project-prewarm"
        model.whisperModelPrewarmTask = prewarmTask
        model.whisperModelDownloadRequestID = UUID()
        model.whisperModelDownloadTask = appOwnedDownloadTask
        model.latestWhisperProgressiveSnapshot = (
            packet: packet,
            sourceLabel: ContentViewModel.whisperProgressiveRecognitionSourceLabel
        )
        model.pendingWhisperProgressiveSnapshot = (
            packet: packet,
            sourceLabel: ContentViewModel.whisperProgressiveRecognitionSourceLabel
        )
        model.whisperProgressiveProtectedRanges[UUID()] = RecognitionTimeRange(
            start: 0,
            end: 1
        )
        model.whisperProgressiveRecognizingSegmentIDs = [UUID()]
        model.whisperProgressivePlaceholderSegmentIDs = [UUID()]
        model.whisperLowConfidenceSegmentIDs = [UUID()]
        model.whisperProgressiveRecognitionDuration = 30

        model.beginSpeechAnalysisProjectTransition(reason: "test_project_open")

        #expect(model.whisperProgressiveProofTask == nil)
        #expect(proofTask.isCancelled)
        #expect(model.sourceSubtitleRecognitionRequestID == nil)
        #expect(model.sourceSubtitleRecognitionTask == nil)
        #expect(sourceRecognitionTask.isCancelled)
        #expect(model.whisperDeviceProofTask == nil)
        #expect(deviceProofTask.isCancelled)
        #expect(model.whisperModelPrewarmTask == nil)
        #expect(model.whisperModelPrewarmModelID == nil)
        #expect(model.whisperModelPrewarmModelPath == nil)
        #expect(prewarmTask.isCancelled)
        #expect(model.whisperModelDownloadTask != nil)
        #expect(!appOwnedDownloadTask.isCancelled)
        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.latestWhisperProgressiveSnapshot == nil)
        #expect(model.whisperProgressiveProtectedRanges.isEmpty)
        #expect(model.whisperProgressiveRecognizingSegmentIDs.isEmpty)
        #expect(model.whisperProgressivePlaceholderSegmentIDs.isEmpty)
        #expect(model.whisperLowConfidenceSegmentIDs.isEmpty)
        #expect(model.whisperProgressiveRecognitionDuration == nil)

        appOwnedDownloadTask.cancel()
        model.whisperModelDownloadTask = nil
        model.whisperModelDownloadRequestID = nil
    }

    @Test func projectTransitionInvalidatesDelayedWaveformVADResult() {
        let model = ContentViewModel(previewMode: false)
        let priorGeneration = model.transcriptStore.snapshot.generation
        let requestID = model.waveformSpeechRegionSession.beginRequest()
        let loadTask = Task<WaveformSpeechRegionLoadResult, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
            return WaveformSpeechRegionLoadResult(
                requestID: requestID,
                extraction: AudioSpeechRegionExtractionResult(
                    speechRanges: [WaveformSpeechRange(start: 0.2, end: 0.8)],
                    duration: 1,
                    detectorLabel: "Delayed VAD",
                    detectorSource: "test"
                ),
                elapsedMilliseconds: 1,
                isCancelled: false
            )
        }
        model.waveformSpeechRegionSession.replaceLoadTask(loadTask)

        model.beginSpeechAnalysisProjectTransition(reason: "delayed_vad_test")
        let transitionedSnapshot = model.transcriptStore.snapshot

        #expect(loadTask.isCancelled)
        #expect(!model.waveformSpeechRegionSession.matches(requestID))
        #expect(transitionedSnapshot.generation == priorGeneration + 1)

        model.applyWaveformSpeechRegionLoadResult(
            WaveformSpeechRegionLoadResult(
                requestID: requestID,
                extraction: AudioSpeechRegionExtractionResult(
                    speechRanges: [WaveformSpeechRange(start: 0.2, end: 0.8)],
                    duration: 1,
                    detectorLabel: "Delayed VAD",
                    detectorSource: "test"
                ),
                elapsedMilliseconds: 1,
                isCancelled: false
            ),
            filename: "prior-project.mov"
        )

        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.transcriptStore.snapshot == transitionedSnapshot)
    }

    @Test func whisperProgressiveSnapshotPublishesStableRowsAndHidesRecognizingRows() {
        var events: [String] = []
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append(event)
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let stableID = UUID()
        let recognizingID = UUID()
        let packet = makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: stableID,
                start: 0,
                end: 2,
                text: "stable row",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: recognizingID,
                start: 2,
                end: 4,
                text: "recognizing row",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ])

        model.applyWhisperProgressiveSnapshot(packet)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == stableID)
        #expect(model.subtitles[0].text == "stable row")
        #expect(model.subtitles.allSatisfy { $0.source == ContentViewModel.whisperProgressiveRecognitionSourceLabel })
        #expect(model.statusMessage.contains("Auto Caption"))
        #expect(events.contains("whisper_progressive_review_snapshot"))
        #expect(reviewFields.last?["stable_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_rows_hidden_for_accuracy"] == .int(1))
        #expect(reviewFields.last?["published_recognizing_row_count"] == .int(0))
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(false))
        #expect(reviewFields.last?["live_accuracy_policy"] == .string("stable_rows_only"))
        #expect(reviewFields.last?["visible_generated_row_count"] == .int(1))
    }

    @Test func whisperProgressiveSnapshotPublishesRecognizingRowsDuringPlayback() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()
        model.isPlaying = true

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "recognizing playback",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "recognizing playback")
        #expect(reviewFields.last?["recognizing_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_rows_hidden_for_accuracy"] == .int(0))
        #expect(reviewFields.last?["published_recognizing_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(true))
        #expect(reviewFields.last?["live_accuracy_policy"] == .string("playback_visible_recognizing_rows"))
        #expect(reviewFields.last?["playback_active"] == .bool(true))
        #expect(reviewFields.last?["visible_generated_row_count"] == .int(1))
    }

    @Test func whisperProgressiveLowConfidenceHighlightClearsAfterUserTextEdit() {
        let model = ContentViewModel(previewMode: false)
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "uncertain draft",
                confidence: 0.3,
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.whisperLowConfidenceSegmentIDs == [rowID])

        model.updateSubtitleText(for: rowID, to: "owner corrected")

        #expect(model.whisperLowConfidenceSegmentIDs.isEmpty)
    }

    @Test func playbackStartReplaysLatestWhisperProgressiveSnapshotWithRecognizingRowsVisible() async {
        var replayFields: [[String: AutomationLogValue]] = []
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_snapshot_replayed_for_playback_start" {
                replayFields.append(fields)
            }
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(phase: .recognizing)

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "visible on playback",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.isEmpty)
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(false))

        model.setPlaybackActive(true)

        #expect(model.isPlaying)
        #expect(replayFields.last?["status"] == .string("scheduled"))
        await waitForViewModelTasks(until: { model.subtitles.map(\.id) == [rowID] })
        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(model.subtitles.first?.text == "visible on playback")
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(true))
        #expect(reviewFields.last?["live_accuracy_policy"] == .string("playback_visible_recognizing_rows"))
    }

    @Test func whisperProgressivePublishDuringPlaybackUsesLiveSilentFrameForSelectionAndProjection() {
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        var projectionFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_playback_live_projection_refreshed" {
                projectionFields.append(fields)
            }
        })
        let liveID = UUID()
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "progressive-live-frame.mp4"
        )
        model.silentVideoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "progressive-live-frame.mp4"
        )
        model.isPlaying = true
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: liveID,
                start: 2.0,
                end: 3.0,
                text: "live subtitle row",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        withExtendedLifetime(cancellable) {
            #expect(model.subtitles.map(\.id) == [liveID])
            #expect(model.selectedSubtitleID == liveID)
            #expect(model.activeSubtitleID == liveID)
            #expect(publishedPositions.last?.currentFrame == 75)
            #expect(projectionFields.last?["playhead_frame"] == .int(75))
            #expect(projectionFields.last?["inserted_subtitle_count"] == .int(1))
        }
    }

    @Test func whisperProgressivePublishDuringPlaybackRepublishesSameFrameForLiveSurfaces() {
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let model = ContentViewModel(previewMode: false)
        let liveID = UUID()
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "progressive-same-frame-live-refresh.mp4"
        )
        model.silentVideoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "progressive-same-frame-live-refresh.mp4"
        )
        model.isPlaying = true
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.publishLivePlaybackPosition(model.silentVideoState)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: liveID,
                start: 2.0,
                end: 3.0,
                text: "same frame live refresh",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        withExtendedLifetime(cancellable) {
            #expect(model.subtitles.map(\.id) == [liveID])
            #expect(model.selectedSubtitleID == liveID)
            #expect(publishedPositions.map(\.currentFrame) == [75, 75])
        }
    }

    @Test func livePlaybackPositionDefersClipSelectionUntilPlaybackStops() {
        var clipSyncFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "nle_playback_stopped_clip_selected" {
                clipSyncFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.silentVideoState = model.videoState
        model.nleTimelineClips = [
            makeNLERecognitionClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/first.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            ),
            makeNLERecognitionClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/second.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            )
        ]
        model.selectedNLEClipID = "clip_0_first"
        model.isPlaying = true

        model.syncPlaybackState(currentTime: 2.5)

        #expect(model.silentVideoState.currentFrame == 75)
        #expect(model.videoState.currentFrame == 0)
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(clipSyncFields.isEmpty)

        model.setPlaybackActive(false)

        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(clipSyncFields.count == 1)
        #expect(clipSyncFields.first?["previous_clip_id"] == .string("clip_0_first"))
        #expect(clipSyncFields.first?["selected_clip_id"] == .string("clip_1_second"))
    }

    @Test func livePlaybackPositionDoesNotMutateClipSelectionOrRepublishSameFrameDuringPlayback() {
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.silentVideoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.nleTimelineClips = [
            makeNLERecognitionClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/first.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            ),
            makeNLERecognitionClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/second.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            )
        ]
        model.selectedNLEClipID = "clip_0_first"
        model.isPlaying = true
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.publishLivePlaybackPosition(model.silentVideoState)
        model.publishLivePlaybackPosition(model.silentVideoState)

        withExtendedLifetime(cancellable) {
            #expect(model.selectedNLEClipID == "clip_0_first")
            #expect(publishedPositions.map(\.currentFrame) == [75])
        }
    }

    @Test func whisperProgressiveStartInstallsFullDurationSilencePlaceholder() {
        var placeholderFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_placeholder_timeline_installed" {
                placeholderFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )

        model.installWhisperProgressivePlaceholderTimeline(
            duration: 10,
            reason: "test",
            startedUptime: ProcessInfo.processInfo.systemUptime
        )

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].isGap)
        #expect(model.subtitles[0].source == ContentViewModel.whisperProgressivePlaceholderSourceLabel)
        #expect(model.subtitles[0].start == 0)
        #expect(abs(model.subtitles[0].end - 10) < 0.0001)
        #expect(placeholderFields.last?["placeholder_gap_count"] == .int(1))
        #expect(placeholderFields.last?["placeholder_gap_coverage_sec"] == .double(10))
    }

    @Test func whisperProgressiveSnapshotFillsFromFrontAndKeepsTrailingPlaceholder() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.installWhisperProgressivePlaceholderTimeline(
            duration: 10,
            reason: "test",
            startedUptime: ProcessInfo.processInfo.systemUptime
        )
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "recognized front",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "recognized front")
        #expect(!model.subtitles[0].isGap)
        #expect(model.subtitles[1].isGap)
        #expect(model.subtitles[1].source == ContentViewModel.whisperProgressivePlaceholderSourceLabel)
        #expect(abs(model.subtitles[1].start - 2) < 0.0001)
        #expect(abs(model.subtitles[1].end - 10) < 0.0001)
        #expect(reviewFields.last?["recognized_subtitle_count"] == .int(1))
        #expect(reviewFields.last?["placeholder_gap_count"] == .int(1))
        #expect(reviewFields.last?["placeholder_gap_coverage_sec"] == .double(8))
    }

    @Test func whisperProgressiveSnapshotMovesSelectionFromPlaceholderGapToGeneratedDraft() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.installWhisperProgressivePlaceholderTimeline(
            duration: 10,
            reason: "test",
            startedUptime: ProcessInfo.processInfo.systemUptime
        )
        let placeholderID = model.subtitles[0].id
        model.selectedSubtitleID = placeholderID
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "recognized front",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.selectedSubtitleID == rowID)
        #expect(model.subtitles.first(where: { $0.id == rowID })?.isGap == false)
        #expect(reviewFields.last?["selected_before"] == .string(placeholderID.uuidString))
        #expect(reviewFields.last?["selected_after"] == .string(rowID.uuidString))
        #expect(reviewFields.last?["selected_after_source"] == .string(ContentViewModel.whisperProgressiveRecognitionSourceLabel))
        #expect(reviewFields.last?["selected_after_is_gap"] == .bool(false))
        #expect(reviewFields.last?["selected_after_reason"] == .string("nearest_generated_subtitle"))
    }

    @Test func whisperProgressiveSnapshotSelectsNearestGeneratedDraftToPlayhead() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 10,
            duration: 30,
            currentFrame: 300,
            totalFrames: 900,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let firstID = UUID()
        let secondID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: firstID,
                start: 0,
                end: 2,
                text: "early draft",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: secondID,
                start: 8,
                end: 11,
                text: "near playhead draft",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.selectedSubtitleID == secondID)
        #expect(reviewFields.last?["selected_after"] == .string(secondID.uuidString))
        #expect(reviewFields.last?["selected_after_reason"] == .string("nearest_generated_subtitle"))
    }

    @Test func whisperProgressiveSnapshotHidesRecognizingDraftUntilStable() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "recognizing first row",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.isEmpty)
        #expect(reviewFields.last?["stable_row_count"] == .int(0))
        #expect(reviewFields.last?["recognizing_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_rows_hidden_for_accuracy"] == .int(1))
        #expect(reviewFields.last?["published_recognizing_row_count"] == .int(0))
        #expect(reviewFields.last?["recognizing_rows_published"] == .bool(false))
        #expect(reviewFields.last?["live_accuracy_policy"] == .string("stable_rows_only"))
        #expect(reviewFields.last?["visible_generated_row_count"] == .int(0))
    }

    @Test func whisperProgressiveStableRowsPublishAsOneLineEditorSubtitles() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "first line\nsecond line",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(model.subtitles[0].text == "first line second line")
        #expect(model.subtitles.allSatisfy { !$0.text.contains("\n") && !$0.text.contains("\r") })
        #expect(reviewFields.last?["stable_row_count"] == .int(1))
        #expect(reviewFields.last?["recognizing_row_count"] == .int(0))
        #expect(reviewFields.last?["visible_generated_row_count"] == .int(1))
        #expect(reviewFields.last?["one_line_violation_count"] == .int(0))
    }

    @Test func whisperProgressivePublishDoesNotReapplyLoRAPackaging() {
        let model = ContentViewModel(previewMode: false)
        let rowID = UUID()
        let alreadyPackagedText = String(repeating: "가", count: 80)

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: alreadyPackagedText,
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == alreadyPackagedText)
    }

    @Test func whisperProgressiveRepeatedSnapshotSkipsNoopSubtitlePublish() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()
        let packet = makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "stable row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ])

        model.applyWhisperProgressiveSnapshot(packet)
        model.applyWhisperProgressiveSnapshot(packet)

        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(reviewFields.count == 2)
        #expect(reviewFields.first?["subtitle_patch_inserted_count"] == .int(1))
        #expect(reviewFields.first?["subtitle_patch_applied"] == .bool(true))
        #expect(reviewFields.last?["subtitle_patch_reused_count"] == .int(1))
        #expect(reviewFields.last?["subtitle_patch_changed_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_inserted_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_removed_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_noop"] == .bool(true))
        #expect(reviewFields.last?["subtitle_patch_applied"] == .bool(false))
    }

    @Test func whisperProgressiveSnapshotPatchTracksChangedExistingSubtitle() {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let rowID = UUID()
        let sourceWindowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "first stable row",
                state: .stableDraft,
                sourceWindowID: sourceWindowID
            )
        ]))
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "updated stable row",
                state: .stableDraft,
                sourceWindowID: sourceWindowID
            )
        ], sequence: 2))

        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(model.subtitles.first?.text == "updated stable row")
        #expect(reviewFields.last?["subtitle_patch_reused_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_changed_count"] == .int(1))
        #expect(reviewFields.last?["subtitle_patch_inserted_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_removed_count"] == .int(0))
        #expect(reviewFields.last?["subtitle_patch_noop"] == .bool(false))
        #expect(reviewFields.last?["subtitle_patch_applied"] == .bool(true))
    }

    @Test func whisperProgressiveStableRowsCanBeEditedBeforeFinalSnapshot() {
        let model = ContentViewModel(previewMode: false)
        let rowID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "live draft",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.updateSubtitleText(for: rowID, to: "test입니다")
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0.2,
                end: 1.8,
                text: "late machine overwrite",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "test입니다")
        #expect(model.whisperProgressiveProtectedRanges[rowID] == RecognitionTimeRange(start: 0, end: 2))
    }

    @Test func whisperProgressiveCleanupIgnoresHiddenRecognizingRows() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let stableID = UUID()
        let unprotectedID = UUID()
        let protectedID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: stableID,
                start: 0,
                end: 2,
                text: "stable draft",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: unprotectedID,
                start: 2,
                end: 4,
                text: "temporary recognizing",
                state: .recognizing,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: protectedID,
                start: 4,
                end: 6,
                text: "editable recognizing",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        let removedCount = model.cleanupWhisperProgressiveTemporaryRows(reason: "test_cancelled")

        #expect(removedCount == 0)
        #expect(model.subtitles.map(\.id) == [stableID])
        #expect(model.subtitles[0].text == "stable draft")
        #expect(model.whisperProgressiveProtectedRanges.isEmpty)
        let cleanup = recorder.events.last { $0.0 == "whisper_progressive_temp_rows_cleanup" }?.1
        #expect(cleanup?["reason"] == .string("test_cancelled"))
        #expect(cleanup?["candidate_recognizing_row_count"] == .int(0))
        #expect(cleanup?["removed_row_count"] == .int(0))
        #expect(cleanup?["preserved_protected_row_count"] == .int(0))
        #expect(cleanup?["status"] == .string("cleaned"))
    }

    @Test func whisperProgressiveCleanupPreservesStableRowsAfterExtractionFailure() {
        let model = ContentViewModel(previewMode: false)
        let stableID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: stableID,
                start: 0,
                end: 2,
                text: "published before extraction failure",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 2,
                end: 4,
                text: "unfinished window",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        _ = model.cleanupWhisperProgressiveTemporaryRows(reason: "failed")

        #expect(model.subtitles.map(\.id) == [stableID])
        #expect(model.subtitles[0].text == "published before extraction failure")
    }

    @Test func whisperProgressiveCleanupDefersWhileBoundaryDragIsActive() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-cleanup-drag.mp4"
        )
        let rowID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "dragging stable row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        let removedCount = model.cleanupWhisperProgressiveTemporaryRows(reason: "test_cancelled_during_drag")

        #expect(removedCount == 0)
        #expect(model.subtitles.map(\.id) == [rowID])
        #expect(model.subtitles[0].text == "dragging stable row")
        let cleanup = recorder.events.last { $0.0 == "whisper_progressive_temp_rows_cleanup" }?.1
        #expect(cleanup?["reason"] == .string("test_cancelled_during_drag"))
        #expect(cleanup?["candidate_recognizing_row_count"] == .int(0))
        #expect(cleanup?["removed_row_count"] == .int(0))
        #expect(cleanup?["active_drag_session"] == .string("boundary"))
        #expect(cleanup?["status"] == .string("deferred_for_drag"))
    }

    @Test func whisperProgressiveSnapshotDefersWhileBoundaryDragIsActive() {
        var events: [String] = []
        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append(event)
            fieldsByEvent[event, default: []].append(fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-drag-conflict.mp4"
        )
        let rowID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "owner row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0.1,
                end: 1.9,
                text: "late machine row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.pendingWhisperProgressiveSnapshot?.packet.sequence == 2)
        #expect(events.contains("whisper_progressive_snapshot_deferred_for_drag"))
    }

    @Test func finishingBoundaryDragFlushesDeferredWhisperSnapshotWithoutOverwritingDragEdit() {
        var events: [String] = []
        var fieldsByEvent: [String: [[String: AutomationLogValue]]] = [:]
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append(event)
            fieldsByEvent[event, default: []].append(fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-drag-conflict.mp4"
        )
        let rowID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "owner row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0.1,
                end: 1.9,
                text: "late machine row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))
        model.finishSubtitleBoundaryDrag(
            segmentID: rowID,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 75
        )

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.subtitles[0].end == 2.5)
        #expect(model.whisperProgressiveProtectedRanges[rowID] == RecognitionTimeRange(start: 0, end: 2.5))
        #expect(events.contains("whisper_progressive_snapshot_deferred_applied"))
        #expect(events.filter { $0 == "whisper_progressive_review_snapshot" }.count == 2)
    }

    @Test func cancellingBoundaryDragFlushesLatestDeferredWhisperSnapshot() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-drag-cancel.mp4"
        )
        let rowID = UUID()
        let latestID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: rowID,
                start: 0,
                end: 2,
                text: "before cancel",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0,
                end: 2,
                text: "older pending",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: latestID,
                start: 0,
                end: 2,
                text: "latest pending",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 3))

        #expect(model.pendingWhisperProgressiveSnapshot?.packet.sequence == 3)
        model.cancelSubtitleBoundaryDrag()

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.map(\.id) == [latestID])
        #expect(model.subtitles[0].text == "latest pending")
    }

    @Test func progressiveSnapshotPublishesImmediatelyDuringPlayback() {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-playback-hold.mp4"
        )
        let originalID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: originalID,
                start: 0,
                end: 2,
                text: "visible before playback",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        let latestID = UUID()
        model.isPlaying = true
        model.playbackController.syncPlaybackActive(true)
        _ = model.playbackTimelineStateForActiveSubtitleSync()
        #expect(model.playbackTimelineCacheSnapshot != nil)
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 0,
                end: 2,
                text: "visible during playback",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: latestID,
                start: 0,
                end: 2,
                text: "latest playback row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 3))

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.map(\.id) == [latestID])
        #expect(model.displayedSubtitles.map(\.id) == [latestID])
        // Publish invalidates the stale snapshot, then the live projection
        // refresh immediately re-derives it from the new rows.
        #expect(model.playbackTimelineCacheSnapshot != nil)
        #expect(model.playbackHasDeferredTimelineCacheInvalidation == false)
        #expect(model.subtitles[0].text == "latest playback row")
        #expect(!events.contains("whisper_progressive_snapshot_coalesced_for_playback"))
        #expect(events.filter { $0 == "whisper_progressive_review_snapshot" }.count == 3)

        model.setPlaybackActive(false)

        #expect(model.pendingWhisperProgressiveSnapshot == nil)
        #expect(model.subtitles.map(\.id) == [latestID])
        #expect(!events.contains("whisper_progressive_snapshot_coalesced_applied"))
    }

    @Test func playbackStartReplaysRecognizingProgressiveRowsWithoutWaitingForStop() async {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-playback-start-recognizing.mp4"
        )
        model.whisperRecognitionMenuState = WhisperRecognitionMenuState(phase: .recognizing)
        let liveID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: liveID,
                start: 0,
                end: 2,
                text: "visible while playing",
                state: .recognizing,
                sourceWindowID: UUID()
            )
        ]))

        #expect(model.subtitles.isEmpty)

        model.setPlaybackActive(true)

        await waitForViewModelTasks(until: { model.subtitles.map(\.id) == [liveID] })

        #expect(model.subtitles.map(\.id) == [liveID])
        #expect(model.subtitles[0].text == "visible while playing")
        #expect(events.contains("whisper_progressive_snapshot_replayed_for_playback_start"))
        #expect(events.filter { $0 == "whisper_progressive_review_snapshot" }.count == 2)
    }

    @Test func speechAutoCaptionReplacementDefersWhileBoundaryDragIsActive() {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-full-replacement-drag.mp4"
        )
        let rowID = UUID()
        model.subtitles = [
            SubtitleSegment(id: rowID, index: 1, start: 0, end: 2, text: "owner row")
        ]

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.1, end: 1.8, text: "full replacement")
        ], sourceLabel: "Full STT")

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.pendingSpeechAutoCaptionReplacement?.sourceLabel == "Full STT")
        #expect(model.pendingSpeechAutoCaptionReplacement?.segments.count == 1)
        #expect(events.contains("speech_auto_caption_deferred_for_drag"))
        #expect(!events.contains("speech_auto_caption_applied"))
    }

    @Test func finishingBoundaryDragFlushesDeferredSpeechAutoCaptionWithoutOverwritingDragEdit() {
        var events: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            events.append(event)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-full-replacement-finish.mp4"
        )
        let rowID = UUID()
        model.subtitles = [
            SubtitleSegment(id: rowID, index: 1, start: 0, end: 2, text: "owner row")
        ]
        let olderProvenance = SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
            LearnedSubtitlePolicyResolution.resolve(
                languageTag: "en-US",
                requestedLoRA: true,
                requestedDL: true
            ),
            usesWordVADRefinement: true
        )
        let latestProvenance = SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
            LearnedSubtitlePolicyResolution.resolve(
                languageTag: "ko-KR",
                requestedLoRA: true,
                requestedDL: true
            ),
            usesWordVADRefinement: true
        )

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.1, end: 1.8, text: "older replacement")
        ], sourceLabel: "Older STT", provenances: [olderProvenance])
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.2, end: 1.9, text: "latest replacement")
        ], sourceLabel: "Latest STT", provenances: [latestProvenance])
        #expect(model.transcriptStore.snapshot.provenances.isEmpty)
        model.finishSubtitleBoundaryDrag(
            segmentID: rowID,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 75
        )

        #expect(model.pendingSpeechAutoCaptionReplacement == nil)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.subtitles[0].end == 2.5)
        #expect(model.transcriptStore.snapshot.provenances == [latestProvenance])
        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        #expect(model.subtitles[0].end == 2)
        #expect(events.filter { $0 == "speech_auto_caption_deferred_for_drag" }.count == 2)
        #expect(events.contains("speech_auto_caption_deferred_applied"))
        #expect(events.contains("speech_auto_caption_applied"))
    }

    @Test func cancellingBoundaryDragFlushesDeferredSpeechAutoCaptionReplacement() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "stt-full-replacement-cancel.mp4"
        )
        let rowID = UUID()
        model.subtitles = [
            SubtitleSegment(id: rowID, index: 1, start: 0, end: 2, text: "owner row")
        ]

        model.beginSubtitleBoundaryDrag(segmentID: rowID, edge: .end, behavior: .singleEdge)
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.1, end: 2.1, text: "older replacement")
        ], sourceLabel: "Older Cancel STT")
        model.applySpeechAutoCaptionSegments([
            SubtitleSegment(index: 1, start: 0.5, end: 2.5, text: "replacement after cancel")
        ], sourceLabel: "Cancel STT")
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == rowID)
        #expect(model.subtitles[0].text == "owner row")
        model.cancelSubtitleBoundaryDrag()

        #expect(model.pendingSpeechAutoCaptionReplacement == nil)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].text == "replacement after cancel")
        #expect(model.subtitles[0].source == "Cancel STT")
    }

    @Test func whisperProgressiveProofMetricPolicyCountsVisibleDraftProofFields() {
        let clean = SubtitleSegment(index: 1, start: 0, end: 1, text: "single line")
        let multiline = SubtitleSegment(index: 2, start: 1, end: 2, text: "two\nlines")
        let gap = SubtitleSegment(index: 3, start: 2, end: 3, text: "", isGap: true)
        let long = SubtitleSegment(index: 4, start: 3, end: 14, text: "long row")

        #expect(WhisperProgressiveProofMetricPolicy.oneLineViolationCount(in: [clean, multiline]) == 1)
        #expect(WhisperProgressiveProofMetricPolicy.progressIsVisible(fraction: 0.02))
        #expect(WhisperProgressiveProofMetricPolicy.progressIsVisible(fraction: 1))
        #expect(!WhisperProgressiveProofMetricPolicy.progressIsVisible(fraction: 1.2))
        #expect(WhisperProgressiveProofMetricPolicy.progressiveUpdateCount(visibleDraftSnapshotCount: 0) == 0)
        #expect(WhisperProgressiveProofMetricPolicy.progressiveUpdateCount(visibleDraftSnapshotCount: 3) == 2)
        let stats = WhisperProgressiveProofMetricPolicy.subtitleDurationStats(
            in: [clean, multiline, gap, long]
        )
        #expect(stats.rowCount == 3)
        #expect(stats.minimum == 1)
        #expect(stats.p50 == 1)
        #expect(stats.p95 == 11)
        #expect(stats.maximum == 11)
        #expect(stats.total == 13)
        #expect(stats.longRowCount == 1)
    }

    @Test func whisperProgressiveProofAuditPolicyHashesEditedTextWithoutLoggingText() {
        let editedText = "test입니다 owner edit"

        #expect(WhisperProgressiveProofAuditPolicy.editedTextHashAlgorithm == "sha256_utf8")
        #expect(WhisperProgressiveProofAuditPolicy.textHash(editedText).count == 64)
        #expect(WhisperProgressiveProofAuditPolicy.textHash(editedText) == "806c65e277a861d5a633807c9363b185ea53213bb2366f0017fc865a2f12d0a1")
        #expect(WhisperProgressiveProofAuditPolicy.utf8ByteCount(editedText) == Data(editedText.utf8).count)
    }

    @Test func whisperProgressiveProofAuditPolicyBuildsLocaleLanguageAndMediaIdentityFields() {
        let mediaURL = URL(fileURLWithPath: "/tmp/taption-english-proof.mp4")
        let fields = WhisperProgressiveProofAuditPolicy.identityFields(
            environment: [
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_LANGUAGE_CODE": "en",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_SHA256": "abcdef",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_BYTE_COUNT": "123456",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_OWNERSHIP": "taption_owned",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_CLIP_ID": "english-smoke",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_RUN_ID": "run-en"
            ],
            mediaURL: mediaURL,
            localeIdentifier: "en-US"
        )

        #expect(WhisperProgressiveProofAuditPolicy.normalizedLocaleIdentifier(" ") == "ko-KR")
        #expect(WhisperProgressiveProofAuditPolicy.languageCode(localeIdentifier: "ko-KR") == "ko")
        #expect(WhisperProgressiveProofAuditPolicy.languageCode(localeIdentifier: "en-US") == "en")
        #expect(fields["locale"] == .string("en-US"))
        #expect(fields["language_code"] == .string("en"))
        #expect(fields["media_filename"] == .string("taption-english-proof.mp4"))
        #expect(fields["media_sha256"] == .string("abcdef"))
        #expect(fields["media_ownership"] == .string("taption_owned"))
        #expect(fields["media_byte_count"] == .int(123456))
        #expect(fields["clip_id"] == .string("english-smoke"))
        #expect(fields["proof_run_id"] == .string("run-en"))
    }

    @Test func whisperProgressiveRuntimeFieldsExposeFastProofBreakdown() {
        let recoveredFailure = WhisperRecognitionAudioExtractionFailure(
            stage: .readerCompletion,
            route: .assetReaderWriter,
            sourceStartTime: 180,
            requestedDuration: 8,
            attemptCount: 1,
            errorDomain: AVFoundationErrorDomain,
            errorCode: -11_847
        )
        let metrics = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.4,
            audioExtractionRoute: .canonicalPCMWindow,
            audioExtractionAttemptCount: 2,
            audioExtractionRecoveredFailure: recoveredFailure,
            clipAudioCacheElapsed: 0.7,
            usesClipAudioCache: true,
            transcriptionElapsed: 1.5,
            packagingElapsed: 0.03,
            windowElapsed: 1.95,
            batchWindowCount: 2
        )
        let fields = ContentViewModel.whisperProgressiveRuntimeFields(metrics)

        #expect(fields["runtime_audio_extraction_elapsed_sec"] == .double(0.4))
        #expect(fields["runtime_audio_extraction_route"] == .string("canonical_pcm_window"))
        #expect(fields["runtime_audio_extraction_attempt_count"] == .int(2))
        #expect(fields["runtime_audio_extraction_recovered"] == .bool(true))
        #expect(fields["runtime_audio_extraction_recovered_stage"] == .string("reader_completion"))
        #expect(fields["runtime_audio_extraction_recovered_error_code"] == .int(-11_847))
        #expect(fields["runtime_clip_audio_cache_elapsed_sec"] == .double(0.7))
        #expect(fields["runtime_clip_audio_cache_used"] == .bool(true))
        #expect(fields["runtime_vad_elapsed_sec"] == .double(0))
        #expect(fields["runtime_transcription_elapsed_sec"] == .double(1.5))
        #expect(fields["runtime_packaging_elapsed_sec"] == .double(0.03))
        #expect(fields["runtime_window_elapsed_sec"] == .double(1.95))
        #expect(fields["runtime_batch_window_count"] == .int(2))
        #expect(fields["resource_governor_policy"] == .string("standard"))
        #expect(fields["resource_governor_throttled"] == .bool(false))
        #expect(fields["real_time_factor"] == .double(0))
    }

    @Test func whisperProgressiveRuntimeFieldsExposeDynamicResourceGovernor() {
        let metrics = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.1,
            transcriptionElapsed: 0.8,
            packagingElapsed: 0.02,
            windowElapsed: 0.95,
            resourceGovernorPolicyID: "interactive_throttle",
            resourceGovernorThrottled: true,
            resourceGovernorWorkerCount: 1,
            resourceGovernorPublishMinimumInterval: 0.45,
            resourceGovernorPlaybackActive: true,
            resourceGovernorEditActive: false
        )
        let fields = ContentViewModel.whisperProgressiveRuntimeFields(metrics)

        #expect(fields["resource_governor_policy"] == .string("interactive_throttle"))
        #expect(fields["resource_governor_throttled"] == .bool(true))
        #expect(fields["resource_governor_worker_count"] == .int(1))
        #expect(fields["resource_governor_publish_interval_sec"] == .double(0.45))
        #expect(fields["resource_governor_playback_active"] == .bool(true))
        #expect(fields["resource_governor_edit_active"] == .bool(false))
    }

    @Test func whisperProgressiveRuntimeMetricMergePreservesObservedThrottle() {
        let throttled = ContentViewModel.whisperProgressiveRuntimeFields(
            WhisperRecognitionProgressiveRuntimeMetrics(
                audioExtractionElapsed: 0.1,
                transcriptionElapsed: 0.8,
                packagingElapsed: 0.02,
                windowElapsed: 0.95,
                resourceGovernorPolicyID: "interactive_throttle",
                resourceGovernorThrottled: true,
                resourceGovernorWorkerCount: 1,
                resourceGovernorPublishMinimumInterval: 0.45,
                resourceGovernorPlaybackActive: true,
                resourceGovernorEditActive: false
            )
        )
        let idle = ContentViewModel.whisperProgressiveRuntimeFields(
            WhisperRecognitionProgressiveRuntimeMetrics(
                audioExtractionElapsed: 0.1,
                transcriptionElapsed: 0.8,
                packagingElapsed: 0.02,
                windowElapsed: 0.95,
                resourceGovernorPolicyID: "standard",
                resourceGovernorThrottled: false,
                resourceGovernorWorkerCount: 2,
                resourceGovernorPublishMinimumInterval: 0.35,
                resourceGovernorPlaybackActive: false,
                resourceGovernorEditActive: false
            )
        )
        let observed = ContentViewModel.mergedWhisperProgressiveRuntimeMetricFields(
            previous: ContentViewModel.mergedWhisperProgressiveRuntimeMetricFields(
                previous: [:],
                current: throttled
            ),
            current: idle
        )

        #expect(observed["resource_governor_throttled"] == .bool(false))
        #expect(observed["resource_governor_throttled_during_recognition"] == .bool(true))
        #expect(
            observed["resource_governor_throttle_policy_during_recognition"]
                == .string("interactive_throttle")
        )
        #expect(observed["resource_governor_worker_count_during_recognition"] == .int(1))
        #expect(observed["resource_governor_playback_active_during_recognition"] == .bool(true))
    }

    @Test func whisperRecognitionBackgroundTaskPriorityProtectsInteractiveLanes() {
        #expect(
            ContentViewModel.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: .smallMultilingual,
                playbackActive: false,
                editActive: false
            ) == "user_initiated_waiting"
        )
        #expect(
            ContentViewModel.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: .smallMultilingual,
                playbackActive: true,
                editActive: false
            ) == "utility_interactive"
        )
        #expect(
            ContentViewModel.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: .largeMultilingual,
                playbackActive: false,
                editActive: false
            ) == "utility_heavy_model"
        )
        #expect(
            ContentViewModel.whisperRecognitionBackgroundTaskPriority(
                modelID: .largeMultilingual,
                playbackActive: false,
                editActive: false
            ) == .utility
        )
    }

    @Test func whisperProgressiveCompletionRuntimeFieldsPreserveObservedThrottleAggregate() {
        let latestAggregate = ContentViewModel.mergedWhisperProgressiveRuntimeMetricFields(
            previous: [:],
            current: ContentViewModel.whisperProgressiveRuntimeFields(
                WhisperRecognitionProgressiveRuntimeMetrics(
                    audioExtractionElapsed: 0.1,
                    transcriptionElapsed: 0.8,
                    packagingElapsed: 0.02,
                    windowElapsed: 0.95,
                    resourceGovernorPolicyID: "interactive_throttle",
                    resourceGovernorThrottled: true,
                    resourceGovernorWorkerCount: 1,
                    resourceGovernorPublishMinimumInterval: 0.45,
                    resourceGovernorPlaybackActive: true,
                    resourceGovernorEditActive: false
                )
            )
        )
        let finalIdle = WhisperRecognitionProgressiveRuntimeMetrics(
            audioExtractionElapsed: 0.1,
            transcriptionElapsed: 0.6,
            packagingElapsed: 0.02,
            windowElapsed: 0.75,
            resourceGovernorPolicyID: "standard",
            resourceGovernorThrottled: false,
            resourceGovernorWorkerCount: 4,
            resourceGovernorPublishMinimumInterval: 0.25,
            resourceGovernorPlaybackActive: false,
            resourceGovernorEditActive: false
        )

        let completion = ContentViewModel.whisperProgressiveCompletionRuntimeFields(
            finalIdle,
            latestRuntimeMetricFields: latestAggregate
        )

        #expect(completion["resource_governor_policy"] == .string("interactive_throttle"))
        #expect(completion["resource_governor_throttled"] == .bool(true))
        #expect(completion["resource_governor_worker_count"] == .int(1))
        #expect(completion["resource_governor_throttled_during_recognition"] == .bool(true))
        #expect(completion["resource_governor_playback_active_during_recognition"] == .bool(true))
    }

    @Test func whisperRecognitionVADSpeechRangesClampToRecognitionDuration() {
        let ranges = ContentViewModel.whisperRecognitionVADSpeechRanges(
            from: [
                WaveformSpeechRange(start: -2, end: 1),
                WaveformSpeechRange(start: 4, end: 8),
                WaveformSpeechRange(start: 10, end: 12)
            ],
            duration: 10
        )

        #expect(ranges == [
            RecognitionTimeRange(start: 0, end: 1),
            RecognitionTimeRange(start: 4, end: 8)
        ])
    }

    @Test func whisperProgressiveUserEditSuppressesLaterOverlappingNewIDRows() {
        let model = ContentViewModel(previewMode: false)
        let originalID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: originalID,
                start: 10,
                end: 14,
                text: "machine row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.updateSubtitleText(for: originalID, to: "owner edit")
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 11,
                end: 13,
                text: "late overwrite",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == originalID)
        #expect(model.subtitles[0].text == "owner edit")
        #expect(model.whisperProgressiveProtectedRanges[originalID] == RecognitionTimeRange(start: 10, end: 14))
    }

    @Test func whisperProgressiveTimingEditRefreshesProtectedRange() {
        let model = ContentViewModel(previewMode: false)
        let originalID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: originalID,
                start: 10,
                end: 14,
                text: "machine row",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.updateSubtitleTiming(for: originalID, startText: "00:09.00", endText: "00:15.00")
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: UUID(),
                start: 14.2,
                end: 14.8,
                text: "late timing overwrite",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2))

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == originalID)
        #expect(model.subtitles[0].start == 9)
        #expect(model.subtitles[0].end == 15)
        #expect(model.whisperProgressiveProtectedRanges[originalID] == RecognitionTimeRange(start: 9, end: 15))
    }

    @Test func whisperProgressiveCutBoundarySnapAlignsGeneratedEdgesAndPreservesProtectedRows() throws {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture.mp4"
        )
        model.timelineCutBoundaryCandidates = .exact(frames: [60, 150, 210, 240], totalFrames: 300)
        model.autoCaptionRunAlignsCutsAndGaps = true

        let protectedID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: protectedID,
                start: 7.0,
                end: 8.0,
                text: "machine protected",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))
        model.updateSubtitleText(for: protectedID, to: "owner protected")

        let generatedID = UUID()
        let overlappingGeneratedID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: generatedID,
                start: 1.90,
                end: 5.08,
                text: "align me",
                state: .stableDraft,
                sourceWindowID: UUID()
            ),
            WhisperRecognitionDraftRow(
                id: overlappingGeneratedID,
                start: 6.95,
                end: 8.05,
                text: "do not overwrite protected",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], sequence: 2, isFinal: true))

        let generated = try #require(model.subtitles.first { $0.id == generatedID })
        let protected = try #require(model.subtitles.first { $0.id == protectedID })
        #expect(generated.start == FrameClockSync.time(for: 60, fps: 30))
        #expect(generated.end == FrameClockSync.time(for: 150, fps: 30))
        #expect(protected.text == "owner protected")
        #expect(protected.start == 7.0)
        #expect(protected.end == 8.0)
        #expect(model.subtitles.contains { $0.id == overlappingGeneratedID } == false)
        #expect(model.whisperProgressiveProtectedRanges[protectedID] == RecognitionTimeRange(start: 7.0, end: 8.0))
        #expect(reviewFields.last?["cut_boundary_snapped_edge_count"] == .int(2))
        #expect(reviewFields.last?["cut_boundary_edge_alignment_policy"] == .string("generated_rows_exact_cut_only"))
    }

    @Test func whisperFinalCutMagnetWaitsUntilConcurrentCutAnalysisIsReady() throws {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture.mp4"
        )
        model.timelineCutBoundaryCandidates = .exact(frames: [60, 150], totalFrames: 300)
        model.autoCaptionRunAlignsCutsAndGaps = true
        model.autoCaptionDefersCutAlignmentUntilBothComplete = true
        model.autoCaptionDeferredCutAnalysisRequestID = UUID()
        let generatedID = UUID()
        let packet = makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: generatedID,
                start: 1.90,
                end: 5.08,
                text: "align after both",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], isFinal: true)

        model.applyWhisperProgressiveSnapshot(packet)

        let deferred = try #require(model.subtitles.first { $0.id == generatedID })
        #expect(deferred.start == 1.90)
        #expect(deferred.end == 5.08)
        #expect(reviewFields.last?["cut_boundary_magnet_enabled"] == .bool(false))
        #expect(reviewFields.last?["cut_boundary_snapped_edge_count"] == .int(0))

        model.autoCaptionDefersCutAlignmentUntilBothComplete = false
        model.autoCaptionDeferredCutAnalysisRequestID = nil
        model.applyWhisperProgressiveSnapshot(packet)

        let aligned = try #require(model.subtitles.first { $0.id == generatedID })
        #expect(aligned.start == FrameClockSync.time(for: 60, fps: 30))
        #expect(aligned.end == FrameClockSync.time(for: 150, fps: 30))
        #expect(reviewFields.last?["cut_boundary_magnet_enabled"] == .bool(true))
        #expect(reviewFields.last?["cut_boundary_snapped_edge_count"] == .int(2))
    }

    @Test func whisperProgressiveCutBoundarySnapUsesSourceFPSForNonThirtyFPS() throws {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        let fps = 59.94
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 600,
            fps: fps,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture-5994.mp4"
        )
        model.timelineCutBoundaryCandidates = .exact(frames: [120, 300], totalFrames: 600)
        model.autoCaptionRunAlignsCutsAndGaps = true

        let generatedID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: generatedID,
                start: FrameClockSync.time(for: 117, fps: fps),
                end: FrameClockSync.time(for: 303, fps: fps),
                text: "align at source fps",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ], isFinal: true))

        let generated = try #require(model.subtitles.first { $0.id == generatedID })
        #expect(generated.start == FrameClockSync.time(for: 120, fps: fps))
        #expect(generated.end == FrameClockSync.time(for: 300, fps: fps))
        #expect(reviewFields.last?["cut_boundary_snapped_edge_count"] == .int(2))
    }

    @Test func whisperProgressiveAppliesDLPayloadBeforeTheSingleExactCutSnap() throws {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture.mp4"
        )
        model.timelineCutBoundaryCandidates = .exact(frames: [90], totalFrames: 300)
        model.autoCaptionRunAlignsCutsAndGaps = true
        let learned = try #require(SubtitleDLTimingProfile.forLanguageTag("ko-KR"))
        let generatedID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(
            rows: [
                WhisperRecognitionDraftRow(
                    id: generatedID,
                    start: 2.6,
                    end: 3.0,
                    text: "1234567890",
                    state: .stableDraft,
                    sourceWindowID: UUID()
                )
            ],
            isFinal: true,
            dlTimingProfile: learned
        ))

        let generated = try #require(model.subtitles.first { $0.id == generatedID })
        #expect(generated.start == 2.0)
        #expect(generated.end == 3.0)
        #expect(reviewFields.last?["dl_final_timing_applied"] == .bool(true))
        #expect(reviewFields.last?["dl_final_profile_id"] == .string("kor_dl"))
        #expect(reviewFields.last?["dl_final_start_adjustment_count"] == .int(1))
        #expect(reviewFields.last?["dl_final_exact_cut_protected_end_count"] == .int(1))
        #expect(
            reviewFields.last?["auto_caption_timing_pipeline"]
                == .string(
                    "vad>whisper_vad>language_packaging>learned_timing>boundary_model_or_midpoint_50_50>cut_exact>publish"
                )
        )
    }

    @Test func whisperProgressiveFinalBoundaryUsesAuthoritativeVADMidpoint() throws {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture.mp4"
        )
        let firstID = UUID()
        let secondID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(
            rows: [
                WhisperRecognitionDraftRow(
                    id: firstID,
                    start: 0.2,
                    end: 1.1,
                    text: "앞 자막",
                    state: .stableDraft,
                    sourceWindowID: UUID()
                ),
                WhisperRecognitionDraftRow(
                    id: secondID,
                    start: 1.4,
                    end: 2.4,
                    text: "뒤 자막",
                    state: .stableDraft,
                    sourceWindowID: UUID()
                )
            ],
            isFinal: true,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.5, end: 2.4)
            ],
            vadAnalysisStatus: "complete"
        ))

        let first = try #require(model.subtitles.first { $0.id == firstID })
        let second = try #require(model.subtitles.first { $0.id == secondID })
        let midpointBoundary = FrameClockSync.time(for: 37, fps: 30)
        #expect(first.end == midpointBoundary)
        #expect(second.start == midpointBoundary)
        #expect(reviewFields.last?["dl_final_vad_speech_range_count"] == .int(2))
        #expect(reviewFields.last?["dl_final_vad_silence_gap_count"] == .int(1))
        #expect(reviewFields.last?["dl_final_vad_silence_gap_adjustment_count"] == .int(0))
        #expect(reviewFields.last?["dl_final_boundary_candidate_gap_count"] == .int(1))
        #expect(reviewFields.last?["dl_final_vad_ratio_30_70_fallback_gap_count"] == .int(0))
        #expect(reviewFields.last?["dl_final_midpoint_fallback_gap_count"] == .int(1))
        #expect(reviewFields.last?["dl_final_boundary_model_runtime_status"] == .string("not_run"))
        #expect(reviewFields.last?["dl_final_boundary_model_input_decision_count"] == .int(0))
        #expect(reviewFields.last?["dl_final_boundary_decision_count"] == .int(1))
        #expect(
            reviewFields.last?["dl_final_boundary_evidence"]
                == .string("30/45/37/7/midpoint_50_50/not_run")
        )
    }

    @Test func whisperProgressiveCompletedSTT1PreviewUsesVADMidpointBeforeFinalPublish() throws {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture.mp4"
        )
        let firstID = UUID()
        let secondID = UUID()
        let windowID = UUID()
        let packet = WhisperRecognitionProgressiveSnapshotPacket(
            jobID: UUID(),
            windowID: windowID,
            windowRange: RecognitionTimeRange(start: 0, end: 3),
            snapshot: WhisperRecognitionDraftTimelineSnapshot(
                rows: [
                    WhisperRecognitionDraftRow(
                        id: firstID,
                        start: 0.2,
                        end: 1.0,
                        text: "앞 자막",
                        state: .stableDraft,
                        sourceWindowID: windowID
                    ),
                    WhisperRecognitionDraftRow(
                        id: secondID,
                        start: 1.0,
                        end: 2.4,
                        text: "뒤 자막",
                        state: .stableDraft,
                        sourceWindowID: windowID
                    )
                ],
                dirtyRanges: [WhisperRecognitionDirtyRange(start: 0, end: 3)],
                generatedThrough: 3
            ),
            progress: WhisperRecognitionProgressState(
                stage: .packaging,
                fraction: 1,
                isComplete: true
            ),
            sequence: 1,
            isFinal: false,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.5, end: 2.4)
            ],
            vadAnalysisStatus: "complete"
        )

        model.applyWhisperProgressiveSnapshot(packet)

        let first = try #require(model.subtitles.first { $0.id == firstID })
        let second = try #require(model.subtitles.first { $0.id == secondID })
        let midpointBoundary = FrameClockSync.time(for: 37, fps: 30)
        #expect(first.end == midpointBoundary)
        #expect(second.start == midpointBoundary)
        #expect(model.transcriptStore.snapshot.analysis == nil)
        #expect(reviewFields.last?["is_final"] == .bool(false))
        #expect(reviewFields.last?["dl_final_timing_applied"] == .bool(false))
        #expect(reviewFields.last?["dl_final_boundary_candidate_gap_count"] == .int(1))
        #expect(reviewFields.last?["dl_final_midpoint_fallback_gap_count"] == .int(1))
    }

    @Test func whisperProgressiveCompletedSTT1PreviewUsesVerifiedDLBeforeMidpoint() throws {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture.mp4"
        )
        let firstID = UUID()
        let secondID = UUID()
        let windowID = UUID()
        let learned = try #require(SubtitleDLTimingProfile.forLanguageTag("ko-KR"))
        let packet = WhisperRecognitionProgressiveSnapshotPacket(
            jobID: UUID(),
            windowID: windowID,
            windowRange: RecognitionTimeRange(start: 0, end: 3),
            snapshot: WhisperRecognitionDraftTimelineSnapshot(
                rows: [
                    WhisperRecognitionDraftRow(
                        id: firstID,
                        start: 0.2,
                        end: 1.0,
                        text: "왼쪽 문장",
                        state: .stableDraft,
                        sourceWindowID: windowID
                    ),
                    WhisperRecognitionDraftRow(
                        id: secondID,
                        start: 1.0,
                        end: 2.4,
                        text: "오른쪽 문장",
                        state: .stableDraft,
                        sourceWindowID: windowID
                    )
                ],
                dirtyRanges: [WhisperRecognitionDirtyRange(start: 0, end: 3)],
                generatedThrough: 3
            ),
            progress: WhisperRecognitionProgressState(
                stage: .packaging,
                fraction: 1,
                isComplete: true
            ),
            sequence: 1,
            isFinal: false,
            dlTimingProfile: learned,
            vadSpeechRanges: [
                RecognitionTimeRange(start: 0.2, end: 1.0),
                RecognitionTimeRange(start: 1.5, end: 2.4)
            ],
            vadAnalysisStatus: "complete"
        )

        model.applyWhisperProgressiveSnapshot(packet)

        let first = try #require(model.subtitles.first { $0.id == firstID })
        let second = try #require(model.subtitles.first { $0.id == secondID })
        let boundaryFrame = FrameClockSync.frame(for: first.end, fps: 30, mode: .nearest)
        #expect(first.end == second.start)
        #expect(boundaryFrame > 30 && boundaryFrame <= 45)
        #expect(model.transcriptStore.snapshot.analysis == nil)
        #expect(reviewFields.last?["dl_final_timing_applied"] == .bool(false))
        #expect(reviewFields.last?["dl_final_boundary_model_aligned_gap_count"] == .int(1))
        #expect(
            reviewFields.last?["dl_final_boundary_model_actual_neural_inference_count"] == .int(1)
        )
        #expect(reviewFields.last?["dl_final_midpoint_fallback_gap_count"] == .int(0))
    }

    @Test func whisperProgressiveCutBoundaryMagnetOffLeavesDLEdgesUnsnapped() throws {
        var reviewFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "whisper_progressive_review_snapshot" {
                reviewFields.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture.mp4"
        )
        model.timelineCutBoundaryCandidates = .exact(frames: [60, 150], totalFrames: 300)
        model.autoCaptionRunAlignsCutsAndGaps = false
        let generatedID = UUID()

        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: generatedID,
                start: 1.9,
                end: 5.08,
                text: "do not snap",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        let generated = try #require(model.subtitles.first { $0.id == generatedID })
        #expect(generated.start == 1.9)
        #expect(generated.end == 5.08)
        #expect(reviewFields.last?["cut_boundary_magnet_enabled"] == .bool(false))
        #expect(reviewFields.last?["cut_boundary_snapped_edge_count"] == .int(0))
    }

    @Test func whisperProgressiveSplitProtectsDerivedRows() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 640, height: 360),
            sourceName: "fixture.mp4"
        )
        let originalID = UUID()
        model.applyWhisperProgressiveSnapshot(makeWhisperProgressiveSnapshotPacket(rows: [
            WhisperRecognitionDraftRow(
                id: originalID,
                start: 0,
                end: 5,
                text: "left right",
                state: .stableDraft,
                sourceWindowID: UUID()
            )
        ]))

        model.splitSubtitleSegment(
            segmentID: originalID,
            splitFrame: 90,
            leftText: "left",
            rightText: "right"
        )

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.allSatisfy { $0.source == ContentViewModel.whisperProgressiveRecognitionSourceLabel })
        #expect(model.whisperProgressiveProtectedRanges.count == 2)
        #expect(model.whisperProgressiveProtectedRanges[model.subtitles[0].id] == RecognitionTimeRange(start: 0, end: 3))
        #expect(model.whisperProgressiveProtectedRanges[model.subtitles[1].id] == RecognitionTimeRange(start: 3, end: 5))
    }

    @Test func whisperProgressiveSnapshotApplyPlanUsesSingleRowStatsPassAndSortedProtectedRanges() throws {
        let source = try sourceText("Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift")
        let planSource = try sourceSlice(
            in: source,
            from: "nonisolated private static func makeWhisperProgressiveSnapshotApplyPlan",
            to: "nonisolated private static func subtitleSegments("
        )
        let rowStatsSource = try sourceSlice(
            in: source,
            from: "nonisolated private static func whisperProgressiveSnapshotRowStats",
            to: "nonisolated private static func protectedRangesOverlap"
        )
        let overlapSource = try sourceSlice(
            in: source,
            from: "nonisolated private static func protectedRangesOverlap",
            to: "nonisolated private static func rangesOverlap"
        )
        let subtitleMappingSource = try sourceSlice(
            in: source,
            from: "nonisolated private static func subtitleSegments(",
            to: "nonisolated private static func whisperProgressiveSnapshotContainsVisibleRecognizingRows"
        )

        #expect(source.contains("nonisolated private struct WhisperProgressiveSnapshotRowStats"))
        #expect(source.contains("nonisolated private struct WhisperProgressiveGeneratedSegmentDiagnosticStats"))
        #expect(planSource.contains("let rowStats = whisperProgressiveSnapshotRowStats(packet.snapshot)"))
        #expect(
            planSource.contains(
                "let resolvesCompletedRecognitionBoundaries = packet.isFinal || packet.progress.isComplete"
            )
        )
        #expect(planSource.contains("let finalTiming = resolvesCompletedRecognitionBoundaries"))
        #expect(planSource.contains("? SubtitleAutoCaptionFinalTimingPipeline.finalized("))
        #expect(planSource.contains(": SubtitleAutoCaptionFinalTimingResult("))
        #expect(planSource.contains("profile: packet.isFinal ? packet.dlTimingProfile : nil"))
        #expect(planSource.contains("boundaryDLDecisions: packet.boundaryDLDecisions"))
        #expect(planSource.contains("runsBundledBoundaryModel: packet.dlTimingProfile != nil"))
        #expect(planSource.contains("exactCutFrames: packet.isFinal && appliesCutBoundaryMagnet"))
        #expect(planSource.contains("let visibleGeneratedSegments = finalTiming.segments"))
        #expect(planSource.contains("let cutBoundarySnappedEdgeCount = visibleGeneratedSegments.reduce"))
        #expect(planSource.contains("finalTiming.cutSnappedEdgeCountsByID[segment.id]"))
        #expect(planSource.contains("provenances: speechAnalysisProvenances + finalTiming.boundaryProvenances"))
        #expect(planSource.contains("boundaryDecisions: finalTiming.boundaryDecisions"))
        #expect(source.contains("if packet.isFinal {\n            let timelineProvenances"))
        #expect(source.contains("transcriptStore.replace(\n                analysis: plan.speechTimelineAnalysis"))
        #expect(planSource.contains("let diagnosticStats = whisperProgressiveGeneratedSegmentDiagnosticStats(visibleGeneratedSegments)"))
        #expect(planSource.contains("let stableDraftRowCount = rowStats.stableDraftRowCount"))
        #expect(planSource.contains("let recognizingDraftRowCount = rowStats.recognizingDraftRowCount"))
        #expect(planSource.contains("rowStats.recognizingRowIDs"))
        #expect(planSource.contains("protectedRangesByID.values.sorted"))
        #expect(planSource.contains("protectedRangesOverlap(segment, protectedRanges)"))
        #expect(!planSource.contains("visibleWhisperDraftRowCount("))
        #expect(!planSource.contains("oneLineViolationCount(in: generatedSegments)"))
        #expect(!planSource.contains("shortDurationRowCount(in: generatedSegments)"))
        #expect(!planSource.contains("longDurationRowCount(in: generatedSegments)"))
        #expect(!planSource.contains("Set(packet.snapshot.rows.compactMap"))
        let finalTimingRange = try #require(
            planSource.range(of: "let finalTiming = resolvesCompletedRecognitionBoundaries")
        )
        let publishInputRange = try #require(
            planSource.range(of: "let visibleGeneratedSegments = finalTiming.segments")
        )
        #expect(finalTimingRange.lowerBound < publishInputRange.lowerBound)
        #expect(!planSource.contains("snapWhisperGeneratedSubtitleEdgesToCutBoundaries("))
        #expect(!subtitleMappingSource.contains("WhisperSubtitlePackagingPolicy"))
        #expect(subtitleMappingSource.contains("return SubtitleSegment("))
        #expect(rowStatsSource.contains("for row in snapshot.rows"))
        #expect(rowStatsSource.contains("recognizingRowIDs.insert(row.id)"))
        #expect(overlapSource.contains("if range.end <= segment.start { continue }"))
        #expect(overlapSource.contains("if range.start >= segment.end { return false }"))
    }

    @Test func stt2FinalPacketIsPublishedExactlyOnceByMenuOwner() throws {
        let source = try sourceText(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        let menuOwner = try sourceSlice(
            in: source,
            from: "let stt1Result = try await consumeWhisperMenuSTT1ProgressiveStream(",
            to: "if autoApplyWordCorrectionsAfterRecognition"
        )
        let stt1Stream = try sourceSlice(
            in: source,
            from: "private func consumeWhisperMenuSTT1ProgressiveStream(",
            to: "nonisolated static func whisperPacket("
        )
        let stt2Postpass = try sourceSlice(
            in: source,
            from: "private func performWhisperMenuSTT2Postpass(",
            to: "func performAppleSpeechTranscriberSTT2Postpass("
        )

        #expect(stt1Stream.contains("let publishedPacket = packet.isFinal"))
        #expect(stt1Stream.contains("isFinal: false"))
        #expect(stt1Stream.contains("if !defersFinalPublication, let finalPacket = lastPacket"))
        #expect(menuOwner.contains("let finalPacket = stt2Postpass.finalPacket ?? lastPacket"))
        #expect(menuOwner.components(separatedBy: "await applyWhisperProgressiveSnapshotPreparingOffMain(").count - 1 == 1)
        #expect(stt2Postpass.contains("isFinal: true"))
        #expect(!stt2Postpass.contains("applyWhisperProgressiveSnapshotPreparingOffMain("))
    }

    @Test func stt2CacheReleaseIsScopedAfterPrimaryModelResolution() throws {
        let source = try sourceText(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        let preparation = try sourceSlice(
            in: source,
            from: "let record = try await ensureWhisperMenuModelDownloaded(",
            to: "let preparationProgressTask = Task"
        )
        let primaryResolution = try #require(preparation.range(of: "guard let modelURL ="))
        let scopedTarget = try #require(
            preparation.range(of: "Self.whisperSTT2PreparationCacheClearTarget(")
        )
        let scopedClear = try #require(
            preparation.range(of: "clearCachedModel(at: cacheClearTarget)")
        )

        #expect(scopedTarget.lowerBound > primaryResolution.lowerBound)
        #expect(scopedClear.lowerBound > scopedTarget.lowerBound)
        #expect(!preparation.contains("clearCachedModel(at: nil)"))
        #expect(preparation.contains("secondaryModelURL: stt2ModelURL"))
        #expect(preparation.contains("stt2_cache_clear_reason"))
    }

    @Test func recognitionProgressResetsAfterModelDownloadAndRemainsMonotonic() {
        let afterDownload = ContentViewModel.whisperMenuRecognitionProgressAfterModelPreparation(
            previousPhase: .downloading,
            currentProgress: 0.985
        )
        #expect(afterDownload == ContentViewModel.whisperMenuInitialRecognitionProgress)

        let afterRecognitionPreparation = ContentViewModel.whisperMenuRecognitionProgressAfterModelPreparation(
            previousPhase: .recognizing,
            currentProgress: 0.28
        )
        #expect(afterRecognitionPreparation == 0.28)

        let firstSTT1Packet = ContentViewModel.whisperMenuRecognitionDisplayProgress(
            reported: 0.08,
            current: afterDownload,
            stt2Pending: true
        )
        #expect(firstSTT1Packet >= afterDownload)
        #expect(firstSTT1Packet < 1)
    }

    @Test func stt2CandidateKeepsRecognitionProgressBelowCompletionUntilFinalPublication() throws {
        let source = try sourceText(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        let recognition = try sourceSlice(
            in: source,
            from: "private func performWhisperMenuRecognition(",
            to: "private func consumeWhisperMenuSTT1ProgressiveStream("
        )
        let stt1Stream = try sourceSlice(
            in: source,
            from: "private func consumeWhisperMenuSTT1ProgressiveStream(",
            to: "nonisolated static func whisperPacket("
        )
        let gapRecovery = try #require(recognition.range(of: "recoverWhisperEmptySubtitleGaps("))
        let terminalProgress = try #require(recognition.range(of: "progressFraction: 1,"))
        let streamStart = try #require(recognition.range(of: "consumeWhisperMenuSTT1ProgressiveStream("))
        // Model preparation preserves already-published progress. A later
        // fallback has its own reset and must not satisfy this assertion.
        let beforeStream = recognition[..<streamStart.lowerBound]
        let initialProgress = try #require(
            beforeStream.range(of: "let recognitionStartProgress = Self.whisperMenuRecognitionProgressAfterModelPreparation(")
        )
        let initialProgressBody = try sourceSlice(
            in: String(beforeStream[initialProgress.lowerBound...]),
            from: "let recognitionStartProgress = Self.whisperMenuRecognitionProgressAfterModelPreparation(",
            to: "updateWhisperRecognitionMenuState("
        )
        let sharedDisplayProgress = try #require(
            stt1Stream.range(of: "let displayProgress = Self.whisperMenuRecognitionDisplayProgress(")
        )
        let continuedAnalysis = try #require(
            stt1Stream.range(of: "updateAutoCaptionContinuedAnalysis(")
        )

        #expect(stt1Stream.contains(
            "stt2Pending: stt2Pending"
        ))
        #expect(stt1Stream.contains("displayProgress: displayProgress"))
        #expect(stt1Stream.contains("progress: displayProgress"))
        #expect(!stt1Stream.contains("progress: packet.progress.fraction"))
        #expect(continuedAnalysis.lowerBound > sharedDisplayProgress.lowerBound)
        #expect(initialProgressBody.contains("previousPhase: whisperRecognitionMenuState.phase"))
        #expect(initialProgressBody.contains("currentProgress: whisperRecognitionMenuState.progressFraction"))
        #expect(initialProgress.lowerBound < streamStart.lowerBound)
        #expect(terminalProgress.lowerBound > gapRecovery.lowerBound)
        #expect(source.contains("Full STT2 comparison running"))
        #expect(source.contains("Selected STT2 refinement running"))
        #expect(recognition.contains("detailText: \"Auto Caption complete\""))
    }

    @Test func autoCaptionPrepublishPackagingDoesNotConsumeTheFinalDLPayload() throws {
        let runtime = try sourceText(
            "Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift"
        )
        let stt1TimingContext = try sourceSlice(
            in: runtime,
            from: "let baseTimingContext = SubtitleTimingRefinementContext(",
            to: "let baseSpeechAnalysisProvenances = SpeechAnalysisProvenance.normalized("
        )
        let stt2TimingContext = try sourceSlice(
            in: runtime,
            from: "let rangeTiming = SubtitleTimingRefinementContext(",
            to: "let packagedRange = WhisperSubtitlePackagingPolicy.packagedDrafts("
        )
        let apple = try sourceText(
            "Taption/Core/Release/Speech/AppleSpeechAutoCaptionPlan.swift"
        )
        let whisperOwner = try sourceText(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        let appleOwner = try sourceText(
            "Taption/UI/Release/ContentViewModel+AppleSpeechTranscriberRecognition.swift"
        )
        let proofOwner = try sourceText(
            "Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift"
        )
        let appleTimingContext = try sourceSlice(
            in: apple,
            from: "let timing = SubtitleTimingRefinementContext(",
            to: "let packaged = WhisperSubtitlePackagingPolicy.packagedDrafts("
        )

        #expect(stt1TimingContext.contains("dlTimingProfile: nil"))
        #expect(stt2TimingContext.contains("dlTimingProfile: nil"))
        #expect(appleTimingContext.contains("dlTimingProfile: nil"))
        #expect(runtime.contains("dlTimingProfile: finalDLTimingProfile"))
        #expect(
            runtime.components(
                separatedBy: "bridgesShortGapsBeforeFinalization: false"
            ).count - 1 == 4
        )
        #expect(
            runtime.components(
                separatedBy: "extendsForReadability: false"
            ).count - 1 == 5
        )
        #expect(
            apple.components(
                separatedBy: "bridgesShortGapsBeforeFinalization: false"
            ).count - 1 == 1
        )
        #expect(
            apple.components(
                separatedBy: "extendsForReadability: false"
            ).count - 1 == 1
        )
        for owner in [whisperOwner, appleOwner] {
            #expect(owner.contains("LearnedSubtitlePolicyResolution.resolve("))
            #expect(owner.contains("\"auto_caption_lora_requested\""))
            #expect(owner.contains("\"auto_caption_lora_effective\""))
            #expect(owner.contains("\"auto_caption_dl_requested\""))
            #expect(owner.contains("\"auto_caption_dl_effective\""))
            #expect(owner.contains("\"auto_caption_policy_sha256\""))
            #expect(
                owner.components(separatedBy: "\"auto_caption_dl_effective\"").count - 1 >= 2
            )
        }
        #expect(
            proofOwner.components(
                separatedBy: "usesLanguagePackagingPolicy: learnedPolicy.effectiveLoRA"
            ).count - 1 == 2
        )
        #expect(
            proofOwner.components(
                separatedBy: "usesLearnedDLTiming: learnedPolicy.effectiveDL"
            ).count - 1 == 2
        )
        #expect(
            proofOwner.components(
                separatedBy: "usesWordVADRefinement: true"
            ).count - 1 == 2
        )
    }

    @Test func automaticEnglishFinalPacketClearsTheKoreanHintDLProfile() throws {
        let korean = try #require(SubtitleDLTimingProfile.forLanguageTag("ko-KR"))

        #expect(ContentViewModel.resolvedWhisperDLTimingProfile(
            original: korean,
            override: nil,
            appliesOverride: true
        ) == nil)
        #expect(ContentViewModel.resolvedWhisperDLTimingProfile(
            original: korean,
            override: nil,
            appliesOverride: false
        ) == korean)
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(source.range(of: endNeedle, range: start.upperBound..<source.endIndex))
        return source[start.lowerBound..<end.lowerBound]
    }
}
