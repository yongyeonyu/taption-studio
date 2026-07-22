import AVFoundation
import Foundation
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
        model.loadFCPXMLProject(from: fcpxmlURL)

        // Timeline + subtitles are installed synchronously (the multisource
        // composition rebuild that follows is async and not required here).
        #expect(model.nleTimelineClips.count == 2)
        #expect(model.nleTimelineClips.first?.timelineStartFrame == 0)
        #expect(model.nleTimelineClips.last?.timelineStartFrame == 30)
        #expect(model.videoState.totalFrames == 60)
        #expect(abs(model.videoState.fps - 30) < 0.01)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "hi")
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
            AISSProjectMarker(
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
            environment: env, styleSettings: SubtitleStyleSettings(), markers: markers
        )

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.loadFCPXMLProject(from: fcpxmlURL)

        #expect(model.nleTimelineClips.count == 2)
        // Selected clip + playhead restored from the sidecar.
        #expect(model.selectedNLEClipID == "fcpxml_clip_1")
        #expect(model.videoState.currentFrame == 45)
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
    }

    // MARK: - rev430 atomic D: project-bundled waveform restore on open

    /// A valid bundled waveform is restored directly into the presentation with
    /// ZERO extraction — the injected loader (which stands in for the extractor)
    /// is never invoked.
    @Test func projectOpenRestoresBundledWaveformWithZeroExtraction() throws {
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
        #expect(model.waveformPeaks == bundledPeaks)
        if case .loaded = model.waveformLoadState {} else {
            Issue.record("expected loaded waveform state after bundle restore")
        }
    }

    /// A corrupt bundle fails closed: the normal extraction path runs (the
    /// injected loader IS invoked once).
    @Test func projectOpenWithCorruptBundleFallsBackToExtraction() throws {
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
