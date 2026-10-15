import AVFoundation
import Foundation
import TaptionProjectFormatKit
import Testing
@testable import Taption

/// Native FCPXML open path (ACTION_ITEMS item#2): exporting a project to FCPXML
/// and re-opening it in the app must restore the clip spine and subtitles. Drives
/// the real `ContentViewModel.loadFCPXMLProject` end-to-end with an on-disk
/// `.fcpxml` whose media exists (same-device same-path case). Uses the
/// frame-centered `(F+0.5)/fps` convention that already round-trips in the
/// Dex-verified `FinalCutProjectImportAppModelTests`.
@MainActor
extension ContentViewModelTests {
    @Test(arguments: [false, true], ["missing", "empty", "ranges"])
    func projectDirectSourceReopenResetsVADLoadState(
        previousWasEmpty: Bool,
        savedResult: String
    ) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DirectProjectVAD-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let mediaURL = root.appendingPathComponent("Source.mov")
        try await makeTinyNLEVideo(at: mediaURL, frameCount: 90)
        let projectURL = root.appendingPathComponent("Saved.fcpxml")
        let writer = ContentViewModel(previewMode: false)
        writer.selectedVideoURL = mediaURL
        writer.nleTimelinePrimaryFPS = 30
        writer.nleTimelineClips = (0..<2).map { index in
            makeNLESaveClip(
                id: "direct-\(index)", order: index, sourcePath: mediaURL.path,
                startFrame: index * 45, endFrame: (index + 1) * 45,
                sourceStartFrame: index * 45, sourceEndFrame: (index + 1) * 45,
                sourceMediaFrameCount: 90, sourceInstanceID: "direct-source"
            )
        }
        writer.videoState = VideoPresentationState(
            currentTime: 1.5, duration: 3, currentFrame: 45, totalFrames: 90,
            fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: mediaURL.lastPathComponent
        )
        let savedRanges = savedResult == "ranges"
            ? [WaveformSpeechRange(start: 0.5, end: 1.5)] : []
        writer.waveformSpeechRanges = savedRanges
        if savedResult != "missing" {
            writer.transcriptStore.registerProvenances([
                SpeechAnalysisProvenance(
                    purpose: "vad_silence_boundaries", strategyID: "direct-project-test",
                    strategyVersion: "1", generatedByCommitSHA: "test",
                    components: [], parameters: []
                )
            ], clearingAnalysis: true)
        }
        #expect(await writer.saveProjectAsFCPXML(to: projectURL, reason: "direct_vad_restore"))
        let recorder = AutomationEventRecorder()
        let reader = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        defer {
            reader.tearDownPlaybackObservers()
            reader.clearNLETimeline()
        }
        let oldRequestID = UUID()
        reader.waveformSpeechRanges = previousWasEmpty
            ? [] : [WaveformSpeechRange(start: 0, end: 0.25)]
        reader.waveformSpeechRegionLoadState = previousWasEmpty
            ? .empty(requestID: oldRequestID, detectorLabel: "Previous project")
            : .loaded(requestID: oldRequestID, rangeCount: 1, detectorLabel: "Previous project")

        #expect(reader.loadFCPXMLProject(from: projectURL))
        let preparation = try #require(reader.directProjectOpenPlayerPreparationTask)
        await preparation.value
        #expect(recorder.events.contains { event, fields in
            event == "nle_project_open_media_route"
                && fields["route"] == .string("direct_source_identity")
        })
        #expect(reader.player?.currentItem != nil)
        #expect(reader.videoState.currentFrame == 45)
        #expect(reader.waveformSpeechRanges == savedRanges)
        let hasSavedResult = reader.transcriptStore.snapshot.provenances.contains {
            $0.purpose == "vad_silence_boundaries"
        }
        #expect(hasSavedResult == (savedResult != "missing"))
        if savedRanges.isEmpty {
            #expect(reader.waveformSpeechRegionLoadState == .idle)
        } else if case let .loaded(requestID, rangeCount, _) = reader.waveformSpeechRegionLoadState {
            #expect(requestID != oldRequestID)
            #expect(rangeCount == savedRanges.count)
        } else {
            Issue.record("Saved speech ranges must publish a new project's loaded state")
        }
        #expect(VADDisplayAnalysisPolicy.shouldStart(
            isVisible: true, hasRuntimeMedia: reader.player?.currentItem != nil,
            speechRangeCount: reader.waveformSpeechRanges.count,
            hasSavedResult: hasSavedResult,
            loadState: reader.waveformSpeechRegionLoadState
        ) == (savedResult == "missing"))
    }

    @Test(arguments: [true, false])
    func projectCompositionWaveformReloadRetainsSavedSpeechRanges(hasSavedRanges: Bool) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProjectVADReload-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let mediaURL = root.appendingPathComponent("Source.mov")
        try await makeTinyNLEVideo(at: mediaURL, frameCount: 90)
        let projectURL = root.appendingPathComponent("Saved.fcpxml")
        let writer = ContentViewModel(previewMode: false)
        writer.selectedVideoURL = mediaURL
        writer.nleTimelinePrimaryFPS = 30
        writer.nleTimelineClips = [
            makeNLESaveClip(
                id: "vad-source", order: 0, sourcePath: mediaURL.path,
                startFrame: 0, endFrame: 90, sourceStartFrame: 0,
                sourceEndFrame: 90, sourceMediaFrameCount: 90, fps: 30
            )
        ]
        writer.videoState = VideoPresentationState(
            currentTime: 0, duration: 3, currentFrame: 0, totalFrames: 90,
            fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: mediaURL.lastPathComponent
        )
        let savedRanges = hasSavedRanges
            ? [WaveformSpeechRange(start: 0.5, end: 1), WaveformSpeechRange(start: 1.5, end: 2.5)]
            : []
        writer.waveformSpeechRanges = savedRanges
        #expect(await writer.saveProjectAsFCPXML(to: projectURL, reason: "saved_vad_reload"))
        let recorder = AutomationEventRecorder()
        let reader = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        // The previous document's ranges must not leak into an empty project.
        reader.waveformSpeechRanges = [WaveformSpeechRange(start: 0, end: 0.25)]
        #expect(reader.loadFCPXMLProject(from: projectURL))
        #expect(await waitForAutomationEvent(recorder, named: "nle_multisource_player_ready"))
        #expect(await waitForAutomationEvent(recorder, named: "nle_multisource_waveform_reload_requested"))
        #expect(reader.waveformSpeechRanges == savedRanges)
        #expect(recorder.events.contains { event, fields in
            event == "nle_multisource_waveform_reload_requested"
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count"] == .int(savedRanges.count)
        })
        reader.tearDownPlaybackObservers()
        reader.clearNLETimeline()
    }

    @Test(arguments: [45, 90])
    func singleClipProjectOpenBuildsPlayerWhenCompositionRouteIsSelected(savedFrame: Int) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SingleClipColdOpen-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let mediaURL = root.appendingPathComponent("Source.mov")
        try await makeTinyNLEVideo(at: mediaURL, frameCount: 90)
        let projectURL = root.appendingPathComponent("Saved.fcpxml")
        let writer = ContentViewModel(previewMode: false)
        writer.selectedVideoURL = mediaURL
        writer.nleTimelinePrimaryFPS = 30
        writer.nleTimelineClips = [
            makeNLESaveClip(
                id: "single-source", order: 0, sourcePath: mediaURL.path,
                startFrame: 0, endFrame: 90, sourceStartFrame: 0,
                sourceEndFrame: 90, sourceMediaFrameCount: 90, fps: 30
            )
        ]
        writer.videoState = VideoPresentationState(
            currentTime: Double(savedFrame) / 30, duration: 3, currentFrame: savedFrame,
            totalFrames: 90, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: mediaURL.lastPathComponent
        )
        writer.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 29.0 / 30.0, text: "Before"),
            SubtitleSegment(index: 2, start: 1, end: 3, text: "After")
        ]
        #expect(await writer.saveProjectAsFCPXML(to: projectURL, reason: "single_clip_cold_open"))
        let recorder = AutomationEventRecorder()
        let reader = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        #expect(reader.player == nil)
        #expect(reader.nleMultisourceCompositionGeneration == 0)
        #expect(reader.loadFCPXMLProject(from: projectURL))
        #expect(await waitForAutomationEvent(recorder, named: "nle_multisource_player_ready"))
        #expect(reader.player?.currentItem != nil)
        #expect(reader.nleTimelineClips.count == 1)
        #expect(reader.videoState.totalFrames == 90)
        #expect(reader.videoState.currentFrame == savedFrame)
        #expect(reader.subtitles.map(\.text) == ["Before", "After"])
        #expect(abs(reader.subtitles[0].end - 29.0 / 30.0) < 0.0001)
        #expect(reader.subtitles[1].start == 1)
        reader.tearDownPlaybackObservers()
        reader.clearNLETimeline()
    }

    @Test func savedSilenceCutReopensWithOriginAndAutoSnapExclusion() async throws {
        let mediaURL = temporaryNLEVideoURL(filename: "silence-origin-reopen.mov")
        try await makeTinyNLEVideo(at: mediaURL, frameCount: 60)
        defer { try? FileManager.default.removeItem(at: mediaURL) }
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SilenceCutReopen-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Silence.fcpxml")

        let writer = ContentViewModel(previewMode: false)
        writer.selectedVideoURL = mediaURL
        writer.nleTimelinePrimaryFPS = 30
        writer.nleTimelineClips = [
            makeNLESaveClip(
                id: "silence-left", order: 0, sourcePath: mediaURL.path,
                startFrame: 0, endFrame: 30, sourceStartFrame: 0,
                sourceEndFrame: 30, sourceMediaFrameCount: 60, fps: 30
            ),
            makeNLESaveClip(
                id: "silence-right", order: 1, sourcePath: mediaURL.path,
                startFrame: 30, endFrame: 60, sourceStartFrame: 30,
                sourceEndFrame: 60, sourceMediaFrameCount: 60, fps: 30
            )
        ]
        writer.timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore(
            candidates: [.init(frame: 30, kind: .exact, origin: .silence)],
            totalFrames: 60
        )
        writer.videoState = VideoPresentationState(
            currentTime: 0, duration: 2, currentFrame: 0,
            totalFrames: 60, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: mediaURL.lastPathComponent
        )
        writer.silenceCutSplitEnabled = true
        writer.silenceCutMinimumSeconds = 1.7
        writer.silenceCutSpeechGuardSeconds = 0.4
        #expect(await writer.saveProjectAsFCPXML(
            to: projectURL, reason: "silence_origin_reopen"
        ))

        let reader = ContentViewModel(previewMode: false)
        #expect(reader.loadFCPXMLProject(from: projectURL))
        #expect(reader.nleTimelineClips.map(\.timelineStartFrame) == [0, 30])
        #expect(reader.timelineCutBoundaryCandidates.candidates.first {
            $0.frame == 30
        }?.origin == .silence)
        #expect(!reader.timelineCutBoundaryCandidates.subtitleAutoSnapFrames.contains(30))
        #expect(reader.silenceCutSplitEnabled)
        #expect(reader.silenceCutMinimumSeconds == 1.7)
        #expect(reader.silenceCutSpeechGuardSeconds == 0.4)
    }

    @Test func photoLibraryProjectSaveReopensWithSavedIdentifierAndClipMap() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "PhotosFCPXMLReopen-\(UUID().uuidString)",
                isDirectory: true
            )
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: root) }

        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let projectURL = root
            .appendingPathComponent("Photos", isDirectory: true)
            .appendingPathComponent("Photos.fcpxml")
        let writer = ContentViewModel(previewMode: false)
        writer.selectedPhotoLibraryVideoIdentifier = identifier
        writer.nleTimelineClips = [
            makeNLEPhotoClip(
                id: "clip_0_photos_reopen",
                order: 0,
                identifier: identifier,
                startFrame: 0,
                endFrame: 90,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            )
        ]
        writer.selectedNLEClipID = "clip_0_photos_reopen"
        writer.nleTimelinePrimaryFPS = 30
        writer.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Photos.mov"
        )
        writer.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Reopened")
        ]
        #expect(await writer.saveProjectAsFCPXML(
            to: projectURL,
            reason: "photos_save_reopen_regression"
        ))

        let recorder = AutomationEventRecorder()
        let reader = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                throw PhotoLibraryVideoPlaybackPipelineError.assetNotFound
            },
            photoLibraryAccessOutcomeProvider: { .granted },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        #expect(reader.loadFCPXMLProject(from: projectURL))
        #expect(reader.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(reader.nleTimelineClips.map(\.id) == ["clip_0_photos_reopen"])
        #expect(
            reader.nleTimelineClips.first?.sourceURL
                .flatMap(ContentViewModel.photoLibraryIdentifier(from:)) == identifier
        )
        #expect(reader.subtitles.map(\.text) == ["Reopened"])
        #expect(
            await waitForAutomationEvent(
                recorder,
                named: "project_photo_video_restore_failed"
            )
        )
    }

    @Test(arguments: [false, true])
    func missingSourceProjectOpenClearsPriorMediaPreview(usesPhotos: Bool) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("MissingSourceReopen-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let priorURL = root.appendingPathComponent("Previous.mov")
        let missingURL = root.appendingPathComponent("Missing.mov")
        try await makeTinyNLEVideo(at: priorURL, frameCount: 60)
        try await makeTinyNLEVideo(at: missingURL, frameCount: 90)
        let projectURL = root.appendingPathComponent("Saved.fcpxml")
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let clip = usesPhotos
            ? makeNLEPhotoClip(
                id: "missing-source", order: 0, identifier: identifier,
                startFrame: 0, endFrame: 90, sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            )
            : makeNLESaveClip(
                id: "missing-source", order: 0, sourcePath: missingURL.path,
                startFrame: 0, endFrame: 90, sourceStartFrame: 0,
                sourceEndFrame: 90, sourceMediaFrameCount: 90, fps: 30
            )
        let writer = ContentViewModel(previewMode: false)
        writer.selectedVideoURL = usesPhotos ? nil : missingURL
        writer.selectedPhotoLibraryVideoIdentifier = usesPhotos ? identifier : nil
        writer.nleTimelineClips = [clip]
        writer.nleTimelinePrimaryFPS = 30
        writer.videoState = VideoPresentationState(
            currentTime: 0, duration: 3, currentFrame: 0,
            totalFrames: 90, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: "Missing.mov"
        )
        writer.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "New project")]
        writer.waveformSpeechRanges = [WaveformSpeechRange(start: 1, end: 2)]
        #expect(await writer.saveProjectAsFCPXML(to: projectURL, reason: "missing_source_reopen"))
        try FileManager.default.removeItem(at: missingURL)

        let recorder = AutomationEventRecorder()
        let reader = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { _ in
                throw PhotoLibraryVideoPlaybackPipelineError.assetNotFound
            },
            photoLibraryAccessOutcomeProvider: { .granted },
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )
        reader.replaceSelectedVideoURL(with: priorURL)
        reader.player = AVPlayer(url: priorURL)
        reader.videoState = VideoPresentationState(
            currentTime: 0, duration: 2, currentFrame: 0,
            totalFrames: 60, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: priorURL.lastPathComponent
        )
        reader.nleTimelinePrimaryFPS = 30
        reader.nleTimelineClips = [makeNLESaveClip(
            id: "prior-source", order: 0, sourcePath: priorURL.path,
            startFrame: 0, endFrame: 30, sourceStartFrame: 0,
            sourceEndFrame: 30, sourceMediaFrameCount: 60, fps: 30
        )]
        let priorPlayerTask: Task<Void, Never>
        if usesPhotos {
            reader.scheduleNLEMultisourcePlayerRebuild(
                reason: "prior_project_test", forcesEditedQueueComposition: true
            )
            priorPlayerTask = try #require(reader.nleMultisourceCompositionTask)
        } else {
            reader.nleTimelineClips.append(makeNLESaveClip(
                id: "prior-source-tail", order: 1, sourcePath: priorURL.path,
                startFrame: 30, endFrame: 60, sourceStartFrame: 30,
                sourceEndFrame: 60, sourceMediaFrameCount: 60, fps: 30
            ))
            #expect(reader.prepareDirectSingleLoadedSourcePlayerForProjectOpen(clips: reader.nleTimelineClips))
            priorPlayerTask = try #require(reader.directProjectOpenPlayerPreparationTask)
        }
        reader.waveformPeaks = [0.25, 0.75, 0.5]
        reader.waveformCache = WaveformLowResolutionCache.build(
            peaks: reader.waveformPeaks, duration: 2, fps: 30, sourceID: priorURL.path
        )
        reader.waveformLoadState = .loaded(requestID: UUID(), peakCount: 3, cacheLevelCount: 1)
        let priorMetadataRequestID = reader.metadataRequestID
        let priorWaveformRequestID = reader.waveformRequestID

        #expect(reader.loadFCPXMLProject(from: projectURL))
        #expect(reader.player == nil)
        #expect(reader.selectedVideoURL == nil)
        #expect(reader.waveformPeaks.isEmpty)
        #expect(reader.waveformCache.isEmpty)
        #expect(reader.waveformLoadState == .idle)
        #expect(reader.metadataRequestID != priorMetadataRequestID)
        #expect(reader.waveformRequestID != priorWaveformRequestID)
        #expect(reader.loadedAISSProjectURL == projectURL)
        #expect(reader.selectedPhotoLibraryVideoIdentifier == (usesPhotos ? identifier : nil))
        #expect(reader.nleTimelineClips.map(\.id) == [clip.id])
        #expect(reader.nleTimelineClips.first?.sourceURL == clip.sourceURL)
        #expect(reader.subtitles.map(\.text) == ["New project"])
        #expect(reader.videoState.totalFrames == 90)
        #expect(reader.videoState.fps == 30)
        #expect(reader.waveformSpeechRanges == writer.waveformSpeechRanges)
        #expect(priorPlayerTask.isCancelled)
        await priorPlayerTask.value
        #expect(reader.player == nil)
        #expect(reader.waveformPeaks.isEmpty)
        if usesPhotos {
            #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restore_failed"))
            #expect(reader.player == nil)
            #expect(reader.waveformPeaks.isEmpty)
            #expect(reader.videoState.totalFrames == 90)
        }
    }

    @Test func loadFCPXMLProjectRestoresClipSpineAndSubtitles() async throws {
        let videoURL = temporaryNLEVideoURL(filename: "fcpxml_open.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        defer { try? FileManager.default.removeItem(at: videoURL) }

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: "fcpxml_open.mov",
            duration: atFrame(60),
            fps: 30,
            width: 160,
            height: 90
        )
        // Two same-source clips (a cut): timeline [0,30) and [30,60).
        let clips = [
            FinalCutProjectExportClip(fileURL: videoURL, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(30)),
            FinalCutProjectExportClip(fileURL: videoURL, displayName: "B",
                                      timelineStart: atFrame(30), sourceStart: atFrame(30), duration: lengthFrames(30))
        ]
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "hi")]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/fcpxml_open.srt"),
            clips: clips
        )
        let fcpxmlURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("fcpxml-open-\(UUID().uuidString).fcpxml")
        try xml.write(to: fcpxmlURL, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: fcpxmlURL) }

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.primaryMediaDisplayName = "previous_project.mov"
        let staleRequestID = model.beginWhisperRecognitionRequest()
        let staleRecognitionTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        model.whisperUserRecognitionTask = staleRecognitionTask

        #expect(model.loadFCPXMLProject(from: fcpxmlURL))

        // Timeline + subtitles are installed synchronously (the multisource
        // composition rebuild that follows is async and not required here).
        #expect(model.nleTimelineClips.count == 2)
        #expect(model.primaryMediaDisplayName == model.nleTimelineClips.first?.displayName)
        #expect(model.savedProjectDisplayName == model.nleTimelineClips.first?.displayName)
        #expect(model.savedProjectDisplayName != "previous_project.mov")
        #expect(model.nleTimelineClips.first?.timelineStartFrame == 0)
        #expect(model.nleTimelineClips.last?.timelineStartFrame == 30)
        #expect(model.videoState.totalFrames == 60)
        #expect(abs(model.videoState.fps - 30) < 0.01)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "hi")
        #expect(model.whisperRecognitionRequestID == nil)
        #expect(model.whisperUserRecognitionTask == nil)
        #expect(staleRecognitionTask.isCancelled)

        let stalePacket = makeWhisperProgressiveSnapshotPacket(
            rows: [
                WhisperRecognitionDraftRow(
                    id: UUID(),
                    start: 0,
                    end: 1,
                    text: "stale prior project caption",
                    state: .finalized,
                    sourceWindowID: UUID()
                )
            ],
            isFinal: true
        )
        await model.applyWhisperProgressiveSnapshotPreparingOffMain(
            stalePacket,
            bypassPlaybackCoalescing: true,
            recognitionRequestID: staleRequestID
        )
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "hi")
    }

    @Test func directFCPXMLOpenWinsOverQueuedOlderRecentFallback() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "FCPXMLGenerationRace-\(UUID().uuidString)",
                isDirectory: true
            )
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: root) }
        let videoURL = root.appendingPathComponent("generation-race.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)

        func makeProject(filename: String, subtitleText: String) throws -> URL {
            let video = FinalCutProjectExportVideo(
                fileURL: videoURL,
                displayName: videoURL.lastPathComponent,
                duration: 2,
                fps: 30,
                width: 160,
                height: 90
            )
            let xml = try FinalCutProjectExport.makeXML(
                video: video,
                subtitles: [
                    SubtitleSegment(
                        index: 1,
                        start: 0.1,
                        end: 0.9,
                        text: subtitleText
                    )
                ],
                srtSidecarURL: root.appendingPathComponent("\(filename).srt"),
                clips: []
            )
            let url = root.appendingPathComponent("\(filename).fcpxml")
            try xml.write(to: url, atomically: true, encoding: .utf8)
            return url
        }

        let olderURL = try makeProject(
            filename: "older",
            subtitleText: "older queued fallback"
        )
        let currentURL = try makeProject(
            filename: "current",
            subtitleText: "current direct project"
        )
        let olderResolverReturned = DispatchSemaphore(value: 0)
        let olderPath = olderURL.standardizedFileURL.path
        let model = ContentViewModel(
            previewMode: false,
            validatedFrameSidecarOpenResolver: { url in
                if url.standardizedFileURL.path == olderPath {
                    olderResolverReturned.signal()
                }
                return .declined(loggableReason: nil)
            },
            automationLogger: { _, _ in }
        )
        let olderEntry = RecentProjectEntry(
            id: "older-fcpxml-project",
            displayName: "Older FCPXML Project",
            path: olderURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .fcpxmlProject
        )

        model.openRecentProject(olderEntry)
        let resolverDidReturn = waitForFCPXMLResolverReturn(
            olderResolverReturned
        )
        #expect(resolverDidReturn)
        occupyFCPXMLTestThread(for: 0.1)

        #expect(model.loadFCPXMLProject(from: currentURL))
        #expect(model.subtitles.map(\.text) == ["current direct project"])

        try await Task.sleep(nanoseconds: 100_000_000)

        #expect(model.subtitles.map(\.text) == ["current direct project"])
        #expect(model.projectOpenLoadSession.requestID == nil)
        #expect(model.projectOpenLoadSession.task == nil)
        #expect(model.savedProjectDisplayName == model.nleTimelineClips.first?.displayName)
    }

    @Test func projectOpenRestoresTheCompleteProjectSettingsSnapshot() async throws {
        let originalDetailSearchRate = TrackpadPreciseScrubRatePolicy.initialRate
        let originalSpeakerEngine = SpeakerDiarizationEngineSelectionStore.loadSelectedEngine()
        defer {
            TrackpadPreciseScrubRatePolicy.setConfiguredRate(originalDetailSearchRate)
            SpeakerDiarizationEngineSelectionStore.saveSelectedEngine(originalSpeakerEngine)
        }
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent(
                "FCPXMLHomeSettings-\(UUID().uuidString)",
                isDirectory: true
            )
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer { try? fileManager.removeItem(at: directory) }

        let videoURL = directory.appendingPathComponent("home-settings.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: videoURL.lastPathComponent,
            duration: 2,
            fps: 30,
            width: 160,
            height: 90
        )
        let clips = [
            FinalCutProjectExportClip(
                fileURL: videoURL,
                displayName: "Home settings clip",
                timelineStart: 0,
                sourceStart: 0,
                duration: 2
            )
        ]
        let subtitles = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "Home settings stay active"
            )
        ]

        var activeHomeSettings = EditorInterfaceSettings(
            invertsTrackpadDirection: false,
            trackpadHorizontalSensitivityStep: 4.5,
            textSizeStep: 1,
            recordingQuality: .high,
            recordingFormat: .m4a,
            voiceInputMicrophoneGainDecibels: 6,
            videoExportFormat: .mov,
            waveformFloor: 0.42,
            waveformHeightScale: 1.35,
            silenceRemovalThreshold: 0.8,
            voiceInputLocaleIdentifier: "ko-KR",
            trackpadToolColumnSide: .left,
            playbackWidgetPosition: .bottomOfTouchpad,
            portraitKeyboardPosition: .aboveTrackpad,
            zoomWindowDurationSeconds: 17,
            subtitleSaveFormat: .speakerColorTags,
            timeFrameWidgetLocation: .videoWidget,
            showsSubtitlePreviewWidget: false,
            waveformVADEnabled: false,
            waveformVADNoiseSuppressionEnabled: true,
            waveformVADPresetLevel: 3,
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: -4,
            playheadSliceAction: .subtitle,
            showsSubtitleStartTime: false,
            showsSubtitleEndTime: false,
            subtitleTimeDisplayFormat: .frame,
            specialButtonPlacements: [
                .microphone,
                .saveProject,
                .editMode,
                .stepFrames,
                .spellCorrection,
                .translateEnglish
            ],
            specialButtonKeyBindings: [
                SpecialButtonKeyBinding(
                    action: .microphone,
                    chord: SpecialButtonKeyChord(
                        keyInput: "m",
                        modifiers: [.command, .shift]
                    )
                )
            ],
            accentTheme: .amberShieldLight
        )
        activeHomeSettings.speakerRecognitionEnabled = true
        activeHomeSettings.speakerLearningEnabled = true
        activeHomeSettings = activeHomeSettings.normalized

        let persistedProjectSettings = EditorInterfaceSettings(
            invertsTrackpadDirection: true,
            trackpadHorizontalSensitivityStep: -3,
            textSizeStep: -4,
            voiceInputLocaleIdentifier: "en-US",
            zoomWindowDurationSeconds: 6,
            waveformVADEnabled: true,
            enableMagnetSnapping: true,
            playheadSliceAction: .clip,
            accentTheme: .blue
        )
        let projectUserSettings = TaptionProjectUserSettingsAsset(
            subtitleStyle: .desktopDefault,
            editorInterfaceSettings: persistedProjectSettings,
            videoCanvasDisplaySettings: .default,
            clipAnalysisPrecisionStep: 2,
            autoCutBoundaryDuringVADEnabled: true,
            subtitleAutoSnapToCutEnabled: false,
            autoCaptionAlignsCutsAndGapsOnStart: false,
            trackpadDetailSearchRate: 1.2,
            speakerDiarizationEngineID: SpeakerDiarizationEngineID.acousticWindowClusterV2.rawValue
        )
        let projectURL = directory.appendingPathComponent(
            "HomeSettings.fcpxml"
        )
        _ = try TaptionFCPXMLProjectWriter().write(
            to: projectURL,
            video: video,
            subtitles: subtitles,
            clips: clips,
            environment: .empty,
            styleSettings: .desktopDefault,
            projectUserSettings: projectUserSettings
        )

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        #expect(model.isHomeScreen)
        model.applyEditorInterfaceSettings(activeHomeSettings)

        #expect(model.loadFCPXMLProject(from: projectURL))

        #expect(model.editorInterfaceSettings == persistedProjectSettings.normalized)
        #expect(model.editorInterfaceSettings.waveformVADEnabled)
        #expect(model.editorInterfaceSettings.accentTheme == .blue)
        #expect(!model.editorInterfaceSettings.whiteModeEnabled)
        #expect(model.editorInterfaceSettings.specialButtonPlacements == persistedProjectSettings.specialButtonPlacements)
        #expect(model.editorInterfaceSettings.specialButtonKeyBindings == persistedProjectSettings.specialButtonKeyBindings)
        #expect(model.clipAnalysisPrecisionStep == 2)
        #expect(model.autoCutBoundaryDuringVADEnabled)
        #expect(!model.subtitleAutoSnapToCutEnabled)
        #expect(!model.autoCaptionAlignsCutsAndGapsOnStart)
        #expect(TrackpadPreciseScrubRatePolicy.initialRate == 1.0)
        #expect(model.selectedSpeakerDiarizationEngine == .acousticWindowClusterV2)

        let resolution = try #require(
            recorder.events.last {
                $0.0 == "editor_settings_project_open_resolved"
            }
        )
        #expect(
            resolution.1["accent_theme"]
                == .string(EditorAccentTheme.blue.rawValue)
        )
        #expect(
            resolution.1["project_accent_theme"]
                == .string(EditorAccentTheme.blue.rawValue)
        )
        #expect(resolution.1["settings_preserved"] == .bool(true))
        #expect(resolution.1["project_settings_present"] == .bool(true))
        #expect(
            resolution.1["special_button_placements"]
                == .string(
                    persistedProjectSettings.specialButtonPlacements
                        .map(\.rawValue)
                        .joined(separator: ",")
                )
        )
        #expect(
            resolution.1["special_button_key_bindings"]
                == .string("")
        )
    }

    @Test func loadFCPXMLProjectRestoresEditStatusFromSidecar() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLOpenEnv-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let videoURL = dir.appendingPathComponent("env_source.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

        let video = FinalCutProjectExportVideo(
            fileURL: videoURL, displayName: "env_source.mov",
            duration: atFrame(60), fps: 30, width: 160, height: 90
        )
        let clips = [
            FinalCutProjectExportClip(fileURL: videoURL, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(30)),
            FinalCutProjectExportClip(fileURL: videoURL, displayName: "B",
                                      timelineStart: atFrame(30), sourceStart: atFrame(30), duration: lengthFrames(30))
        ]
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "hi")]
        let transcriptProvenance = SpeechAnalysisProvenance(
            purpose: "word_boundary",
            strategyID: "fcpxml-open-test",
            strategyVersion: "1",
            generatedByCommitSHA: "test",
            components: [],
            parameters: []
        )
        let transcriptAnalysis = try #require(SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: UUID(uuidString: "12345678-1234-1234-1234-1234567890AB")!,
            wordTimings: [],
            vadSpeechRanges: [],
            vadStatus: "unavailable",
            subtitleCues: subtitles,
            canonicalFPS: 30,
            totalCanonicalFrames: 60,
            sourceFrameMaps: [],
            provenances: [transcriptProvenance]
        ))
        // Sidecar selects the second clip (reconstruct assigns id "fcpxml_clip_1")
        // and a mid-timeline playhead — both must be restored on open.
        let env = TaptionEditEnvironment(
            editor: TaptionEditEnvironment.EditorState(
                lastPlayheadFrame: 45,
                selectedNLEClipID: "fcpxml_clip_1",
                subtitleStorage: "external_srt",
                subtitleSRTPath: "EnvProject.srt",
                subtitleSegmentCount: 1,
                canvasDisplay: nil
            ),
            media: TaptionEditEnvironment.MediaIdentity(
                mediaSource: "file", photoLibraryIdentifier: nil, securityScopedBookmarkBase64: nil
            ),
            sttTracks: nil,
            vad: nil
        )

        let fcpxmlURL = dir.appendingPathComponent("EnvProject.fcpxml")
        let markers = [
            TaptionProjectMarkerRecord(
                id: "marker-review",
                frame: 24,
                time: atFrame(24),
                fps: 30,
                label: "Review transition",
                color: TimelineMarker.defaultColorHex
            )
        ]
        _ = try TaptionFCPXMLProjectWriter().write(
            to: fcpxmlURL, video: video, subtitles: subtitles, clips: clips,
            environment: env,
            styleSettings: SubtitleStyleSettings(),
            markers: markers,
            speechAnalysisProvenances: [transcriptProvenance],
            speechTimelineAnalysis: transcriptAnalysis
        )

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.loadFCPXMLProject(from: fcpxmlURL)

        #expect(model.nleTimelineClips.count == 2)
        // Selected clip + playhead restored from the sidecar.
        #expect(model.selectedNLEClipID == "fcpxml_clip_1")
        #expect(model.videoState.currentFrame == 45)
        let loadedTranscript = model.transcriptStore.snapshot
        #expect(loadedTranscript.analysis == transcriptAnalysis)
        #expect(loadedTranscript.provenances == [transcriptProvenance])
        #expect(model.timelineMarkers.markers == [
            TimelineMarker(
                id: "marker-review",
                frame: 24,
                label: "Review transition",
                colorHex: TimelineMarker.defaultColorHex
            )
        ])
    }

    @Test func loadTaptionFCPXMLUsesCanonicalAssetsSRTAcrossClipBoundaries() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLCanonicalSRT-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let videoURL = dir.appendingPathComponent("canonical_source.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: videoURL.lastPathComponent,
            duration: atFrame(60),
            fps: 30,
            width: 160,
            height: 90
        )
        let clips = [
            FinalCutProjectExportClip(
                fileURL: videoURL,
                displayName: "A",
                timelineStart: 0,
                sourceStart: 0,
                duration: lengthFrames(30)
            ),
            FinalCutProjectExportClip(
                fileURL: videoURL,
                displayName: "B",
                timelineStart: atFrame(30),
                sourceStart: atFrame(30),
                duration: lengthFrames(30)
            )
        ]
        let savedSubtitle = SubtitleSegment(
            index: 1,
            start: atFrame(20),
            end: atFrame(40),
            text: "Saved text crossing the clip boundary"
        )
        let projectURL = dir.appendingPathComponent("Canonical.fcpxml")
        _ = try TaptionFCPXMLProjectWriter().write(
            to: projectURL,
            video: video,
            subtitles: [savedSubtitle],
            clips: clips,
            environment: .empty,
            styleSettings: SubtitleStyleSettings()
        )

        let xml = try String(contentsOf: projectURL, encoding: .utf8)
        let reconstructed = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
        #expect(reconstructed.subtitles.count == 2)

        var loadedEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                if event == "fcpxml_project_loaded" {
                    loadedEvents.append(fields)
                }
            }
        )
        model.loadFCPXMLProject(from: projectURL)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == savedSubtitle.text)
        let halfFrameTolerance = (0.5 / 30.0) + 0.001
        #expect(abs((model.subtitles.first?.start ?? 0) - savedSubtitle.start) <= halfFrameTolerance)
        #expect(abs((model.subtitles.first?.end ?? 0) - savedSubtitle.end) <= halfFrameTolerance)
        #expect(loadedEvents.last?["subtitle_source"] == .string("canonical_assets_srt"))
    }

    @Test func loadFCPXMLProjectWithoutSidecarSelectsFirstClip() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLOpenNoEnv-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let videoURL = dir.appendingPathComponent("noenv_source.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

        let video = FinalCutProjectExportVideo(
            fileURL: videoURL, displayName: "noenv_source.mov",
            duration: atFrame(60), fps: 30, width: 160, height: 90
        )
        let clips = [
            FinalCutProjectExportClip(fileURL: videoURL, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(60))
        ]
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "hi")]
        // Write only the .fcpxml (no sidecar) — like a third-party FCPXML.
        let xml = try FinalCutProjectExport.makeXML(
            video: video, subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/noenv.srt"), clips: clips
        )
        let fcpxmlURL = dir.appendingPathComponent("NoEnv.fcpxml")
        try xml.write(to: fcpxmlURL, atomically: true, encoding: .utf8)

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.timelineMarkers = TimelineMarkerStore(
            markers: [TimelineMarker(id: "stale", frame: 4, label: "Previous project")]
        )
        model.loadFCPXMLProject(from: fcpxmlURL)

        #expect(model.nleTimelineClips.count == 1)
        // No sidecar → edit status resets: first clip selected, playhead at start.
        #expect(model.selectedNLEClipID == model.nleTimelineClips.first?.id)
        #expect(model.videoState.currentFrame == 0)
        #expect(model.timelineMarkers.isEmpty)
    }

    @Test func fcpxmlProjectSaveURLIsManagedFcpxml() async throws {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        let url = model.fcpxmlProjectSaveURL()
        // Default project format is FCPXML in the managed project directory.
        #expect(url.pathExtension == "fcpxml")
        #expect(url.deletingPathExtension().lastPathComponent.isEmpty == false)
        #expect(
            url.deletingLastPathComponent().lastPathComponent
                == url.deletingPathExtension().lastPathComponent
        )
    }

    @Test func newFCPXMLProjectAndCanonicalSRTUseExactMediaStem() async throws {
        let localProject = makeLocalProjectStore()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { _, _ in }
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/Summer Trip 01.mp4")

        let url = model.fcpxmlProjectSaveURL()

        #expect(url.lastPathComponent == "Summer Trip 01.fcpxml")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Summer Trip 01")
        #expect(TaptionFCPXMLProjectWriter.srtSidecarURL(for: url).lastPathComponent == "Summer Trip 01.srt")
    }

    @Test func dirtyFCPXMLProjectExitSavesBeforeClearingEditorSession() async throws {
        let localProject = makeLocalProjectStore()
        try FileManager.default.createDirectory(at: localProject.directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }

        let videoURL = localProject.directory.appendingPathComponent("exit-save.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 30)
        let projectFolderURL = localProject.directory.appendingPathComponent("Exit Save", isDirectory: true)
        try FileManager.default.createDirectory(at: projectFolderURL, withIntermediateDirectories: true)
        let projectURL = projectFolderURL.appendingPathComponent("Exit Save.fcpxml")
        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: videoURL.lastPathComponent,
            duration: 1,
            fps: 30,
            width: 160,
            height: 90
        )
        _ = try TaptionFCPXMLProjectWriter().write(
            to: projectURL,
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 0.8, text: "Before exit")],
            clips: [
                FinalCutProjectExportClip(
                    fileURL: videoURL,
                    displayName: videoURL.lastPathComponent,
                    timelineStart: 0,
                    sourceStart: 0,
                    duration: 1
                )
            ],
            environment: .empty,
            styleSettings: SubtitleStyleSettings()
        )

        var eventNames: [String] = []
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, _ in eventNames.append(event) }
        )
        model.loadFCPXMLProject(from: projectURL)
        let subtitleID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: subtitleID, to: "Saved by Exit")

        model.handleExitRequest(source: "editor_bottom_menu_exit")
        await waitForViewModelTasks(until: { model.isHomeScreen })

        let savedSRT = try String(
            contentsOf: TaptionFCPXMLProjectWriter.srtSidecarURL(for: projectURL),
            encoding: .utf8
        )
        let saveIndex = try #require(eventNames.firstIndex(of: "fcpxml_project_saved"))
        let exitIndex = try #require(eventNames.firstIndex(of: "editor_session_exited"))
        #expect(savedSRT.contains("Saved by Exit"))
        #expect(saveIndex < exitIndex)
        #expect(model.isHomeScreen)
    }

    @Test func coalescedDirtyFCPXMLProjectExitKeepsInitialSourceInExitDiagnostics() async throws {
        let localProject = makeLocalProjectStore()
        try FileManager.default.createDirectory(at: localProject.directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }

        let videoURL = localProject.directory.appendingPathComponent("exit-save-source.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 30)
        let projectURL = localProject.directory.appendingPathComponent("Exit Save Source.fcpxml")
        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: videoURL.lastPathComponent,
            duration: 1,
            fps: 30,
            width: 160,
            height: 90
        )
        _ = try TaptionFCPXMLProjectWriter().write(
            to: projectURL,
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 0.8, text: "Before exit")],
            clips: [
                FinalCutProjectExportClip(
                    fileURL: videoURL,
                    displayName: videoURL.lastPathComponent,
                    timelineStart: 0,
                    sourceStart: 0,
                    duration: 1
                )
            ],
            environment: .empty,
            styleSettings: SubtitleStyleSettings()
        )

        var coalescedEvents: [[String: AutomationLogValue]] = []
        var exitedEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                if event == "editor_session_exit_save_coalesced" { coalescedEvents.append(fields) }
                if event == "editor_session_exited" { exitedEvents.append(fields) }
            }
        )
        model.loadFCPXMLProject(from: projectURL)
        let subtitleID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: subtitleID, to: "Saved by first Exit")

        model.handleExitRequest(source: "first_exit_control")
        model.handleExitRequest(source: "second_exit_control")
        await waitForViewModelTasks(until: { model.isHomeScreen })

        #expect(coalescedEvents.count == 1)
        #expect(coalescedEvents.first?["source"] == .string("second_exit_control"))
        #expect(exitedEvents.count == 1)
        #expect(exitedEvents.first?["source"] == .string("first_exit_control"))
    }

    @Test func failedDirtyFCPXMLProjectExitKeepsEditorSessionOpen() async throws {
        let preservationDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: preservationDirectory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: preservationDirectory) }
        let existingProjectURL = preservationDirectory.appendingPathComponent("Existing.fcpxml")
        let recoveryURL = preservationDirectory.appendingPathComponent("Existing.recovery.srt")
        let existingProjectData = Data("existing-project".utf8)
        let recoveryData = Data("recovery-copy".utf8)
        try existingProjectData.write(to: existingProjectURL)
        try recoveryData.write(to: recoveryURL)

        var eventNames: [String] = []
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: LocalAISSProjectStore(
                projectDirectoryURL: URL(fileURLWithPath: "/dev/null/project", isDirectory: true)
            ),
            automationLogger: { event, _ in eventNames.append(event) }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 1,
            currentFrame: 0,
            totalFrames: 30,
            fps: 30,
            resolution: CGSize(width: 160, height: 90),
            sourceName: "unwritable.mov"
        )
        model.replaceSelectedVideoURL(with: URL(fileURLWithPath: "/dev/null/unwritable.mov"))
        model.loadedAISSProjectURL = existingProjectURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 0.8, text: "Unsaved")]
        model.resetSubtitleSaveBaseline()
        let subtitleID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: subtitleID, to: "Must remain open")

        model.handleExitRequest(source: "editor_bottom_menu_exit")
        await waitForViewModelTasks(until: {
            eventNames.contains("editor_session_exit_save_failed")
        })

        #expect(model.isHomeScreen == false)
        #expect(model.subtitles.first?.text == "Must remain open")
        #expect(eventNames.contains("editor_session_exited") == false)
        #expect(model.editorExitSaveFailurePrompt != nil)

        model.resolveEditorExitSaveFailure(.retry)
        await waitForViewModelTasks(until: {
            eventNames.filter { $0 == "editor_session_exit_save_failed" }.count == 2
        })
        #expect(model.editorExitSaveFailurePrompt != nil)
        #expect(model.isHomeScreen == false)

        model.resolveEditorExitSaveFailure(.cancel)
        #expect(model.editorExitSaveFailurePrompt == nil)
        #expect(model.isHomeScreen == false)

        model.handleExitRequest(source: "editor_bottom_menu_exit")
        await waitForViewModelTasks(until: {
            model.editorExitSaveFailurePrompt != nil
        })
        model.resolveEditorExitSaveFailure(.homeWithoutSave)
        #expect(model.isHomeScreen)
        #expect(eventNames.contains("editor_session_exit_without_save"))
        #expect(try Data(contentsOf: existingProjectURL) == existingProjectData)
        #expect(try Data(contentsOf: recoveryURL) == recoveryData)
    }

    // MARK: - rev430 atomic D: project-bundled waveform restore on open

    /// A valid bundled waveform is restored directly into the presentation with
    /// ZERO extraction — the injected loader (which stands in for the extractor)
    /// is never invoked.
    @Test func projectOpenRestoresBundledWaveformWithZeroExtraction() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-open-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("source.mov")
        try Data("open-restore-source".utf8).write(to: videoURL)
        let projectURL = dir.appendingPathComponent("ZeroExtract.fcpxml")

        let fingerprint = try #require(WaveformAsyncLoader.canonicalMediaCacheKey(for: videoURL))
        let bundledPeaks: [Float] = [0.2, 0.7, 0.5, 0.9]
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: bundledPeaks, duration: 4, canonicalMediaFingerprint: fingerprint, projectURL: projectURL
        ))

        let box = WaveformLoaderInvocationBox()
        let model = makeModel(countingWith: box)
        model.loadedAISSProjectURL = projectURL
        model.replaceSelectedVideoURL(with: videoURL)
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 4, currentFrame: 0, totalFrames: 120,
            fps: 30, resolution: CGSize(width: 160, height: 90), sourceName: "source.mov"
        )
        let requestID = UUID()
        model.waveformRequestID = requestID

        model.startWaveformLoad(from: videoURL, requestID: requestID)

        #expect(box.count == 0)
        await waitForViewModelTasks(until: {
            model.waveformPeaks == bundledPeaks
        })
        #expect(model.waveformPeaks == bundledPeaks)
        if case .loaded = model.waveformLoadState {} else {
            Issue.record("expected loaded waveform state after bundle restore")
        }
    }

    @Test func projectBundledNLEWaveformUsesExactCompositionFingerprint() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-nle-open-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let projectURL = dir.appendingPathComponent("ExactNLE.fcpxml")
        let compositionKey = "nle|v2|timeline_fps=60000|exact-owner-project-signature"
        let peaks: [Float] = [0.1, 0.6, 0.9, 0.25]

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.loadedAISSProjectURL = projectURL
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: compositionKey
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 240,
            fps: 60,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "nle_multisource_composition"
        )
        model.waveformPeaks = peaks
        model.waveformCache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 4,
            fps: 60,
            sourceID: "nle_multisource_composition"
        )

        #expect(model.currentProjectWaveformFingerprint() == compositionKey)
        model.saveProjectBundledWaveformPeaksIfPossible(projectURL: projectURL)
        #expect(
            AISSProjectWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                expectedFingerprint: compositionKey
            ) == .restored(WaveformPeakResult(waveform: peaks, duration: 4))
        )

        model.waveformPeaks = []
        let requestID = UUID()
        model.waveformRequestID = requestID
        #expect(model.restoreProjectBundledWaveformPeaksIfPossible(
            fingerprint: compositionKey,
            sourceID: "nle_multisource_composition",
            requestID: requestID
        ))
        #expect(model.waveformPeaks == peaks)
        #expect(!model.restoreProjectBundledWaveformPeaksIfPossible(
            fingerprint: "\(compositionKey)-changed",
            sourceID: "nle_multisource_composition",
            requestID: UUID()
        ))
    }

    /// Regression for the physical 28-minute `How-to-Filter...` project: its
    /// 162,488-peak bundle must be read, hashed, decoded and converted into the
    /// render cache without occupying MainActor before the first timeline drag.
    @Test func largeProjectWaveformRestorePreparationDoesNotBlockFirstInput() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-first-input-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let projectURL = dir.appendingPathComponent("How-to-Filter.fcpxml")
        let fingerprint = "nle|v2|how-to-filter-first-input-regression"
        let peakCount = 162_488
        let peaks = (0..<peakCount).map { index in
            Float(index % 257) / 256
        }
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: peaks,
            duration: 1_692,
            canonicalMediaFingerprint: fingerprint,
            projectURL: projectURL
        ))

        let probe = ProjectWaveformMainActorProbe()
        let requestID = UUID()
        let preparationTask = Task { @MainActor in
            probe.enteredUptime = ProcessInfo.processInfo.systemUptime
            return await ContentViewModel.prepareProjectBundledWaveformRestore(
                projectURL: projectURL,
                fingerprint: fingerprint,
                sourceID: "nle_multisource_composition",
                requestID: requestID,
                durationHint: 1_692,
                fps: 60
            )
        }

        while probe.enteredUptime == nil {
            await Task.yield()
        }
        let mainActorResumeMilliseconds = Int(
            (ProcessInfo.processInfo.systemUptime - (probe.enteredUptime ?? 0)) * 1_000
        )
        #expect(
            mainActorResumeMilliseconds < 50,
            "large project restore occupied MainActor for \(mainActorResumeMilliseconds)ms"
        )

        switch await preparationTask.value {
        case .restored(let result, let restoredPeakCount, _):
            #expect(result.requestID == requestID)
            #expect(result.cacheHit)
            #expect(result.cacheSource == "project_bundle")
            #expect(restoredPeakCount == peakCount)
            #expect(result.waveform.waveform.count == peakCount)
            #expect(!result.cache.levels.isEmpty)
        case .miss(let reason, _):
            Issue.record("expected exact large bundle restore, got miss: \(reason)")
        }
    }

    @Test func nleProjectRestoreKeepsResidentWaveformThroughCompositionBuild() {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        let requestID = UUID()
        let peaks: [Float] = [0.2, 0.8, 0.4]
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 3,
            fps: 30,
            sourceID: "nle_multisource_composition"
        )
        model.waveformRequestID = requestID
        model.waveformPeaks = peaks
        model.waveformCache = cache
        model.waveformLoadState = .loaded(
            requestID: requestID,
            peakCount: peaks.count,
            cacheLevelCount: cache.levels.count
        )

        model.beginNLEMultisourceWaveformPlaceholder(
            reason: "project_restore_test",
            clipCount: 3,
            preservesExistingWaveform: true
        )

        #expect(model.waveformPeaks == peaks)
        #expect(model.waveformCache == cache)
        if case .loaded = model.waveformLoadState {
            // Expected: the exact project waveform remains visible while the
            // player composition is prepared.
        } else {
            Issue.record("expected loaded waveform to survive the project-open composition build")
        }
    }

    /// A corrupt bundle fails closed: the normal extraction path runs (the
    /// injected loader IS invoked once).
    @Test func projectOpenWithCorruptBundleFallsBackToExtraction() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-open-corrupt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("source.mov")
        try Data("open-corrupt-source".utf8).write(to: videoURL)
        let projectURL = dir.appendingPathComponent("Corrupt.fcpxml")

        let fingerprint = try #require(WaveformAsyncLoader.canonicalMediaCacheKey(for: videoURL))
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: [0.2, 0.7, 0.5], duration: 3, canonicalMediaFingerprint: fingerprint, projectURL: projectURL
        ))
        // Corrupt the payload so byteSize / SHA-256 no longer match the manifest.
        let assetURL = AISSProjectWaveformPeakAssetStore.assetURL(projectURL: projectURL)
        var payload = try Data(contentsOf: assetURL)
        payload.append(contentsOf: [0xAB, 0xCD, 0xEF])
        try payload.write(to: assetURL, options: .atomic)

        let box = WaveformLoaderInvocationBox()
        let model = makeModel(countingWith: box)
        model.loadedAISSProjectURL = projectURL
        model.replaceSelectedVideoURL(with: videoURL)
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 3, currentFrame: 0, totalFrames: 90,
            fps: 30, resolution: CGSize(width: 160, height: 90), sourceName: "source.mov"
        )
        let requestID = UUID()
        model.waveformRequestID = requestID

        model.startWaveformLoad(from: videoURL, requestID: requestID)

        await waitForViewModelTasks(until: { box.count == 1 })
        #expect(box.count == 1)
    }

    /// The bundled waveform identity is the ORIGINAL media identity: independent
    /// of the NLE cut list (so a pure split keeps it), and a genuine media change
    /// (different fingerprint) fails closed to extraction.
    @Test func projectBundledWaveformIdentityIsOriginalMediaNotCutList() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-open-identity-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("source.mov")
        try Data("identity-source".utf8).write(to: videoURL)
        let projectURL = dir.appendingPathComponent("Identity.fcpxml")

        let fingerprint = try #require(WaveformAsyncLoader.canonicalMediaCacheKey(for: videoURL))
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: [0.3, 0.6], duration: 2, canonicalMediaFingerprint: fingerprint, projectURL: projectURL
        ))

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.loadedAISSProjectURL = projectURL
        model.replaceSelectedVideoURL(with: videoURL)
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 2, currentFrame: 0, totalFrames: 60,
            fps: 30, resolution: CGSize(width: 160, height: 90), sourceName: "source.mov"
        )

        // The CVM fingerprint is derived from the original media only (no cut
        // list), so it matches the pure-file identity regardless of clip topology.
        #expect(model.canonicalMediaWaveformFingerprint() == fingerprint)
        // A split does not touch the file, so a reopen still restores the bundle.
        #expect(model.restoreProjectBundledWaveformPeaksIfPossible(url: videoURL, requestID: model.waveformRequestID))

        // A genuine media change rekeys → the old bundle fails closed.
        try Data("identity-source-re-encoded-larger".utf8).write(to: videoURL)
        model.waveformPeaks = []
        #expect(!model.restoreProjectBundledWaveformPeaksIfPossible(url: videoURL, requestID: model.waveformRequestID))
    }

    @Test func fcpxmlSlowPathReappliesRequiredCueAvatarMetadata() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLSlowMetadata-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let videoURL = dir.appendingPathComponent("slow_metadata.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: videoURL.lastPathComponent,
            duration: 2,
            fps: 30,
            width: 160,
            height: 90
        )
        let clips = [
            FinalCutProjectExportClip(
                fileURL: videoURL,
                displayName: videoURL.lastPathComponent,
                timelineStart: 0,
                sourceStart: 0,
                duration: 2
            )
        ]
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(pack: .expression, tile: 8),
            animationSeed: 991
        )
        let subtitles = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "Hello\nWorld",
                speaker: "00",
                speakerLineAssignments: ["00", "01"],
                speakerAvatarLinePerformances: [nil, performance]
            )
        ]
        let projectURL = dir.appendingPathComponent("SlowMetadata.fcpxml")
        _ = try TaptionFCPXMLProjectWriter().write(
            to: projectURL,
            video: video,
            subtitles: subtitles,
            clips: clips,
            environment: .empty,
            styleSettings: .desktopDefault
        )

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        #expect(model.loadFCPXMLProject(from: projectURL))

        #expect(model.fcpxmlOpenParseInvocations == 1)
        #expect(model.fcpxmlOpenSRTParseInvocations == 1)
        #expect(model.subtitles.first?.speakerLineAssignments == ["00", "01"])
        #expect(model.subtitles.first?.speakerAvatarLinePerformances == [nil, performance])
    }

    // MARK: - rev430 atomic E2: pre-parse validated-frame-sidecar fast path

    private struct FrameSidecarOpenExpectation {
        let subtitles: [SubtitleSegment]
        let clips: [AISSProjectMappedClip]
        let totalFrames: Int
        let fps: Double
        let selectedClipID: String?
        let currentFrame: Int
        let markers: [TimelineMarker]
    }

    /// Writes a Taption FCPXML project, opens it ONCE through the canonical
    /// parse/reconstruct slow path to capture the ground-truth arrays, then
    /// persists the timeline frame sidecars bound to the exact canonical FCPXML +
    /// SRT bytes — so a *second* open of the same URL takes the pre-parse fast
    /// path. Returns the project URL and the slow-path expectation to compare
    /// against. `videoURL` need not exist on disk (a metadata-only open).
    private func stageValidatedFrameSidecarProject(
        dir: URL,
        videoURL: URL,
        clipCount: Int,
        framesPerClip: Int,
        subtitles: [SubtitleSegment],
        selectedClipIndex: Int,
        playheadFrame: Int,
        markers: [TaptionProjectMarkerRecord] = [],
        wordCorrectionRecognitionBaseline: WordCorrectionRecognitionBaseline? = nil,
        persistedSidecarSubtitles: [SubtitleSegment]? = nil
    ) throws -> (url: URL, expected: FrameSidecarOpenExpectation) {
        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }
        let totalFrameCount = clipCount * framesPerClip
        let video = FinalCutProjectExportVideo(
            fileURL: videoURL, displayName: videoURL.lastPathComponent,
            duration: atFrame(totalFrameCount), fps: 30, width: 160, height: 90
        )
        // Contiguous same-source split (a pure cut list).
        let clips = (0..<clipCount).map { i in
            FinalCutProjectExportClip(
                fileURL: videoURL, displayName: "clip_\(i)",
                timelineStart: i == 0 ? 0 : atFrame(i * framesPerClip),
                sourceStart: i == 0 ? 0 : atFrame(i * framesPerClip),
                duration: lengthFrames(framesPerClip)
            )
        }
        let env = TaptionEditEnvironment(
            editor: TaptionEditEnvironment.EditorState(
                lastPlayheadFrame: playheadFrame,
                selectedNLEClipID: "fcpxml_clip_\(selectedClipIndex)",
                subtitleStorage: "external_srt",
                subtitleSRTPath: "FrameSidecar.srt",
                subtitleSegmentCount: subtitles.count,
                canvasDisplay: nil
            ),
            media: TaptionEditEnvironment.MediaIdentity(
                mediaSource: "file", photoLibraryIdentifier: nil, securityScopedBookmarkBase64: nil
            ),
            sttTracks: nil, vad: nil
        )
        let projectURL = dir.appendingPathComponent("FrameSidecar.fcpxml")
        _ = try TaptionFCPXMLProjectWriter().write(
            to: projectURL, video: video, subtitles: subtitles, clips: clips,
            environment: env, styleSettings: SubtitleStyleSettings(), markers: markers,
            wordCorrectionRecognitionBaseline: wordCorrectionRecognitionBaseline
        )

        // Ground truth via the canonical slow path (no frame sidecar exists yet).
        let expectedModel = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        expectedModel.loadFCPXMLProject(from: projectURL)
        let frameSidecarSubtitles = persistedSidecarSubtitles
            ?? expectedModel.subtitles
        let expected = FrameSidecarOpenExpectation(
            subtitles: frameSidecarSubtitles,
            clips: expectedModel.nleTimelineClips,
            totalFrames: expectedModel.videoState.totalFrames,
            fps: expectedModel.videoState.fps,
            selectedClipID: expectedModel.selectedNLEClipID,
            currentFrame: expectedModel.videoState.currentFrame,
            markers: expectedModel.timelineMarkers.markers
        )

        // Persist the frame sidecars bound to the exact canonical bytes so the next
        // open authenticates and hydrates from them (mirrors the app save flow).
        let fcpxmlData = try Data(contentsOf: projectURL)
        let srtData = try Data(
            contentsOf: TaptionFCPXMLProjectWriter.srtSidecarURL(for: projectURL)
        )
        let rate = FrameTimeQuantizer.rate(for: expected.fps)
        let saved = AISSProjectTimelineFrameSidecarStore.save(
            subtitleRecords: ContentViewModel.timelineSubtitleFrameRecords(
                from: frameSidecarSubtitles, fps: expected.fps
            ),
            clipRecords: ContentViewModel.timelineClipFrameRecords(from: expected.clips),
            fps: AISSProjectTimelineFrameSidecarStore.RationalRate(
                numerator: Int(rate.numerator), denominator: Int(rate.denominator)
            ),
            totalFrames: expected.totalFrames,
            canonicalFCPXMLData: fcpxmlData,
            canonicalSRTData: srtData,
            saveGeneration: 1,
            projectIdentity: projectURL.lastPathComponent,
            projectURL: projectURL
        )
        #expect(saved)
        return (projectURL, expected)
    }

    /// Recent-project opening applies the shared validated-frame plan directly,
    /// so the plan must carry optional app assets such as the recognition baseline.
    @Test func recentFCPXMLSidecarOpenRetainsRecognitionBaselineThroughSaveAndReopen() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLFastPathBaseline-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("baseline_source.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        let subtitles = [
            SubtitleSegment(index: 1, start: atFrame(2), end: atFrame(18), text: "First line"),
            SubtitleSegment(index: 2, start: atFrame(20), end: atFrame(40), text: "Second line")
        ]
        let baseline = WordCorrectionRecognitionBaseline.capture(
            subtitles,
            mediaIdentity: videoURL.standardizedFileURL.absoluteString,
            generationID: UUID(),
            language: "en",
            fps: 30
        )
        let (url, _) = try stageValidatedFrameSidecarProject(
            dir: dir,
            videoURL: videoURL,
            clipCount: 2,
            framesPerClip: 30,
            subtitles: subtitles,
            selectedClipIndex: 1,
            playheadFrame: 33,
            wordCorrectionRecognitionBaseline: baseline
        )

        let resolution = await Task.detached(priority: .userInitiated) {
            ContentViewModel.resolveValidatedFrameSidecarOpenPlan(url: url)
        }.value
        guard case .opened(let plan, _) = resolution else {
            Issue.record("validated recent-project plan must resolve")
            return
        }
        #expect(plan.isFastPath)
        #expect(plan.recognitionBaseline == baseline)

        let model = ContentViewModel(previewMode: false)
        defer {
            model.tearDownPlaybackObservers()
            model.clearNLETimeline()
        }
        model.applyOpenedFCPXMLProject(plan)
        #expect(model.wordCorrectionLearning.baseline == baseline)
        #expect(await model.saveProjectAsFCPXML(to: url, reason: "recent_baseline_roundtrip", silent: true))
        #expect(try TaptionFCPXMLProjectAssetsReader.validatedRecognitionBaseline(for: url) == baseline)

        let reopenedResolution = ContentViewModel.resolveValidatedFrameSidecarOpenPlan(url: url)
        guard case .opened(let reopenedPlan, _) = reopenedResolution else {
            Issue.record("saved project must reopen through the validated sidecar plan")
            return
        }
        #expect(reopenedPlan.recognitionBaseline == baseline)
    }

    /// The valid fast path opens the project with ZERO FCPXML parse/reconstruct and
    /// ZERO SRT parse, and reconstructs user-visible arrays/IDs/text/timing/clip
    /// semantics identical to the canonical slow path.
    @Test func fcpxmlFastPathOpensFromFrameSidecarsWithZeroParsing() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLFastPath-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("fast_source.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        let subtitles = [
            SubtitleSegment(index: 1, start: atFrame(2), end: atFrame(18), text: "First line"),
            SubtitleSegment(index: 2, start: atFrame(20), end: atFrame(40),
                            text: "Second crossing the clip", speaker: "A")
        ]
        let (url, expected) = try stageValidatedFrameSidecarProject(
            dir: dir, videoURL: videoURL, clipCount: 2, framesPerClip: 30,
            subtitles: subtitles, selectedClipIndex: 1, playheadFrame: 33,
            markers: [TaptionProjectMarkerRecord(id: "m1", frame: 24, time: atFrame(24), fps: 30,
                                        label: "Cut", color: TimelineMarker.defaultColorHex)]
        )

        var loadedEvents: [[String: AutomationLogValue]] = []
        var phaseEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "fcpxml_project_loaded" { loadedEvents.append(fields) }
            if event == "project_open_main_actor_phase" { phaseEvents.append(fields) }
        })
        model.primaryMediaDisplayName = "previous_fast_path_project.mov"
        model.loadFCPXMLProject(from: url)

        // Zero canonical parsing on the fast path.
        #expect(model.fcpxmlOpenParseInvocations == 0)
        #expect(model.fcpxmlOpenReconstructInvocations == 0)
        #expect(model.fcpxmlOpenSRTParseInvocations == 0)
        #expect(loadedEvents.last?["fast_path"] == .bool(true))
        #expect(loadedEvents.last?["subtitle_source"] == .string("canonical_frame_sidecar"))
        #expect(
            phaseEvents.contains {
                $0["phase"] == .string("validated_frame_sidecar_plan")
                    && $0["fast_path"] == .bool(true)
            }
        )
        #expect(
            phaseEvents.contains {
                $0["phase"] == .string("apply_timeline_and_settings")
                    && $0["thread"] == .string("main")
            }
        )
        #expect(
            phaseEvents.contains {
                $0["phase"] == .string("apply_frame_indexes_and_editing_prewarm")
                    && $0["frame_sidecar_hydrated"] == .bool(true)
                    && $0["timeline_cache_ready"] == .bool(true)
            }
        )
        #expect(
            phaseEvents.contains {
                $0["phase"] == .string("project_apply_returned")
                    && $0["fast_path"] == .bool(true)
            }
        )

        // User-visible arrays identical to the canonical slow path.
        #expect(model.subtitles == expected.subtitles)
        #expect(model.nleTimelineClips == expected.clips)
        #expect(model.savedProjectDisplayName == expected.clips.first?.displayName)
        #expect(model.savedProjectDisplayName != "previous_fast_path_project.mov")
        #expect(model.videoState.totalFrames == expected.totalFrames)
        #expect(abs(model.videoState.fps - expected.fps) < 0.0001)
        #expect(model.selectedNLEClipID == expected.selectedClipID)
        #expect(model.videoState.currentFrame == expected.currentFrame)
        #expect(model.timelineMarkers.markers == expected.markers)
    }

    /// The fast path restores the exact stable subtitle UUIDs the sidecar stored,
    /// and does so deterministically across repeated reopens.
    @Test func fcpxmlFastPathRestoresStableSubtitleUUIDs() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLFastPathUUID-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("uuid_source.mov")

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        let subtitles = [
            SubtitleSegment(index: 1, start: atFrame(1), end: atFrame(10), text: "alpha"),
            SubtitleSegment(index: 2, start: atFrame(12), end: atFrame(24), text: "beta")
        ]
        let (url, expected) = try stageValidatedFrameSidecarProject(
            dir: dir, videoURL: videoURL, clipCount: 1, framesPerClip: 30,
            subtitles: subtitles, selectedClipIndex: 0, playheadFrame: 0
        )

        let first = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        first.loadFCPXMLProject(from: url)
        #expect(first.fcpxmlOpenParseInvocations == 0)
        #expect(first.subtitles.map(\.id) == expected.subtitles.map(\.id))

        // Stable across a second reopen (no fresh-UUID churn).
        let second = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        second.loadFCPXMLProject(from: url)
        #expect(second.subtitles.map(\.id) == first.subtitles.map(\.id))
    }

    @Test func fcpxmlFastPathRestoresAdjacentSilenceIdentityOrderAndFrames() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLFastPathSilence-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("silence_source.mov")

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        let first = SubtitleSegment(
            index: 1,
            start: atFrame(0),
            end: atFrame(20),
            text: "First"
        )
        let firstGap = SubtitleSegment(
            id: UUID(),
            index: 2,
            start: atFrame(20),
            end: atFrame(30),
            text: "",
            isGap: true,
            source: SubtitleTimelineRows.silenceSource
        )
        let secondGap = SubtitleSegment(
            id: UUID(),
            index: 3,
            start: atFrame(30),
            end: atFrame(45),
            text: "",
            isGap: true,
            source: SubtitleTimelineRows.silenceSource
        )
        let second = SubtitleSegment(
            index: 4,
            start: atFrame(45),
            end: atFrame(60),
            text: "Second"
        )
        let persistedRows = [first, firstGap, secondGap, second]
        let (url, expected) = try stageValidatedFrameSidecarProject(
            dir: dir,
            videoURL: videoURL,
            clipCount: 1,
            framesPerClip: 90,
            subtitles: persistedRows,
            selectedClipIndex: 0,
            playheadFrame: 0,
            persistedSidecarSubtitles: persistedRows
        )

        let canonicalSRT = try String(
            contentsOf: TaptionFCPXMLProjectWriter.srtSidecarURL(for: url),
            encoding: .utf8
        )
        let canonicalCues = SRTParser.parse(canonicalSRT)
        #expect(canonicalCues.map(\.text) == ["First", "Second"])
        #expect(abs(canonicalCues[0].start - first.start) < 0.001)
        #expect(abs(canonicalCues[0].end - first.end) < 0.001)
        #expect(abs(canonicalCues[1].start - second.start) < 0.001)
        #expect(abs(canonicalCues[1].end - second.end) < 0.001)

        let slowHydrationModel = ContentViewModel(
            previewMode: false,
            automationLogger: { _, _ in }
        )
        slowHydrationModel.subtitles = [first, second]
        slowHydrationModel.resetSubtitleSaveBaseline()
        #expect(slowHydrationModel.hydrateProjectTimelineFrameSidecarsIfPossible(
            url: url,
            canonicalSubtitles: [first, second],
            canonicalClips: expected.clips,
            fps: expected.fps
        ))
        #expect(slowHydrationModel.subtitles.filter(\.isGap).map(\.id) == [
            firstGap.id,
            secondGap.id,
        ])
        #expect(slowHydrationModel.unsavedSubtitleChanges == .empty)

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.loadFCPXMLProject(from: url)

        #expect(model.fcpxmlOpenParseInvocations == 0)
        #expect(model.subtitles.map(\.id) == expected.subtitles.map(\.id))
        #expect(model.subtitles.filter(\.isGap).map(\.id) == [firstGap.id, secondGap.id])
        #expect(model.unsavedSubtitleChanges == .empty)
        #expect(model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: model.videoState.normalizedFPS)
        } == expected.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: expected.fps)
        })
    }

    /// The fast path installs the FrameClockSegmentIndex (inside `timelineCache`),
    /// the SyncedClipIndex and the TimelineCache into the real view-model
    /// properties, so the first lookup/repaint recomputes NOTHING.
    @Test func fcpxmlFastPathPrewarmsIndexesWithZeroRecompute() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLFastPathIndex-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("index_source.mov")

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        let subtitles = (0..<12).map { i in
            SubtitleSegment(index: i + 1, start: atFrame(i * 7), end: atFrame(i * 7 + 5),
                            text: "row \(i)")
        }
        let (url, _) = try stageValidatedFrameSidecarProject(
            dir: dir, videoURL: videoURL, clipCount: 3, framesPerClip: 30,
            subtitles: subtitles, selectedClipIndex: 0, playheadFrame: 8
        )

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.loadFCPXMLProject(from: url)
        #expect(model.fcpxmlOpenParseInvocations == 0)
        #expect(model.betaDeviceTimelineFullRebuildCount == 0)

        // Three indexes installed on the real properties: TimelineCache (which
        // carries the FrameClockSegmentIndex) and the SyncedClipIndex.
        let cache = try #require(model.timelineCache)
        #expect(model.nleSyncedClipIndex != nil)
        // The installed frame index resolves every subtitle by its sidecar frame
        // range, keyed by the restored stable UUID.
        for subtitle in model.subtitles {
            let midFrame = FrameClockSync.frame(
                for: (subtitle.start + subtitle.end) / 2, fps: model.videoState.fps
            )
            #expect(cache.displayedSubtitleFrameIndex.activeSegmentID(currentFrame: midFrame) == subtitle.id)
        }

        // First lookup / repaint recomputes nothing (cache hit, no rebuild).
        model.betaDeviceTimelineFullRebuildCount = 0
        _ = model.displayedSubtitles
        _ = model.timelineDerivedState()
        _ = model.editorSubtitles
        #expect(model.betaDeviceTimelineFullRebuildCount == 0)
        // Playhead sync reuses the prewarmed synced-clip index.
        #expect(model.syncedNLEClipID(at: 8) != nil)
    }

    @Test func fcpxmlFastPathPreparesTimelinePresentationOffMain() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent(
                "FCPXMLFastPathPrepared-\(UUID().uuidString)",
                isDirectory: true
            )
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("prepared_source.mov")
        func atFrame(_ frame: Int) -> TimeInterval {
            (Double(frame) + 0.5) / 30.0
        }
        let subtitles = (0..<64).map { index in
            SubtitleSegment(
                index: index + 1,
                start: atFrame(index * 8),
                end: atFrame(index * 8 + 6),
                text: "prepared \(index)"
            )
        }
        let (url, expected) = try stageValidatedFrameSidecarProject(
            dir: dir,
            videoURL: videoURL,
            clipCount: 4,
            framesPerClip: 128,
            subtitles: subtitles,
            selectedClipIndex: 1,
            playheadFrame: 120
        )

        let resolution = await Task.detached(priority: .userInitiated) {
            ContentViewModel.resolveValidatedFrameSidecarOpenPlan(url: url)
        }.value
        guard case .opened(let plan, _) = resolution else {
            Issue.record("validated sidecar must resolve off-main")
            return
        }
        let prepared = try #require(plan.preparedTimelinePresentation)
        #expect(plan.importedSubtitles == expected.subtitles)
        #expect(prepared.cache.displayedSubtitles == expected.subtitles)
        #expect(prepared.snapshot.segments.count >= expected.subtitles.count)
        #expect(
            prepared.snapshot.segments.map(\.id)
                == prepared.cache.timelineSubtitles.map(\.id)
        )
    }

    /// 30-minute-scale proof: 1,000 subtitles + 314 clips hydrate with zero
    /// parse/reconstruct/SRT parse, arrays exact, and all three indexes prewarmed.
    @Test func fcpxmlFastPath30MinuteThousandCaptionScaleHydratesZeroParse() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLFastPathScale-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        // Metadata-only open (source need not exist) so 314 clips install without a
        // heavy real-media composition build.
        let videoURL = dir.appendingPathComponent("scale_source.mov")

        let clipCount = 314
        let framesPerClip = 172   // 314 * 172 = 54,008 frames ≈ 30 min @ 30 fps
        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        // 1,000 non-overlapping subtitles spread across the timeline.
        let subtitles = (0..<1000).map { i in
            SubtitleSegment(index: i + 1, start: atFrame(i * 54), end: atFrame(i * 54 + 40),
                            text: "caption \(i)")
        }
        let (url, expected) = try stageValidatedFrameSidecarProject(
            dir: dir, videoURL: videoURL, clipCount: clipCount, framesPerClip: framesPerClip,
            subtitles: subtitles, selectedClipIndex: 200, playheadFrame: 12_345
        )
        #expect(expected.subtitles.count == 1000)
        #expect(expected.clips.count == 314)

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.loadFCPXMLProject(from: url)

        #expect(model.fcpxmlOpenParseInvocations == 0)
        #expect(model.fcpxmlOpenReconstructInvocations == 0)
        #expect(model.fcpxmlOpenSRTParseInvocations == 0)
        #expect(model.subtitles.count == 1000)
        #expect(model.nleTimelineClips.count == 314)
        #expect(model.subtitles == expected.subtitles)
        #expect(model.nleTimelineClips == expected.clips)
        #expect(model.betaDeviceTimelineFullRebuildCount == 0)
        // Three indexes prewarmed.
        #expect(model.timelineCache != nil)
        #expect(model.nleSyncedClipIndex != nil)
        model.betaDeviceTimelineFullRebuildCount = 0
        _ = model.displayedSubtitles
        #expect(model.betaDeviceTimelineFullRebuildCount == 0)
        #expect(model.selectedNLEClipID == expected.selectedClipID)
    }

    /// A corrupt frame manifest fails closed: the open re-parses the canonical
    /// FCPXML/SRT (parse/reconstruct invoked) and still restores the project.
    @Test func fcpxmlCorruptFrameSidecarFallsBackToCanonicalParse() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLFastPathCorrupt-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("corrupt_source.mov")

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(2), end: atFrame(18), text: "hi")]
        let (url, expected) = try stageValidatedFrameSidecarProject(
            dir: dir, videoURL: videoURL, clipCount: 2, framesPerClip: 30,
            subtitles: subtitles, selectedClipIndex: 0, playheadFrame: 0
        )
        // Corrupt the frame manifest so restore fails closed.
        try Data("{ not valid json".utf8).write(
            to: AISSProjectTimelineFrameSidecarStore.manifestURL(projectURL: url)
        )

        var loadedEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "fcpxml_project_loaded" { loadedEvents.append(fields) }
        })
        model.loadFCPXMLProject(from: url)

        #expect(model.fcpxmlOpenParseInvocations >= 1)
        #expect(model.fcpxmlOpenReconstructInvocations >= 1)
        #expect(loadedEvents.last?["fast_path"] == .bool(false))
        #expect(model.nleTimelineClips.count == expected.clips.count)
        #expect(model.subtitles.count == expected.subtitles.count)
    }

    /// An external edit to the canonical FCPXML bytes (SHA mismatch) fails closed:
    /// the sidecar is not trusted and the open re-parses the canonical documents.
    @Test func fcpxmlEditedCanonicalBytesFallBackToCanonicalParse() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLFastPathEdit-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("edit_source.mov")

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(2), end: atFrame(18), text: "hi")]
        let (url, expected) = try stageValidatedFrameSidecarProject(
            dir: dir, videoURL: videoURL, clipCount: 1, framesPerClip: 60,
            subtitles: subtitles, selectedClipIndex: 0, playheadFrame: 0
        )
        // Append a trailing comment: harmless to the line-based parser, but the raw
        // bytes' SHA no longer matches the manifest, so the fast path must decline.
        var xml = try String(contentsOf: url, encoding: .utf8)
        xml += "\n<!-- external tool touched this -->\n"
        try xml.write(to: url, atomically: true, encoding: .utf8)

        var loadedEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "fcpxml_project_loaded" { loadedEvents.append(fields) }
        })
        model.loadFCPXMLProject(from: url)

        #expect(model.fcpxmlOpenParseInvocations >= 1)
        #expect(loadedEvents.last?["fast_path"] == .bool(false))
        #expect(model.subtitles.count == expected.subtitles.count)
        #expect(model.nleTimelineClips.count == expected.clips.count)
    }

    private func makeModel(countingWith box: WaveformLoaderInvocationBox) -> ContentViewModel {
        ContentViewModel(
            previewMode: false,
            waveformLoader: { request in
                box.increment()
                return Task {
                    WaveformAsyncLoader.makeResult(
                        for: request,
                        waveform: WaveformPeakResult(waveform: [0.01], duration: 1),
                        elapsedMilliseconds: 0
                    )
                }
            },
            automationLogger: { _, _ in }
        )
    }

    private func waitForFCPXMLResolverReturn(
        _ semaphore: DispatchSemaphore
    ) -> Bool {
        semaphore.wait(timeout: .now() + 10) == .success
    }

    private func occupyFCPXMLTestThread(for interval: TimeInterval) {
        Thread.sleep(forTimeInterval: interval)
    }
}

/// Thread-safe invocation counter for the injected waveform loader. `@unchecked
/// Sendable` because the `@Sendable` loader closure captures it; access is
/// serialized by the lock.
private final class WaveformLoaderInvocationBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() {
        lock.lock()
        value += 1
        lock.unlock()
    }
    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

@MainActor
private final class ProjectWaveformMainActorProbe {
    var enteredUptime: TimeInterval?
}
