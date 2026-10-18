import AVFoundation
import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import Testing
import TaptionSpeechPolicy
import TaptionSpeechRuntimeKit
@testable import Taption

extension ContentViewModelTests {
    @Test func whisperSharedClipAudioCacheKeyIncludesDurationAndPreprocessing() {
        let key = ContentViewModel.whisperSharedClipAudioCacheKey(
            sourceKey: "source-a",
            duration: 1.234,
            preprocessingMode: .denoisePlusClearVoice
        )

        #expect(key.contains("source-a"))
        #expect(key.contains("duration_ms=1234"))
        #expect(key.contains("preprocessing=denoise_plus_clear_voice"))
    }

    @Test func sharedClipAudioCacheStoreRefcountsAndExpiresAfterTTL() async throws {
        let store = WhisperRecognitionSharedClipAudioCacheStore()
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("shared-clip-audio-cache-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }

        let creationCounter = SharedClipAudioCacheCreationCounter()
        let firstLease = try await store.acquire(key: "clip-a") {
            let count = await creationCounter.increment()
            return try makeSharedClipAudioCache(root: root, name: "created-\(count)")
        }
        let secondLease = try await store.acquire(key: "clip-a") {
            let count = await creationCounter.increment()
            return try makeSharedClipAudioCache(root: root, name: "created-\(count)")
        }

        #expect(await creationCounter.value() == 1)
        #expect(firstLease.cacheHit == false)
        #expect(secondLease.cacheHit == true)
        #expect(secondLease.referenceCountAfterAcquire == 2)

        let firstRelease = await store.release(firstLease, ttl: 0.03)
        #expect(firstRelease.referenceCountAfterRelease == 1)
        #expect(firstRelease.scheduledForRemoval == false)
        #expect(fileManager.fileExists(atPath: firstLease.cache.audioResult.rawAudioURL.path))
        #expect(fileManager.fileExists(atPath: firstLease.cache.audioResult.audioURL.path))

        let secondRelease = await store.release(secondLease, ttl: 0.03)
        #expect(secondRelease.referenceCountAfterRelease == 0)
        #expect(secondRelease.scheduledForRemoval)

        for _ in 0..<20 {
            if !fileManager.fileExists(atPath: firstLease.cache.audioResult.rawAudioURL.path),
               !fileManager.fileExists(atPath: firstLease.cache.audioResult.audioURL.path) {
                break
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        #expect(fileManager.fileExists(atPath: firstLease.cache.audioResult.rawAudioURL.path) == false)
        #expect(fileManager.fileExists(atPath: firstLease.cache.audioResult.audioURL.path) == false)

        let thirdLease = try await store.acquire(key: "clip-a") {
            let count = await creationCounter.increment()
            return try makeSharedClipAudioCache(root: root, name: "created-\(count)")
        }
        #expect(await creationCounter.value() == 2)
        #expect(thirdLease.cacheHit == false)
        _ = await store.release(thirdLease, ttl: 0)
        await store.removeAll()
    }

    @Test func sharedClipAudioCacheRejectsUnreadableCAFAndRecreatesIt() async throws {
        let store = WhisperRecognitionSharedClipAudioCacheStore()
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("shared-clip-audio-recovery-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }

        let creationCounter = SharedClipAudioCacheCreationCounter()
        let firstLease = try await store.acquire(
            key: "clip-recovery",
            validate: ContentViewModel.whisperRecognitionSharedClipAudioCacheIsReusable
        ) {
            let count = await creationCounter.increment()
            return try makeSharedClipAudioCache(root: root, name: "created-\(count)")
        }
        #expect(await ContentViewModel.whisperRecognitionSharedClipAudioCacheIsReusable(firstLease.cache))

        // Match Stop -> immediate Start: the old lease can still be active
        // while its temporary CAF has already become unreadable.
        try Data("not-a-caf".utf8).write(to: firstLease.cache.audioResult.audioURL)
        #expect(!(await ContentViewModel.whisperRecognitionSharedClipAudioCacheIsReusable(firstLease.cache)))

        let replacementLease = try await store.acquire(
            key: "clip-recovery",
            validate: ContentViewModel.whisperRecognitionSharedClipAudioCacheIsReusable
        ) {
            let count = await creationCounter.increment()
            return try makeSharedClipAudioCache(root: root, name: "created-\(count)")
        }

        #expect(await creationCounter.value() == 2)
        #expect(replacementLease.cacheHit == false)
        #expect(await ContentViewModel.whisperRecognitionSharedClipAudioCacheIsReusable(replacementLease.cache))
        let staleRelease = await store.release(firstLease, ttl: 0)
        #expect(staleRelease.referenceCountAfterRelease == 0)
        let replacementRelease = await store.release(replacementLease, ttl: 0)
        #expect(replacementRelease.referenceCountAfterRelease == 0)
        #expect(replacementRelease.scheduledForRemoval)
        await store.removeAll()
    }

    @Test func waveformLoadingStateCommitsAsyncCacheWithoutBlockingEditor() async {
        let model = ContentViewModel(previewMode: false, waveformLoader: { request in
            Task.detached(priority: .utility) {
                try? await Task.sleep(nanoseconds: 10_000_000)
                return WaveformAsyncLoader.makeResult(
                    for: request,
                    waveform: WaveformPeakResult(waveform: [0, 1, 0.5], duration: 3),
                    elapsedMilliseconds: 10
                )
            }
        })

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/async_waveform.mp4"))

        #expect(model.waveformLoadState.isLoading)
        #expect(model.waveformCache.isEmpty)
        #expect(model.statusMessage == AppUIStrings.videoLoadedMessage("async_waveform.mp4"))

        await waitForViewModelTasks {
            model.waveformPeaks == [0, 1, 0.5]
        }

        #expect(model.waveformPeaks == [0, 1, 0.5])
        #expect(model.waveformCache.isEmpty == false)
        #expect(model.waveformLoadState == .loaded(
            requestID: model.waveformRequestID,
            peakCount: 3,
            cacheLevelCount: model.waveformCache.levels.count
        ))
    }

    @Test func waveformSpeechRegionLoadingStateCommitsAsyncResultWithoutBlockingEditor() async {
        let speechRanges = [
            WaveformSpeechRange(start: 0.3, end: 0.8),
            WaveformSpeechRange(start: 1.1, end: 1.6),
        ]
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in
                Task.detached(priority: .utility) {
                    try? await Task.sleep(nanoseconds: 10_000_000)
                    return WaveformAsyncLoader.makeResult(
                        for: request,
                        waveform: WaveformPeakResult(waveform: [0.1, 0.4], duration: 2),
                        elapsedMilliseconds: 2
                    )
                }
            },
            speechRegionAssetLoader: { request in
                let requestID = request.requestID
                return Task.detached(priority: .utility) {
                    try? await Task.sleep(nanoseconds: 10_000_000)
                    return WaveformSpeechRegionLoadResult(
                        requestID: requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: speechRanges,
                            duration: 2,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd"
                        ),
                        elapsedMilliseconds: 10,
                        isCancelled: false
                    )
                }
            }
        )

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/async_speech_regions.mp4"))

        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.statusMessage == AppUIStrings.videoLoadedMessage("async_speech_regions.mp4"))

        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.4, text: "Existing subtitle")
        ]
        let subtitlesBeforeManualVAD = model.subtitles
        let exportSourceBeforeManualVAD = model.burnedSubtitleVideoExportSource
        let exportRowsBeforeManualVAD = model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }
        let srtExportBeforeManualVAD = model.srtExportContent(for: model.effectiveSRTSaveFormat)

        model.startManualWaveformSpeechRegionDetection()
        let isSpeechRegionLoading: Bool
        if case .loading = model.waveformSpeechRegionLoadState {
            isSpeechRegionLoading = true
        } else {
            isSpeechRegionLoading = false
        }
        #expect(isSpeechRegionLoading)

        await waitForViewModelTasks {
            model.waveformSpeechRanges == speechRanges
        }

        #expect(model.waveformSpeechRanges == speechRanges)
        #expect(model.subtitles == subtitlesBeforeManualVAD)
        #expect(model.burnedSubtitleVideoExportSource == exportSourceBeforeManualVAD)
        #expect(model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap } == exportRowsBeforeManualVAD)
        #expect(model.srtExportContent(for: model.effectiveSRTSaveFormat) == srtExportBeforeManualVAD)
        if case .loaded(_, let rangeCount, let detectorLabel) = model.waveformSpeechRegionLoadState {
            #expect(rangeCount == speechRanges.count)
            #expect(detectorLabel == "WebRTC VAD (BSD)")
        } else {
            Issue.record("Expected waveform speech-region state to finish in loaded state.")
        }
    }

    @Test func manualVADStartsWaveformSpeechRegionsWithoutWaitingForWaveform() async {
        let speechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.0, end: 2.4),
        ]
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in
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
            },
            speechRegionAssetLoader: { request in
                let requestID = request.requestID
                return Task.detached(priority: .utility) {
                    try? await Task.sleep(nanoseconds: 10_000_000)
                    return WaveformSpeechRegionLoadResult(
                        requestID: requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: speechRanges,
                            duration: 3,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd"
                        ),
                        elapsedMilliseconds: 10,
                        isCancelled: false
                    )
                }
            }
        )

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/vad_independent_from_waveform.mp4"))

        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(model.waveformSpeechRanges.isEmpty)

        model.startManualWaveformSpeechRegionDetection()
        let didStartSpeechRegionLoad: Bool
        if case .loading = model.waveformSpeechRegionLoadState {
            didStartSpeechRegionLoad = true
        } else {
            didStartSpeechRegionLoad = false
        }
        #expect(didStartSpeechRegionLoad)

        await waitForViewModelTasks()

        #expect(model.waveformSpeechRanges == speechRanges)
        #expect(model.subtitles.isEmpty)
        #expect(model.displayedSubtitles.isEmpty)
        #expect(model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }.isEmpty)
        #expect(
            model.srtExportContent(for: model.effectiveSRTSaveFormat)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty
        )
        if case .loaded(_, let rangeCount, let detectorLabel) = model.waveformSpeechRegionLoadState {
            #expect(rangeCount == speechRanges.count)
            #expect(detectorLabel == "WebRTC VAD (BSD)")
        } else {
            Issue.record("Expected VAD to finish while waveform extraction is still pending.")
        }
        model.cancelWaveformLoad(resetState: true)
    }

    @Test func waveformSpeechRegionProgressNotificationUpdatesLoadState() async {
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in
                Task {
                    WaveformAsyncLoader.makeResult(
                        for: request,
                        waveform: WaveformPeakResult(waveform: [0.1], duration: 1),
                        elapsedMilliseconds: 1
                    )
                }
            },
            speechRegionLoader: { request in
                Task {
                    WaveformSpeechRegionLoadResult(
                        requestID: request.requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: [],
                            duration: 1,
                            detectorLabel: "Mock",
                            detectorSource: "Mock"
                        ),
                        elapsedMilliseconds: 1,
                        isCancelled: false
                    )
                }
            }
        )

        let requestID = UUID()
        model.waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)

        NotificationCenter.default.post(
            name: Notification.Name("WaveformSpeechRegionLoadProgress"),
            object: nil,
            userInfo: [
                "requestID": requestID,
                "progress": 0.45
            ]
        )

        try? await Task.sleep(nanoseconds: 50_000_000)

        #expect(model.waveformSpeechRegionLoadState == .loading(requestID: requestID, progress: 0.45))
    }

    @Test func waveformProgressNotificationKeepsPartialCacheHiddenWhileLoading() async {
        var progressLogs: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "waveform_partial_loaded" {
                progressLogs.append(fields)
            }
        })
        let requestID = UUID()
        let waveform = WaveformPeakResult(waveform: [0.0, 0.35, 0.7, 0.2], duration: 4)
        let preparedCache = WaveformLowResolutionCache.build(
            peaks: waveform.waveform,
            duration: waveform.duration,
            fps: 30,
            sourceID: "off-main-prepared"
        )
        model.waveformRequestID = requestID
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "partial-waveform.mp4"
        )
        model.waveformLoadState = .loading(requestID: requestID)

        NotificationCenter.default.post(
            name: WaveformAsyncLoadProgressNotification.name,
            object: nil,
            userInfo: [
                WaveformAsyncLoadProgressNotification.requestIDKey: requestID,
                WaveformAsyncLoadProgressNotification.waveformKey: waveform,
                WaveformAsyncLoadProgressNotification.cacheKey: preparedCache,
                WaveformAsyncLoadProgressNotification.elapsedMillisecondsKey: 80
            ]
        )

        await waitForViewModelTasks {
            !progressLogs.isEmpty
        }

        #expect(model.waveformPeaks.isEmpty)
        #expect(model.waveformCache.isEmpty)
        #expect(model.waveformLoadState.isLoading)
        #expect(!model.waveformLoadState.isResolvedForPresentation)
        #expect(model.waveformPartialReadyUptime != nil)
        #expect(progressLogs.first?["render_applied"] == .bool(false))
        #expect(progressLogs.first?["cache_prepared_off_main"] == .bool(true))
        #expect(progressLogs.first?["status"] == .string("buffered_until_complete"))
        #expect(progressLogs.first?["cache_level_count"] == .int(preparedCache.levels.count))

        _ = model.beginMediaLoadSession()
        #expect(model.waveformPartialReadyUptime == nil)
    }

    @Test func validatedWaveformCachePresentsImmediatelyWhileRefreshContinues() async {
        let model = ContentViewModel(previewMode: false)
        let requestID = UUID()
        let waveform = WaveformPeakResult(
            waveform: [0.1, 0.5, 0.9, 0.3],
            duration: 4
        )
        let cache = WaveformLowResolutionCache.build(
            peaks: waveform.waveform,
            duration: waveform.duration,
            fps: 30,
            sourceID: "cached-project.mp4"
        )
        model.waveformRequestID = requestID
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "cached-project.mp4"
        )
        model.waveformLoadState = .loading(requestID: requestID)

        NotificationCenter.default.post(
            name: WaveformAsyncLoadProgressNotification.name,
            object: nil,
            userInfo: [
                WaveformAsyncLoadProgressNotification.requestIDKey: requestID,
                WaveformAsyncLoadProgressNotification.waveformKey: waveform,
                WaveformAsyncLoadProgressNotification.cacheKey: cache,
                WaveformAsyncLoadProgressNotification.elapsedMillisecondsKey: 2,
                WaveformAsyncLoadProgressNotification.kindKey:
                    WaveformAsyncLoadProgressNotification.cachedPreviewKind
            ]
        )

        await waitForViewModelTasks {
            model.waveformPeaks == waveform.waveform
        }

        #expect(model.waveformCache == cache)
        #expect(model.waveformLoadState.isResolvedForPresentation)
    }

    @Test func waveformProgressApplicationCapsAndBuffersNoisyPartialUpdates() async {
        var progressLogCount = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "waveform_partial_loaded" {
                progressLogCount += 1
            }
        })
        let requestID = UUID()
        let waveform = WaveformPeakResult(waveform: Array(repeating: Float(0.4), count: 64), duration: 10)
        model.waveformRequestID = requestID
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "noisy-progress.mp4"
        )
        model.waveformLoadState = .loading(requestID: requestID)

        for index in 0..<20 {
            model.applyWaveformLoadProgress(
                requestID: requestID,
                waveform: waveform,
                elapsedMilliseconds: index * 2_000
            )
        }

        #expect(
            progressLogCount
                == min(20, WaveformProgressApplicationState.maximumProgressLogCount)
        )
        #expect(model.waveformPeaks.isEmpty)
        #expect(model.waveformCache.isEmpty)
        #expect(model.waveformPartialReadyUptime != nil)
        #expect(model.waveformLoadState.isLoading)
    }

    @Test func cutScanReadinessWaiterResumesImmediatelyWhenPartialWaveformApplies() async {
        let model = ContentViewModel(previewMode: false)
        let metadataRequestID = UUID()
        let waveformRequestID = UUID()
        model.metadataRequestID = metadataRequestID
        model.waveformRequestID = waveformRequestID
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "partial-consumer.mp4"
        )
        model.waveformLoadState = .loading(requestID: waveformRequestID)
        let waitTask = Task { @MainActor in
            await model.waitForWaveformReadinessForCutScan(
                requestID: metadataRequestID,
                sourceName: "partial-consumer.mp4",
                totalFrames: 300
            )
        }
        await Task.yield()
        #expect(model.cutBoundaryWaveformReadinessWaiter != nil)

        model.applyWaveformLoadProgress(
            requestID: waveformRequestID,
            waveform: WaveformPeakResult(waveform: [0.1, 0.5, 0.2], duration: 10),
            elapsedMilliseconds: 100
        )
        await waitTask.value

        #expect(model.cutBoundaryWaveformReadinessWaiter == nil)
        #expect(model.waveformPartialReadyUptime != nil)
    }

    @Test func waveformSpeechRegionDisplayProgressReportsMeasuredWorkOnly() {
        let model = ContentViewModel(previewMode: false)
        let requestID = UUID()

        model.waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
        model.beginWaveformSpeechRegionDisplayProgress(requestID: requestID)
        #expect(model.waveformSpeechRegionDisplayProgress == 0)

        model.updateSpeechRegionLoadProgress(requestID: requestID, progress: 0.35)
        #expect(model.waveformSpeechRegionDisplayProgress == 0.35)
        #expect(
            model.waveformSpeechRegionLoadState
                == .loading(requestID: requestID, progress: 0.35)
        )

        model.updateSpeechRegionLoadProgress(requestID: requestID, progress: 0.2)
        #expect(model.waveformSpeechRegionDisplayProgress == 0.35)

        model.finishWaveformSpeechRegionDisplayProgress()
        #expect(model.waveformSpeechRegionDisplayProgress == 0)
        #expect(model.waveformSpeechRegionDisplayProgressTask == nil)
    }

    @Test func manualVADWithoutMediaPublishesAnActionableFailureWithoutClearingEvidence() {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.waveformVADEnabled = true
        let existingRanges = [WaveformSpeechRange(start: 1, end: 2)]
        model.waveformSpeechRanges = existingRanges

        model.startManualWaveformSpeechRegionDetection()

        #expect(model.statusMessage == AppUIStrings.waveformVADNeedsVideoMessage)
        #expect(model.waveformSpeechRanges == existingRanges)
        #expect(model.waveformSpeechRegionLoadState == .idle)
    }

    @Test func emptyWaveformResultEnablesFallbackTimelineAndKeepsScrubAvailable() async {
        let model = ContentViewModel(previewMode: false, waveformLoader: { request in
            Task.detached(priority: .utility) {
                WaveformAsyncLoader.makeResult(
                    for: request,
                    waveform: WaveformPeakResult(waveform: [], duration: 12),
                    elapsedMilliseconds: 2
                )
            }
        })

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/no_audio.mp4"))
        await waitForViewModelTasks {
            model.waveformLoadState.usesFallbackTimeline
                && model.waveformCache.descriptor.duration == 12
        }

        #expect(model.waveformPeaks.isEmpty)
        #expect(model.waveformCache.isEmpty)
        #expect(model.waveformCache.descriptor.duration == 12)
        #expect(model.waveformLoadState.usesFallbackTimeline)
        #expect(model.waveformLoadState.accessibilityValue == "fallback no waveform")

        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 12,
            currentFrame: 0,
            totalFrames: 288,
            fps: 24,
            resolution: .zero,
            sourceName: "no_audio.mp4"
        )
        model.scrubTimelineNavigation(
            toFrame: 96,
            finished: true,
            avoidEdgeSubtitleSelection: true,
            bypassesVADSnapping: true
        )

        #expect(model.videoState.currentFrame == 96)
        #expect(abs(model.videoState.currentTime - 4.0) < 0.0001)
    }

    @Test func loadedExitClosesSessionWithoutRequestingAppTermination() {
        let model = ContentViewModel(previewMode: false)
        let appExitRequester = RecordingAppExitRequester()
        model.subtitles = SubtitleSegment.examples

        model.handleExitRequest(appExitRequester: appExitRequester)

        #expect(appExitRequester.didRequestExit == false)
        #expect(model.subtitles.isEmpty)
        #expect(model.statusMessage == AppUIStrings.editorExitedMessage)
    }

    @Test func homeExitRequestsAppTermination() {
        let model = ContentViewModel(previewMode: false)
        let appExitRequester = RecordingAppExitRequester()

        model.handleExitRequest(appExitRequester: appExitRequester)

        #expect(appExitRequester.didRequestExit == true)
        #expect(model.isHomeScreen == true)
    }

    @Test func exitRequestStampsSourceIntoRoutedAndSessionExitDiagnostics() {
        // Owner log 20260708: an editor session closed ~5s after a trackpad
        // drag with no record of which control fired the exit. The routed
        // source must reach both the routing event and editor_session_exited.
        var routedEvents: [[String: AutomationLogValue]] = []
        var exitedEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                if event == "exit_request_routed" { routedEvents.append(fields) }
                if event == "editor_session_exited" { exitedEvents.append(fields) }
            }
        )
        let appExitRequester = RecordingAppExitRequester()
        model.subtitles = SubtitleSegment.examples

        model.handleExitRequest(source: "editor_bottom_menu_exit", appExitRequester: appExitRequester)

        #expect(routedEvents.count == 1)
        #expect(routedEvents.first?["source"] == .string("editor_bottom_menu_exit"))
        #expect(routedEvents.first?["is_home_screen"] == .bool(false))
        #expect(exitedEvents.count == 1)
        #expect(exitedEvents.first?["source"] == .string("editor_bottom_menu_exit"))
        #expect(model.pendingExitRequestSource == nil)
    }

    @Test func homeExitRequestStampsSourceIntoHomeExitDiagnostics() {
        var homeExitEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                if event == "home_exit_requested" { homeExitEvents.append(fields) }
            }
        )
        let appExitRequester = RecordingAppExitRequester()

        model.handleExitRequest(source: "home_menu_exit", appExitRequester: appExitRequester)

        #expect(appExitRequester.didRequestExit == true)
        #expect(homeExitEvents.count == 1)
        #expect(homeExitEvents.first?["source"] == .string("home_menu_exit"))
        #expect(model.pendingExitRequestSource == nil)
    }

    @Test func temporaryVoiceInputSegmentCreatesPlaceholderSubtitleAndLogs() throws {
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
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "One"),
            SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Two")
        ]

        let didCreate = model.createTemporaryVoiceInputSegment(startFrame: 30, endFrame: 60)

        #expect(didCreate)
        #expect(model.subtitles.count == 3)
        let inserted = try #require(model.subtitles.first { $0.start == 1.0 && $0.end == 2.0 })
        #expect(inserted.text == AppUIStrings.voiceInputPendingText)
        #expect(model.selectedSubtitleID == inserted.id)
        #expect(model.statusMessage == AppUIStrings.voiceSegmentCreatedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_segment_created"
                && fields["start_frame"] == .int(30)
                && fields["end_frame"] == .int(60)
                && fields["status"] == .string("ok")
        })
    }

    @Test func temporaryVoiceInputSegmentRejectsOverlapWithExistingSubtitle() {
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
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Existing")
        ]

        let didCreate = model.createTemporaryVoiceInputSegment(startFrame: 35, endFrame: 55)

        #expect(didCreate == false)
        #expect(model.subtitles.count == 1)
        #expect(model.statusMessage == AppUIStrings.voiceSegmentUnavailableMessage)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_segment_creation_failed"
                && fields["reason"] == .string("overlap")
                && fields["status"] == .string("rejected")
        })
    }

    @Test func temporaryVoiceInputSegmentRejectsMinimumSpan() {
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
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 3.0, end: 4.0, text: "Existing")
        ]

        let didCreate = model.createTemporaryVoiceInputSegment(startFrame: 30, endFrame: 31)

        #expect(didCreate == false)
        #expect(model.subtitles.count == 1)
        #expect(model.statusMessage == AppUIStrings.voiceSegmentUnavailableMessage)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_segment_creation_failed"
                && fields["reason"] == .string("minimum_span")
                && fields["status"] == .string("invalid_range")
        })
    }

    @Test func startingVoiceScriptAuthoringWithoutSubtitleRowsReportsUnavailable() {
        let model = ContentViewModel(previewMode: false)

        model.startVoiceScriptAuthoring()

        #expect(model.voiceScriptState.isActive == false)
        #expect(model.statusMessage == AppUIStrings.voiceScriptAuthoringUnavailableMessage)
    }

    @Test func voiceScriptRecordingKeepsSubtitleTimingFixedWhileSavingMeasuredDuration() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(
            index: 1,
            start: 0,
            end: 0.2,
            text: "One"
        )
        let second = SubtitleSegment(
            index: 2,
            start: 0.2,
            end: 0.4,
            text: "Two"
        )
        model.subtitles = [first, second]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        #expect(model.voiceScriptState.isActive)
        #expect(model.selectedSubtitleID == first.id)

        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 300_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        let updatedFirst = try #require(model.subtitles.first(where: { $0.id == first.id }))
        let updatedSecond = try #require(model.subtitles.first(where: { $0.id == second.id }))
        #expect(updatedFirst.text == "Recorded line")
        #expect(abs(updatedFirst.start - first.start) < 0.0001)
        #expect(abs(updatedFirst.end - first.end) < 0.0001)
        #expect(abs(updatedSecond.start - second.start) < 0.0001)
        #expect(abs(updatedSecond.end - second.end) < 0.0001)
        #expect(model.voiceScriptState.recordedSegmentIDs.contains(first.id))
        #expect(model.voiceScriptState.recordingSegmentID == nil)
        #expect(transcriber.requestedRecordingFormats.last == .wav)
        #expect(transcriber.requestedRecordingQualities.last == .high)
        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.formatRawValue == EditorInterfaceSettings.RecordingFormat.wav.rawValue)
        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.temporaryFileURL?.pathExtension == "wav")
        #expect((model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.recordedDuration ?? 0) > 0.2)
        #expect(model.statusMessage == AppUIStrings.voiceInputSpeechAppliedMessage)
    }

    @Test func voiceScriptNextAppliesReviewTranscriptAndKeepsSpeechInputOpen() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Two")
        model.subtitles = [first, second]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.finalTranscript("First take", sourceLabel: "Apple Speech Legacy (ko-KR)"))

        model.selectAdjacentVoiceScriptSegment(direction: 1)

        #expect(model.subtitles.first(where: { $0.id == first.id })?.text == "First take")
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.voiceScriptState.isActive)
        #expect(model.voiceScriptState.selectedSegmentID == second.id)
        #expect(model.voiceScriptState.recordedSegmentIDs.contains(first.id))
        #expect(model.voiceInputSpeechSessionState?.segmentID == second.id)
        #expect(model.voiceInputSpeechSessionState?.currentSubtitleText == "Two")
        #expect(model.voiceInputSpeechSessionState?.phase == .requestingPermissions)
    }

    @Test func voiceScriptNextAppliesLiveTranscriptAndDetachesCurrentRecorder() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Two")
        model.subtitles = [first, second]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.transcript("Partial take"))

        model.selectAdjacentVoiceScriptSegment(direction: 1)

        #expect(model.subtitles.first(where: { $0.id == first.id })?.text == "Partial take")
        #expect(transcriber.stopCallCount == 1)
        #expect(transcriber.cancelCallCount == 0)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.voiceScriptState.isActive)
        #expect(model.voiceScriptState.selectedSegmentID == second.id)
        #expect(model.voiceInputSpeechSessionState?.segmentID == second.id)
        #expect(model.voiceInputSpeechSessionState?.currentSubtitleText == "Two")
        #expect(model.voiceInputSpeechSessionState?.phase == .requestingPermissions)
    }

    @Test func releaseSurfaceAdjacentSubtitleSelectionDoesNotRouteIntoVoiceScriptNavigation() {
        let appEnvironment = AppEnvironment(
            environment: [
                "AISS_APP_CHANNEL": "internal",
                "AISS_PRODUCT_SURFACE": "release"
            ]
        )
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            appEnvironment: appEnvironment,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Two")
        model.subtitles = [first, second]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)

        model.selectAdjacentSubtitleSegment(direction: 1)

        #expect(model.surfaceMode == .release)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.voiceScriptState.selectedSegmentID == second.id)
        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(transcriber.startCallCount == 0)
    }

    @Test func releaseSurfaceAdjacentSubtitleSelectionCentersPlayheadOnNextEditableRowIncludingGap() {
        let appEnvironment = AppEnvironment(
            environment: [
                "AISS_APP_CHANNEL": "internal",
                "AISS_PRODUCT_SURFACE": "release"
            ]
        )
        let model = ContentViewModel(previewMode: false, appEnvironment: appEnvironment)
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Two")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedSubtitleID = first.id

        let expectedGap = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 0.2) < 0.0001 && abs(segment.end - 1.0) < 0.0001
        }
        #expect(expectedGap != nil)

        let gapRange = expectedGap.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30) }
        let expectedFrame = gapRange.map { range in
            let upperPlayableFrame = max(range.lowerBound, range.upperBound - 1)
            return min(
                upperPlayableFrame,
                range.lowerBound + max(0, (upperPlayableFrame - range.lowerBound) / 2)
            )
        }

        model.selectAdjacentSubtitleSegment(direction: 1)

        #expect(model.selectedSubtitleID == expectedGap?.id)
        #expect(model.videoState.currentFrame == expectedFrame)
    }

    @Test func voiceScriptNavigationAutomaticallyStartsNewSpeechSession() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Two")
        model.subtitles = [first, second]

        // 1. Start authoring and transcribe "First speech" on the first segment
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 100_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("First speech", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        #expect(model.subtitles[0].text == "First speech")
        #expect(model.subtitles[1].text == "Two")

        // 2. Navigate next (direction: 1) -> second segment should NOT be copy-pasted, but a new speech session should start listening automatically!
        model.selectAdjacentVoiceScriptSegment(direction: 1)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.subtitles[0].text == "First speech")
        #expect(model.subtitles[1].text == "Two") // Stays "Two" (no copy-paste!)
        #expect(model.voiceInputSpeechSessionState?.segmentID == second.id)
        #expect(model.voiceInputSpeechSessionState?.currentSubtitleText == "Two")
        #expect(model.voiceInputSpeechSessionState?.phase == .requestingPermissions) // Auto started!

        // 3. Emit a new transcript for the second segment and confirm it overwrites it
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 100_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Second speech", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        #expect(model.subtitles[1].text == "Second speech") // Overwritten by the new speech!
    }

    @Test func voiceScriptRecordingLeavesFollowingSegmentsInPlace() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        let second = SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Two")
        let third = SubtitleSegment(index: 3, start: 0.4, end: 0.6, text: "Three")
        model.subtitles = [first, second, third]

        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 320_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        let updatedFirst = try #require(model.subtitles.first(where: { $0.id == first.id }))
        let updatedSecond = try #require(model.subtitles.first(where: { $0.id == second.id }))
        let updatedThird = try #require(model.subtitles.first(where: { $0.id == third.id }))
        let delta = updatedFirst.end - first.end

        #expect(abs(delta) < 0.0001)
        #expect(abs(updatedSecond.start - second.start) < 0.0001)
        #expect(abs(updatedSecond.end - second.end) < 0.0001)
        #expect(abs(updatedThird.start - third.start) < 0.0001)
        #expect(abs(updatedThird.end - third.end) < 0.0001)
    }

    @Test func voiceScriptRecordingUsesSelectedWAVFormatInArtifactMetadata() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingRecordingFormat(.wav)
        )
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 220_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        #expect(
            model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.formatRawValue
                == EditorInterfaceSettings.RecordingFormat.wav.rawValue
        )
        #expect(transcriber.requestedRecordingFormats.last == .wav)
        #expect(transcriber.requestedRecordingQualities.last == .high)
        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id]?.temporaryFileURL?.pathExtension == "wav")
    }

    @Test func voiceScriptRecordingUsesSelectedHighQualityProfile() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingRecordingQuality(.high)
        )
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 220_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        #expect(transcriber.requestedRecordingFormats.last == .wav)
        #expect(transcriber.requestedRecordingQualities.last == .high)
    }

    @Test func voiceInputSpeechSessionStartsWithConfiguredLocale() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.applyEditorInterfaceSettings(
            EditorInterfaceSettings(
                voiceInputMicrophoneGainDecibels: 5,
                voiceInputLocaleIdentifier: "en-US"
            )
        )
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.presentVoiceInputSpeechSession(for: first.id)
        model.startVoiceInputSpeechSession()

        #expect(transcriber.requestedLocaleIdentifiers.last == "en-US")
        #expect(transcriber.requestedMicrophoneGainDecibels.last == 5)
    }

    @Test func liveVoiceVADSessionStartsWithConfiguredLocale() {
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer
        )
        model.applyEditorInterfaceSettings(
            EditorInterfaceSettings(
                voiceInputMicrophoneGainDecibels: -3,
                voiceInputLocaleIdentifier: "ko-KR"
            )
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")
        model.presentVoiceInputLiveVADSession()
        model.startVoiceInputLiveVADSession()

        #expect(capturer.requestedLocaleIdentifiers.last == "ko-KR")
        #expect(capturer.requestedMicrophoneGainDecibels.last == -3)
    }

    @Test func applyingWaveformInterfaceSettingsPersistsThemAndLogsTheDisplayContract() throws {
        let suiteName = "ContentViewModelTests.waveformSettings.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let recorder = AutomationEventRecorder()
        let store = EditorInterfaceSettingsStore(defaults: defaults)
        let model = ContentViewModel(
            previewMode: false,
            editorInterfaceSettingsStore: store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let updated = model.editorInterfaceSettings
            .steppingWaveformFloor(0.3)
            .steppingWaveformHeightScale(0.4)

        model.applyEditorInterfaceSettings(updated)

        let reloaded = ContentViewModel(
            previewMode: false,
            editorInterfaceSettings: store.load(),
            editorInterfaceSettingsStore: store
        )
        let event = try #require(recorder.events.last(where: { $0.0 == "editor_settings_updated" }))

        #expect(abs(model.editorInterfaceSettings.waveformFloor - updated.waveformFloor) < 0.0001)
        #expect(abs(model.editorInterfaceSettings.waveformHeightScale - 1.4) < 0.0001)
        #expect(abs(reloaded.editorInterfaceSettings.waveformFloor - updated.waveformFloor) < 0.0001)
        #expect(abs(reloaded.editorInterfaceSettings.waveformHeightScale - 1.4) < 0.0001)
        #expect(event.1["waveform_floor_percent"] == .int(updated.waveformFloorPercent))
        #expect(event.1["waveform_height_percent"] == .int(140))
        #expect(model.statusMessage == AppUIStrings.settingsAppliedMessage)
    }

    @Test func voiceScriptRestartArchivesPreviousRecordingArtifact() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 250_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()
        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id] != nil)

        model.restartVoiceScriptRecordingFromSpecialArea()

        #expect(model.voiceScriptState.isActive)
        #expect(model.voiceInputSpeechSessionState?.segmentID == first.id)
        #expect(model.voiceScriptState.recordingArtifactsBySegmentID[first.id] == nil)
        #expect(model.voiceScriptState.archivedRecordingArtifactsBySegmentID[first.id]?.count == 1)
    }

    @Test func voiceScriptRecordingStopsAfterOneSecondWithoutSpeechAndRollsBack() async throws {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 2.0, text: "One")
        model.subtitles = [first]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        #expect(model.subtitles[0].text == "One")
        #expect(model.voiceInputSpeechSessionState?.transcript.isEmpty == true)

        try await Task.sleep(nanoseconds: 1_150_000_000)

        #expect(transcriber.stopCallCount == 1)
        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == "One")
        #expect(recorder.events.contains { event, _ in
            event == "voice_script_recording_auto_stopped"
        })
    }

    @Test func requestSRTExportLogsVoiceScriptRecordingPlanWhenArtifactsExist() async throws {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]
        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 220_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        model.requestSRTExport()

        let requestEvent = recorder.events.first { $0.0 == "srt_export_requested" }
        #expect(requestEvent?.1["voice_script_recording_count"] == .int(1))
        let planEvent = recorder.events.first { $0.0 == "voice_script_export_plan_ready" }
        #expect(planEvent?.1["recording_count"] == .int(1))
        #expect(planEvent?.1["base_name"] == .string("voice"))
        #expect(planEvent?.1["status"] == .string("ok"))
    }

    @Test func voiceInputSpeechSessionAppliesTranscriptToSelectedPlaceholderAndLogs() throws {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let placeholder = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 2.0,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        model.subtitles = [placeholder]
        model.selectedSubtitleID = placeholder.id

        model.presentVoiceInputSpeechSession(for: placeholder.id)

        #expect(model.voiceInputSpeechSessionState?.phase == .ready)
        #expect(model.voiceInputSpeechSessionState?.segmentID == placeholder.id)
        #expect(model.voiceInputSpeechSessionState?.currentSubtitleText == AppUIStrings.voiceInputPendingText)
        #expect(model.voiceInputSpeechSessionState?.presentsTranscriptInEditor == false)

        model.startVoiceInputSpeechSession()

        #expect(transcriber.startCallCount == 1)
        #expect(model.voiceInputSpeechSessionState?.phase == .requestingPermissions)
        #expect(model.voiceInputSpeechSessionState?.presentsTranscriptInEditor == false)
        #expect(model.voiceInputSpeechSessionState?.recordingStartedUptime != nil)
        #expect(model.voiceInputSpeechSessionState?.microphoneWaveformLevels.isEmpty == true)
        let emptyPresentationRevision = model.voiceInputSpeechSessionState?.transcriptPresentationRevision ?? 0
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        #expect(model.voiceInputSpeechSessionState?.presentsTranscriptInEditor == true)
        #expect(model.subtitles[0].text == AppUIStrings.voiceInputPendingText)
        transcriber.emit(.microphoneLevel(0.42, isSpeechActive: true))
        transcriber.emit(.transcript("Mock voice line"))

        #expect(model.voiceInputSpeechSessionState?.phase == .listening)
        #expect(model.voiceInputSpeechSessionState?.transcript == "Mock voice line")
        #expect((model.voiceInputSpeechSessionState?.transcriptPresentationRevision ?? 0) > emptyPresentationRevision)
        #expect(model.subtitles[0].text == AppUIStrings.voiceInputPendingText)
        #expect(model.voiceInputSpeechSessionState?.microphoneWaveformLevels.count == 1)
        #expect(abs(Double((model.voiceInputSpeechSessionState?.microphoneWaveformLevels.first ?? 0) - 0.42)) < 0.0001)
        #expect(model.voiceInputSpeechSessionState?.recordingQuality == .ok)
        transcriber.emit(.microphoneQuality(.clipping))
        #expect(model.voiceInputSpeechSessionState?.recordingQuality == .clipping)
        transcriber.emit(.microphoneQuality(.ok))
        #expect(model.voiceInputSpeechSessionState?.recordingQuality == .ok)
        #expect(
            VoiceInputMicrophoneWaveformPolicy.elapsedText(startedUptime: 10, currentUptime: 75) == "01:05"
        )

        model.stopVoiceInputSpeechSession()

        #expect(transcriber.stopCallCount == 1)
        #expect(model.voiceInputSpeechSessionState?.phase == .finalizing)
        transcriber.emit(.finalTranscript("Mock voice line", sourceLabel: "Apple Speech Legacy (ko-KR)"))

        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == "Mock voice line")
        #expect(model.subtitles[0].source == VoiceInputPlaceholderPolicy.recognizedTranscriptSource)
        #expect(model.statusMessage == AppUIStrings.voiceInputSpeechAppliedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_transcription_started"
                && fields["segment_id"] == .string(placeholder.id.uuidString)
                && fields["status"] == .string("started")
        })
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_transcription_stopped"
                && fields["segment_id"] == .string(placeholder.id.uuidString)
                && fields["status"] == .string("stopping")
        })
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_transcription_applied"
                && fields["segment_id"] == .string(placeholder.id.uuidString)
                && fields["text_length"] == .int("Mock voice line".count)
                && fields["source"] == .string("Apple Speech Legacy (ko-KR)")
                && fields["status"] == .string("ok")
        })
    }

    @Test func voiceInputSpeechFailureKeepsPlaceholderAndLogs() {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let placeholder = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 2.0,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        model.subtitles = [placeholder]
        model.selectedSubtitleID = placeholder.id

        model.presentVoiceInputSpeechSession(for: placeholder.id)
        model.startVoiceInputSpeechSession()
        transcriber.emit(.failed(.microphonePermissionDenied))

        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == AppUIStrings.voiceInputPendingText)
        #expect(model.voiceScriptState.isActive == false)
        #expect(model.statusMessage == AppUIStrings.voiceInputSpeechFailureMessage(.microphonePermissionDenied))
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_transcription_failed"
                && fields["segment_id"] == .string(placeholder.id.uuidString)
                && fields["reason"] == .string("microphonePermissionDenied")
                && fields["status"] == .string("error")
        })
    }

    @Test func voiceInputSpeechButtonRetapCancelsAndRestoresOriginalText() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let placeholder = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 2.0,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        model.subtitles = [placeholder]
        model.selectedSubtitleID = placeholder.id

        model.startVoiceScriptAuthoring(preferredSegmentID: placeholder.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.transcript("First take"))

        #expect(model.voiceInputSpeechSessionState?.phase == .listening)
        #expect(model.voiceInputSpeechSessionState?.transcript == "First take")
        #expect(model.subtitles[0].text == AppUIStrings.voiceInputPendingText)

        model.toggleVoiceScriptRecording()

        #expect(transcriber.cancelCallCount == 1)
        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == AppUIStrings.voiceInputPendingText)
        #expect(model.voiceScriptState.isActive == false)
        #expect(model.canUndoSubtitleEdit == false)
    }

    @Test func voiceInputSpeechLateFailureDoesNotOverrideCommittedTranscript() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let placeholder = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 2.0,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        model.subtitles = [placeholder]
        model.selectedSubtitleID = placeholder.id

        model.presentVoiceInputSpeechSession(for: placeholder.id)
        model.startVoiceInputSpeechSession()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.transcript("Recognized line"))

        transcriber.emit(.finalTranscript(
            "Recognized line",
            sourceLabel: "Apple Speech Legacy (ko-KR)"
        ))
        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == "Recognized line")

        transcriber.emit(.failed(.noSpeechDetected))

        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == "Recognized line")
    }

    @Test func voiceInputSpeechPartialAutoCommitsOnceAfterOneSecondInactivity() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Original")
        model.subtitles = [segment]
        model.startVoiceScriptAuthoring(preferredSegmentID: segment.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 650_000_000)
        transcriber.emit(.microphoneLevel(0.02, isSpeechActive: false))
        transcriber.emit(.transcript("Immediate subtitle"))

        #expect(model.subtitles[0].text == "Original")
        #expect(model.canUndoSubtitleEdit == false)
        // Neither an inactive microphone sample nor a recognition callback
        // proves acoustic activity. Only active microphone VAD extends the
        // one-second deadline.
        try await Task.sleep(nanoseconds: 550_000_000)

        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == "Immediate subtitle")
        #expect(model.voiceScriptState.isActive == false)
        #expect(model.voiceScriptState.selectedSegmentID == nil)
        #expect(model.voiceScriptState.recordingSegmentID == nil)
        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[0].text == "Original")
    }

    @Test func voiceInputActiveMicrophoneLevelExtendsOneSecondInactivityDeadline() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Original")
        model.subtitles = [segment]
        model.startVoiceScriptAuthoring(preferredSegmentID: segment.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.transcript("Extended by speech"))

        try await Task.sleep(nanoseconds: 650_000_000)
        transcriber.emit(.microphoneLevel(0.42, isSpeechActive: true))
        try await Task.sleep(nanoseconds: 600_000_000)

        #expect(model.voiceInputSpeechSessionState != nil)
        #expect(model.subtitles[0].text == "Original")

        try await Task.sleep(nanoseconds: 600_000_000)

        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == "Extended by speech")
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func voiceInputSpeechEmptyInactivityRestoresOriginalAndExits() async throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Original")
        model.subtitles = [segment]
        model.startVoiceScriptAuthoring(preferredSegmentID: segment.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))

        #expect(model.voiceInputSpeechSessionState?.presentsTranscriptInEditor == true)
        #expect(model.subtitles[0].text == "Original")
        try await Task.sleep(nanoseconds: 1_150_000_000)

        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.subtitles[0].text == "Original")
        #expect(model.voiceScriptState.isActive == false)
        #expect(model.voiceScriptState.selectedSegmentID == nil)
        #expect(model.voiceScriptState.recordingSegmentID == nil)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.voiceInputSpeechFailureMessage(.noSpeechDetected))
    }

    @Test func voiceInputSpeechFinalCommitKeepsTimingAdjustedDuringRecognition() throws {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Original")
        model.subtitles = [segment]
        model.startVoiceScriptAuthoring(preferredSegmentID: segment.id)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.transcript("Adjusted subtitle"))

        model.updateSubtitleTimingFrames(
            for: segment.id,
            startFrame: 45,
            endFrame: 105
        )
        transcriber.emit(.finalTranscript(
            "Adjusted subtitle",
            sourceLabel: "Apple Speech Legacy (ko-KR)"
        ))

        let committed = try #require(model.subtitles.first(where: { $0.id == segment.id }))
        #expect(committed.text == "Adjusted subtitle")
        #expect(FrameClockSync.segmentFrameRange(
            for: committed,
            fps: model.videoState.normalizedFPS
        ) == 45...105)
        #expect(model.undoSubtitleEdit())
        let textUndone = try #require(model.subtitles.first(where: { $0.id == segment.id }))
        #expect(textUndone.text == "Original")
        #expect(FrameClockSync.segmentFrameRange(
            for: textUndone,
            fps: model.videoState.normalizedFPS
        ) == 45...105)
    }

    @Test func voiceInputSpeechIgnoresStaleCallbackFromCancelledSession() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "One")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Two")
        model.subtitles = [first, second]

        model.presentVoiceInputSpeechSession(for: first.id)
        model.startVoiceInputSpeechSession()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.cancelVoiceInputSpeechSession()

        model.presentVoiceInputSpeechSession(for: second.id)
        model.startVoiceInputSpeechSession()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.transcript("Stale first"), startCallIndex: 0)

        #expect(model.voiceInputSpeechSessionState?.segmentID == second.id)
        #expect(model.voiceInputSpeechSessionState?.transcript.isEmpty == true)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.text == "One")
        #expect(model.subtitles.first(where: { $0.id == second.id })?.text == "Two")
    }

    @Test func projectTransitionCancelsVoiceInputSpeechAndIgnoresLateCallback() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Original")
        model.subtitles = [segment]
        model.presentVoiceInputSpeechSession(for: segment.id)
        model.startVoiceInputSpeechSession()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        transcriber.emit(.transcript("Transient"))

        model.beginSpeechAnalysisProjectTransition(reason: "test_project_transition")
        transcriber.emit(.transcript("Late transcript"), startCallIndex: 0)

        #expect(transcriber.cancelCallCount == 1)
        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.voiceScriptState.isActive == false)
        #expect(model.subtitles[0].text == "Original")
    }

    @Test func presentingLiveVADCancelsActiveSegmentSpeechSession() {
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Original")
        model.subtitles = [segment]
        model.presentVoiceInputSpeechSession(for: segment.id)
        model.startVoiceInputSpeechSession()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))

        model.presentVoiceInputLiveVADSession()

        #expect(transcriber.cancelCallCount == 1)
        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.voiceInputLiveVADSessionState?.phase == .ready)
        #expect(model.subtitles[0].text == "Original")
    }

    @Test func stopVoiceScriptAuthoringClearsSpeechSessionAndStopsVoiceModeImmediately() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 0.2, text: "One")
        model.subtitles = [first]

        model.startVoiceScriptAuthoring(preferredSegmentID: first.id)
        model.presentVoiceInputSpeechSession(for: first.id)

        #expect(model.voiceScriptState.isActive)
        #expect(model.voiceInputSpeechSessionState != nil)

        model.stopVoiceScriptAuthoring()

        #expect(!model.voiceScriptState.isActive)
        #expect(model.voiceScriptState.selectedSegmentID == nil)
        #expect(model.voiceScriptState.recordingSegmentID == nil)
        #expect(model.voiceInputSpeechSessionState == nil)
        #expect(model.statusMessage == AppUIStrings.voiceScriptAuthoringStoppedMessage)
    }

    @Test func voiceInputVADTranscriptionsAppendGapOnlySubtitleSegmentsAndLog() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 0.8, text: "Existing")
        ]

        let insertedCount = model.applyVoiceInputVADTranscriptions(
            [
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 1.0, endTime: 2.0, detectorSource: "webrtc_vad"),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 1.1,
                            endTime: 1.9,
                            text: "Added by voice",
                            backend: .sfSpeechRecognizerOnDevice,
                            localeIdentifier: "ko-KR"
                        )
                    ]
                )
            ]
        )

        #expect(insertedCount == 1)
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[1].text == "Added by voice")
        #expect(model.subtitles[1].source == "Apple Speech Legacy (ko-KR)")
        #expect(model.selectedSubtitleID == model.subtitles[1].id)
        #expect(model.statusMessage == AppUIStrings.voiceInputVADSegmentsAppliedMessage(1))
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_vad_segments_applied"
                && fields["requested_segment_count"] == .int(1)
                && fields["mapped_segment_count"] == .int(1)
                && fields["inserted_segment_count"] == .int(1)
                && fields["rejected_overlap_count"] == .int(0)
                && fields["status"] == .string("ok")
        })
    }

    @Test func voiceInputVADTranscriptionsRejectOverlapsAndReportPartialInsert() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Existing")
        ]

        let insertedCount = model.applyVoiceInputVADTranscriptions(
            [
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 0.0, endTime: 0.8),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 0.0,
                            endTime: 0.7,
                            text: "Before",
                            backend: .speechTranscriber
                        )
                    ]
                ),
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 1.4, endTime: 2.4),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 1.4,
                            endTime: 2.3,
                            text: "Overlap",
                            backend: .speechTranscriber
                        )
                    ]
                )
            ]
        )

        #expect(insertedCount == 1)
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].text == "Before")
        #expect(model.subtitles[1].text == "Existing")
        #expect(model.statusMessage == AppUIStrings.voiceInputVADSegmentsAppliedMessage(1))
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_vad_segments_applied"
                && fields["requested_segment_count"] == .int(2)
                && fields["mapped_segment_count"] == .int(2)
                && fields["inserted_segment_count"] == .int(1)
                && fields["rejected_overlap_count"] == .int(1)
                && fields["status"] == .string("partial")
        })
    }

    @Test func voiceInputVADTranscriptionsFailWhenOnlyOverlapsRemain() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Existing")
        ]

        let insertedCount = model.applyVoiceInputVADTranscriptions(
            [
                VoiceInputVADTranscription(
                    segment: VoiceInputVADSegment(startTime: 1.2, endTime: 2.2),
                    chunks: [
                        AppleSpeechTranscriptionChunk(
                            startTime: 1.2,
                            endTime: 2.1,
                            text: "Blocked",
                            backend: .speechTranscriber
                        )
                    ]
                )
            ]
        )

        #expect(insertedCount == 0)
        #expect(model.subtitles.count == 1)
        #expect(model.statusMessage == AppUIStrings.voiceInputVADSegmentsUnavailableMessage)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_vad_segments_failed"
                && fields["requested_segment_count"] == .int(1)
                && fields["mapped_segment_count"] == .int(1)
                && fields["rejected_overlap_count"] == .int(1)
                && fields["reason"] == .string("overlap")
                && fields["status"] == .string("rejected")
        })
    }

    @Test func liveVoiceVADSessionAppliesDetectedSubtitlesAndLogs() {
        let recorder = AutomationEventRecorder()
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 0.8, text: "Existing")
        ]

        model.presentVoiceInputLiveVADSession()
        #expect(model.voiceInputLiveVADSessionState?.phase == .ready)

        model.startVoiceInputLiveVADSession()
        #expect(capturer.startCallCount == 1)
        #expect(model.voiceInputLiveVADSessionState?.phase == .requestingPermissions)

        capturer.emit(.listening(detectorLabel: "Mock VAD", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        capturer.emit(.progress(detectedSegmentCount: 2, elapsedTime: 3.4))
        capturer.emit(
            .completed(
                [
                    VoiceInputVADTranscription(
                        segment: VoiceInputVADSegment(startTime: 1.0, endTime: 1.9, detectorSource: "mock_vad"),
                        chunks: [
                            AppleSpeechTranscriptionChunk(
                                startTime: 1.0,
                                endTime: 1.9,
                                text: "First live voice line",
                                backend: .sfSpeechRecognizerOnDevice,
                                localeIdentifier: "ko-KR"
                            )
                        ]
                    ),
                    VoiceInputVADTranscription(
                        segment: VoiceInputVADSegment(startTime: 2.3, endTime: 3.1, detectorSource: "mock_vad"),
                        chunks: [
                            AppleSpeechTranscriptionChunk(
                                startTime: 2.3,
                                endTime: 3.1,
                                text: "Second live voice line",
                                backend: .sfSpeechRecognizerOnDevice,
                                localeIdentifier: "ko-KR"
                            )
                        ]
                    )
                ],
                detectorLabel: "Mock VAD",
                sourceLabel: "Apple Speech Legacy (ko-KR)"
            )
        )

        #expect(model.voiceInputLiveVADSessionState == nil)
        #expect(model.subtitles.count == 3)
        #expect(model.subtitles[1].text == "First live voice line")
        #expect(model.subtitles[2].text == "Second live voice line")
        #expect(model.statusMessage == AppUIStrings.voiceInputVADSegmentsAppliedMessage(2))
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_live_vad_started"
                && fields["status"] == .string("started")
        })
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_live_vad_applied"
                && fields["detector"] == .string("Mock VAD")
                && fields["detected_segment_count"] == .int(2)
                && fields["inserted_segment_count"] == .int(2)
                && fields["status"] == .string("ok")
        })
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_vad_segments_applied"
                && fields["inserted_segment_count"] == .int(2)
                && fields["status"] == .string("ok")
        })
    }

    @Test func liveVoiceVADFailureKeepsPanelAndLogs() {
        let recorder = AutomationEventRecorder()
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")

        model.presentVoiceInputLiveVADSession()
        model.startVoiceInputLiveVADSession()
        capturer.emit(.listening(detectorLabel: "Mock VAD", sourceLabel: "Apple Speech Legacy"))
        capturer.emit(.progress(detectedSegmentCount: 1, elapsedTime: 1.2))
        capturer.emit(.failed(.microphonePermissionDenied))

        #expect(model.voiceInputLiveVADSessionState?.phase == .failed)
        #expect(model.voiceInputLiveVADSessionState?.failure == .microphonePermissionDenied)
        #expect(model.voiceInputLiveVADSessionState?.detectedSegmentCount == 1)
        #expect(model.statusMessage == AppUIStrings.voiceInputLiveVADFailureMessage(.microphonePermissionDenied))
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_live_vad_failed"
                && fields["reason"] == .string("microphonePermissionDenied")
                && fields["status"] == .string("error")
        })
    }

    @Test func cancelLiveVoiceVADReadyPanelDismissesWithoutCancelledStatus() {
        let recorder = AutomationEventRecorder()
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")
        model.statusMessage = "Existing status"
        // `ContentViewModel.init` emits the "editor_settings_startup_loaded"
        // diagnostic (build 328); the pin is that present+cancel of a VAD-ready
        // panel adds no event of its own.
        let startupEvents = recorder.events.map(\.0)
        #expect(startupEvents == ["editor_settings_startup_loaded"])

        model.presentVoiceInputLiveVADSession()
        model.cancelVoiceInputLiveVADSession()

        #expect(capturer.cancelCallCount == 1)
        #expect(model.voiceInputLiveVADSessionState == nil)
        #expect(model.statusMessage == "Existing status")
        #expect(recorder.events.map(\.0) == startupEvents)
    }

    @Test func cancelLiveVoiceVADListeningSessionClearsStateAndLogsCancellation() {
        let recorder = AutomationEventRecorder()
        let capturer = VoiceInputLiveVADCapturerProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceInputLiveVADCapturer: capturer,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")

        model.presentVoiceInputLiveVADSession()
        model.startVoiceInputLiveVADSession()
        capturer.emit(.listening(detectorLabel: "Mock VAD", sourceLabel: "Apple Speech Legacy"))
        capturer.emit(.progress(detectedSegmentCount: 2, elapsedTime: 1.6))

        model.cancelVoiceInputLiveVADSession()

        #expect(capturer.cancelCallCount == 1)
        #expect(model.voiceInputLiveVADSessionState == nil)
        #expect(model.statusMessage == AppUIStrings.voiceInputLiveVADCancelledMessage)
        #expect(recorder.events.contains { event, fields in
            event == "voice_input_live_vad_cancelled"
                && fields["detected_segment_count"] == .int(2)
                && fields["status"] == .string("cancelled")
        })
    }

}

private actor SharedClipAudioCacheCreationCounter {
    private var currentValue = 0

    func increment() -> Int {
        currentValue += 1
        return currentValue
    }

    func value() -> Int {
        currentValue
    }
}

private func makeSharedClipAudioCache(
    root: URL,
    name: String
) throws -> WhisperRecognitionSharedClipAudioCache {
    let rawURL = root.appendingPathComponent("\(name)-raw.caf")
    let processedURL = root.appendingPathComponent("\(name)-processed.caf")
    try writeSilentSharedClipAudioCAF(to: rawURL)
    try writeSilentSharedClipAudioCAF(to: processedURL)
    return WhisperRecognitionSharedClipAudioCache(
        audioResult: WhisperRecognitionAudioExtractionResult(
            sourceMediaURL: root.appendingPathComponent("\(name).mp4"),
            rawAudioURL: rawURL,
            audioURL: processedURL,
            sourceStartTime: 0,
            requestedDuration: 1,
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
        elapsed: 0.01
    )
}

private func writeSilentSharedClipAudioCAF(to url: URL) throws {
    let format = try #require(
        AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16_000,
            channels: 1,
            interleaved: false
        )
    )
    let file = try AVAudioFile(
        forWriting: url,
        settings: format.settings,
        commonFormat: .pcmFormatFloat32,
        interleaved: false
    )
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_600))
    buffer.frameLength = 1_600
    try file.write(from: buffer)
}
