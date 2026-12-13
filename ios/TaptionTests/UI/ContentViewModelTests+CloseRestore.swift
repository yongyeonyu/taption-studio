import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner directive: closing the video or closing the subtitles must be
/// reversible. These tests pin the round trip *field by field* — a partial
/// restore (some state back, some silently dropped) is the failure mode this
/// repository has already produced once with the waveform disk cache, so every
/// property the close path clears has an assertion here rather than a spot
/// check on a couple of representative fields.
@Suite(.serialized)
@MainActor
struct ContentViewModelCloseRestoreTests {
    init() {
        if let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
    }

    // MARK: - Fixtures

    private func loadedVideoModel(
        recorder: AutomationEventRecorder? = nil
    ) -> ContentViewModel {
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder?.append(event, fields: fields)
        })
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/close-restore-source.mov")
        model.videoState = VideoPresentationState(
            currentTime: 10,
            duration: 20,
            currentFrame: 300,
            totalFrames: 600,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720),
            sourceName: "close-restore-source.mov"
        )
        model.waveformPeaks = [0.25, 0.5, 0.75, 0.5, 0.25]
        model.waveformCache = WaveformLowResolutionCache.build(
            peaks: model.waveformPeaks,
            duration: 20,
            fps: 30,
            sourceID: "close-restore-source.mov"
        )
        model.waveformLoadState = .loaded(requestID: UUID(), peakCount: 5, cacheLevelCount: 1)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 1, end: 2),
            WaveformSpeechRange(start: 5, end: 7)
        ]
        model.waveformVADProjectAssetResolvedCacheKey = "vad:video-close-restore"
        let transcriptAnalysis = SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: UUID(),
            wordTimings: [],
            vadSpeechRanges: [],
            vadStatus: "unavailable",
            subtitleCues: [],
            canonicalFPS: 30,
            totalCanonicalFrames: 600,
            sourceFrameMaps: [],
            provenances: [.legacyUnknown]
        )
        model.transcriptStore.replace(
            analysis: transcriptAnalysis,
            provenances: [.legacyUnknown]
        )
        model.timelineMarkers = TimelineMarkerStore(
            markers: [
                TimelineMarker(id: "marker-a", frame: 60, label: "chapter one"),
                TimelineMarker(id: "marker-b", frame: 240, label: "chapter two")
            ]
        )
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: .fileURL(URL(fileURLWithPath: "/tmp/close-restore-runtime.mov")),
            waveformSourceID: "close-restore-source.mov",
            waveformCacheKey: "runtime-override:close-restore-source.mov"
        )
        model.nleRuntimeAssetByClipID = [
            "clip-a": AVURLAsset(url: URL(fileURLWithPath: "/tmp/close-restore-source.mov"))
        ]
        model.nleClipSourceKeyByID = ["clip-a": "source-key-a"]
        model.nleResolvedSourceURLByKey = [
            "source-key-a": URL(fileURLWithPath: "/tmp/close-restore-source.mov")
        ]
        return model
    }

    private func loadedSubtitleModel(
        recorder: AutomationEventRecorder? = nil
    ) -> ContentViewModel {
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder?.append(event, fields: fields)
        })
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1, end: 3, text: "First"),
            SubtitleSegment(index: 2, start: 4, end: 6, text: "Second"),
            SubtitleSegment(index: 3, start: 7, end: 9, text: "Third")
        ]
        model.selectedSubtitleID = model.subtitles[1].id
        model.selectedSrtURL = URL(fileURLWithPath: "/tmp/close-restore.srt")
        model.loadedAISSProjectURL = URL(fileURLWithPath: "/tmp/close-restore.aissproj")
        model.projectEditableFinalTrackURL = URL(fileURLWithPath: "/tmp/close-restore-final.srt")
        model.waveformVADProjectAssetResolvedCacheKey = "vad:subtitle-close-restore"
        let transcriptAnalysis = SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: UUID(),
            wordTimings: [],
            vadSpeechRanges: [],
            vadStatus: "unavailable",
            subtitleCues: model.subtitles,
            canonicalFPS: 30,
            totalCanonicalFrames: 300,
            sourceFrameMaps: [],
            provenances: [.legacyUnknown]
        )
        model.transcriptStore.replace(
            analysis: transcriptAnalysis,
            provenances: [.legacyUnknown]
        )
        return model
    }

    // MARK: - Video close is reversible

    @Test func closingVideoArmsARestorePointAndEnablesUndo() {
        let recorder = AutomationEventRecorder()
        let model = loadedVideoModel(recorder: recorder)
        let proofTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        model.whisperProgressiveProofTask = proofTask

        model.closeCurrentVideo()

        #expect(proofTask.isCancelled)
        #expect(model.whisperProgressiveProofTask == nil)
        #expect(model.canRestoreClosedEditorSession == true)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(model.subtitleUndoCount == 1)
        #expect(model.subtitleRedoCount == 0)
        #expect(model.closedEditorRestorePoints.map(\.kind) == [.video])
        #expect(recorder.events.contains { event, fields in
            event == "editor_close_restore_point_armed"
                && fields["kind"] == .string("video")
                && fields["captured_waveform_peaks"] == .int(5)
                && fields["captured_waveform_speech_ranges"] == .int(2)
                && fields["captured_markers"] == .int(2)
                && fields["captured_nle_runtime_assets"] == .int(1)
        })
    }

    @Test func undoAfterVideoCloseRestoresEveryClearedField() {
        let recorder = AutomationEventRecorder()
        let model = loadedVideoModel(recorder: recorder)
        let videoURL = model.selectedVideoURL
        let videoState = model.videoState
        let peaks = model.waveformPeaks
        let cache = model.waveformCache
        let loadState = model.waveformLoadState
        let speechRanges = model.waveformSpeechRanges
        let markers = model.timelineMarkers
        let cutBoundaries = model.timelineCutBoundaryCandidates
        let runtimeOverrides = model.loadedMediaRuntimeOverrides
        let runtimeAssets = model.nleRuntimeAssetByClipID
        let clipSourceKeys = model.nleClipSourceKeyByID
        let resolvedSourceURLs = model.nleResolvedSourceURLByKey
        let vadCacheKey = model.waveformVADProjectAssetResolvedCacheKey
        let transcriptSnapshot = model.transcriptStore.snapshot

        model.closeCurrentVideo()
        #expect(model.waveformPeaks.isEmpty)
        #expect(model.videoState == .empty)
        #expect(model.waveformVADProjectAssetResolvedCacheKey == nil)
        #expect(model.transcriptStore.snapshot.provenances.isEmpty)
        #expect(model.transcriptStore.snapshot.analysis == nil)

        let restored = model.undoSubtitleEdit()

        #expect(restored == true)
        #expect(model.selectedVideoURL == videoURL)
        #expect(model.isVideoLoaded == true)
        #expect(model.videoState == videoState)
        // Every count, not just "non-empty": a truncated restore is the exact
        // failure this suite exists to catch.
        #expect(model.waveformPeaks == peaks)
        #expect(model.waveformCache == cache)
        #expect(model.waveformLoadState == loadState)
        #expect(model.waveformSpeechRanges == speechRanges)
        #expect(model.timelineMarkers == markers)
        #expect(model.timelineMarkers.markers.count == 2)
        #expect(model.timelineCutBoundaryCandidates == cutBoundaries)
        #expect(model.loadedMediaRuntimeOverrides?.waveformSourceID == runtimeOverrides?.waveformSourceID)
        #expect(model.loadedMediaRuntimeOverrides?.waveformCacheKey == runtimeOverrides?.waveformCacheKey)
        #expect(model.nleRuntimeAssetByClipID.keys.sorted() == runtimeAssets.keys.sorted())
        #expect(model.nleClipSourceKeyByID == clipSourceKeys)
        #expect(model.nleResolvedSourceURLByKey == resolvedSourceURLs)
        #expect(model.waveformVADProjectAssetResolvedCacheKey == vadCacheKey)
        #expect(model.transcriptStore.snapshot.provenances == transcriptSnapshot.provenances)
        #expect(model.transcriptStore.snapshot.analysis == transcriptSnapshot.analysis)
        #expect(model.statusMessage == AppUIStrings.videoCloseUndoneMessage)
        #expect(model.canRestoreClosedEditorSession == false)
        #expect(recorder.events.contains { event, fields in
            event == "editor_close_restore_applied"
                && fields["kind"] == .string("video")
                && fields["restored_waveform_peaks"] == .int(5)
                && fields["restored_markers"] == .int(2)
        })
    }

    // MARK: - Subtitle close is reversible

    @Test func undoAfterSubtitleCloseRestoresEveryClearedField() {
        let recorder = AutomationEventRecorder()
        let model = loadedSubtitleModel(recorder: recorder)
        let subtitles = model.subtitles
        let selectedSubtitleID = model.selectedSubtitleID
        let srtURL = model.selectedSrtURL
        let projectURL = model.loadedAISSProjectURL
        let finalTrackURL = model.projectEditableFinalTrackURL
        let vadCacheKey = model.waveformVADProjectAssetResolvedCacheKey
        let transcriptSnapshot = model.transcriptStore.snapshot
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/close-restore-source.mov")

        model.closeCurrentSubtitlesForRegeneration()
        #expect(model.subtitles.isEmpty)
        #expect(model.selectedSrtURL == nil)
        #expect(model.loadedAISSProjectURL == projectURL)
        #expect(model.projectEditableFinalTrackURL == finalTrackURL)
        #expect(model.waveformVADProjectAssetResolvedCacheKey == nil)
        #expect(model.transcriptStore.snapshot.provenances.isEmpty)
        #expect(model.transcriptStore.snapshot.analysis == nil)
        #expect(ContentViewModel.editorHomeExitSaveDecision(
            isVideoLoaded: model.isVideoLoaded,
            hasSavedProject: model.loadedAISSProjectURL != nil
        ) == .saveExistingProject)
        #expect(model.canUndoSubtitleEdit == true)

        let restored = model.undoSubtitleEdit()

        #expect(restored == true)
        #expect(model.subtitles == subtitles)
        #expect(model.subtitles.count == 3)
        #expect(model.selectedSubtitleID == selectedSubtitleID)
        #expect(model.selectedSrtURL == srtURL)
        #expect(model.loadedAISSProjectURL == projectURL)
        #expect(model.projectEditableFinalTrackURL == finalTrackURL)
        #expect(model.waveformVADProjectAssetResolvedCacheKey == vadCacheKey)
        #expect(model.transcriptStore.snapshot.provenances == transcriptSnapshot.provenances)
        #expect(model.transcriptStore.snapshot.analysis == transcriptSnapshot.analysis)
        #expect(model.statusMessage == AppUIStrings.subtitleCloseUndoneMessage)
        #expect(model.canRestoreClosedEditorSession == false)
        #expect(recorder.events.contains { event, fields in
            event == "editor_close_restore_applied"
                && fields["kind"] == .string("subtitles")
                && fields["restored_subtitles"] == .int(3)
        })
    }

    @Test func subtitleCloseRestoreBringsBackTheEditHistoryTheCloseWiped() {
        let model = loadedSubtitleModel()
        let before = model.subtitles
        var edited = model.subtitles
        edited[0] = edited[0].updatingText("First edited")
        model.subtitles = edited
        model.registerSubtitleEdit(before: before, changedSegmentIDs: [edited[0].id])
        #expect(model.subtitleEditHistory.undoCount == 1)

        model.closeCurrentSubtitlesForRegeneration()
        // The close wipes the per-edit stack; the snapshot is what carries it.
        #expect(model.subtitleEditHistory.undoCount == 0)

        #expect(model.undoSubtitleEdit() == true)
        #expect(model.subtitleEditHistory.undoCount == 1)
        #expect(model.subtitles.first?.text == "First edited")

        // And the recovered stack still works: the next undo is the edit.
        #expect(model.undoSubtitleEdit() == true)
        #expect(model.subtitles == before)
    }

    /// TYPFX1212: the jamo typing effect keys on the rows the close removes.
    /// A save while the subtitles are closed moves the saved baseline, so the
    /// restore has to bring back the close-time baseline too, or an unsaved
    /// toggle reads as saved and never reaches the package.
    @Test func subtitleCloseRestoreBringsBackTheUnsavedTypingEffect() {
        let model = loadedSubtitleModel()
        model.resetSubtitleSaveBaseline()
        let lineID = model.subtitles[0].id
        model.setSubtitleTypingEffect(true, for: lineID)
        #expect(model.hasUnsavedSubtitleTypingEffectChanges)
        let typingAtClose = model.subtitleTypingEffect

        model.closeCurrentSubtitlesForRegeneration()
        // A save in the gap rebaselines everything to the closed state.
        model.resetSubtitleSaveBaseline()
        model.subtitleTypingEffect = .empty
        model.refreshSubtitleTypingEffectUnsavedChanges(scheduleAutosave: false)

        #expect(model.undoSubtitleEdit() == true)
        #expect(model.subtitleTypingEffect == typingAtClose)
        #expect(model.isSubtitleTypingEffectEnabled(for: lineID))
        #expect(model.hasUnsavedSubtitleTypingEffectChanges)
    }

    /// EMPHDS1213: emphasis comes back with the rows it keys on, like the
    /// typing effect.
    @Test func subtitleCloseRestoreBringsBackUnsavedEmphasis() throws {
        let model = loadedSubtitleModel()
        model.resetSubtitleSaveBaseline()
        let line = model.subtitles[0]
        let phrase = try #require(line.text.split(separator: " ").first.map(String.init))
        let span = try #require(SubtitleEmphasisSpan(line: 0, phrase: phrase, style: .bold))
        #expect(model.addSubtitleEmphasis([(line.id, span)]) == 1)
        let emphasisAtClose = model.subtitleEmphasis

        model.closeCurrentSubtitlesForRegeneration()
        model.resetSubtitleSaveBaseline()
        model.subtitleEmphasis = .empty
        model.refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: false)

        #expect(model.undoSubtitleEdit() == true)
        #expect(model.subtitleEmphasis == emphasisAtClose)
        #expect(model.hasUnsavedSubtitleEmphasisChanges)
    }

    // MARK: - Bounds and safety

    /// Owner (round 2): one snapshot per kind. Closing the video and then the
    /// subtitles takes two undos to unwind, newest first.
    @Test func closingBothSurfacesTakesTwoUndosToUnwind() {
        let model = loadedVideoModel()
        model.subtitles = [SubtitleSegment(index: 1, start: 1, end: 3, text: "Only")]
        let subtitles = model.subtitles
        let peaks = model.waveformPeaks

        model.closeCurrentVideo()
        #expect(model.closedEditorRestorePoints.map(\.kind) == [.video])
        model.closeCurrentSubtitlesForRegeneration()
        // Both slots live, newest first.
        #expect(model.closedEditorRestorePoints.map(\.kind) == [.subtitles, .video])

        #expect(model.undoSubtitleEdit() == true)
        #expect(model.subtitles == subtitles)
        #expect(model.isVideoLoaded == false)
        #expect(model.canRestoreClosedEditorSession == true)

        #expect(model.undoSubtitleEdit() == true)
        #expect(model.isVideoLoaded == true)
        #expect(model.waveformPeaks == peaks)
        #expect(model.canRestoreClosedEditorSession == false)
    }

    /// At most one snapshot per kind, so the retained set can never exceed two
    /// however many times a surface is closed and reopened.
    @Test func closingTheSameSurfaceTwiceKeepsOneSlotPerKind() {
        let model = loadedVideoModel()
        model.subtitles = [SubtitleSegment(index: 1, start: 1, end: 3, text: "Only")]

        model.closeCurrentVideo()
        model.closeCurrentSubtitlesForRegeneration()
        // Restore then re-close the subtitles: the second subtitle snapshot
        // must replace the first, not add a third slot.
        #expect(model.undoSubtitleEdit() == true)
        model.closeCurrentSubtitlesForRegeneration()

        #expect(model.closedEditorRestorePoints.count == 2)
        #expect(Set(model.closedEditorRestorePoints.map(\.kind)).count == 2)
    }

    /// A snapshot whose surface the user refilled is refused but retained, and
    /// the scan falls through to the next one — so the video is still
    /// reachable after the subtitles were regenerated.
    @Test func refusedSnapshotDoesNotBlockTheOneBehindIt() {
        let recorder = AutomationEventRecorder()
        let model = loadedVideoModel(recorder: recorder)
        model.subtitles = [SubtitleSegment(index: 1, start: 1, end: 3, text: "Only")]

        model.closeCurrentVideo()
        model.closeCurrentSubtitlesForRegeneration()
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 2, text: "Regenerated")]

        #expect(model.undoSubtitleEdit() == true)
        // The subtitle snapshot was refused (D-1) and the video restored.
        #expect(model.subtitles.first?.text == "Regenerated")
        #expect(model.isVideoLoaded == true)
        #expect(recorder.events.contains { event, fields in
            event == "editor_close_restore_refused"
                && fields["kind"] == .string("subtitles")
        })
    }

    @Test func restoreIsRefusedWhenTheSurfaceIsNoLongerEmpty() {
        let recorder = AutomationEventRecorder()
        let model = loadedSubtitleModel(recorder: recorder)

        model.closeCurrentSubtitlesForRegeneration()
        // The user regenerated instead of undoing: the snapshot must not
        // overwrite the new content.
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 2, text: "Regenerated")]

        #expect(model.undoSubtitleEdit() == false)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Regenerated")
        #expect(recorder.events.contains { event, fields in
            event == "editor_close_restore_refused"
                && fields["kind"] == .string("subtitles")
        })
    }

    @Test func exitingTheEditorSessionDropsTheRestorePoint() {
        let recorder = AutomationEventRecorder()
        let model = loadedVideoModel(recorder: recorder)

        model.closeCurrentVideo()
        #expect(model.canRestoreClosedEditorSession == true)
        let proofTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        model.whisperProgressiveProofTask = proofTask

        model.exitEditorSession()

        #expect(proofTask.isCancelled)
        #expect(model.whisperProgressiveProofTask == nil)
        #expect(model.canRestoreClosedEditorSession == false)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(recorder.events.contains { event, fields in
            event == "editor_close_restore_point_discarded"
                && fields["reason"] == .string("exit_editor_session")
        })
    }

    @Test func closingAnEmptySurfaceArmsNothing() {
        let model = ContentViewModel(previewMode: false)

        model.closeCurrentSubtitlesForRegeneration()

        #expect(model.canRestoreClosedEditorSession == false)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.subtitlesClosedMessage)
    }

    @Test func closingSubtitlesCancelsProofBeforeItCanRepublish() async throws {
        let model = loadedSubtitleModel()
        model.whisperProgressiveRecognizingSegmentIDs = [UUID()]
        model.whisperProgressivePlaceholderSegmentIDs = [UUID()]
        model.whisperLowConfidenceSegmentIDs = [UUID()]
        let proofTask = Task { @MainActor [weak model] in
            do {
                try await Task.sleep(nanoseconds: 50_000_000)
            } catch {
                return
            }
            model?.subtitles = [
                SubtitleSegment(
                    index: 1,
                    start: 0,
                    end: 1,
                    text: "stale proof callback"
                )
            ]
        }
        model.whisperProgressiveProofTask = proofTask

        model.closeCurrentSubtitlesForRegeneration()
        try await Task.sleep(nanoseconds: 100_000_000)

        #expect(proofTask.isCancelled)
        #expect(model.whisperProgressiveProofTask == nil)
        #expect(model.subtitles.isEmpty)
        #expect(model.whisperProgressiveRecognizingSegmentIDs.isEmpty)
        #expect(model.whisperProgressivePlaceholderSegmentIDs.isEmpty)
        #expect(model.whisperLowConfidenceSegmentIDs.isEmpty)
    }
}
