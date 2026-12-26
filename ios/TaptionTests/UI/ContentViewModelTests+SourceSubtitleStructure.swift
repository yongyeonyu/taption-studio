import Foundation
import Combine
import Testing
import TaptionSpeechRuntimeKit
@testable import Taption

/// Source-subtitle structure (소스 도메인 자막 2단계) — 표시 전환 + 편집
/// write-back + undo. The timeline caption lane of a new-structure project is a
/// pure projection of raw source captions + the user's overlay + the clip
/// in/out list; every edit funnels through `registerSubtitleEdit` /
/// `registerNLETimelineEdit` into source-frame overlay revisions. These tests
/// pin the owner-visible values: a lengthened clip re-reveals the original
/// caption, an edit survives trim + re-extend, split/merge/delete/insert round
/// trip through the overlay, undo restores the exact pre-edit projection, and
/// legacy projects never enter any of these paths.
@MainActor
struct ContentViewModelSourceSubtitleStructureTests {
    @Test func keyboardSilenceMergeWritesOneSourceTransactionAndSurvivesReprojectionUndoRedo() throws {
        for target in [SubtitleSegmentMergeProposal.Target.previous, .next] {
            let first = NLESourceSubtitleEntry(startFrame: 0, endFrame: 30, text: "Keep first", origin: .importedFile)
            let second = NLESourceSubtitleEntry(startFrame: 60, endFrame: 90, text: "Keep second", origin: .importedFile)
            let model = try Self.makeModel(clips: [Self.clip(timeline: 0..<120, source: 0..<120)], entries: [first, second])
            model.videoState = VideoPresentationState(currentTime: 1.5, duration: 4, currentFrame: 45, totalFrames: 120, fps: Self.fps, resolution: .zero, sourceName: "source-silence.mov")
            let before = model.subtitles
            let gap = try #require(model.timelineSubtitles.first { $0.isGap && Self.frameRange(of: $0) == 30..<60 })
            let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: model.timelineSubtitles, segmentID: gap.id, target: target, fps: Self.fps, totalFrames: 120
            ))
            let probe = CanonicalTransactionProbe(model: model)
            model.mergeSubtitleSegments(proposal)
            Self.expectCanonicalTransactionCounts(model, probe: probe, revisions: 1, undoEntries: 1, saveRequests: 1)
            let after = model.subtitles
            #expect(after.map(\.text) == before.map(\.text))
            #expect(after.map(\.id) == before.map(\.id))
            #expect(after.map(Self.frameRange) == (target == .previous ? [0..<60, 60..<90] : [0..<30, 30..<90]))
            #expect(!model.normalizedSourceSubtitleOverlays.isEmpty)
            #expect(model.reprojectSourceSubtitles(reason: "keyboard_silence_reopen_projection"))
            #expect(model.subtitles == after)
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == before)
            #expect(model.normalizedSourceSubtitleOverlays.isEmpty)
            #expect(model.redoSubtitleEdit())
            #expect(model.subtitles == after)
        }
    }

    @Test func keyboardSplitSilencesMergePersistsAsSilenceThroughSourceProjectionAndFrameSidecar() throws {
        let first = NLESourceSubtitleEntry(startFrame: 0, endFrame: 30, text: "Keep first", origin: .importedFile)
        let second = NLESourceSubtitleEntry(startFrame: 90, endFrame: 120, text: "Keep second", origin: .importedFile)
        let model = try Self.makeModel(clips: [Self.clip(timeline: 0..<120, source: 0..<120)], entries: [first, second])
        model.videoState = VideoPresentationState(currentTime: 1.5, duration: 4, currentFrame: 45, totalFrames: 120, fps: Self.fps, resolution: .zero, sourceName: "split-source-silence.mov")
        let gap = try #require(model.timelineSubtitles.first { $0.isGap && Self.frameRange(of: $0) == 30..<90 })
        model.splitSilenceSegment(gap, splitFrame: 60)
        let before = model.subtitles
        let left = try #require(model.timelineSubtitles.first { $0.isGap && Self.frameRange(of: $0) == 30..<60 })
        let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: model.timelineSubtitles, segmentID: left.id, target: .next, fps: Self.fps, totalFrames: 120
        ))
        let probe = CanonicalTransactionProbe(model: model)
        model.mergeSubtitleSegments(proposal)
        Self.expectCanonicalTransactionCounts(model, probe: probe, revisions: 1, undoEntries: 1, saveRequests: 1)
        let after = model.subtitles
        let merged = try #require(after.first { $0.id == left.id })
        #expect(merged.isGap && merged.text.isEmpty)
        #expect(Self.frameRange(of: merged) == 30..<90)
        #expect(model.reprojectSourceSubtitles(reason: "keyboard_silence_sidecar_projection", preservingGapSegments: after.filter(\.isGap)))
        #expect(model.subtitles == after)
        let records = ContentViewModel.timelineSubtitleFrameRecords(from: after, fps: Self.fps)
        #expect(TimelineFrameSidecarIndexBuilder.subtitleSegments(from: records, fps: Self.fps) == after)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles == after)
    }

    @Test func replacingImportedDocumentCannotRestorePreviousSourceCaptionsAfterSave() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("subtitle-reimport-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let identifier = "11111111-1111-4111-8111-111111111111/L0/001"
        for clipCount in [1, 2] {
            let model = ContentViewModel()
            let clips = (0..<clipCount).map { index in
                makeNLEPhotoClip(id: "clip_\(index)", order: index, identifier: identifier,
                    startFrame: index * 900 / clipCount, endFrame: (index + 1) * 900 / clipCount,
                    sourceStartFrame: index * 900 / clipCount, sourceEndFrame: (index + 1) * 900 / clipCount,
                    sourceMediaFrameCount: 900)
            }
            model.selectedPhotoLibraryVideoIdentifier = identifier
            model.nleTimelinePrimaryFPS = 30
            model.nleTimelineClips = clips
            model.videoState = VideoPresentationState(currentTime: 0, duration: 30, currentFrame: 0,
                totalFrames: 900, fps: 30, resolution: CGSize(width: 1920, height: 1080), sourceName: "Original.mov")
            model.projectSourceSubtitleStructureEnabled = true
            let key = try #require(model.nleWaveformSourceKey(for: clips[0]))
            let oldDomain = try #require(NLESourceSubtitleDomain(fps: 30, mediaFrameCount: 900,
                entries: [.init(startFrame: 150, endFrame: 210, text: "Old recognition", origin: .automaticRecognition)],
                recognizedRanges: [0..<900]))
            let overlay = NLESourceSubtitleOverlay.empty.applyingInsertion(
                .init(startFrame: 300, endFrame: 330, text: "Old edit", origin: .userInserted))
            model.nleSourceSubtitleStore.promote(oldDomain, for: key)
            model.nleSourceSubtitleStore.setOverlay(overlay, for: key)
            let originalURL = root.appendingPathComponent("original-\(clipCount).finalier")
            model.loadedAISSProjectURL = originalURL
            #expect(AISSProjectSourceSubtitleAssetStore.save(domain: oldDomain, sourceKey: key, projectURL: originalURL))
            #expect(AISSProjectSourceSubtitleAssetStore.save(overlay: overlay, sourceKey: key, projectURL: originalURL))
            model.sourceSubtitleRecognitionRequestID = UUID()
            model.replaceImportedSubtitles([
                SubtitleSegment(index: 1, start: 5, end: 7, text: "Reviewed correction"),
                SubtitleSegment(index: 2, start: 20, end: 22, text: "Recovered speech")
            ], quantizationContext: "reviewed_file_replacement")
            let reviewed = model.subtitles.filter { !$0.isGap }
            #expect(reviewed.map(\.text) == ["Reviewed correction", "Recovered speech"])
            #expect(model.loadedAISSProjectURL == nil)
            #expect(model.sourceSubtitleRecognitionRequestID == nil)
            #expect(model.nleTimelineClips == clips)
            #expect(model.nleSourceSubtitleStore.overlays.isEmpty)
            #expect(!model.nleSourceSubtitleStore.domains.values.flatMap(\.entries).contains { $0.text == "Old recognition" })

            let importedURL = root.appendingPathComponent("reviewed-\(clipCount).finalier")
            #expect(await model.saveProjectAsFCPXML(to: importedURL, reason: "reviewed_import_roundtrip"))
            let store = LocalAISSProjectStore(projectDirectoryURL: root)
            let renamedURL = try #require(try store.renameProject(at: importedURL, to: "Reviewed final \(clipCount)"))
            let savedURL = try #require(try store.duplicateProject(at: renamedURL))
            let reopened = ContentViewModel(previewMode: false,
                photoLibraryVideoProjectLoader: { _ in throw PhotoLibraryVideoPlaybackPipelineError.assetNotFound },
                photoLibraryAccessOutcomeProvider: { .granted })
            #expect(reopened.loadFinalierProject(from: savedURL))
            reopened.projectSourceSubtitleStructureEnabled = true
            await reopened.restoreProjectBundledSourceSubtitlesIfAvailable(projectURL: savedURL)
            #expect(reopened.subtitles.filter { !$0.isGap }.map(\.text) == reviewed.map(\.text))
            #expect(reopened.subtitles.filter { !$0.isGap }.map(\.id) == reviewed.map(\.id))
            #expect(reopened.nleTimelineClips.map(\.timelineStartFrame) == clips.map(\.timelineStartFrame))
            if case .restored(let unchanged) = AISSProjectSourceSubtitleAssetStore.restoreDomain(projectURL: originalURL, sourceKey: key) {
                #expect(unchanged == oldDomain)
            } else { Issue.record("Replacing a subtitle document changed its original project's source asset") }
        }
    }

    @Test func restoredFractionalPhotoSourcePreservesEditingAndRecognitionCoverage() async throws {
        let fps = 60_000.0 / 1_001
        let rawKey = "photos|11111111-1111-4111-8111-111111111111/L0/001|107669|1796272|59940"
        let clips = NLEMulticlipTimelinePlanner.appendedClips(
            after: [],
            mediaDrafts: [.init(
                sourceURL: URL(string: "ph:///11111111-1111-4111-8111-111111111111%2FL0%2F001"),
                displayName: "restored-frame-grid.mov",
                duration: FrameClockSync.time(for: 107_669, fps: fps),
                fps: fps, sourceSize: nil, kind: .video
            )],
            timelineFPS: fps
        )
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("caption-rounding-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let projectURL = directory.appendingPathComponent("project.fcpxml")
        let domain = try #require(NLESourceSubtitleDomain(
            fps: fps, mediaFrameCount: 107_669,
            entries: [NLESourceSubtitleEntry(startFrame: 3_000, endFrame: 3_120, text: "Stored caption", origin: .importedFile)],
            recognizedRanges: [0..<107_669]
        ))
        let overlay = NLESourceSubtitleOverlay.empty.applyingInsertion(
            NLESourceSubtitleEntry(startFrame: 30, endFrame: 60, text: "Stored edit", origin: .userInserted)
        )
        #expect(AISSProjectSourceSubtitleAssetStore.save(domain: domain, sourceKey: rawKey, projectURL: projectURL))
        #expect(AISSProjectSourceSubtitleAssetStore.save(overlay: overlay, sourceKey: rawKey, projectURL: projectURL))
        let model = ContentViewModel()
        model.nleTimelinePrimaryFPS = fps
        model.nleTimelineClips = clips
        model.projectSourceSubtitleStructureEnabled = true
        model.loadedAISSProjectURL = projectURL
        Self.setAutoSnap(false, on: model)
        await model.restoreProjectBundledSourceSubtitlesIfAvailable(projectURL: projectURL)
        #expect(Set(model.sourceSubtitleKeyByClipID(for: clips).values) == [rawKey])
        #expect(model.provenDirectSourceSubtitleKey() == rawKey)
        #expect(model.currentSourceSubtitleRecognitionJobs().isEmpty)
        let before = model.subtitles
        #expect(before.filter { !$0.isGap }.map(\.text) == ["Stored edit", "Stored caption"])
        model.subtitles.append(SubtitleSegment(
            index: model.nextSubtitlePersistentIndex(),
            start: FrameClockSync.time(for: 100, fps: fps),
            end: FrameClockSync.time(for: 150, fps: fps), text: "New edit"
        ))
        model.registerSubtitleEdit(before: before)
        #expect(model.subtitles.filter { !$0.isGap }.count == 3)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.filter { !$0.isGap }.map(\.id) == before.filter { !$0.isGap }.map(\.id))
        #expect(model.nleSourceSubtitleStore.overlays[rawKey] == overlay)
    }

    @Test func progressiveFractionalPhotoSplitPreservesInsertedSubtitleAndUndo() throws {
        let fps = 60_000.0 / 1_001
        let original = try #require(NLEMulticlipTimelinePlanner.appendedClips(
            after: [],
            mediaDrafts: [.init(
                sourceURL: URL(string: "ph:///11111111-1111-4111-8111-111111111111%2FL0%2F001"),
                displayName: "fractional-tail.mov",
                duration: 1_796.272,
                fps: fps,
                sourceSize: nil,
                kind: .video
            )],
            timelineFPS: fps
        ).first)
        let sourceKey = try #require(NLEWaveformSourceIdentity.photoLibrary(for: original))
        let entries = (0..<490).map { index in
            NLESourceSubtitleEntry(
                startFrame: 3_000 + index * 200,
                endFrame: 3_120 + index * 200,
                text: "Caption \(index + 1)",
                origin: .importedFile
            )
        }
        let domain = try #require(NLESourceSubtitleDomain(
            fps: fps,
            mediaFrameCount: original.sourceMediaFrameCount,
            entries: entries
        ))
        let model = ContentViewModel()
        model.nleTimelinePrimaryFPS = fps
        model.nleTimelineClips = [original]
        model.projectSourceSubtitleStructureEnabled = true
        model.nleSourceSubtitleStore.promote(domain, for: sourceKey)
        Self.setAutoSnap(false, on: model)
        #expect(model.sourceSubtitleKeyByClipIDOverride == nil)
        #expect(model.reprojectSourceSubtitles(reason: "fractional_source_activation"))
        let before = model.subtitles.filter { !$0.isGap }
        #expect(before.count == 490)

        model.beginProgressiveClipAnalysisEditBatch()
        for frame in [2_030, 4_096, 8_192] {
            #expect(model.applyProgressiveClipAnalysisBoundary(frame).splitCount == 1)
        }
        let beforeInsertion = model.subtitles
        let inserted = SubtitleSegment(
            index: model.nextSubtitlePersistentIndex(),
            start: FrameClockSync.time(for: 30, fps: fps),
            end: FrameClockSync.time(for: 60, fps: fps),
            text: "Concurrent caption"
        )
        model.subtitles.append(inserted)
        model.registerSubtitleEdit(before: beforeInsertion)
        #expect(model.subtitles.filter { !$0.isGap }.count == 491)
        #expect(model.subtitles.contains { $0.id == inserted.id })
        #expect(model.undoSubtitleEdit())
        let restored = model.subtitles.filter { !$0.isGap }
        #expect(restored.map(\.id) == before.map(\.id))
        #expect(restored.map(\.text) == before.map(\.text))
        #expect(restored.map(\.start) == before.map(\.start))
        #expect(restored.map(\.end) == before.map(\.end))
        #expect(model.nleSourceSubtitleStore.domains[sourceKey] == domain)
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 2_030, 4_096, 8_192])
        model.completeProgressiveClipAnalysisEditBatch(focusFrame: nil)
        #expect(model.subtitles.filter { !$0.isGap }.count == 490)
    }

    @Test("Additional recognition failure preserves captions and rejects a stale completion")
    func additionalRecognitionFailurePreservesCaptionsAndRejectsStaleCompletion() throws {
        let entry = NLESourceSubtitleEntry(startFrame: 0, endFrame: 30, text: "preserved", origin: .importedFile)
        let model = try Self.makeModel(clips: [Self.clip(timeline: 0..<30, source: 0..<30)], entries: [entry])
        let captions = model.subtitles
        let revision = model.subtitleSourceRevision
        let dirty = model.unsavedSubtitleChanges
        let undoCount = model.subtitleEditHistory.undoCount
        let requestID = UUID()
        model.sourceSubtitleRecognitionRequestID = requestID
        model.statusMessage = "main output complete"
        var failed = NLESourceSubtitleRecognitionScheduler.Summary()
        failed.plannedChunkCount = 2
        failed.failedChunkCount = 1
        model.finishSourceSubtitleRecognition(summary: failed, requestID: UUID())
        #expect(model.statusMessage == "main output complete")
        #expect(model.sourceSubtitleRecognitionRequestID == requestID)
        model.finishSourceSubtitleRecognition(summary: failed, requestID: requestID)
        #expect(model.statusMessage == AppUIStrings.sourceSubtitleRecognitionIncompleteMessage)
        #expect(AppUILocalization.english.text(model.statusMessage) == AppUIStrings.sourceSubtitleRecognitionIncompleteMessage)
        #expect(AppUILocalization(language: .korean).text(model.statusMessage) == "추가 원본 자막 인식을 완료하지 못했습니다. 기존 자막은 유지됩니다.")
        #expect(model.sourceSubtitleRecognitionRequestID == nil)
        #expect(model.subtitles == captions)
        #expect(model.subtitleSourceRevision == revision)
        #expect(model.unsavedSubtitleChanges == dirty)
        #expect(model.subtitleEditHistory.undoCount == undoCount)
        model.statusMessage = "new project"
        model.finishSourceSubtitleRecognition(summary: failed, requestID: requestID)
        #expect(model.statusMessage == "new project")
    }

    @Test("A cancelled additional pass does not replace the existing status with failure")
    func cancelledAdditionalRecognitionDoesNotPublishFailure() {
        let model = ContentViewModel()
        let requestID = UUID()
        model.sourceSubtitleRecognitionRequestID = requestID
        model.statusMessage = "main output complete"
        var cancelled = NLESourceSubtitleRecognitionScheduler.Summary()
        cancelled.failedChunkCount = 1
        cancelled.wasCancelled = true
        model.finishSourceSubtitleRecognition(summary: cancelled, requestID: requestID)
        #expect(model.statusMessage == "main output complete")
        #expect(model.sourceSubtitleRecognitionRequestID == nil)
    }

    @Test("Media diagnostics distinguish a readable input from missing media without exposing paths")
    func sourceRecognitionMediaDiagnosticsArePrivateAndDiscriminating() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let mediaURL = directory.appendingPathComponent("private-name.mov")
        try Data([1, 2, 3, 4]).write(to: mediaURL)
        let readable = NLESourceSubtitleMediaDiagnostics.fields(for: mediaURL)
        let missing = NLESourceSubtitleMediaDiagnostics.fields(for: directory.appendingPathComponent("missing.mov"))
        #expect(readable["input_exists"] == .bool(true))
        #expect(readable["input_readable"] == .bool(true))
        #expect(readable["input_size_bytes"] == .int(4))
        #expect(missing["input_exists"] == .bool(false))
        #expect(missing["input_size_bytes"] == .int(-1))
        #expect(readable["input_url_digest"] != missing["input_url_digest"])
        for value in readable.values {
            if case .string(let text) = value {
                #expect(!text.contains(directory.path))
                #expect(!text.contains("private-name"))
            }
        }
        let failure = WhisperRecognitionAudioExtractionError.exportFailed(
            WhisperRecognitionAudioExtractionFailure(stage: .audioTrackLoad, route: .assetReaderWriter, sourceStartTime: 0, requestedDuration: 1, attemptCount: 1, errorDomain: "AVFoundationErrorDomain", errorCode: -11828, underlyingErrorDomain: "NSOSStatusErrorDomain", underlyingErrorCode: -12847)
        )
        let fields = NLESourceSubtitleMediaDiagnostics.errorFields(for: failure)
        #expect(fields["failure_stage"] == .string("audio_track_load"))
        #expect(fields["error_code"] == .int(-11828))
        #expect(fields["underlying_error_code"] == .int(-12847))
    }

    @Test("Input diagnostics are correlated only with the current recognition request")
    func sourceRecognitionDiagnosticsRejectStaleRequests() {
        var events: [(String, [String: AutomationLogValue])] = []
        let model = ContentViewModel(automationLogger: { event, fields in
            events.append((event, fields))
        })
        events.removeAll()
        let requestID = UUID()
        model.sourceSubtitleRecognitionRequestID = requestID
        model.logSourceSubtitleRecognitionDiagnostic("probe", fields: [:], requestID: UUID(), reason: "test")
        #expect(events.isEmpty)
        model.logSourceSubtitleRecognitionDiagnostic("probe", fields: ["input_exists": .bool(true)], requestID: requestID, reason: "test")
        #expect(events.count == 1)
        #expect(events.first?.1["recognition_request_id"] == .string(requestID.uuidString))
        #expect(events.first?.1["input_exists"] == .bool(true))
    }

    private final class CommittedPresentationProbe:
        SubtitleTimelineCommittedPresentationConsumer {
        private(set) var packets: [SubtitleTimelineCommittedPresentationPacket] = []

        func applyCommittedSubtitlePresentation(
            _ packet: SubtitleTimelineCommittedPresentationPacket
        ) -> SubtitleTimelineCommittedPresentationReceipt {
            packets.append(packet)
            return SubtitleTimelineCommittedPresentationReceipt(
                applied: true,
                revision: packet.revision,
                elapsedMilliseconds: 0,
                visibleNodeCount: packet.snapshot.segments.count
            )
        }

        func applyLiveSubtitlePresentation(
            _ packet: SubtitleTimelineLivePresentationPacket
        ) -> SubtitleTimelineLivePresentationReceipt {
            SubtitleTimelineLivePresentationReceipt(
                applied: true,
                generation: packet.generation,
                elapsedMilliseconds: 0,
                visibleNodeCount: packet.effectiveFrameRangeCount
            )
        }
    }

    /// One gesture release requests persistence by publishing the refreshed
    /// subtitle dirty state and then immediately entering
    /// `scheduleAutosaveBackupIfNeeded()`. The durable debounce is deliberately
    /// disabled in shipping builds, so this publication is the observable test
    /// seam for the save-request lane (without writing a project bundle).
    @MainActor
    private final class CanonicalTransactionProbe {
        let presentation = CommittedPresentationProbe()
        let revisionBefore: Int
        let undoCountBefore: Int
        private(set) var saveRequestPublicationCount = 0
        private var saveRequestCancellable: AnyCancellable?

        init(model: ContentViewModel) {
            model.resetSubtitleSaveBaseline()
            revisionBefore = model.subtitleSourceRevision
            undoCountBefore = model.subtitleEditHistory.undoCount
            saveRequestCancellable = nil
            model.committedSubtitlePresentationCoordinator.register(presentation)
            saveRequestCancellable = model.$unsavedSubtitleChanges
                .dropFirst()
                .sink { [weak self] _ in
                    self?.saveRequestPublicationCount += 1
                }
        }
    }

    private static let sourceKey = "canonical|source-structure.mov|10|20"
    private static let sourcePath = "/tmp/source-subtitle-structure/source.mov"
    private static let mediaFrameCount = 900
    private static let fps: Double = 30

    private static func clip(
        id: String = "clip_a",
        order: Int = 0,
        timeline: Range<Int>,
        source: Range<Int>
    ) -> AISSProjectMappedClip {
        makeNLESaveClip(
            id: id,
            order: order,
            sourcePath: sourcePath,
            startFrame: timeline.lowerBound,
            endFrame: timeline.upperBound,
            sourceStartFrame: source.lowerBound,
            sourceEndFrame: source.upperBound,
            sourceMediaFrameCount: mediaFrameCount,
            sourceInstanceID: "instance_a"
        )
    }

    private static func makeModel(
        clips: [AISSProjectMappedClip],
        entries: [NLESourceSubtitleEntry]
    ) throws -> ContentViewModel {
        let model = ContentViewModel()
        model.nleTimelinePrimaryFPS = fps
        model.nleTimelineClips = clips
        model.sourceSubtitleKeyByClipIDOverride = Dictionary(
            uniqueKeysWithValues: clips.map { ($0.id, sourceKey) }
        )
        model.projectSourceSubtitleStructureEnabled = true
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: fps,
                mediaFrameCount: mediaFrameCount,
                entries: entries
            )
        )
        model.nleSourceSubtitleStore.promote(domain, for: sourceKey)
        #expect(model.reprojectSourceSubtitles(reason: "test_activation"))
        return model
    }

    private static func frameRange(
        of segment: SubtitleSegment
    ) -> Range<Int> {
        let start = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
        let end = FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest)
        return start..<end
    }

    private static func retimedSegment(
        _ segment: SubtitleSegment,
        startFrame: Int,
        endFrame: Int,
        text: String? = nil
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: segment.id,
            index: segment.index,
            start: FrameClockSync.time(for: startFrame, fps: fps),
            end: FrameClockSync.time(for: endFrame, fps: fps),
            text: text ?? segment.text,
            speaker: segment.speaker,
            speakerLineAssignments: segment.speakerLineAssignments,
            isGap: false,
            source: segment.source
        )
    }

    private static func expectCanonicalTransactionCounts(
        _ model: ContentViewModel,
        probe: CanonicalTransactionProbe,
        revisions: Int,
        undoEntries: Int,
        saveRequests: Int
    ) {
        #expect(model.subtitleSourceRevision - probe.revisionBefore == revisions)
        #expect(probe.presentation.packets.count == revisions)
        #expect(model.subtitleEditHistory.undoCount - probe.undoCountBefore == undoEntries)
        #expect(probe.saveRequestPublicationCount == saveRequests)
    }

    // MARK: - 표시 전환: 늘리면 원본 자막 재등장

    @Test
    func clipLengtheningRevealsOriginalSourceCaption() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 100,
            endFrame: 200,
            text: "원본 자막",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<150, source: 0..<150)],
            entries: [entry]
        )

        // Trimmed view: the caption is clamped to the clip's out point without
        // being deleted from the raw layer.
        let trimmed = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(Self.frameRange(of: trimmed) == 100..<150)
        #expect(trimmed.text == "원본 자막")

        // Lengthen the clip back over the media it never destroyed.
        let snapshotBefore = model.currentNLETimelineEditSnapshot()
        model.nleTimelineClips = [Self.clip(timeline: 0..<300, source: 0..<300)]
        model.registerNLETimelineEdit(before: snapshotBefore)

        let revealed = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(Self.frameRange(of: revealed) == 100..<200)
        #expect(revealed.text == "원본 자막")
        #expect(model.nleSourceSubtitleStore.overlays[Self.sourceKey]?.isEmpty ?? true)
    }

    @Test
    func nleClipEditPreservesPreEditPersistentSubtitleIndices() throws {
        let entries = [
            NLESourceSubtitleEntry(
                startFrame: 10,
                endFrame: 40,
                text: "첫 번째",
                origin: .importedFile
            ),
            NLESourceSubtitleEntry(
                startFrame: 50,
                endFrame: 80,
                text: "두 번째",
                origin: .importedFile
            ),
            NLESourceSubtitleEntry(
                startFrame: 250,
                endFrame: 300,
                text: "끝 자막",
                origin: .importedFile
            )
        ]
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)],
            entries: entries
        )
        let projected = model.subtitles
        model.subtitles = [
            projected[0].updatingIndex(2),
            projected[1].updatingIndex(1),
            projected[2]
        ]
        let expectedIndices = Dictionary(
            uniqueKeysWithValues: model.subtitles.map { ($0.id, $0.index) }
        )

        let snapshotBeforeShorten = model.currentNLETimelineEditSnapshot()
        let subtitlesBeforeShorten = model.subtitles
        model.nleTimelineClips = [Self.clip(timeline: 0..<290, source: 0..<290)]
        model.subtitles = model.renumberSubtitleSegments(model.subtitles)
        model.registerNLETimelineEdit(
            before: snapshotBeforeShorten,
            beforeSubtitles: subtitlesBeforeShorten
        )

        #expect(
            Dictionary(uniqueKeysWithValues: model.subtitles.map { ($0.id, $0.index) })
                == expectedIndices
        )

        let snapshotBeforeLengthen = model.currentNLETimelineEditSnapshot()
        let subtitlesBeforeLengthen = model.subtitles
        model.nleTimelineClips = [Self.clip(timeline: 0..<300, source: 0..<300)]
        model.subtitles = model.renumberSubtitleSegments(model.subtitles)
        model.registerNLETimelineEdit(
            before: snapshotBeforeLengthen,
            beforeSubtitles: subtitlesBeforeLengthen
        )

        #expect(
            Dictionary(uniqueKeysWithValues: model.subtitles.map { ($0.id, $0.index) })
                == expectedIndices
        )
    }

    // MARK: - 편집 write-back: 수정본이 트림·재확장에도 유지

    @Test
    func tabTimingDoesNotReprojectAReplacedDocumentFromAStaleSourceProjection() throws {
        let projectedEntry = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "Projected row",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)],
            entries: [projectedEntry]
        )
        let projectedRow = try #require(model.subtitles.first)
        let replacementRows = [projectedRow] + (1..<159).map { offset in
            let start = Double(offset * 2)
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + 1,
                text: "Replacement \(offset + 1)"
            )
        }
        model.subtitles = replacementRows
        model.videoState = VideoPresentationState(
            currentTime: 15.0 / Self.fps,
            duration: 320,
            currentFrame: 15,
            totalFrames: 9_600,
            fps: Self.fps,
            resolution: .zero,
            sourceName: "stale-source-projection.mov"
        )

        _ = model.handleTabShortcutPressed(source: "unit_test_stale_source_projection")

        #expect(model.subtitles.count == 159)
        #expect(Set(model.subtitles.map(\.id)) == Set(replacementRows.map(\.id)))
        #expect(model.subtitles.dropFirst() == replacementRows.dropFirst())
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == replacementRows)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles.count == 159)
        #expect(Set(model.subtitles.map(\.id)) == Set(replacementRows.map(\.id)))
    }

    @Test
    func damageRepairDoesNotReprojectAReplacedDocumentFromAStaleSourceProjection() throws {
        let projectedEntry = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "Projected row",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)],
            entries: [projectedEntry]
        )
        let projectedRow = try #require(model.subtitles.first).updatingIndex(1)
        let damagedRow = SubtitleSegment(
            index: 2,
            start: FrameClockSync.time(for: 33, fps: Self.fps),
            end: FrameClockSync.time(for: 36, fps: Self.fps),
            text: "손상 복구가 필요한 충분히 긴 자막입니다"
        )
        let normalRows = (0..<157).map { offset in
            let startFrame = 150 + offset * 33
            return SubtitleSegment(
                index: offset + 3,
                start: FrameClockSync.time(for: startFrame, fps: Self.fps),
                end: FrameClockSync.time(for: startFrame + 30, fps: Self.fps),
                text: "Replacement \(offset + 3)"
            )
        }
        let replacementRows = [projectedRow, damagedRow] + normalRows
        model.subtitles = replacementRows
        let report = SubtitleDamageScanPolicy.scan(
            segments: replacementRows,
            fps: Self.fps
        )
        let finding = try #require(
            report.repairableFindings.first { $0.id == damagedRow.id }
        )
        let expectedProposal = try #require(finding.proposal)

        model.confirmSubtitleDamageRepair(
            SubtitleDamageRepairPromptState(
                projectKey: "stale-source-projection-damage-repair",
                report: report
            )
        )

        #expect(model.subtitles.count == 159)
        #expect(Set(model.subtitles.map(\.id)) == Set(replacementRows.map(\.id)))
        let repairedRow = try #require(model.subtitles.first { $0.id == damagedRow.id })
        #expect(
            Self.frameRange(of: repairedRow)
                == expectedProposal.startFrame..<expectedProposal.endFrame
        )
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == replacementRows)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles.count == 159)
        #expect(Set(model.subtitles.map(\.id)) == Set(replacementRows.map(\.id)))
    }

    @Test
    func writeBackRejectsAStaleProjectionEvenWhenReplacementRetainsTheSameIDs() throws {
        let projectedEntry = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "Projected row",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)],
            entries: [projectedEntry]
        )
        let projectedRow = try #require(model.subtitles.first)
        let replacement = SubtitleSegment(
            id: projectedRow.id,
            index: projectedRow.index,
            start: FrameClockSync.time(for: 60, fps: Self.fps),
            end: FrameClockSync.time(for: 90, fps: Self.fps),
            text: "Replacement retaining source ID",
            source: projectedRow.source
        )
        let editedReplacement = replacement.updatingTiming(
            startFrame: 60,
            endFrame: 95,
            fps: Self.fps
        )
        model.subtitles = [editedReplacement]

        let result = model.applySourceSubtitleWriteBackIfNeeded(
            before: [replacement],
            after: [editedReplacement]
        )

        #expect(result?.projectionApplied == nil)
        #expect(model.subtitles == [editedReplacement])
        #expect(model.normalizedSourceSubtitleOverlays.isEmpty)
    }

    @Test
    func boundaryTrimAfterUndoWithoutSourceContentPreservesTheRestoredDocument() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 1,
            text: "Old projection",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<900, source: 0..<900)],
            entries: [entry]
        )
        let restoredRows = (0..<452).map { offset in
            SubtitleSegment(
                index: offset + 1,
                start: Double(offset == 0 ? 0 : 60 + offset) / Self.fps,
                end: Double(offset == 0 ? 30 : 61 + offset) / Self.fps,
                text: "Caption \(offset + 1)"
            )
        }
        model.nleSourceSubtitleStore.removeAll()
        model.subtitleEditHistory.registerChange(
            before: restoredRows,
            after: model.subtitles,
            beforeSourceOverlays: [:],
            afterSourceOverlays: [:]
        )

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == restoredRows)
        #expect(model.latestSourceSubtitleProjection == nil)
        let probe = CanonicalTransactionProbe(model: model)
        let target = restoredRows[0]
        model.beginSubtitleBoundaryDrag(segmentID: target.id, edge: .end, behavior: .singleEdge)
        model.finishSubtitleBoundaryDrag(
            segmentID: target.id, edge: .end, behavior: .singleEdge, targetFrame: 45
        )

        Self.expectCanonicalTransactionCounts(
            model, probe: probe, revisions: 1, undoEntries: 1, saveRequests: 1
        )
        var expected = restoredRows
        expected[0] = target.updatingTiming(startFrame: 0, endFrame: 45, fps: Self.fps)
        #expect(model.subtitles == expected)
        let records = ContentViewModel.timelineSubtitleFrameRecords(from: model.subtitles, fps: Self.fps)
        #expect(TimelineFrameSidecarIndexBuilder.subtitleSegments(from: records, fps: Self.fps) == expected)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == restoredRows)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles == expected)
    }

    @Test
    func projectHydrationWithoutSourceContentDropsThePreviousProjection() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 0, endFrame: 30, text: "Previous project", origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)], entries: [entry]
        )
        let rows = [SubtitleSegment(index: 1, start: 2, end: 3, text: "Reopened caption")]
        model.subtitles = rows
        model.nleSourceSubtitleStore.removeAll()

        #expect(!model.reprojectSourceSubtitles(reason: "project_open_hydration"))
        #expect(model.latestSourceSubtitleProjection == nil)
        #expect(model.subtitles == rows)
        model.beginSubtitleBoundaryDrag(segmentID: rows[0].id, edge: .end, behavior: .singleEdge)
        model.finishSubtitleBoundaryDrag(
            segmentID: rows[0].id, edge: .end, behavior: .singleEdge, targetFrame: 100
        )
        #expect(model.subtitles == [rows[0].updatingTiming(startFrame: 60, endFrame: 100, fps: Self.fps)])
    }

    @Test(arguments: [false, true])
    func sourceSessionResetDropsProjectionEvenWithoutResidentContent(emptyStore: Bool) throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 0, endFrame: 30, text: "Previous project", origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)], entries: [entry]
        )
        let before = model.subtitles
        if emptyStore {
            model.projectSourceSubtitleStructureEnabled = false
            model.nleSourceSubtitleStore.removeAll()
        }
        model.resetSourceSubtitleDomainSession(reason: "project_open")

        #expect(model.latestSourceSubtitleProjection == nil)
        #expect(!model.projectSourceSubtitleStructureEnabled)
        #expect(model.nleSourceSubtitleStore.domains.isEmpty)
        #expect(model.subtitles == before)
    }

    @Test
    func boundaryReleasePublishesOnlyCanonicalSourceProjection() throws {
        let first = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "첫 번째",
            origin: .importedFile
        )
        let second = NLESourceSubtitleEntry(
            startFrame: 60,
            endFrame: 90,
            text: "두 번째",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<120, source: 0..<120)],
            entries: [first, second]
        )
        let probe = CommittedPresentationProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)

        model.beginSubtitleBoundaryDrag(
            segmentID: first.id,
            edge: .end,
            behavior: .singleEdge
        )
        model.finishSubtitleBoundaryDrag(
            segmentID: first.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 45
        )

        #expect(probe.packets.count == 1)
        #expect(model.subtitles.allSatisfy { !$0.isGap })
        #expect(
            probe.packets.last?.snapshot.segments.first(where: { $0.id == first.id })?
                .endFrame == 45
        )
        #expect(Self.frameRange(of: try #require(model.subtitles.first)) == 0..<45)
    }

    @Test
    func attachedLeadingBoundaryReleasePublishesOnlyCanonicalSourceProjection() throws {
        // Physical build 700 regression: moving the start of a subtitle that
        // was attached to its predecessor creates the silence row in the
        // derived timeline, not in the source-backed `subtitles` array. The
        // release must still suppress the transient pre-write-back revision;
        // otherwise the retained lane receives rN and rN+1 for one finger-up
        // and the settled redraw can wait for the next input transaction.
        let first = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "첫 번째",
            origin: .importedFile
        )
        let second = NLESourceSubtitleEntry(
            startFrame: 30,
            endFrame: 60,
            text: "두 번째",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<120, source: 0..<120)],
            entries: [first, second]
        )
        // A real edited project carries persistent, non-contiguous row
        // indices. Both the transient drag and the source projection preserve
        // them; otherwise one local boundary edit becomes a whole-document
        // cache replacement.
        model.subtitles[0] = model.subtitles[0].updatingIndex(10)
        model.subtitles[1] = model.subtitles[1].updatingIndex(20)
        let probe = CommittedPresentationProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)

        model.beginSubtitleBoundaryDrag(
            segmentID: second.id,
            edge: .start,
            behavior: .singleEdge
        )
        model.finishSubtitleBoundaryDrag(
            segmentID: second.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 45
        )

        #expect(probe.packets.count == 1)
        let canonicalPacket = try #require(probe.packets.last)
        #expect(
            canonicalPacket.snapshot.segments.first(where: { $0.id == second.id })?
                .startFrame == 45
        )
        #expect(
            canonicalPacket.snapshot.segments.contains {
                $0.isGap && $0.startFrame == 30 && $0.endFrame == 45
            }
        )
        #expect(
            Self.frameRange(
                of: try #require(model.subtitles.first { $0.id == second.id })
            ) == 45..<60
        )
        #expect(model.subtitles.map(\.index) == [10, 20])
    }

    @Test
    func segmentMoveReleaseCommitsOneCanonicalRevisionUndoAndSaveRequest() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "이동 자막",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<120, source: 0..<120)],
            entries: [entry]
        )
        let probe = CanonicalTransactionProbe(model: model)

        model.beginSubtitleSegmentMove(segmentID: entry.id)
        let committedStartFrame = model.finishSubtitleSegmentMove(
            segmentID: entry.id,
            targetStartFrame: 40
        )

        Self.expectCanonicalTransactionCounts(
            model,
            probe: probe,
            revisions: 1,
            undoEntries: 1,
            saveRequests: 1
        )
        #expect(
            Self.frameRange(
                of: try #require(model.subtitles.first { $0.id == entry.id })
            ) == 40..<70
        )
        #expect(committedStartFrame == 40)
        #expect(!model.unsavedSubtitleChanges.isEmpty)
    }

    @Test
    func syntheticSilenceMoveWritesBackReprojectsAndCommitsOnce() throws {
        let first = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "첫 번째",
            origin: .importedFile
        )
        let second = NLESourceSubtitleEntry(
            startFrame: 60,
            endFrame: 90,
            text: "두 번째",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<120, source: 0..<120)],
            entries: [first, second]
        )
        let before = model.subtitles
        let gap = try #require(model.timelineSubtitles.first { segment in
            segment.isGap && Self.frameRange(of: segment) == 30..<60
        })
        let probe = CanonicalTransactionProbe(model: model)

        model.beginSubtitleSegmentMove(segmentID: gap.id)
        model.finishSubtitleSegmentMove(
            segmentID: gap.id,
            targetStartFrame: 90
        )

        Self.expectCanonicalTransactionCounts(
            model,
            probe: probe,
            revisions: 1,
            undoEntries: 1,
            saveRequests: 1
        )
        #expect(model.subtitles.map(Self.frameRange) == [0..<30, 30..<60, 60..<90])
        #expect(model.subtitles.map(\.isGap) == [false, false, true])
        #expect(model.timelineSubtitles.contains { segment in
            segment.isGap && Self.frameRange(of: segment) == 60..<90
        })
        let projection = try #require(model.latestSourceSubtitleProjection)
        #expect(
            NLESourceSubtitleProjection.subtitleSegments(for: projection)
                == model.subtitles.filter { !$0.isGap }
        )
        #expect(!model.normalizedSourceSubtitleOverlays.isEmpty)

        // Direct silence edits persist outside the source-caption overlay in
        // the frame sidecar. Prove that exact save/reopen representation here,
        // including the moved gap's stable identity and frame range.
        let persistedFrames = ContentViewModel.timelineSubtitleFrameRecords(
            from: model.subtitles,
            fps: Self.fps
        )
        let reopenedRows = TimelineFrameSidecarIndexBuilder.subtitleSegments(
            from: persistedFrames,
            fps: Self.fps
        )
        #expect(reopenedRows == model.subtitles)

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(model.normalizedSourceSubtitleOverlays.isEmpty)
        #expect(model.timelineSubtitles.contains { segment in
            segment.isGap && Self.frameRange(of: segment) == 30..<60
        })
    }

    @Test
    func overwriteReleaseCommitsOneCanonicalRevisionUndoAndSaveRequest() throws {
        let first = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "첫 번째",
            origin: .importedFile
        )
        let second = NLESourceSubtitleEntry(
            startFrame: 30,
            endFrame: 60,
            text: "두 번째",
            origin: .importedFile
        )
        let moving = NLESourceSubtitleEntry(
            startFrame: 60,
            endFrame: 90,
            text: "이동 자막",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<120, source: 0..<120)],
            entries: [first, second, moving]
        )
        let sourceRevision = SubtitleSegmentUXSourceRevision.resolve(
            source: model.subtitles,
            sourceFrameRanges: SubtitleBoundaryAdjustment.frameRangesByID(
                from: model.subtitles,
                fps: Self.fps
            )
        )
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: moving.id,
            keepSegmentID: moving.id,
            coveredSegmentIDs: [first.id, second.id],
            selectedSegmentIDs: [first.id, second.id, moving.id],
            draggedSegmentID: moving.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 90,
            presentation: .overwriteSweep,
            sourceRevision: sourceRevision
        )
        let probe = CanonicalTransactionProbe(model: model)

        model.deleteCoveredSubtitleSegment(proposal)

        Self.expectCanonicalTransactionCounts(
            model,
            probe: probe,
            revisions: 1,
            undoEntries: 1,
            saveRequests: 1
        )
        #expect(model.subtitles.map(\.id) == [moving.id])
        #expect(Self.frameRange(of: try #require(model.subtitles.first)) == 0..<90)
        #expect(!model.unsavedSubtitleChanges.isEmpty)
    }

    @Test
    func unchangedSegmentMovePublishesNoRevisionUndoOrSaveRequest() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "그대로",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<120, source: 0..<120)],
            entries: [entry]
        )
        let before = model.subtitles
        let probe = CanonicalTransactionProbe(model: model)

        model.beginSubtitleSegmentMove(segmentID: entry.id)
        let committedStartFrame = model.finishSubtitleSegmentMove(
            segmentID: entry.id,
            targetStartFrame: 0
        )

        Self.expectCanonicalTransactionCounts(
            model,
            probe: probe,
            revisions: 0,
            undoEntries: 0,
            saveRequests: 0
        )
        #expect(model.subtitles == before)
        #expect(committedStartFrame == 0)
        #expect(model.unsavedSubtitleChanges.isEmpty)
    }

    @Test
    func sourceProjectionFailureRejectsSegmentMoveAndReturnsNoCommittedStart() throws {
        let first = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "첫 번째",
            origin: .importedFile
        )
        let moving = NLESourceSubtitleEntry(
            startFrame: 30,
            endFrame: 60,
            text: "이동 자막",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<90, source: 0..<90)],
            entries: [first, moving]
        )
        let before = model.subtitles
        let overlaysBefore = model.normalizedSourceSubtitleOverlays

        // Preserve the activated source projection while making the current
        // clip topology unprovable, matching a fail-closed projection commit.
        model.nleTimelineClips = []
        let probe = CanonicalTransactionProbe(model: model)

        model.beginSubtitleSegmentMove(segmentID: moving.id)
        let committedStartFrame = model.finishSubtitleSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 0
        )

        Self.expectCanonicalTransactionCounts(
            model,
            probe: probe,
            revisions: 0,
            undoEntries: 0,
            saveRequests: 0
        )
        #expect(committedStartFrame == nil)
        #expect(model.subtitles == before)
        #expect(model.normalizedSourceSubtitleOverlays == overlaysBefore)
        #expect(model.unsavedSubtitleChanges.isEmpty)
    }

    @Test
    func sourceProjectionFailureRejectsOverwriteWithoutRevisionUndoOrSaveRequest() throws {
        let covered = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 30,
            text: "덮일 자막",
            origin: .importedFile
        )
        let moving = NLESourceSubtitleEntry(
            startFrame: 30,
            endFrame: 60,
            text: "이동 자막",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<90, source: 0..<90)],
            entries: [covered, moving]
        )
        let before = model.subtitles
        let overlaysBefore = model.normalizedSourceSubtitleOverlays
        let sourceRevision = SubtitleSegmentUXSourceRevision.resolve(
            source: before,
            sourceFrameRanges: SubtitleBoundaryAdjustment.frameRangesByID(
                from: before,
                fps: Self.fps
            )
        )
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: covered.id,
            rightSegmentID: moving.id,
            keepSegmentID: moving.id,
            coveredSegmentIDs: [covered.id],
            draggedSegmentID: moving.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 60,
            presentation: .overwriteSweep,
            sourceRevision: sourceRevision
        )

        // Keep the activated projection as the write-back map, but make the
        // current topology unprovable. The overwrite must restore its staged
        // overlay and leave the visible canonical document untouched.
        model.nleTimelineClips = []
        let probe = CanonicalTransactionProbe(model: model)

        model.deleteCoveredSubtitleSegment(proposal)

        Self.expectCanonicalTransactionCounts(
            model,
            probe: probe,
            revisions: 0,
            undoEntries: 0,
            saveRequests: 0
        )
        #expect(model.subtitles == before)
        #expect(model.normalizedSourceSubtitleOverlays == overlaysBefore)
        #expect(model.unsavedSubtitleChanges.isEmpty)
    }

    @Test
    func textEditSurvivesTrimAndReextend() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 100,
            endFrame: 200,
            text: "원본 자막",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)],
            entries: [entry]
        )

        model.updateSubtitleText(for: entry.id, to: "수정본 자막")

        // The edit landed as a source-frame overlay revision, not a raw mutation.
        let overlay = try #require(model.nleSourceSubtitleStore.overlays[Self.sourceKey])
        let revision = try #require(overlay.revision(for: entry.id))
        #expect(revision.kind == .edited)
        #expect(revision.entry?.text == "수정본 자막")
        #expect(revision.entry?.startFrame == 100)
        #expect(revision.entry?.endFrame == 200)
        let domainEntry = model.nleSourceSubtitleStore.domains[Self.sourceKey]?
            .entries.first { $0.id == entry.id }
        #expect(domainEntry?.text == "원본 자막")

        // Trim past the caption's tail, then re-extend: the revision survives.
        let trimSnapshot = model.currentNLETimelineEditSnapshot()
        model.nleTimelineClips = [Self.clip(timeline: 0..<150, source: 0..<150)]
        model.registerNLETimelineEdit(before: trimSnapshot)
        let trimmed = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(Self.frameRange(of: trimmed) == 100..<150)
        #expect(trimmed.text == "수정본 자막")

        let extendSnapshot = model.currentNLETimelineEditSnapshot()
        model.nleTimelineClips = [Self.clip(timeline: 0..<300, source: 0..<300)]
        model.registerNLETimelineEdit(before: extendSnapshot)
        let reextended = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(Self.frameRange(of: reextended) == 100..<200)
        #expect(reextended.text == "수정본 자막")
    }

    // MARK: - 분할·병합·삭제·추가 왕복

    @Test
    func splitMergeDeleteInsertRoundTripThroughOverlay() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 100,
            endFrame: 200,
            text: "왼쪽 오른쪽",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)],
            entries: [entry]
        )
        let original = try #require(model.subtitles.first { $0.id == entry.id })

        // 분할: the same array mutation every split surface commits.
        var before = model.subtitles
        let index = try #require(model.subtitles.firstIndex { $0.id == entry.id })
        let left = Self.retimedSegment(original, startFrame: 100, endFrame: 150, text: "왼쪽")
        let right = SubtitleSegment(
            index: model.nextSubtitlePersistentIndex(),
            start: FrameClockSync.time(for: 150, fps: Self.fps),
            end: FrameClockSync.time(for: 200, fps: Self.fps),
            text: "오른쪽"
        )
        model.subtitles[index] = left
        model.subtitles.insert(right, at: index + 1)
        model.registerSubtitleEdit(before: before)

        var overlay = try #require(model.nleSourceSubtitleStore.overlays[Self.sourceKey])
        #expect(overlay.revision(for: entry.id)?.entry?.frameRange == 100..<150)
        #expect(overlay.insertions.map(\.id) == [right.id])
        #expect(overlay.insertions.first?.frameRange == 150..<200)
        #expect(model.subtitles.filter { !$0.isGap }.count == 2)
        #expect(Self.frameRange(of: model.subtitles[0]) == 100..<150)
        #expect(Self.frameRange(of: model.subtitles[1]) == 150..<200)

        // 병합: extend the left half back over both and drop the right half.
        before = model.subtitles
        let mergedText = "왼쪽 오른쪽"
        let leftIndex = try #require(model.subtitles.firstIndex { $0.id == entry.id })
        model.subtitles[leftIndex] = Self.retimedSegment(
            model.subtitles[leftIndex],
            startFrame: 100,
            endFrame: 200,
            text: mergedText
        )
        model.subtitles.removeAll { $0.id == right.id }
        model.registerSubtitleEdit(before: before)

        overlay = try #require(model.nleSourceSubtitleStore.overlays[Self.sourceKey])
        #expect(overlay.revision(for: entry.id)?.entry?.frameRange == 100..<200)
        #expect(overlay.insertions.isEmpty)
        let merged = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(Self.frameRange(of: merged) == 100..<200)
        #expect(merged.text == mergedText)

        // 삭제: a removal revision masks the raw entry without destroying it.
        model.deleteSubtitleRow(for: entry.id)
        overlay = try #require(model.nleSourceSubtitleStore.overlays[Self.sourceKey])
        #expect(overlay.revision(for: entry.id)?.kind == .removed)
        #expect(!model.subtitles.contains { $0.id == entry.id })
        #expect(
            model.nleSourceSubtitleStore.domains[Self.sourceKey]?
                .entries.contains { $0.id == entry.id } == true
        )

        // 추가: a fresh caption anchors as a source-frame overlay insertion.
        before = model.subtitles
        let added = SubtitleSegment(
            index: model.nextSubtitlePersistentIndex(),
            start: FrameClockSync.time(for: 220, fps: Self.fps),
            end: FrameClockSync.time(for: 280, fps: Self.fps),
            text: "새 자막"
        )
        model.subtitles.append(added)
        model.registerSubtitleEdit(before: before)

        overlay = try #require(model.nleSourceSubtitleStore.overlays[Self.sourceKey])
        #expect(overlay.insertions.map(\.id) == [added.id])
        #expect(overlay.insertions.first?.frameRange == 220..<280)
        let projected = try #require(model.subtitles.first { $0.id == added.id })
        #expect(Self.frameRange(of: projected) == 220..<280)
        #expect(projected.text == "새 자막")
    }

    // MARK: - undo: 오버레이 리비전 단위 복원 = 재투영 동일 값

    @Test
    func timePopupApplyPersistsRippleMoveThroughSourceProjectionAndOneUndo() throws {
        let first = NLESourceSubtitleEntry(
            startFrame: 30,
            endFrame: 60,
            text: "첫 번째",
            origin: .importedFile
        )
        let second = NLESourceSubtitleEntry(
            startFrame: 90,
            endFrame: 120,
            text: "두 번째",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<180, source: 0..<180)],
            entries: [first, second]
        )
        let before = model.subtitles

        model.previewSubtitleTimingFrames(
            for: first.id,
            startFrame: 45,
            endFrame: 75
        )
        model.updateSubtitleTimingFrames(
            for: first.id,
            startFrame: 45,
            endFrame: 75
        )

        #expect(Self.frameRange(of: try #require(
            model.subtitles.first { $0.id == first.id }
        )) == 45..<75)
        #expect(Self.frameRange(of: try #require(
            model.subtitles.first { $0.id == second.id }
        )) == 105..<135)
        let overlay = try #require(model.nleSourceSubtitleStore.overlays[Self.sourceKey])
        #expect(overlay.revision(for: first.id)?.entry?.frameRange == 45..<75)
        #expect(overlay.revision(for: second.id)?.entry?.frameRange == 105..<135)
        #expect(model.subtitleTimingPreviewTimelineCache == nil)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(!model.undoSubtitleEdit())
    }

    @Test
    func timePopupApplyShortensFirstCueAndReopensRemainingSilence() throws {
        let first = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 150,
            text: "첫 번째",
            origin: .importedFile
        )
        let second = NLESourceSubtitleEntry(
            startFrame: 150,
            endFrame: 180,
            text: "두 번째",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<360, source: 0..<360)],
            entries: [first, second]
        )
        let before = model.subtitles
        let probe = CanonicalTransactionProbe(model: model)

        model.updateSubtitleTimingFrames(
            for: first.id,
            startFrame: 0,
            endFrame: 90
        )

        Self.expectCanonicalTransactionCounts(
            model,
            probe: probe,
            revisions: 1,
            undoEntries: 1,
            saveRequests: 1
        )
        #expect(Self.frameRange(of: try #require(
            model.subtitles.first { $0.id == first.id }
        )) == 0..<90)
        #expect(Self.frameRange(of: try #require(
            model.subtitles.first { $0.id == second.id }
        )) == 150..<180)
        #expect(
            model.timelineSubtitles.contains {
                $0.isGap && Self.frameRange(of: $0) == 90..<150
            }
        )
        let persistedFrames = ContentViewModel.timelineSubtitleFrameRecords(
            from: model.subtitles,
            fps: Self.fps
        )
        let reopenedSubtitles = TimelineFrameSidecarIndexBuilder.subtitleSegments(
            from: persistedFrames,
            fps: Self.fps
        )
        #expect(reopenedSubtitles == model.subtitles)
        let reopenedRows = SubtitleTimelineRows.rows(
            for: reopenedSubtitles,
            duration: 12,
            fps: Self.fps,
            includeLeading: true,
            includeTrailing: false
        )
        #expect(
            reopenedRows.contains {
                $0.isGap && Self.frameRange(of: $0) == 90..<150
            }
        )
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(model.nleSourceSubtitleStore.overlays[Self.sourceKey]?.isEmpty ?? true)
    }

    @Test
    func leadingSilenceBoundaryTrimKeepsRemainderAcrossSourceSidecarReopen() throws {
        let first = NLESourceSubtitleEntry(
            startFrame: 150,
            endFrame: 180,
            text: "첫 번째",
            origin: .importedFile
        )
        let second = NLESourceSubtitleEntry(
            startFrame: 210,
            endFrame: 240,
            text: "두 번째",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<360, source: 0..<360)],
            entries: [first, second]
        )
        let before = model.subtitles
        let leadingGap = try #require(model.timelineSubtitles.first { segment in
            segment.isGap && Self.frameRange(of: segment) == 0..<150
        })
        let probe = CanonicalTransactionProbe(model: model)

        model.beginSubtitleBoundaryDrag(
            segmentID: leadingGap.id,
            edge: .end,
            behavior: .singleEdge
        )
        model.finishSubtitleBoundaryDrag(
            segmentID: leadingGap.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 90
        )

        Self.expectCanonicalTransactionCounts(
            model,
            probe: probe,
            revisions: 1,
            undoEntries: 1,
            saveRequests: 1
        )
        #expect(model.subtitles.contains {
            $0.id == leadingGap.id && Self.frameRange(of: $0) == 0..<90
        })
        #expect(model.timelineSubtitles.contains {
            $0.isGap && Self.frameRange(of: $0) == 90..<150
        })
        let persistedFrames = ContentViewModel.timelineSubtitleFrameRecords(
            from: model.subtitles,
            fps: Self.fps
        )
        let reopenedSubtitles = TimelineFrameSidecarIndexBuilder.subtitleSegments(
            from: persistedFrames,
            fps: Self.fps
        )
        #expect(reopenedSubtitles == model.subtitles)
        let reopenedRows = SubtitleTimelineRows.rows(
            for: reopenedSubtitles,
            duration: 12,
            fps: Self.fps,
            includeLeading: true,
            includeTrailing: false
        )
        #expect(reopenedRows.contains {
            $0.isGap && Self.frameRange(of: $0) == 90..<150
        })
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
    }

    @Test
    func undoRestoresExactPreEditProjectionAndOverlay() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 100,
            endFrame: 200,
            text: "원본 자막",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)],
            entries: [entry]
        )

        var subtitleSnapshots: [[SubtitleSegment]] = []
        var overlaySnapshots: [[String: NLESourceSubtitleOverlay]] = []

        func capture() {
            subtitleSnapshots.append(model.subtitles)
            overlaySnapshots.append(model.normalizedSourceSubtitleOverlays)
        }

        // Edit 1: text.
        capture()
        model.updateSubtitleText(for: entry.id, to: "수정본 자막")

        // Edit 2: timing (start pulled later).
        capture()
        let before = model.subtitles
        let index = try #require(model.subtitles.firstIndex { $0.id == entry.id })
        model.subtitles[index] = Self.retimedSegment(
            model.subtitles[index],
            startFrame: 120,
            endFrame: 200
        )
        model.registerSubtitleEdit(before: before)

        // Edit 3: delete.
        capture()
        model.deleteSubtitleRow(for: entry.id)

        // Undo the three edits: each step must restore the exact pre-edit
        // projection value AND the exact pre-edit overlay table.
        for step in stride(from: subtitleSnapshots.count - 1, through: 0, by: -1) {
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == subtitleSnapshots[step])
            #expect(model.normalizedSourceSubtitleOverlays == overlaySnapshots[step])
            // The displayed array must equal a fresh re-projection of the
            // restored overlay state (projection is the single truth).
            let projection = try #require(model.latestSourceSubtitleProjection)
            #expect(
                NLESourceSubtitleProjection.subtitleSegments(for: projection)
                    == model.subtitles
            )
        }
        #expect(model.nleSourceSubtitleStore.overlays[Self.sourceKey]?.isEmpty ?? true)
        let restored = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(restored.text == "원본 자막")
        #expect(Self.frameRange(of: restored) == 100..<200)

        // Redo forward: same equality in the other direction.
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles.first { $0.id == entry.id }?.text == "수정본 자막")
        #expect(model.redoSubtitleEdit())
        let retimed = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(Self.frameRange(of: retimed) == 120..<200)
        #expect(model.redoSubtitleEdit())
        #expect(!model.subtitles.contains { $0.id == entry.id })
    }

    @Test
    func clipEditUndoRestoresProjectionWithoutOverlayChange() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 100,
            endFrame: 200,
            text: "원본 자막",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<150, source: 0..<150)],
            entries: [entry]
        )
        let beforeSubtitles = model.subtitles

        let snapshotBefore = model.currentNLETimelineEditSnapshot()
        model.nleTimelineClips = [Self.clip(timeline: 0..<300, source: 0..<300)]
        model.registerNLETimelineEdit(before: snapshotBefore)
        #expect(
            Self.frameRange(of: try #require(model.subtitles.first)) == 100..<200
        )

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == beforeSubtitles)
        #expect(
            Self.frameRange(of: try #require(model.subtitles.first)) == 100..<150
        )
        #expect(model.nleSourceSubtitleStore.overlays[Self.sourceKey]?.isEmpty ?? true)

        #expect(model.redoSubtitleEdit())
        #expect(
            Self.frameRange(of: try #require(model.subtitles.first)) == 100..<200
        )
    }

    /// Device session 3B64162C-... proved the progressive callback published
    /// snapped rows, then `nle_clip_edit_commit` projected the unchanged source
    /// entries and silently restored their old frames. The completed Cut
    /// Analysis batch must first record that timing intent in the source
    /// overlay, so projection, undo and redo all agree.
    @Test
    func clipAnalysisAutoSnapSurvivesFinalSourceProjectionAndUndo() throws {
        let left = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 58,
            text: "왼쪽",
            origin: .importedFile
        )
        let right = NLESourceSubtitleEntry(
            startFrame: 62,
            endFrame: 120,
            text: "오른쪽",
            origin: .importedFile
        )
        let initialClip = Self.clip(
            id: "clip_a",
            timeline: 0..<120,
            source: 0..<120
        )
        let model = try Self.makeModel(
            clips: [initialClip],
            entries: [left, right]
        )
        model.subtitleAutoSnapToCutEnabled = true
        let originalSubtitles = model.subtitles

        model.beginProgressiveClipAnalysisEditBatch()
        let splitClips = [
            Self.clip(
                id: "clip_a",
                timeline: 0..<60,
                source: 0..<60
            ),
            Self.clip(
                id: "clip_b",
                order: 1,
                timeline: 60..<120,
                source: 60..<120
            )
        ]
        model.nleTimelineClips = splitClips
        model.sourceSubtitleKeyByClipIDOverride = Dictionary(
            uniqueKeysWithValues: splitClips.map { ($0.id, Self.sourceKey) }
        )
        // Production publishes the detector's exact analysis candidate before
        // applying the boundary (ContentViewModel+ManualMediaAnalysis). Since
        // 3740f20fc only provenance-carrying candidates are auto-snap cuts, so
        // a bare clip edge is not enough.
        model.timelineCutBoundaryCandidates = model.timelineCutBoundaryCandidates.merging(
            [TimelineCutBoundaryCandidate(frame: 60, kind: .exact, origin: .analysis)],
            totalFrames: 120
        )

        let progressive = model.applyProgressiveClipAnalysisBoundary(60)
        #expect(progressive.reconciledExistingClipBoundary)
        #expect(progressive.didPublishSubtitleAlignment)
        #expect(model.subtitles.map(Self.frameRange) == [0..<60, 60..<120])

        model.completeProgressiveClipAnalysisEditBatch(focusFrame: 60)

        #expect(model.subtitles.map(Self.frameRange) == [0..<60, 60..<120])
        #expect(!model.normalizedSourceSubtitleOverlays.isEmpty)
        #expect(model.pendingSourceSubtitleOverlaysBeforeClipEdit == nil)

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips == [initialClip])
        #expect(model.subtitles == originalSubtitles)
        #expect(model.normalizedSourceSubtitleOverlays.isEmpty)

        #expect(model.redoSubtitleEdit())
        #expect(model.nleTimelineClips == splitClips)
        #expect(model.subtitles.map(Self.frameRange) == [0..<60, 60..<120])
    }

    /// Project open derives exact cut candidates from the clip edges
    /// (`TimelineCutBoundaryCandidateStore.projectMetadata`); auto-snap reads
    /// those candidates, not the raw clip array.
    private static func seedOpenedProjectCutCandidates(on model: ContentViewModel) {
        model.timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: model.nleTimelineClips,
            cutBoundaries: [],
            totalFrames: model.nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
        )
    }

    private static func setAutoSnap(_ enabled: Bool, on model: ContentViewModel) {
        let key = "taption.clipAnalysis.subtitleAutoSnapToCut"
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        model.updateSubtitleAutoSnapToCutEnabled(enabled)
    }

    @Test
    func enablingAutoSnapAfterAnalysisPublishesOnceAndSurvivesUndoAndPersistence() throws {
        let entries = [
            NLESourceSubtitleEntry(startFrame: 0, endFrame: 58, text: "latest left", origin: .importedFile),
            NLESourceSubtitleEntry(startFrame: 62, endFrame: 120, text: "latest right", origin: .importedFile)
        ]
        let clips = [
            Self.clip(timeline: 0..<60, source: 0..<60),
            Self.clip(id: "clip_b", order: 1, timeline: 60..<120, source: 60..<120)
        ]
        let model = try Self.makeModel(clips: clips, entries: entries)
        Self.seedOpenedProjectCutCandidates(on: model)
        model.subtitleAutoSnapToCutEnabled = false
        let before = model.subtitles
        let probe = CanonicalTransactionProbe(model: model)

        Self.setAutoSnap(true, on: model)

        #expect(model.subtitles.map(Self.frameRange) == [0..<60, 60..<120])
        #expect(model.subtitles.map(\.text) == before.map(\.text))
        #expect(model.subtitles.map(\.id) == before.map(\.id))
        #expect(model.nleTimelineClips == clips)
        Self.expectCanonicalTransactionCounts(model, probe: probe, revisions: 1, undoEntries: 1, saveRequests: 1)
        #expect(model.timelineSubtitles.filter { !$0.isGap }.map(Self.frameRange) == [0..<60, 60..<120])
        let encoded = try JSONEncoder().encode(model.normalizedSourceSubtitleOverlays)
        let restored = try JSONDecoder().decode([String: NLESourceSubtitleOverlay].self, from: encoded)
        let reopened = try Self.makeModel(clips: clips, entries: entries)
        Self.seedOpenedProjectCutCandidates(on: reopened)
        for (key, overlay) in restored { reopened.nleSourceSubtitleStore.setOverlay(overlay, for: key) }
        #expect(reopened.reprojectSourceSubtitles(reason: "test_reopen"))
        #expect(reopened.subtitles.map(Self.frameRange) == [0..<60, 60..<120])

        Self.setAutoSnap(true, on: model)
        Self.expectCanonicalTransactionCounts(model, probe: probe, revisions: 1, undoEntries: 1, saveRequests: 1)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(model.normalizedSourceSubtitleOverlays.isEmpty)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles.map(Self.frameRange) == [0..<60, 60..<120])
        Self.setAutoSnap(false, on: model)
        #expect(model.subtitles.map(Self.frameRange) == [0..<60, 60..<120])
    }

    @Test
    func enablingAutoSnapLeavesNonCutGapsAndProjectEndpointsUntouched() throws {
        let entries = [
            NLESourceSubtitleEntry(startFrame: 5, endFrame: 28, text: "first", origin: .importedFile),
            NLESourceSubtitleEntry(startFrame: 32, endFrame: 90, text: "second", origin: .importedFile),
            NLESourceSubtitleEntry(startFrame: 200, endFrame: 298, text: "left", origin: .importedFile),
            NLESourceSubtitleEntry(startFrame: 302, endFrame: 450, text: "right", origin: .importedFile)
        ]
        let model = try Self.makeModel(clips: [
            Self.clip(timeline: 0..<300, source: 0..<300),
            Self.clip(id: "clip_b", order: 1, timeline: 300..<500, source: 300..<500)
        ], entries: entries)
        Self.seedOpenedProjectCutCandidates(on: model)
        model.subtitleAutoSnapToCutEnabled = false
        Self.setAutoSnap(true, on: model)
        #expect(model.subtitles.map(Self.frameRange) == [5..<28, 32..<90, 200..<300, 300..<450])
    }

    @Test
    func enablingAutoSnapWithoutCutsOrSubtitlesDoesNotCreateEdit() throws {
        for hasSubtitles in [true, false] {
            let model = try Self.makeModel(
                clips: [Self.clip(timeline: 0..<120, source: 0..<120)],
                entries: hasSubtitles ? [NLESourceSubtitleEntry(startFrame: 5, endFrame: 118, text: "preserved", origin: .importedFile)] : []
            )
            model.subtitleAutoSnapToCutEnabled = false
            let before = model.subtitles
            let revision = model.subtitleSourceRevision
            let undo = model.subtitleEditHistory.undoCount
            Self.setAutoSnap(true, on: model)
            #expect(model.subtitles == before)
            #expect(model.subtitleSourceRevision == revision)
            #expect(model.subtitleEditHistory.undoCount == undo)
        }
    }

    @Test
    func enablingAutoSnapUsesExactSourceFramesAtNonThirtyFPS() {
        for fps in [24.0, 59.94] {
            let model = ContentViewModel()
            model.videoState = VideoPresentationState(
                currentTime: 0, duration: 600 / fps, currentFrame: 0,
                totalFrames: 600, fps: fps,
                resolution: CGSize(width: 640, height: 360), sourceName: "snap-fixture.mp4"
            )
            model.timelineCutBoundaryCandidates = .exact(frames: [120, 300], totalFrames: 600)
            model.subtitles = [SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 118, fps: fps),
                end: FrameClockSync.time(for: 302, fps: fps), text: "preserved"
            )]
            model.subtitleAutoSnapToCutEnabled = false
            Self.setAutoSnap(true, on: model)
            #expect(model.subtitles.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) } == [120...300])
            #expect(model.timelineSubtitles.filter { !$0.isGap }.map {
                FrameClockSync.segmentFrameRange(for: $0, fps: fps)
            } == [120...300])
        }
    }

    @Test
    func enablingAutoSnapDuringAnalysisOrEditingPreservesActiveTransaction() throws {
        for busyOwner in 0..<4 {
            let model = try Self.makeModel(clips: [
                Self.clip(timeline: 0..<60, source: 0..<60),
                Self.clip(id: "clip_b", order: 1, timeline: 60..<120, source: 60..<120)
            ], entries: [
                NLESourceSubtitleEntry(startFrame: 0, endFrame: 58, text: "user edit", origin: .importedFile),
                NLESourceSubtitleEntry(startFrame: 62, endFrame: 120, text: "right", origin: .importedFile)
            ])
            model.subtitleAutoSnapToCutEnabled = false
            switch busyOwner {
            case 0: model.beginProgressiveClipAnalysisEditBatch()
            case 1: model.autoCaptionDefersCutAlignmentUntilBothComplete = true
            case 2: model.isSubtitleEditingSessionActive = true
            default: model.isNLEClipReorderPreviewSessionActive = true
            }
            let before = model.subtitles
            let revision = model.subtitleSourceRevision
            let undo = model.subtitleEditHistory.undoCount
            Self.setAutoSnap(true, on: model)
            #expect(model.subtitleAutoSnapToCutEnabled)
            #expect(model.subtitles == before)
            #expect(model.subtitleSourceRevision == revision)
            #expect(model.subtitleEditHistory.undoCount == undo)
            #expect(!model.autoCaptionRunAlignsCutsAndGaps)
        }
    }

    // MARK: - 트림 화살표 스냅 = 의도적 변형만 오버레이 기록

    @Test
    func trimArrowBoundarySyncRecordsIntentionalDeformationAsOverlayRevision() throws {
        let entry = NLESourceSubtitleEntry(
            startFrame: 100,
            endFrame: 200,
            text: "경계 자막",
            origin: .importedFile
        )
        let baseClip = Self.clip(timeline: 0..<200, source: 0..<200)
        let model = try Self.makeModel(clips: [baseClip], entries: [entry])
        let displayed = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(Self.frameRange(of: displayed) == 100..<200)

        // A trailing lengthen whose boundary sync stretched the touching
        // caption to the clip's new out point — the user-intent deformation.
        let extendedClip = Self.clip(timeline: 0..<260, source: 0..<260)
        let adjusted = Self.retimedSegment(displayed, startFrame: 100, endFrame: 260)
        let snapshotBefore = model.currentNLETimelineEditSnapshot()
        model.recordSourceSubtitleClipBoundarySyncDeformation(
            outcome: .adjusted(entry.id),
            adjustedSubtitles: [adjusted],
            updatedClip: extendedClip,
            edge: .trailing
        )
        model.nleTimelineClips = [extendedClip]
        model.registerNLETimelineEdit(before: snapshotBefore)

        let overlay = try #require(model.nleSourceSubtitleStore.overlays[Self.sourceKey])
        let revision = try #require(overlay.revision(for: entry.id))
        #expect(revision.kind == .edited)
        #expect(revision.entry?.frameRange == 100..<260)
        let stretched = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(Self.frameRange(of: stretched) == 100..<260)
        #expect(model.pendingSourceSubtitleOverlaysBeforeClipEdit == nil)

        // Undo restores the clip AND clears the deformation in one operation.
        #expect(model.undoSubtitleEdit())
        #expect(model.nleSourceSubtitleStore.overlays[Self.sourceKey]?.isEmpty ?? true)
        let restored = try #require(model.subtitles.first { $0.id == entry.id })
        #expect(Self.frameRange(of: restored) == 100..<200)
    }

    // MARK: - 레거시 프로젝트 완전 무영향

    @Test
    func legacyProjectsNeverTouchTheSourceSubtitleStore() throws {
        let model = ContentViewModel()
        #expect(!model.usesSourceSubtitleStructure)
        let segment = SubtitleSegment(
            index: 1,
            start: 1.0,
            end: 2.0,
            text: "레거시 자막"
        )
        model.subtitles = [segment]

        model.updateSubtitleText(for: segment.id, to: "레거시 수정")
        #expect(model.subtitles.first?.text == "레거시 수정")

        let before = model.subtitles
        model.deleteSubtitleRow(for: segment.id)
        #expect(model.subtitles.isEmpty)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)

        #expect(model.nleSourceSubtitleStore.overlays.isEmpty)
        #expect(model.nleSourceSubtitleStore.domains.isEmpty)
        #expect(model.latestSourceSubtitleProjection == nil)
    }

    // MARK: - 저장/내보내기 경로 호환: 투영 출력은 기존 세그먼트 계약 유지

    @Test
    func projectionOutputSatisfiesExistingSegmentContracts() throws {
        let first = NLESourceSubtitleEntry(
            startFrame: 30,
            endFrame: 90,
            text: "첫 번째",
            origin: .importedFile
        )
        let second = NLESourceSubtitleEntry(
            startFrame: 120,
            endFrame: 210,
            text: "두 번째",
            origin: .importedFile
        )
        let model = try Self.makeModel(
            clips: [Self.clip(timeline: 0..<300, source: 0..<300)],
            entries: [first, second]
        )
        // Timeline-ordered, 1-based contiguous indexes, no gap rows, exact
        // frame-grid seconds — the invariants SRT/FCPXML export and the
        // timeline caches already rely on.
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(SubtitleTimelineRows.areSortedByStartTime(model.subtitles))
        #expect(model.subtitles.allSatisfy { !$0.isGap })
        for segment in model.subtitles {
            let range = Self.frameRange(of: segment)
            #expect(segment.start == FrameClockSync.time(for: range.lowerBound, fps: Self.fps))
            #expect(segment.end == FrameClockSync.time(for: range.upperBound, fps: Self.fps))
        }
    }

    // MARK: - PERF20X1226 Wave 1: .finalier single-row text edit fast path & IME folding

    private static func makeLargeFinalierModel(
        subtitleCount: Int = 1_000,
        clipCount: Int = 178
    ) throws -> ContentViewModel {
        let clipFrames = 500
        let mediaFrames = clipCount * clipFrames + 1_000
        let clips: [AISSProjectMappedClip] = (0..<clipCount).map { idx in
            let start = idx * clipFrames
            return makeNLESaveClip(
                id: "clip_\(idx)",
                order: idx,
                sourcePath: sourcePath,
                startFrame: start,
                endFrame: start + clipFrames,
                sourceStartFrame: start,
                sourceEndFrame: start + clipFrames,
                sourceMediaFrameCount: mediaFrames,
                sourceInstanceID: "instance_large"
            )
        }
        let entries: [NLESourceSubtitleEntry] = (0..<subtitleCount).map { idx in
            let start = idx * 80
            return NLESourceSubtitleEntry(
                startFrame: start,
                endFrame: start + 60,
                text: "Original caption \(idx)",
                origin: .importedFile
            )
        }
        let model = ContentViewModel()
        model.nleTimelinePrimaryFPS = fps
        model.nleTimelineClips = clips
        model.sourceSubtitleKeyByClipIDOverride = Dictionary(
            uniqueKeysWithValues: clips.map { ($0.id, sourceKey) }
        )
        model.projectSourceSubtitleStructureEnabled = true
        let domain = try #require(
            NLESourceSubtitleDomain(
                fps: fps,
                mediaFrameCount: mediaFrames,
                entries: entries
            )
        )
        model.nleSourceSubtitleStore.promote(domain, for: sourceKey)
        #expect(model.reprojectSourceSubtitles(reason: "perf_w1_activation"))
        #expect(model.subtitles.count == subtitleCount)
        return model
    }

    @Test
    func finalierSingleRowTextEditFoldsIMEAndAdvancesRevisionOnceWithUndoRedo() throws {
        let model = try Self.makeLargeFinalierModel(subtitleCount: 1_000, clipCount: 178)
        let target = model.subtitles[500]
        let originalText = target.text
        let rev0 = model.subtitleSourceRevision

        model.updateSubtitleText(for: target.id, to: "안", isComposing: true)
        let rev1 = model.subtitleSourceRevision
        model.updateSubtitleText(for: target.id, to: "안녕", isComposing: true)
        let rev2 = model.subtitleSourceRevision
        model.updateSubtitleText(for: target.id, to: "안녕하세요", isComposing: false)
        let rev3 = model.subtitleSourceRevision

        #expect(rev1 == rev0 + 1)
        #expect(rev2 == rev1 + 1)
        #expect(rev3 == rev2 + 1)
        #expect(model.subtitleEditHistory.undoCount == 1)
        #expect(model.subtitles[500].text == "안녕하세요")
        let editedEntry = try #require(
            model.nleSourceSubtitleStore.resolved(for: Self.sourceKey)
                .first(where: { $0.id == target.id })?.entry
        )
        #expect(editedEntry.text == "안녕하세요")

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[500].text == originalText)
        #expect(model.nleSourceSubtitleStore.overlay(for: Self.sourceKey).isEmpty)

        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles[500].text == "안녕하세요")
        let redoneEntry = try #require(
            model.nleSourceSubtitleStore.resolved(for: Self.sourceKey)
                .first(where: { $0.id == target.id })?.entry
        )
        #expect(redoneEntry.text == "안녕하세요")
    }

    @Test
    func finalierTextEditAcrossDuplicateSourceEntryUpdatesBothRows() throws {
        let shared = NLESourceSubtitleEntry(
            startFrame: 0,
            endFrame: 60,
            text: "공유 자막",
            origin: .importedFile
        )
        // Two non-contiguous clips displaying the exact same source range.
        let clips = [
            Self.clip(id: "clip_0", order: 0, timeline: 0..<60, source: 0..<60),
            Self.clip(id: "clip_1", order: 1, timeline: 120..<180, source: 0..<60)
        ]
        let model = try Self.makeModel(clips: clips, entries: [shared])
        #expect(model.subtitles.count == 2)

        model.updateSubtitleText(for: model.subtitles[0].id, to: "동시 수정", isComposing: false)
        #expect(model.subtitles.map(\.text) == ["동시 수정", "동시 수정"])
    }

    @Test
    func benchmarkFinalierSingleRowTextEdit1000Subtitles178Clips() throws {
        let model = try Self.makeLargeFinalierModel(subtitleCount: 1_000, clipCount: 178)
        let target = model.subtitles[500]
        // Warm up once
        model.updateSubtitleText(for: target.id, to: "warmup", isComposing: false)
        let iterations = 20
        let started = ProcessInfo.processInfo.systemUptime
        for i in 0..<iterations {
            model.updateSubtitleText(for: target.id, to: "bench-\(i)", isComposing: false)
        }
        let elapsedMs = (ProcessInfo.processInfo.systemUptime - started) * 1_000
        let avgMs = elapsedMs / Double(iterations)
        print(
            String(
                format: "[PERF20X1226-BENCH] finalier_text_edit_20x_ms=%.3f avg_ms=%.3f",
                elapsedMs,
                avgMs
            )
        )
        #expect(model.subtitles[500].text == "bench-\(iterations - 1)")
    }
}
