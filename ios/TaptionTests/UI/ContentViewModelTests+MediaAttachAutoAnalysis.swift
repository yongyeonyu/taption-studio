import AVFoundation
import CoreGraphics
import Foundation
import TaptionSpeechPolicy
import Testing
@testable import Taption

/// Owner directive (2026-07, "영상 불러오면 자동으로 VAD, 컷 경계 분석하지 말고 웨이브폼만
/// 불러오는 걸로 변경"): loading media must only extract the waveform. Automatic VAD
/// (speech-region) analysis and automatic cut-boundary / "클립 분석" detection are
/// severed for every load entry point. The explicit VAD-popup run and the explicit
/// 클립 분석 run stay working, and reopening a saved project still restores the
/// persisted cut markers without recomputing them.
///
/// Behavioural coverage drives the view-model-reachable single-media entry points
/// (`loadVideo`, `loadPhotoLibraryVideo`) which reach `openLoadedMedia` synchronously
/// under XCTest (AV1 prompt bypassed). The batch entry points
/// (`loadVideosAsNLEMulticlip` / `loadPhotoLibraryVideosAsNLEMulticlip`) and the
/// cut-boundary severance inside the async metadata-load completion are UI/async-only
/// paths that a synchronous unit test cannot observe deterministically, so those are
/// pinned with source-structure assertions in the same style the codebase already
/// uses for the prescan/manual-VAD contracts (see NLEClipStripTimelineLayoutTests).
@MainActor
struct MediaAttachAutoAnalysisTests {
    // MARK: - Behavioural: single-media attach loads waveform, skips analysis

    @Test func vadDisplayRunsOnceForMissingResultAndKeepsItWhenHidden() async {
        let recorder = AutomationEventRecorder()
        let speechRanges = [WaveformSpeechRange(start: 0.4, end: 0.9)]
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in Self.neverCompletingWaveform(request) },
            speechRegionAssetLoader: { request in
                let requestID = request.requestID
                return Task.detached(priority: .utility) {
                    try? await Task.sleep(nanoseconds: 5_000_000)
                    return WaveformSpeechRegionLoadResult(
                        requestID: requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: speechRanges,
                            duration: 2,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd"
                        ),
                        elapsedMilliseconds: 5,
                        isCancelled: false
                    )
                }
            },
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )
        model.loadVideo(from: URL(fileURLWithPath: "/tmp/vad_display_on_demand.mp4"))
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 2, currentFrame: 0, totalFrames: 60,
            fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: "vad_display_on_demand.mp4"
        )
        model.editorInterfaceSettings.waveformVADEnabled = false
        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingShowsVADRegions(true)
        )
        model.ensureVADDisplayAnalysisIfNeeded(reason: "duplicate_check")
        #expect(recorder.events.filter { $0.0 == "vad_display_analysis_requested" }.count == 1)
        await waitForViewModelTasks(until: { model.waveformSpeechRanges == speechRanges })
        #expect(model.waveformSpeechRanges == speechRanges)

        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingShowsVADRegions(false)
        )
        #expect(model.waveformSpeechRanges == speechRanges)
        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingShowsVADRegions(true)
        )
        #expect(recorder.events.filter { $0.0 == "vad_display_analysis_requested" }.count == 1)
        #expect(model.waveformSpeechRanges == speechRanges)
        #expect(!model.editorInterfaceSettings.waveformVADEnabled)
        model.cancelWaveformLoad(resetState: true)
    }

    @Test func vadDisplayPolicyReusesCompletedEmptyAndSavedResults() {
        let requestID = UUID()
        #expect(VADDisplayAnalysisPolicy.shouldStart(
            isVisible: true, hasRuntimeMedia: true, speechRangeCount: 0,
            hasSavedResult: false, loadState: .idle
        ))
        #expect(!VADDisplayAnalysisPolicy.shouldStart(
            isVisible: true, hasRuntimeMedia: true, speechRangeCount: 0,
            hasSavedResult: false,
            loadState: .empty(requestID: requestID, detectorLabel: "WebRTC VAD")
        ))
        #expect(!VADDisplayAnalysisPolicy.shouldStart(
            isVisible: true, hasRuntimeMedia: true, speechRangeCount: 0,
            hasSavedResult: true, loadState: .idle
        ))
        #expect(!VADDisplayAnalysisPolicy.shouldStart(
            isVisible: false, hasRuntimeMedia: true, speechRangeCount: 0,
            hasSavedResult: false, loadState: .idle
        ))
        #expect(!VADDisplayAnalysisPolicy.shouldStart(
            isVisible: true, hasRuntimeMedia: false, speechRangeCount: 0,
            hasSavedResult: false, loadState: .idle
        ))
    }

    @Test func fileMediaAttachStartsWaveformSkipsAutoAnalysisAndLogsSkip() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in Self.neverCompletingWaveform(request) },
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/attach_waveform_only.mp4"))

        // Waveform extraction begins on attach.
        #expect(model.waveformLoadState.isLoading)
        // VAD (speech regions) does not auto-run — the manual-only model stays idle.
        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(model.waveformSpeechRanges.isEmpty)
        // Cut-boundary / clip analysis does not auto-run.
        #expect(model.clipAnalysisProgress == nil)
        #expect(model.cutBoundaryDetectionLastStatus == "idle")

        // Exactly one skip diagnostic row for this attach, with the expected fields.
        let skipRows = recorder.events.filter { $0.0 == "media_attach_auto_analysis_skipped" }
        #expect(skipRows.count == 1)
        #expect(skipRows.first?.1["entry_point"] == .string("file_direct"))
        #expect(skipRows.first?.1["skipped"] == .string("vad,cut_boundary"))
        #expect(skipRows.first?.1["waveform_started"] == .bool(true))

        // The retired auto-VAD start row and the auto cut-boundary prescan rows must
        // not appear on a fresh load.
        #expect(!recorder.events.contains { $0.0 == "waveform_speech_region_auto_start_requested" })
        #expect(!recorder.events.contains { $0.0 == "cut_boundary_background_scan_started" })
        #expect(!recorder.events.contains { $0.0 == "cut_boundary_background_scan_skipped" })

        model.cancelWaveformLoad(resetState: true)
    }

    @Test func photoLibraryMediaAttachSkipsAutoAnalysisAndLogsSkip() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in Self.neverCompletingWaveform(request) },
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )

        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/attach_photo_waveform_only.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "attach-photo-waveform-only",
            displayName: "Attach Photo.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)

        #expect(model.waveformLoadState.isLoading)
        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.clipAnalysisProgress == nil)
        #expect(model.cutBoundaryDetectionLastStatus == "idle")

        let skipRows = recorder.events.filter { $0.0 == "media_attach_auto_analysis_skipped" }
        #expect(skipRows.count == 1)
        #expect(skipRows.first?.1["entry_point"] == .string("photos_direct"))
        #expect(skipRows.first?.1["skipped"] == .string("vad,cut_boundary"))
        #expect(skipRows.first?.1["waveform_started"] == .bool(true))

        model.cancelWaveformLoad(resetState: true)
    }

    // MARK: - Behavioural: explicit runs still work

    @Test func explicitVADRunStillLoadsSpeechRegionsAfterMediaAttach() async throws {
        let speechRanges = [
            WaveformSpeechRange(start: 0.4, end: 0.9),
            WaveformSpeechRange(start: 1.3, end: 1.8),
        ]
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in Self.neverCompletingWaveform(request) },
            speechRegionAssetLoader: { request in
                let requestID = request.requestID
                return Task.detached(priority: .utility) {
                    try? await Task.sleep(nanoseconds: 5_000_000)
                    return WaveformSpeechRegionLoadResult(
                        requestID: requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: speechRanges,
                            duration: 2,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd"
                        ),
                        elapsedMilliseconds: 5,
                        isCancelled: false
                    )
                }
            }
        )

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/explicit_vad_after_attach.mp4"))
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "explicit_vad_after_attach.mp4"
        )
        var avatarStyle = model.subtitleStyleSettings
        avatarStyle.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        avatarStyle.setSpeakerAvatarPlaybackMode(.automatic, for: 0)
        model.subtitleStyleSettings = avatarStyle
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: 2,
                text: "VAD avatar performance",
                speaker: "00",
                speakerLineAssignments: ["00"]
            )
        ]
        // No auto VAD on load.
        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(model.waveformSpeechRanges.isEmpty)

        // The explicit VAD run (waveform VAD popup "run") still works. The auto-cut
        // toggle being off must not block the speech-region run.
        model.editorInterfaceSettings.waveformVADEnabled = true
        model.autoCutBoundaryDuringVADEnabled = false
        model.startManualWaveformSpeechRegionDetection()

        let startedLoading: Bool
        if case .loading = model.waveformSpeechRegionLoadState {
            startedLoading = true
        } else {
            startedLoading = false
        }
        #expect(startedLoading)

        await waitForViewModelTasks(until: { model.waveformSpeechRanges == speechRanges })
        #expect(model.waveformSpeechRanges == speechRanges)
        let envelope = try #require(
            model.subtitles.first?
                .speakerAvatarPerformance(at: 0)?
                .voiceEnvelope
        )
        let activity = try #require(envelope.voiceActivityFrames)
        #expect(activity.count == 60)
        #expect(activity[11] == 0)
        #expect(activity[12] == 255)
        #expect(activity[26] == 255)
        #expect(activity[27] == 0)
        #expect(activity[38] == 0)
        #expect(activity[39] == 255)
        #expect(activity[53] == 255)
        #expect(activity[54] == 0)

        model.cancelWaveformLoad(resetState: true)
    }

    @Test func explicitClipAnalysisRunStillStartsAfterMediaAttach() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in Self.neverCompletingWaveform(request) },
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/explicit_clip_analysis.mp4"))
        // Metadata never loads for a synthetic path, so pin a timeline the explicit
        // 클립 분석 run can operate on.
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720),
            sourceName: "explicit_clip_analysis.mp4"
        )

        model.startVideoClipAnalysisDetection(
            intent: .standaloneManual,
            powerRoute: .externalPower
        )

        // The explicit 클립 분석 run is not severed: it engages synchronously.
        #expect(model.cutBoundaryDetectionLastStatus == "clip_analysis_started")
        #expect(model.clipAnalysisProgress == 0)
        #expect(model.clipAnalysisProgressDetail?.stage == .preparing)
        #expect(recorder.events.contains { $0.0 == "clip_analysis_scan_started" })

        model.cancelBackgroundCutBoundaryDetection(reason: "test_cleanup")
        model.cancelWaveformLoad(resetState: true)
    }

    @Test func cutAnalysisOnUnknownOrBatteryPowerEmitsNoticeWithoutPowerRefusal() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )
        var posted: [String] = []
        let token = NotificationCenter.default.addObserver(
            forName: .taptionEditorStatusEvent,
            object: nil,
            queue: .main
        ) { notification in
            if let message = notification.userInfo?[EditorStatusEventCenter.messageKey] as? String {
                posted.append(message)
            }
        }
        defer { NotificationCenter.default.removeObserver(token) }

        model.timelineCutBoundaryCandidates = .exact(frames: [12, 42], totalFrames: 60)
        model.clipAnalysisProgress = 0.5

        let started = model.startVideoClipAnalysisDetection(
            intent: .standaloneManual,
            powerRoute: .unknown
        )

        #expect(!started)
        #expect(model.cutBoundaryDetectionTask == nil)
        #expect(model.cutBoundaryDetectionLastStatus == "clip_analysis_skipped")
        #expect(model.statusMessage != AppUIStrings.cutAnalysisExternalPowerRequiredMessage)
        #expect(posted.contains(AppUIStrings.cutAnalysisContinuingOnBatteryMessage))
        let refusal = recorder.events.last { $0.0 == "clip_analysis_scan_refused" }
        #expect(refusal == nil)
        let batteryNotice = recorder.events.last { $0.0 == "clip_analysis_battery_notice" }
        #expect(batteryNotice?.1["status"] == .string("continuing_on_battery"))
        #expect(batteryNotice?.1["power_route"] == .string("unknown"))
    }

    @Test func backgroundCutPrescanMissingAssetFailsClosedAndLogsSkip() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )

        model.startBackgroundCutBoundaryDetectionIfPossible(
            asset: nil,
            requestID: UUID(),
            sourceName: "missing-prescan-source.mp4",
            fps: 30,
            totalFrames: 300,
            duration: 10
        )

        #expect(model.cutBoundaryDetectionTask == nil)
        #expect(model.cutBoundaryDetectionLastStatus == "skipped")
        #expect(model.cutBoundaryDetectionLastSampleCount == 0)
        #expect(recorder.events.contains { event, fields in
            event == "cut_boundary_background_scan_skipped"
                && fields["source"] == .string("low_resolution_prescan")
                && fields["status"] == .string("missing_asset_or_empty_timeline")
                && fields["source_name"] == .string("missing-prescan-source.mp4")
                && fields["total_frames"] == .int(300)
                && fields["drag_time_analysis_count"] == .int(0)
        })
    }

    // MARK: - Source-structure contracts (async / UI-only paths)

    @Test func metadataLoadNoLongerStartsCutBoundaryPrescanOnAttach() throws {
        let source = try Self.sourceText("Taption/UI/Release/ContentViewModel+LoadedMediaSession.swift")
        // `previewAsset` moved to ContentViewModel+MediaOpen.swift, which broke the
        // old end anchor. `startMetadataLoad` is now the last declaration in this
        // file, so the body runs to end-of-file — no end anchor to go stale.
        let start = try #require(source.range(of: "func startMetadataLoad("))
        let body = String(source[start.lowerBound...])
        // Metadata still applies, but the automatic prescan invocation is gone.
        #expect(body.contains("self.applyVideoMetadata(metadata, sourceName: sourceName)"))
        #expect(!body.contains("startBackgroundCutBoundaryDetectionIfPossible"))
    }

    @Test func batchMediaAttachLogsAutoAnalysisSkipForEachEntryPoint() throws {
        let batchSource = try Self.sourceText("Taption/UI/Release/ContentViewModel+MediaBatchOpen.swift")
        let sessionSource = try Self.sourceText("Taption/UI/Release/ContentViewModel+LoadedMediaSession.swift")
        #expect(batchSource.contains("logMediaAttachAutoAnalysisSkipped("))
        #expect(batchSource.contains(#"entryPoint: "file_picker_batch""#))
        #expect(batchSource.contains(#"entryPoint: "photo_library_batch""#))
        // The skip helper reports both analyses as skipped.
        #expect(sessionSource.contains(#""skipped": .string("vad,cut_boundary")"#))
    }

    @Test func projectTimelineMetadataRestoresPersistedCutsWithoutRecompute() throws {
        let source = try Self.sourceText("Taption/UI/Release/ContentViewModel+MediaMetadata.swift")
        let body = try Self.sourceSlice(
            in: source,
            from: "func applyProjectTimelineMetadata(",
            to: "createPreloadedVoiceInputPlaceholderIfNeeded()"
        )
        // Restore path cancels any in-flight scan and rebuilds candidates from the
        // persisted project cut boundaries — it never launches a fresh prescan.
        #expect(body.contains(#"cancelBackgroundCutBoundaryDetection(reason: "project_timeline_metadata")"#))
        #expect(body.contains("TimelineCutBoundaryCandidateStore.projectMetadata("))
        #expect(body.contains("cutBoundaries: mappedFields.cutBoundaries"))
        #expect(body.contains("timelineCutBoundaryCandidates = cutBoundaryStore"))
        #expect(body.contains("applyLoadedProjectMarkers(mappedFields.markers)"))
        #expect(!body.contains("startBackgroundCutBoundaryDetectionIfPossible"))
    }

    @Test func explicitVADRunNoLongerDuplicatesCutAnalysis() throws {
        let source = try Self.sourceText(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        #expect(source.contains("func startManualWaveformSpeechRegionDetection("))
        #expect(!source.contains("func startManualVADCutBoundaryDetectionIfPossible("))
        #expect(!source.contains("if self.autoCutBoundaryDuringVADEnabled"))
        #expect(!source.contains("autoSplitNLETimelineAtConfirmedCutBoundaries(autoSplitFrames)"))
    }

    // MARK: - Helpers

    nonisolated private static func neverCompletingWaveform(
        _ request: WaveformAsyncLoadRequest
    ) -> Task<WaveformAsyncLoadResult, Never> {
        let requestID = request.requestID
        let durationHint = request.durationHint
        return Task.detached(priority: .utility) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            return WaveformAsyncLoadResult(
                requestID: requestID,
                waveform: WaveformPeakResult(waveform: [], duration: durationHint ?? 0),
                cache: .empty,
                elapsedMilliseconds: 0,
                isCancelled: true,
                cacheHit: false,
                cacheSource: "cancelled"
            )
        }
    }

    private static func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private static func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(source.range(of: endNeedle, range: start.upperBound..<source.endIndex))
        return source[start.lowerBound..<end.lowerBound]
    }
}
