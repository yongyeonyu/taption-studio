import AVFoundation
import Combine
import CoreGraphics
import Foundation
import UIKit
import UniformTypeIdentifiers
import Testing
@testable import Taption
import TaptionSubtitlePolicy

extension ContentViewModelTests {
    // MARK: - Edit Part 1 (originally lines 1123-2271)
    @Test func speakerAvatarCueEditPublishesTheWholeUpdatedSubtitleArraySynchronously() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "First line\nSecond line",
            speaker: "S1",
            speakerLineAssignments: ["S1", "S1"]
        )
        model.subtitles = [segment]
        var publishedValues: [[SubtitleSegment]] = []
        let publication = model.$subtitles
            .dropFirst()
            .sink { publishedValues.append($0) }

        let changed = model.applySpeakerAvatarEdit(
            segmentID: segment.id,
            lineIndex: 0,
            choice: .manual(SpeakerAvatarTileSelection(pack: .expression, tile: 4)),
            scope: .cue
        )

        #expect(changed)
        #expect(publishedValues == [model.subtitles])
        #expect(model.subtitles[0].speakerAvatarPerformance(at: 0)?.manualSelection?.tile == 4)
        #expect(model.subtitles[0].speakerAvatarPerformance(at: 1)?.manualSelection?.tile == 4)
        withExtendedLifetime(publication) {}
    }

    @Test func speakerAvatarExpressionOverridesOnlyTheCurrentCueWhileSpeakerModeStaysAutomatic() {
        let model = ContentViewModel(previewMode: false)
        var settings = model.subtitleStyleSettings
        settings.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        settings.setSpeakerAvatarPlaybackMode(.automatic, for: 0)
        model.subtitleStyleSettings = settings
        let first = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First",
            speaker: "00",
            speakerLineAssignments: ["00"]
        )
        let second = SubtitleSegment(
            index: 2,
            start: 1,
            end: 2,
            text: "Second",
            speaker: "00",
            speakerLineAssignments: ["00"]
        )
        model.subtitles = [first, second]

        let changed = model.applySpeakerAvatarEdit(
            segmentID: first.id,
            lineIndex: 0,
            choice: .manual(SpeakerAvatarTileSelection(pack: .expression, tile: 9)),
            scope: .cue
        )

        #expect(changed)
        #expect(model.subtitleStyleSettings.speakerAvatarBehavior(for: 0).mode == .automatic)
        #expect(model.subtitles[0].speakerAvatarPerformance(at: 0)?.manualSelection?.tile == 9)
        #expect(model.subtitles[0].speakerAvatarPerformance(at: 0)?.modeOverride == .manual)
        #expect(model.subtitles[1].speakerAvatarPerformance(at: 0)?.manualSelection == nil)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, second])
    }

    @Test func speakerAvatarChoiceReplacesWarmAutomaticAndFixedPresentationAndRoundTrips() throws {
        for mode in [
            SpeakerAvatarPlaybackMode.automatic,
            SpeakerAvatarPlaybackMode.representative
        ] {
            let model = ContentViewModel(previewMode: false)
            var settings = model.subtitleStyleSettings
            settings.setSpeakerAvatarCharacter(
                SpeakerAvatarBuiltInPacks.defaultCharacter,
                for: 0
            )
            settings.setSpeakerAvatarPlaybackMode(mode, for: 0)
            model.subtitleStyleSettings = settings
            let segment = SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "Current subtitle",
                speaker: "00",
                speakerLineAssignments: ["00"]
            )
            model.subtitles = [segment]
            model.resetSubtitleSaveBaseline()
            _ = model.timelineDerivedState()

            let changed = model.applySpeakerAvatarEdit(
                segmentID: segment.id,
                lineIndex: 0,
                choice: .manual(
                    SpeakerAvatarTileSelection(pack: .expression, tile: 9)
                ),
                scope: .cue
            )

            #expect(changed)
            let cache = model.timelineDerivedState()
            let presented = model.activeSubtitleSegment(
                using: cache,
                activeSubtitleID: segment.id
            )
            #expect(
                presented?.speakerAvatarPerformance(at: 0)?
                    .manualSelection?.tile == 9
            )
            #expect(model.unsavedSubtitleChanges.hasMetadataChange(for: segment.id))

            let snapshot = try #require(
                SubtitleMetadataSidecar.snapshot(
                    for: model.correctedSubtitlesForCurrentFPS(),
                    styleSettings: model.subtitleStyleSettings
                )
            )
            let data = try JSONEncoder().encode(snapshot)
            let decoded = try JSONDecoder().decode(
                SubtitleMetadataSidecar.self,
                from: data
            )
            let reopened = decoded.applying(to: [segment])
            #expect(reopened.didApplySegmentMetadata)
            #expect(
                reopened.subtitles[0].speakerAvatarPerformance(at: 0)?
                    .manualSelection?.tile == 9
            )
        }
    }

    @Test func presentingSubtitleWarningsUpdatesBottomStatusAndEmitsOneDiagnostic() {
        var events: [(String, [String: AutomationLogValue])] = []
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                events.append((event, fields))
            }
        )
        let segmentID = UUID()

        model.presentSubtitleWarningDetails(
            segmentID: segmentID,
            displayIndex: 3,
            warningMessages: [
                "Subtitle timing overlaps another caption.",
                "Speech recognition confidence is low."
            ]
        )

        #expect(
            model.statusMessage ==
                "Subtitle 3 warning: Subtitle timing overlaps another caption. "
                + "• Speech recognition confidence is low."
        )
        let warningEvents = events.filter { $0.0 == "subtitle_warning_details_presented" }
        #expect(warningEvents.count == 1)
        #expect(warningEvents.first?.1["segment_id"] == .string(segmentID.uuidString))
        #expect(warningEvents.first?.1["display_index"] == .int(3))
        #expect(warningEvents.first?.1["warning_count"] == .int(2))
    }

    @Test func textEditDiagnosticsDistinguishNoChangeAndLinkPublishedMutationAndHistory() throws {
        var events: [(String, [String: AutomationLogValue])] = []
        let model = ContentViewModel(previewMode: true, automationLogger: { events.append(($0, $1)) })
        let segment = model.subtitles[1]
        let revisionBefore = model.subtitleSourceRevision
        let missingID = UUID()
        model.updateSubtitleText(for: missingID, to: "비밀 본문")
        model.updateSubtitleText(for: segment.id, to: segment.text)
        model.updateSubtitleText(for: segment.id, to: "비밀 본문😀", isComposing: true)

        let results = events.filter { $0.0 == "subtitle_text_edit_result" }.map(\.1)
        #expect(results.count == 3)
        #expect(results[0]["outcome"] == .string("target_missing"))
        #expect(results[0]["segment_id"] == .string(missingID.uuidString))
        #expect(results[0]["mutation_id"] == .string(""))
        #expect(results[1]["outcome"] == .string("unchanged"))
        #expect(results[1]["before_subtitles_revision"] == .int(revisionBefore))
        #expect(results[1]["subtitles_revision"] == .int(revisionBefore))
        #expect(results[1]["mutation_id"] == .string(""))
        #expect(results[2]["outcome"] == .string("applied"))
        #expect(results[2]["is_composing"] == .bool(true))
        #expect(results[2]["requested_utf16_length"] == .int(7))
        #expect(results[2]["subtitles_revision"] == .int(model.subtitleSourceRevision))
        let published = try #require(events.last { $0.0 == "subtitle_committed_presentation_published" })
        #expect(results[2]["mutation_id"] == published.1["mutation_id"])
        #expect(results[2]["mutation_id"] != .string(""))

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[1].text == segment.text)
        let undo = try #require(events.last { $0.0 == "subtitle_edit_undone" })
        #expect(undo.1["current_frame"] == .int(model.videoState.currentFrame))
        #expect(undo.1["selected_segment_id"] == .string(segment.id.uuidString))
        #expect(undo.1["mutation_id"] == .string("subtitle-r\(model.subtitleSourceRevision)"))
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles[1].text == "비밀 본문😀")
        let redo = try #require(events.last { $0.0 == "subtitle_edit_redone" })
        #expect(redo.1["current_frame"] == .int(model.videoState.currentFrame))
        #expect(redo.1["selected_segment_id"] == .string(segment.id.uuidString))
        #expect(redo.1["mutation_id"] == .string("subtitle-r\(model.subtitleSourceRevision)"))
        for fields in results + [undo.1, redo.1] {
            #expect(fields["text"] == nil && fields["new_text"] == nil)
            #expect(!fields.values.contains(.string("비밀 본문😀")))
        }
    }

    @Test func updateSubtitleTextReplacesMatchingSegment() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[1].id

        model.updateSubtitleText(for: segmentID, to: "Updated subtitle text")

        #expect(model.subtitles[1].text == "Updated subtitle text")
        #expect(model.selectedSubtitleID == segmentID)
        #expect(model.subtitles[0].text == SubtitleSegment.examples[0].text)
        #expect(model.statusMessage == AppUIStrings.subtitleTextEditedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(model.unsavedSubtitleChanges.hasTextChange(for: segmentID))
        #expect(!model.unsavedSubtitleChanges.hasTimingChange(for: segmentID))
    }

    /// EDX929B255 ①: a debounced commit that lands mid-Hangul-composition
    /// ('소설ㄱ') folds into the next commit of the row, so undo returns to the
    /// text before the syllable instead of the half-composed jamo.
    @Test func compositionTextCommitsFoldIntoOneUndoStep() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[1].id
        model.updateSubtitleText(for: segmentID, to: "소설")
        let undoCountBefore = model.subtitleEditHistory.undoCount

        model.updateSubtitleText(for: segmentID, to: "소설ㄱ", isComposing: true)
        model.updateSubtitleText(for: segmentID, to: "소설가", isComposing: true)
        model.updateSubtitleText(for: segmentID, to: "소설가 ", isComposing: false)

        #expect(model.subtitleEditHistory.undoCount == undoCountBefore + 1)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[1].text == "소설")
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles[1].text == "소설가 ")

        // A finished (non-composing) commit is its own undo step again.
        model.updateSubtitleText(for: segmentID, to: "소설가 끝")
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[1].text == "소설가 ")
    }

    @Test func unchangedCompositionCommitSeparatesFollowingUndo() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[1].id
        model.updateSubtitleText(for: segmentID, to: "소설")
        model.updateSubtitleText(for: segmentID, to: "소설가", isComposing: true)
        let undoCount = model.subtitleEditHistory.undoCount
        model.updateSubtitleText(for: segmentID, to: "소설가", isComposing: false)
        #expect(model.subtitleEditHistory.undoCount == undoCount)
        model.updateSubtitleText(for: segmentID, to: "소설가!")
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[1].text == "소설가")
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[1].text == "소설")
    }

    @Test func compositionFoldNeverCrossesRowsOrUndo() {
        let model = ContentViewModel(previewMode: true)
        let first = model.subtitles[0].id
        let second = model.subtitles[1].id
        let secondOriginal = model.subtitles[1].text

        model.updateSubtitleText(for: first, to: "ㄱ", isComposing: true)
        model.updateSubtitleText(for: second, to: "다른 행")
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[1].text == secondOriginal)
        #expect(model.subtitles[0].text == "ㄱ")

        model.updateSubtitleText(for: first, to: "가", isComposing: true)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[0].text == "ㄱ")
    }

    @Test func proofreadingReplacementCreatesOneUndoAndPreservesCueMetadata() throws {
        let model = ContentViewModel(previewMode: true)
        let target = SubtitleSegment(
            index: 1,
            start: 1.25,
            end: 3.5,
            text: "이렇게 하면 되요",
            speaker: "S2",
            speakerLineAssignments: ["S2"],
            source: "proofreading-fixture"
        )
        let untouched = SubtitleSegment(
            index: 2,
            start: 4,
            end: 5,
            text: "다른 자막",
            speaker: "S1"
        )
        model.subtitles = [target, untouched]
        let coordinator = SubtitleProofreadingCoordinator { _, _ in
            (.unavailable, [])
        }
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (target.text as NSString)
                    .range(of: "되요").location,
                in: target.text
            )
        )
        coordinator.begin(
            SubtitleProofreadingRequest(
                segmentID: target.id,
                sourceText: target.text,
                sourceRevision: model.subtitleSourceRevision,
                wordRange: range,
                anchorScreenRect: .zero
            )
        )
        let replacement = try #require(coordinator.wordReplacement("돼요"))

        model.updateSubtitleText(for: replacement.0, to: replacement.1)

        let updated = try #require(model.subtitles.first)
        #expect(updated.text == "이렇게 하면 돼요")
        #expect(updated.start == target.start)
        #expect(updated.end == target.end)
        #expect(updated.speaker == target.speaker)
        #expect(updated.speakerLineAssignments == target.speakerLineAssignments)
        #expect(updated.speakerAvatarLinePerformances == target.speakerAvatarLinePerformances)
        #expect(updated.source == target.source)
        #expect(model.subtitles[1] == untouched)
        #expect(model.subtitleUndoCount == 1)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [target, untouched])
        #expect(!model.undoSubtitleEdit())
    }

    @Test func textOnlyEditPatchesTimelineAndScriptCachesWithoutTimingRebuild() {
        let model = ContentViewModel(previewMode: false)
        let segments = (0..<12).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index) + 0.8,
                text: "Caption \(index)"
            )
        }
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 12,
            currentFrame: 0,
            totalFrames: 360,
            fps: 30,
            resolution: .zero,
            sourceName: "cache.mp4"
        )
        model.subtitles = segments
        let target = segments[6]
        let previousRevision = model.subtitleSourceRevision
        _ = model.timelineDerivedState()
        _ = model.scriptEditableSegments

        model.updateSubtitleText(for: target.id, to: "즉시 반영")

        let cache = model.timelineDerivedState()
        #expect(model.subtitleSourceRevision == previousRevision + 1)
        #expect(cache.signature.sourceFingerprint == model.subtitleSourceRevision)
        #expect(cache.displayedSubtitleFrameIndex.segment(id: target.id)?.text == "즉시 반영")
        #expect(cache.timelineSubtitleFrameIndex.segment(id: target.id)?.text == "즉시 반영")
        #expect(cache.playbackBoundarySnapshot.activeSubtitleProjection(currentFrame: 185)?.segment.text == "즉시 반영")
        #expect(model.scriptEditableSegments.first(where: { $0.id == target.id })?.text == "즉시 반영")
        #expect(cache.displayedSubtitleFrameIndex.segment(id: target.id)?.start == target.start)
        #expect(cache.displayedSubtitleFrameIndex.segment(id: target.id)?.end == target.end)
    }

    @Test func successfulSRTExportClearsUnsavedSubtitleMarkers() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "Saved clean")
        #expect(model.unsavedSubtitleChanges.hasTextChange(for: segmentID))

        model.handleSRTExportCompletion(.success(URL(fileURLWithPath: "/tmp/Saved clean.srt")))

        #expect(model.unsavedSubtitleChanges.isEmpty)
    }

    @Test func selectingSubtitleOverridesActiveSubtitleWhilePaused() {
        let model = ContentViewModel(previewMode: true)
        let selectedID = model.subtitles[0].id

        model.selectSubtitle(selectedID)

        #expect(model.selectedSubtitleID == selectedID)
        #expect(model.activeSubtitleID == selectedID)
        #expect(model.activeSubtitleText == model.subtitles[0].text)
    }

    @Test func repeatedSameSubtitleSelectionPublishesOnce() {
        var events: [(String, [String: AutomationLogValue])] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append((event, fields))
        })
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Subtitle")
        model.subtitles = [segment]

        var rootPublishCount = 0
        let cancellable = model.objectWillChange.sink { _ in rootPublishCount += 1 }
        defer { cancellable.cancel() }

        // The first selection legitimately publishes (it also drives activeSubtitleID);
        // what must cost nothing is every repeat.
        model.selectSubtitle(segment.id)
        let publishesForRealSelection = rootPublishCount

        // Text-focus acquisition re-routed selectSubtitle 13x for one row on launch,
        // and each unchanged @Published write re-invalidated the editor root.
        for _ in 0..<12 {
            model.selectSubtitle(segment.id)
        }

        #expect(model.selectedSubtitleID == segment.id)
        #expect(rootPublishCount == publishesForRealSelection)
        #expect(events.filter { $0.0 == "subtitle_row_selected" }.count == 1)
    }

    @Test func repeatedSameSubtitleSelectionKeepsVoiceScriptSelectionInSync() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Subtitle")
        model.subtitles = [segment]
        model.selectSubtitle(segment.id)

        model.voiceScriptState.isActive = true
        model.voiceScriptState.selectedSegmentID = nil

        // The idempotent guard must still reconcile dependent state it would otherwise skip.
        model.selectSubtitle(segment.id)

        #expect(model.voiceScriptState.selectedSegmentID == segment.id)
    }

    @Test func selectingSubtitlePreservesClipFocusAndSyncedSelectionFollowsTargetFrame() {
        var events: [(String, [String: AutomationLogValue])] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            events.append((event, fields))
        })
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Subtitle")
        model.subtitles = [segment]
        model.selectedNLEClipID = "clip_0_first"

        model.selectSubtitle(segment.id)

        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(!events.contains { $0.0 == "nle_clip_selection_cleared_for_subtitle_selection" })

        model.selectedNLEClipID = "clip_1_second"
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/clip_0_first.mov",
                startFrame: 0,
                endFrame: 30,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            ),
            makeNLESaveClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/clip_1_second.mov",
                startFrame: 30,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            )
        ]
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: .zero,
            sourceName: "select-sync.mp4"
        )

        model.selectSubtitleAndSyncPlayback(segment.id)

        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.selectedNLEClipID == "clip_0_first")
        let syncEvent = events.last {
            $0.0 == "nle_clip_selection_synchronized_for_subtitle_selection"
        }
        #expect(syncEvent?.1["previous_clip_id"] == .string("clip_1_second"))
        #expect(syncEvent?.1["selected_clip_id"] == .string("clip_0_first"))
        #expect(syncEvent?.1["target_frame"] == .int(0))
        #expect(syncEvent?.1["source"] == .string("select_subtitle_sync_playback"))
    }

    @Test func selectingSubtitleWithPlayheadSyncMovesToSegmentStartAndKeepsSelection() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "select-sync.mp4"
        )
        model.subtitles = [first, second]

        model.selectSubtitleAndSyncPlayback(second.id)

        #expect(model.selectedSubtitleID == second.id)
        #expect(model.activeSubtitleID == second.id)
        #expect(model.activeSubtitleText == "Second")
        #expect(model.videoState.currentFrame == 120)
        #expect(abs(model.videoState.currentTime - 4.0) < 0.0001)
    }

    @Test func selectingSubtitleWithPreferredFrameUsesTappedTimelineFrame() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 2.0, end: 4.0, text: "Tapped")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "select-sync.mp4"
        )
        model.subtitles = [segment]

        model.selectSubtitleAndSyncPlayback(segment.id, preferredFrame: 75)

        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.activeSubtitleID == segment.id)
        #expect(model.videoState.currentFrame == 75)
        #expect(abs(model.videoState.currentTime - 2.5) < 0.0001)
    }

    @Test func selectingSubtitleWithPlayheadSyncIgnoresStalePlaybackCallbackUntilTargetFrameArrives() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 30,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "select-sync.mp4"
        )
        model.subtitles = [first, second]

        model.selectSubtitleAndSyncPlayback(second.id)
        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 30)

        #expect(model.selectedSubtitleID == second.id)

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 135)
        #expect(model.selectedSubtitleID == second.id)

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 30)
        #expect(model.selectedSubtitleID == first.id)
    }

    @Test func timelineScrubSelectsSilentGapRow() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-scrub.mp4"
        )
        model.subtitles = [first, second]

        let expectedGapID = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 2.0) < 0.0001
        }?.id
        var scrubTransactions: [PlaybackActiveSubtitleVisualTransaction] = []
        let cancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .filter { $0.sourceName == "gap-scrub.mp4" }
            .sink { scrubTransactions.append($0) }

        model.scrubTimelineNavigation(toFrame: 45, finished: false)

        withExtendedLifetime(cancellable) {
            #expect(model.selectedSubtitleID == nil)
            // Owner (2026-07-29): the silence row highlights too, so the root
            // active id now falls back to the gap-inclusive projection instead
            // of leaving the paused editor with nothing highlighted. The leaf
            // bus still carries the same row.
            #expect(model.activeSubtitleID == expectedGapID)
            #expect(scrubTransactions.last?.presentationSource == .timelineTrackpad)
            #expect(scrubTransactions.last?.activeSubtitleID == expectedGapID)
            #expect(scrubTransactions.last?.activeSubtitleText == "")
        }
    }

    @Test func playbackSyncClearsSelectionInSilentGap() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-play.mp4"
        )
        model.subtitles = [first, second]

        model.selectedSubtitleID = first.id
        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 45)

        #expect(model.selectedSubtitleID == nil)
    }

    @Test func assignNextSpeakerCyclesSpeakerAndRegistersUndo() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Speaker test", speaker: "00")
        model.subtitles = [segment]

        model.assignNextSpeaker(to: segment.id)

        #expect(model.subtitles[0].speaker == "01")
        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSpeakerAssignedMessage)
        #expect(model.canUndoSubtitleEdit == true)

        model.undoSubtitleEdit()
        #expect(model.subtitles[0].speaker == "00")
    }

    @Test func assignNextSpeakerCyclesSpecificLineAndAllowsNone() {
        let model = ContentViewModel(previewMode: false)
        // "None" is the last stop of the per-line cycle
        // (nil -> S1 -> ... -> last slot -> nil), so line 1 has to start on the
        // final slot. A literal "02" here predated S4 and stopped proving the
        // "allows none" half once the diarization cap went 3 -> 4.
        let lastSlotID = SpeakerPresentation.directAssignmentSlots.last?.id
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00",
            speakerLineAssignments: ["00", lastSlotID]
        )
        model.subtitles = [segment]

        model.assignNextSpeaker(to: segment.id, lineIndex: 1, lineCount: 2)

        #expect(model.subtitles[0].speaker == "00")
        #expect(model.subtitles[0].speakerLineAssignments == ["00"])
        #expect(model.subtitles[0].resolvedSpeakerLineAssignments(lineCount: 2) == ["00", nil])
        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSpeakerAssignedMessage)
    }

    @Test func seekingClearsManualSubtitleSelection() {
        let model = ContentViewModel(previewMode: true)
        let selectedID = model.subtitles[2].id

        model.selectSubtitle(selectedID)
        model.stepFrame(1)

        #expect(model.selectedSubtitleID == nil)
    }

    /// BUG-012: next frame at the end moved the playhead past the timeline.
    @Test func stepFrameStopsAtBothEndsOfTheTimeline() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 299.0 / 30.0,
            duration: 10,
            currentFrame: 299,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "step.mp4"
        )

        for _ in 0..<4 { model.stepFrame(1) }
        #expect(model.videoState.currentFrame == 300)

        model.stepFrame(-1)
        #expect(model.videoState.currentFrame == 299)

        model.stepFrame(-1_000)
        #expect(model.videoState.currentFrame == 0)
    }

    @Test func videoFrameJumpSeeksToClampedFrameAndUpdatesStatus() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "jump.mp4"
        )

        model.jumpToFrame(90)

        #expect(model.videoState.currentFrame == 90)
        #expect(abs(model.videoState.currentTime - 3.0) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.videoFrameJumpedMessage(90))

        model.jumpToFrame(999)

        #expect(model.videoState.currentFrame == 300)
        #expect(model.statusMessage == AppUIStrings.videoFrameJumpedMessage(300))
    }

    @Test func videoFrameJumpPreviewSeeksLiveAndCancelRestoresOriginalFrame() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 2,
            duration: 10,
            currentFrame: 60,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "jump.mp4"
        )

        model.previewFrameJump(to: 75)

        #expect(model.videoState.currentFrame == 75)
        #expect(abs(model.videoState.currentTime - 2.5) < 0.0001)
        #expect(recorder.events.last?.0 == "video_frame_jump_previewed")
        #expect(recorder.events.last?.1["target_frame"] == .int(75))

        model.rollbackPreviewedFrameJump(to: 60)

        #expect(model.videoState.currentFrame == 60)
        #expect(abs(model.videoState.currentTime - 2.0) < 0.0001)
        #expect(recorder.events.last?.0 == "video_frame_jump_cancelled")
        #expect(recorder.events.last?.1["restored_frame"] == .int(60))
    }

    @Test func openingVideoInfoLogsCurrentMetadata() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 1,
            duration: 3,
            currentFrame: 30,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720),
            sourceName: "info.mp4",
            details: VideoFileExtendedMetadata(
                container: "MP4",
                codec: "H.264 / AVC",
                bitrate: 9_200_000,
                audioSummary: "1 track | AAC | 2 ch | 48.0 kHz",
                recordedDate: "2026-05-29 00:14:22 +0900",
                cameraSummary: "Apple | iPhone 17 Pro",
                locationSummary: "37.33490, -122.00902 | 12.5m",
                colorPrimaries: "BT.709",
                transferFunction: "BT.709",
                yCbCrMatrix: "BT.709 | Video range",
                chromaSubsampling: "4:2:0",
                pixelFormat: "420V",
                hdrSummary: "SDR"
            )
        )

        model.openVideoInfo()

        #expect(recorder.events.last?.0 == "video_info_opened")
        #expect(recorder.events.last?.1["filename"] == .string("info.mp4"))
        #expect(recorder.events.last?.1["duration"] == .double(3.0))
        #expect(recorder.events.last?.1["fps"] == .double(30.0))
        #expect(recorder.events.last?.1["total_frames"] == .int(90))
        #expect(recorder.events.last?.1["resolution"] == .string("1280x720 | 30fps"))
        #expect(recorder.events.last?.1["recorded"] == .string("2026-05-29 00:14:22 +0900"))
        #expect(recorder.events.last?.1["camera"] == .string("Apple | iPhone 17 Pro"))
        #expect(recorder.events.last?.1["location"] == .string("37.33490, -122.00902 | 12.5m"))
        #expect(recorder.events.last?.1["container"] == .string("MP4"))
        #expect(recorder.events.last?.1["codec"] == .string("H.264 / AVC"))
        #expect(recorder.events.last?.1["bitrate_bps"] == .int(9_200_000))
        #expect(recorder.events.last?.1["audio"] == .string("1 track | AAC | 2 ch | 48.0 kHz"))
        #expect(recorder.events.last?.1["pixel_format"] == .string("420V"))
        #expect(recorder.events.last?.1["chroma"] == .string("4:2:0"))
        #expect(recorder.events.last?.1["color_primaries"] == .string("BT.709"))
        #expect(recorder.events.last?.1["transfer"] == .string("BT.709"))
        #expect(recorder.events.last?.1["ycbcr_matrix"] == .string("BT.709 | Video range"))
        #expect(recorder.events.last?.1["hdr"] == .string("SDR"))
        #expect(recorder.events.last?.1["metadata_status"] == .string("resolved"))
        #expect(recorder.events.last?.1["displayed_row_count"] != nil)
        #expect(recorder.events.last?.1["displayed_rows"] != nil)
        #expect(recorder.events.last?.1["status"] == .string("ok"))
    }

    @Test func openingUnreadVideoInfoWithoutASourceReferenceFailsClosed() {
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
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "unresolved.mp4",
            details: .empty
        )
        model.nleTimelineClips = []

        model.openVideoInfo()

        let fields = recorder.events.last?.1
        #expect(recorder.events.last?.0 == "video_info_opened")
        #expect(fields?["source_count"] == .int(0))
        #expect(fields?["metadata_status"] == .string("unavailable"))
        #expect(fields?["status"] == .string("unavailable"))
        #expect(fields?["reason"] == .string("no_source_reference"))
        #expect(fields?["codec"] == nil)
        #expect(fields?["container"] == nil)
        #expect(fields?["displayed_rows"] == nil)
    }

    @Test func updateSubtitleTimingReplacesMatchingSegmentAndClampsEnd() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id
        let fps = model.canvasVideoState.normalizedFPS

        model.updateSubtitleTiming(for: segmentID, startText: "01:02", endText: "01:01")

        let updatedRange = FrameClockSync.segmentFrameRange(for: model.subtitles[0], fps: fps)
        let expectedStartFrame = FrameClockSync.frame(for: 62, fps: fps, mode: .nearest)
        #expect(updatedRange.lowerBound == expectedStartFrame)
        #expect(updatedRange.upperBound == expectedStartFrame + 1)
        #expect(model.subtitles[0].start == FrameClockSync.time(for: expectedStartFrame, fps: fps))
        #expect(model.subtitles[0].end == FrameClockSync.time(for: expectedStartFrame + 1, fps: fps))
        #expect(model.selectedSubtitleID == segmentID)
        #expect(model.statusMessage == AppUIStrings.subtitleTimingEditedMessage)
        #expect(model.unsavedSubtitleChanges.hasTimingChange(for: segmentID))
        #expect(!model.unsavedSubtitleChanges.hasTextChange(for: segmentID))
    }

    @Test func equalTimeFieldDeltasMoveSelectedSegmentWholeAndShiftFollowing() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "Third")
        model.subtitles = [first, second, third]
        let fps = model.canvasVideoState.normalizedFPS

        // Moving both boundaries by the same frame delta is a whole-segment
        // translation, so following rows inherit that exact delta.
        model.updateSubtitleTiming(
            for: first.id,
            startText: "00:02",
            endText: "00:03"
        )

        let startFrame = FrameClockSync.frame(for: 1.0, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: 2.0, fps: fps, mode: .nearest)
        let deltaFrames = FrameClockSync.frame(for: 2.0, fps: fps, mode: .nearest) - startFrame
        let deltaSeconds = FrameClockSync.time(for: deltaFrames, fps: fps)

        // Selected segment moved as a whole and retained its duration.
        #expect(model.subtitles[0].start == FrameClockSync.time(for: startFrame + deltaFrames, fps: fps))
        #expect(model.subtitles[0].end == FrameClockSync.time(for: endFrame + deltaFrames, fps: fps))
        // Every following segment shifted by the same delta.
        #expect(abs(model.subtitles[1].start - (3.0 + deltaSeconds)) < 0.001)
        #expect(abs(model.subtitles[1].end - (4.0 + deltaSeconds)) < 0.001)
        #expect(abs(model.subtitles[2].start - (5.0 + deltaSeconds)) < 0.001)
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.statusMessage == AppUIStrings.subtitleTimingEditedMessage)
    }

    @Test func frameTimeEditAllowsOverlapNegativeTimingAndOneUndoCommit() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1, end: 3, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
        model.subtitles = [first, second]
        let fps = model.videoState.normalizedFPS

        model.updateSubtitleTimingFrames(
            for: first.id,
            startFrame: -15,
            endFrame: 105
        )

        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[0].start,
            fps: fps
        ) == -15)
        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[0].end,
            fps: fps
        ) == 105)
        #expect(model.timelineDerivedState().overlappingSubtitleIDs == Set([first.id, second.id]))
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, second])
        #expect(!model.undoSubtitleEdit())
    }

    @Test func equalFrameDeltasPreserveEveryDurationPastVideoTail() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
        model.subtitles = [first, second]
        let fps = model.videoState.normalizedFPS
        let firstStart = SubtitleTimeEditing.signedFrame(for: first.start, fps: fps)
        let firstEnd = SubtitleTimeEditing.signedFrame(for: first.end, fps: fps)
        let secondStart = SubtitleTimeEditing.signedFrame(for: second.start, fps: fps)
        let secondEnd = SubtitleTimeEditing.signedFrame(for: second.end, fps: fps)

        model.updateSubtitleTimingFrames(
            for: first.id,
            startFrame: firstStart + 60,
            endFrame: firstEnd + 60
        )

        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[0].start,
            fps: fps
        ) == firstStart + 60)
        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[0].end,
            fps: fps
        ) == firstEnd + 60)
        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[1].start,
            fps: fps
        ) == secondStart + 60)
        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[1].end,
            fps: fps
        ) == secondEnd + 60)
        #expect(model.timelineDerivedState().timelineTotalFrames >= secondEnd + 60)
    }

    @Test func leadingOverflowTranslatesEveryTimelineAnchorAndUndoRedoAsOneEdit() throws {
        let model = ContentViewModel(previewMode: false)
        let fps = 30.0
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: fps,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Source.mov",
            details: .empty
        )
        model.nleTimelinePrimaryFPS = fps
        let clip = makeNLESaveClip(
            id: "clip",
            order: 0,
            sourcePath: "/tmp/Source.mov",
            startFrame: 0,
            endFrame: 120,
            sourceStartFrame: 0,
            sourceEndFrame: 120,
            sourceMediaFrameCount: 120,
            fps: fps
        )
        model.nleTimelineClips = [clip]
        let first = SubtitleSegment(
            index: 1,
            start: FrameClockSync.time(for: 10, fps: fps),
            end: FrameClockSync.time(for: 20, fps: fps),
            text: "First"
        )
        let second = SubtitleSegment(
            index: 2,
            start: FrameClockSync.time(for: 40, fps: fps),
            end: FrameClockSync.time(for: 50, fps: fps),
            text: "Second"
        )
        model.subtitles = [first, second]
        model.timelineCutBoundaryCandidates = .detected(frames: [45], totalFrames: 120)
        model.timelineMarkers = TimelineMarkerStore(
            markers: [TimelineMarker(id: "marker", frame: 60, label: "Anchor")]
        )
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 1, end: 2)]

        model.updateSubtitleTimingFrames(
            for: first.id,
            startFrame: -5,
            endFrame: 5,
            movesPreviousSubtitles: false,
            movesFollowingSubtitles: false
        )

        let leading = try #require(model.timelineFillerState.leading)
        #expect(leading.startFrame == 0)
        #expect(leading.endFrame == 5)
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [5])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [125])
        #expect(model.subtitles.map {
            SubtitleTimeEditing.signedFrame(for: $0.start, fps: fps)
        } == [0, 45])
        #expect(model.subtitles.map {
            SubtitleTimeEditing.signedFrame(for: $0.end, fps: fps)
        } == [10, 55])
        #expect(model.timelineCutBoundaryCandidates.candidates.contains {
            $0.kind == .detected && $0.frame == 50
        })
        #expect(model.timelineMarkers.markers.map(\.frame) == [65])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(
                start: FrameClockSync.time(for: 35, fps: fps),
                end: FrameClockSync.time(for: 65, fps: fps)
            )
        ])
        #expect(model.videoState.totalFrames == 125)

        #expect(model.undoSubtitleEdit())
        #expect(model.timelineFillerState == .empty)
        #expect(model.nleTimelineClips == [clip])
        #expect(model.subtitles == [first, second])
        #expect(model.timelineCutBoundaryCandidates.candidates.contains {
            $0.kind == .detected && $0.frame == 45
        })
        #expect(model.timelineMarkers.markers.map(\.frame) == [60])
        #expect(model.waveformSpeechRanges == [WaveformSpeechRange(start: 1, end: 2)])
        #expect(model.videoState.totalFrames == 120)
        #expect(model.redoSubtitleEdit())
        #expect(model.timelineFillerState.leading?.endFrame == 5)
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [5])
        #expect(model.timelineMarkers.markers.map(\.frame) == [65])
    }

    @Test func trailingOverflowPublishesExtendedTimelineAndUndoRestoresIt() throws {
        let model = ContentViewModel(previewMode: false)
        let fps = 30.0
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: fps,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Source.mov",
            details: .empty
        )
        let clip = makeNLESaveClip(
            id: "clip",
            order: 0,
            sourcePath: "/tmp/Source.mov",
            startFrame: 0,
            endFrame: 120,
            sourceStartFrame: 0,
            sourceEndFrame: 120,
            sourceMediaFrameCount: 120,
            fps: fps
        )
        model.nleTimelinePrimaryFPS = fps
        model.nleTimelineClips = [clip]
        let segment = SubtitleSegment(
            index: 1,
            start: FrameClockSync.time(for: 100, fps: fps),
            end: FrameClockSync.time(for: 110, fps: fps),
            text: "Tail"
        )
        model.subtitles = [segment]

        model.updateSubtitleTimingFrames(
            for: segment.id,
            startFrame: 120,
            endFrame: 130,
            movesPreviousSubtitles: false,
            movesFollowingSubtitles: false
        )

        let trailing = try #require(model.timelineFillerState.trailing)
        #expect(trailing.startFrame == 120)
        #expect(trailing.endFrame == 130)
        #expect(model.nleTimelineClips == [clip])
        #expect(model.videoState.totalFrames == 130)
        #expect(model.timelineDerivedState().timelineTotalFrames == 130)
        #expect(model.undoSubtitleEdit())
        #expect(model.timelineFillerState == .empty)
        #expect(model.videoState.totalFrames == 120)
        #expect(model.subtitles == [segment])
    }

    @Test func leadingOverflowPreviewMatchesApplyWithoutMutatingCanonicalTimeline() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1, end: 2, text: "Preview")
        model.subtitles = [segment]
        let fps = model.videoState.normalizedFPS
        let originalVideoState = model.videoState

        model.previewSubtitleTimingFrames(
            for: segment.id,
            startFrame: -10,
            endFrame: 20,
            movesPreviousSubtitles: false,
            movesFollowingSubtitles: false
        )

        let preview = model.subtitleTimingPreviewTimelineCache?.displayedSubtitles.first
        #expect(preview.map {
            SubtitleTimeEditing.signedFrame(for: $0.start, fps: fps)
        } == 0)
        #expect(preview.map {
            SubtitleTimeEditing.signedFrame(for: $0.end, fps: fps)
        } == 30)
        #expect(model.subtitles == [segment])
        #expect(model.timelineFillerState == .empty)
        #expect(model.videoState == originalVideoState)
        model.cancelSubtitleTimingPreview()
        #expect(model.subtitles == [segment])
        #expect(model.timelineFillerState == .empty)

        model.updateSubtitleTimingFrames(
            for: segment.id,
            startFrame: -10,
            endFrame: 20,
            movesPreviousSubtitles: false,
            movesFollowingSubtitles: false
        )

        #expect(model.subtitles.first.map {
            SubtitleTimeEditing.signedFrame(for: $0.start, fps: fps)
        } == 0)
        #expect(model.subtitles.first.map {
            SubtitleTimeEditing.signedFrame(for: $0.end, fps: fps)
        } == 30)
        #expect(model.timelineFillerState.leading?.endFrame == 10)
    }

    @Test func invalidSubtitleTimePreviewClearsThePreviousValidPresentation() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1, end: 2, text: "Preview")
        model.subtitles = [segment]

        model.previewSubtitleTimingFrames(
            for: segment.id,
            startFrame: 10,
            endFrame: 20
        )
        #expect(model.subtitleTimingPreviewTimelineCache != nil)
        #expect(model.subtitleTimingPreviewPresentation != nil)
        #expect(model.subtitleTimingEditPreviewDraft != nil)

        model.previewSubtitleTimingFrames(
            for: UUID(),
            startFrame: 20,
            endFrame: 30
        )
        #expect(model.subtitleTimingPreviewTimelineCache == nil)
        #expect(model.subtitleTimingPreviewPresentation == nil)
        #expect(model.subtitleTimingEditPreviewDraft == nil)
    }

    @Test func subtitleTimePreviewPublishesTransientFillerAndEveryTimelineAnchor() throws {
        let model = ContentViewModel(previewMode: false)
        let fps = 30.0
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: fps,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Source.mov",
            details: .empty
        )
        model.nleTimelinePrimaryFPS = fps
        let clip = makeNLESaveClip(
            id: "clip",
            order: 0,
            sourcePath: "/tmp/Source.mov",
            startFrame: 0,
            endFrame: 120,
            sourceStartFrame: 0,
            sourceEndFrame: 120,
            sourceMediaFrameCount: 120,
            fps: fps
        )
        let segment = SubtitleSegment(
            index: 1,
            start: FrameClockSync.time(for: 10, fps: fps),
            end: FrameClockSync.time(for: 20, fps: fps),
            text: "Preview"
        )
        model.nleTimelineClips = [clip]
        model.subtitles = [segment]
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 1, end: 2)]
        model.timelineCutBoundaryCandidates = .detected(frames: [45], totalFrames: 120)
        model.timelineMarkers = TimelineMarkerStore(
            markers: [TimelineMarker(id: "marker", frame: 60, label: "Anchor")]
        )

        model.previewSubtitleTimingFrames(
            for: segment.id,
            startFrame: -5,
            endFrame: 5,
            movesPreviousSubtitles: false,
            movesFollowingSubtitles: false
        )

        let preview = try #require(model.subtitleTimingPreviewPresentation)
        #expect(preview.fillerState.leading?.endFrame == 5)
        #expect(preview.clips.map(\.timelineStartFrame) == [5])
        #expect(preview.clips.map(\.timelineEndFrame) == [125])
        #expect(preview.markers.map(\.frame) == [65])
        #expect(preview.cutBoundaryCandidates.candidates.contains {
            $0.kind == .detected && $0.frame == 50
        })
        #expect(preview.speechRanges == [
            WaveformSpeechRange(
                start: FrameClockSync.time(for: 35, fps: fps),
                end: FrameClockSync.time(for: 65, fps: fps)
            )
        ])
        #expect(model.nleTimelineClips == [clip])
        #expect(model.timelineMarkers.markers.map(\.frame) == [60])
        #expect(model.timelineCutBoundaryCandidates.candidates.contains {
            $0.kind == .detected && $0.frame == 45
        })
        #expect(model.waveformSpeechRanges == [WaveformSpeechRange(start: 1, end: 2)])
        #expect(model.timelineFillerState == .empty)

        model.cancelSubtitleTimingPreview()
        #expect(model.subtitleTimingPreviewPresentation == nil)
        #expect(model.subtitleTimingPreviewTimelineCache == nil)
        #expect(model.nleTimelineClips == [clip])
    }

    @Test func wholeSegmentMoveHonorsEveryPreviousAndFollowingCheckboxCombination() {
        let combinations: [(previous: Bool, following: Bool, shifted: Set<Int>)] = [
            (false, false, [1]),
            (true, false, [0, 1]),
            (false, true, [1, 2]),
            (true, true, [0, 1, 2])
        ]

        for combination in combinations {
            let model = ContentViewModel(previewMode: false)
            let source = [
                SubtitleSegment(index: 1, start: 0, end: 1, text: "First"),
                SubtitleSegment(index: 2, start: 3, end: 4, text: "Second"),
                SubtitleSegment(index: 3, start: 6, end: 7, text: "Third")
            ]
            model.subtitles = source
            let fps = model.videoState.normalizedFPS
            let delta = 15
            let selectedStart = SubtitleTimeEditing.signedFrame(
                for: source[1].start,
                fps: fps
            )
            let selectedEnd = SubtitleTimeEditing.signedFrame(
                for: source[1].end,
                fps: fps
            )

            model.updateSubtitleTimingFrames(
                for: source[1].id,
                startFrame: selectedStart + delta,
                endFrame: selectedEnd + delta,
                movesPreviousSubtitles: combination.previous,
                movesFollowingSubtitles: combination.following
            )

            for index in source.indices {
                let expectedDelta = combination.shifted.contains(index) ? delta : 0
                #expect(SubtitleTimeEditing.signedFrame(
                    for: model.subtitles[index].start,
                    fps: fps
                ) == SubtitleTimeEditing.signedFrame(
                    for: source[index].start,
                    fps: fps
                ) + expectedDelta)
                #expect(SubtitleTimeEditing.signedFrame(
                    for: model.subtitles[index].end,
                    fps: fps
                ) == SubtitleTimeEditing.signedFrame(
                    for: source[index].end,
                    fps: fps
                ) + expectedDelta)
            }
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == source)
            #expect(!model.undoSubtitleEdit())
        }
    }

    @Test func durationOnlyEditNeverUsesPreviousOrFollowingCheckboxes() {
        let model = ContentViewModel(previewMode: false)
        let source = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "First"),
            SubtitleSegment(index: 2, start: 3, end: 4, text: "Second"),
            SubtitleSegment(index: 3, start: 6, end: 7, text: "Third")
        ]
        model.subtitles = source
        let fps = model.videoState.normalizedFPS
        let selectedStart = SubtitleTimeEditing.signedFrame(for: source[1].start, fps: fps)
        let selectedEnd = SubtitleTimeEditing.signedFrame(for: source[1].end, fps: fps)

        model.updateSubtitleTimingFrames(
            for: source[1].id,
            startFrame: selectedStart,
            endFrame: selectedEnd + 15,
            movesPreviousSubtitles: true,
            movesFollowingSubtitles: true
        )

        #expect(model.subtitles[0] == source[0])
        #expect(model.subtitles[2] == source[2])
        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[1].start,
            fps: fps
        ) == selectedStart)
        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[1].end,
            fps: fps
        ) == selectedEnd + 15)
        #expect(model.timelineFillerState == .empty)
    }

    @Test func durationChangeEditsOnlySelectedSegmentAndKeepsFollowingFrames() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1, end: 3, text: "First")
        let second = SubtitleSegment(index: 2, start: 5, end: 7, text: "Second")
        model.subtitles = [first, second]
        let fps = model.videoState.normalizedFPS
        let firstStart = SubtitleTimeEditing.signedFrame(for: first.start, fps: fps)
        let firstEnd = SubtitleTimeEditing.signedFrame(for: first.end, fps: fps)
        let secondRange = FrameClockSync.segmentFrameRange(for: second, fps: fps)

        model.updateSubtitleTimingFrames(
            for: first.id,
            startFrame: firstStart,
            endFrame: firstEnd - 15
        )

        #expect(FrameClockSync.segmentFrameRange(
            for: model.subtitles[0],
            fps: fps
        ) == firstStart...(firstEnd - 15))
        #expect(FrameClockSync.segmentFrameRange(
            for: model.subtitles[1],
            fps: fps
        ) == secondRange)
    }

    @Test func backwardWholeSegmentTranslationRejectsCrossingPreviousSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1, end: 3, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 6, text: "Second")
        model.subtitles = [first, second]
        let fps = model.videoState.normalizedFPS
        let secondStart = SubtitleTimeEditing.signedFrame(for: second.start, fps: fps)
        let secondEnd = SubtitleTimeEditing.signedFrame(for: second.end, fps: fps)

        model.updateSubtitleTimingFrames(
            for: second.id,
            startFrame: secondStart - 60,
            endFrame: secondEnd - 60
        )

        #expect(model.subtitles == [first, second])
        #expect(!model.undoSubtitleEdit())
    }

    @Test func subtitleTimePreviewPublishesLiveCacheWithoutMutatingDocument() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1, end: 2, text: "Preview")
        model.subtitles = [segment]

        model.previewSubtitleTimingFrames(
            for: segment.id,
            startFrame: -10,
            endFrame: 40
        )

        #expect(model.subtitles == [segment])
        #expect(
            (model.subtitleTimingPreviewTimelineCache?.displayedSubtitles.first?.start ?? 0) < 0
        )
        model.cancelSubtitleTimingPreview()
        #expect(model.subtitleTimingPreviewTimelineCache == nil)
        #expect(model.subtitleTimingEditPreviewDraft == nil)
        #expect(model.subtitles == [segment])
    }

    @Test func unchangedSubtitleTimeApplyClearsDraftWithoutUndoAndLogsNoOp() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let segment = SubtitleSegment(index: 1, start: 1, end: 2, text: "No-op")
        model.subtitles = [segment]
        let fps = model.videoState.normalizedFPS
        let startFrame = SubtitleTimeEditing.signedFrame(for: segment.start, fps: fps)
        let endFrame = SubtitleTimeEditing.signedFrame(for: segment.end, fps: fps)

        model.previewSubtitleTimingFrames(
            for: segment.id,
            startFrame: startFrame,
            endFrame: endFrame
        )
        model.updateSubtitleTimingFrames(
            for: segment.id,
            startFrame: startFrame,
            endFrame: endFrame
        )

        #expect(model.subtitles == [segment])
        #expect(model.subtitleTimingPreviewTimelineCache == nil)
        #expect(model.subtitleTimingEditPreviewDraft == nil)
        #expect(!model.undoSubtitleEdit())
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_timing_edit_noop"
                && fields["segment_id"] == .string(segment.id.uuidString)
                && fields["status"] == .string("unchanged")
        })
    }

    @Test func subtitleTimeApplyCommitsSubmittedRippleDraftInsteadOfStalePreview() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
        model.subtitles = [first, second]
        let fps = model.videoState.normalizedFPS
        let firstStart = SubtitleTimeEditing.signedFrame(for: first.start, fps: fps)
        let firstEnd = SubtitleTimeEditing.signedFrame(for: first.end, fps: fps)
        let secondStart = SubtitleTimeEditing.signedFrame(for: second.start, fps: fps)
        let secondEnd = SubtitleTimeEditing.signedFrame(for: second.end, fps: fps)

        model.previewSubtitleTimingFrames(
            for: first.id,
            startFrame: -12,
            endFrame: 75
        )
        model.updateSubtitleTimingFrames(
            for: first.id,
            startFrame: firstStart + 30,
            endFrame: firstEnd + 30
        )

        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[0].start,
            fps: fps
        ) == firstStart + 30)
        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[0].end,
            fps: fps
        ) == firstEnd + 30)
        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[1].start,
            fps: fps
        ) == secondStart + 30)
        #expect(SubtitleTimeEditing.signedFrame(
            for: model.subtitles[1].end,
            fps: fps
        ) == secondEnd + 30)
        #expect(model.subtitleTimingPreviewTimelineCache == nil)
        #expect(model.subtitleTimingEditPreviewDraft == nil)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, second])
        #expect(!model.undoSubtitleEdit())
    }

    @Test func updateSubtitleTextOnGapCreatesFreshSubtitleOnlyWhenTextIsNonBlank() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.subtitles = [first, second]

        guard let gap = model.timelineSubtitles.first(where: { $0.isGap }) else {
            Issue.record("Expected a generated silence gap between subtitles.")
            return
        }

        model.updateSubtitleText(for: gap.id, to: "   ")
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.contains(where: { $0.id == gap.id }) == false)

        model.updateSubtitleText(for: gap.id, to: "Inserted from gap")

        let insertedID = model.selectedSubtitleID
        let inserted = insertedID.flatMap { id in
            model.subtitles.first(where: { $0.id == id })
        }
        #expect(inserted?.isGap == false)
        #expect(inserted?.text == "Inserted from gap")
        #expect(inserted?.source == SubtitleSegment.manualAddRowSource)
        #expect(insertedID != nil)
        #expect(insertedID != gap.id)
        #expect(model.subtitles.filter { $0.id == insertedID }.count == 1)
        #expect(Set(model.subtitles.map(\.id)).count == model.subtitles.count)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, second])
        #expect(!model.undoSubtitleEdit())
    }

    @Test func updateSubtitleTextOnPersistedGapRemovesGapAndPublishesOnce() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let gap = SubtitleSegment(
            index: 2,
            start: 1.0,
            end: 2.0,
            text: "",
            isGap: true,
            source: SubtitleTimelineRows.silenceSource
        )
        let second = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Second")
        model.subtitles = [first, gap, second]

        var publishCount = 0
        var publishedSelectedIDs: [UUID?] = []
        let cancellable = model.$subtitles.dropFirst().sink { _ in
            publishCount += 1
            publishedSelectedIDs.append(model.selectedSubtitleID)
        }
        model.updateSubtitleText(for: gap.id, to: "Exact typed text")

        withExtendedLifetime(cancellable) {
            #expect(publishCount == 1)
            #expect(model.subtitles.count == 3)
            #expect(model.subtitles.contains(where: { $0.id == gap.id }) == false)
            #expect(Set(model.subtitles.map(\.id)).count == model.subtitles.count)
            #expect(model.selectedSubtitleID != gap.id)
            #expect(publishedSelectedIDs.count == 1)
            #expect(publishedSelectedIDs[0] == model.selectedSubtitleID)
            #expect(publishedSelectedIDs[0] != gap.id)
            #expect(model.subtitles.first(where: { $0.id == model.selectedSubtitleID })?.text == "Exact typed text")
            #expect(model.subtitleUndoCount == 1)
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == [first, gap, second])
            #expect(!model.undoSubtitleEdit())
        }
    }

    @Test func staleSilenceSegmentCallbackIsNoOp() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.subtitles = [first, second]
        let staleGap = model.timelineSubtitles.first { $0.isGap }
        #expect(staleGap != nil)
        guard let staleGap else { return }

        model.subtitles = [first, second.updatingTiming(start: 1.0, end: 3.0)]
        let before = model.subtitles
        model.selectedSubtitleID = nil

        #expect(model.convertSilenceSegmentToSubtitle(staleGap, text: "Stale input") == nil)
        #expect(model.subtitles == before)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.subtitleUndoCount == 0)
    }

    @Test func addSubtitleFromSilenceSegmentPublishesSubtitlesOnce() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-add.mp4"
        )
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.subtitles = [first, second]
        _ = model.timelineDerivedState() // warm the D1 timeline cache

        guard let gap = model.timelineSubtitles.first(where: { $0.isGap }) else {
            Issue.record("Expected a generated silence gap between subtitles.")
            return
        }

        var publishCount = 0
        let cancellable = model.$subtitles.dropFirst().sink { _ in publishCount += 1 }

        #expect(model.addSubtitleFromSilenceSegment(gap) == gap.id)
        #expect(publishCount == 0)
        #expect(model.subtitleUndoCount == 0)
        #expect(model.subtitles == [first, second])
        model.updateSubtitleText(for: gap.id, to: "입력")

        withExtendedLifetime(cancellable) {
            // Single canonical publish: the previous in-place append + reassign
            // fired `subtitles.didSet` twice, so the D1 splice saw the intermediate
            // out-of-order append and fell back to a full rebuild (measured E8
            // rebuild = 1). One publish keeps the splice warm.
            #expect(publishCount == 1)

            // Equivalent final document: the gap is now a real, sorted subtitle.
            #expect(model.subtitles.count == 3)
            let inserted = model.subtitles.first(where: { $0.id == model.selectedSubtitleID })
            #expect(inserted != nil)
            #expect(inserted?.isGap == false)
            #expect(inserted?.text == "입력")
            #expect(inserted?.id != gap.id)
            #expect(Set(model.subtitles.map(\.id)).count == model.subtitles.count)
            #expect(model.subtitles.map(\.start) == model.subtitles.map(\.start).sorted())

            // The warm cache reflects the inserted row (splice or rebuild — the
            // result must be correct either way).
            if let insertedID = model.selectedSubtitleID {
                #expect(
                    model.timelineDerivedState()
                        .displayedSubtitleFrameIndex.segment(id: insertedID) != nil
                )
            }
            #expect(model.subtitleUndoCount == 1)
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == [first, second])
            #expect(!model.undoSubtitleEdit())
        }
    }

    @Test func addSubtitleFromSilenceSegmentPreservesExplicitGapText() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.subtitles = [first, second]
        _ = model.timelineDerivedState()

        guard let gap = model.timelineSubtitles.first(where: { $0.isGap }) else {
            Issue.record("Expected a generated silence gap between subtitles.")
            return
        }
        var publishCount = 0
        let cancellable = model.$subtitles.dropFirst().sink { _ in publishCount += 1 }

        let createdID = model.addSubtitleFromSilenceSegment(
            gap.updatingText("Typed retention input")
        )

        withExtendedLifetime(cancellable) {
            #expect(publishCount == 1)
            #expect(model.subtitles.first(where: { $0.id == createdID })?.text ==
                "Typed retention input")
            #expect(model.subtitles.filter { $0.id == createdID }.count == 1)
            #expect(Set(model.subtitles.map(\.id)).count == model.subtitles.count)
            #expect(model.subtitleUndoCount == 1)
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == [first, second])
        }
    }

    @Test func updateSubtitleTimingRejectsInvalidInput() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleTiming(for: segmentID, startText: "bad", endText: "01:01")

        #expect(model.subtitles[0].start == SubtitleSegment.examples[0].start)
        #expect(model.statusMessage == AppUIStrings.subtitleTimingUpdateFailedMessage)
    }

    @Test func addSubtitleRowAppendsNewEditableSegment() {
        let model = ContentViewModel(previewMode: true)
        let previousLast = model.subtitles.last
        let fps = model.canvasVideoState.normalizedFPS
        let expectedPreviousEndFrame = FrameClockSync.frame(
            for: previousLast?.end ?? 0,
            fps: fps,
            mode: .nearest
        )
        let expectedGapFrames = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .nearest))
        let expectedLengthFrames = max(1, FrameClockSync.frame(for: 1.0, fps: fps, mode: .nearest))

        model.addSubtitleRow()

        let newRange = model.subtitles.last.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        #expect(model.subtitles.count == SubtitleSegment.examples.count + 1)
        #expect(model.subtitles.last?.index == SubtitleSegment.examples.count + 1)
        #expect(newRange?.lowerBound == expectedPreviousEndFrame + expectedGapFrames)
        #expect(newRange?.upperBound == expectedPreviousEndFrame + expectedGapFrames + expectedLengthFrames)
        #expect(model.subtitles.last?.text == "")
        #expect(model.subtitles.last?.isGap == true)
        #expect(model.subtitles.last?.source == SubtitleSegment.manualAddRowSource)
        #expect(model.selectedSubtitleID == model.subtitles.last?.id)
        #expect(model.statusMessage == AppUIStrings.subtitleRowAddedMessage)
        #expect(model.subtitles.dropLast() == SubtitleSegment.examples)
    }

    @Test func addSubtitleRowOnEmptyTrackStartsAtZeroAndUsesFrameGrid() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = []
        let fps = model.canvasVideoState.normalizedFPS
        let expectedLengthFrames = max(1, FrameClockSync.frame(for: 1.0, fps: fps, mode: .nearest))

        model.addSubtitleRow()

        #expect(model.subtitles.count == 1)
        let newRange = model.subtitles.first.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        #expect(newRange?.lowerBound == 0)
        #expect(newRange?.upperBound == expectedLengthFrames)
        #expect(model.selectedSubtitleID == model.subtitles.first?.id)
    }

    @Test func splitSilenceSegmentUsesRequestedSliceFrameImmediately() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-split.mp4"
        )
        model.subtitles = [first, second]

        let gap = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        #expect(gap != nil)

        if let gap {
            model.splitSilenceSegment(gap, splitFrame: 45)
        }

        let splitGaps = model.timelineSubtitles.filter(\.isGap).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        #expect(splitGaps.contains(30...45))
        #expect(splitGaps.contains(45...90))
        #expect(model.statusMessage == AppUIStrings.silenceSegmentSplitMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func deleteSubtitleRowOnGeneratedSilenceSegmentExtendsPreviousOnly() {
        // Fill the silence without moving the next speech onset.
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-delete.mp4"
        )
        model.subtitles = [first, second]

        let gap = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        #expect(gap != nil)

        if let gap {
            model.selectSubtitle(gap.id)
            model.deleteSubtitleRow(for: gap.id)
        }

        let updatedFirst = model.subtitles.first(where: { $0.id == first.id })
        let updatedSecond = model.subtitles.first(where: { $0.id == second.id })
        #expect(updatedFirst.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 90)
        #expect(updatedSecond.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).lowerBound } == 90)
        #expect(updatedSecond.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 120)
        #expect(model.timelineSubtitles.filter(\.isGap).isEmpty)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func deleteGeneratedSilenceSegmentPreservesLaterSegments() {
        // Extending the previous cue closes only the deleted silence; later segments keep their
        // original timing.
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "Third")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 7,
            currentFrame: 0,
            totalFrames: 210,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-delete-ripple.mp4"
        )
        model.subtitles = [first, second, third]

        let gap = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        #expect(gap != nil)

        if let gap {
            model.deleteSilenceSegment(gap)
        }

        let updatedSecond = model.subtitles.first(where: { $0.id == second.id })
        let updatedThird = model.subtitles.first(where: { $0.id == third.id })
        #expect(updatedSecond?.start == 3.0)
        #expect(updatedSecond?.end == 4.0)
        #expect(updatedThird?.start == 5.0)
        #expect(updatedThird?.end == 6.0)
        let remainingGaps = model.timelineSubtitles.filter(\.isGap).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        // The 1.0s silence between second and third is preserved (frames 120–150).
        #expect(remainingGaps.contains(120...150))
        #expect(!remainingGaps.contains { $0.lowerBound < 30 })
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
    }

    @Test func deleteSilenceSegmentKeepsAdjacentGapMergeBehaviorAfterSplit() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-delete-merged.mp4"
        )
        model.subtitles = [first, second]

        let initialGap = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        #expect(initialGap != nil)

        if let initialGap {
            model.splitSilenceSegment(initialGap, splitFrame: 45)
        }

        let leftSplitGap = model.subtitles.first { segment in
            guard segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: 30)
            return range.lowerBound == 30 && range.upperBound == 45
        }
        #expect(leftSplitGap != nil)

        if let leftSplitGap {
            model.deleteSilenceSegment(leftSplitGap)
        }

        let gapRanges = model.timelineSubtitles.filter(\.isGap).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        #expect(gapRanges == [30...90])
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func deletePersistedSingleSilenceSegmentExtendsPreviousOnly() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 90, fps: 30, index: 2)
        let second = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "persisted-gap-delete-half.mp4"
        )
        model.subtitles = [first, gap, second]

        model.deleteSilenceSegment(gap)

        let updatedFirst = model.subtitles.first(where: { $0.id == first.id })
        let updatedSecond = model.subtitles.first(where: { $0.id == second.id })
        #expect(updatedFirst?.end == 3.0)
        #expect(updatedSecond?.start == 3.0)
        #expect(updatedSecond?.end == 4.0)
        #expect(model.timelineSubtitles.filter(\.isGap).isEmpty)
    }

    @Test func deleteSilenceSegmentResolvesByFrameIntervalWhenTheRowIdentityChanged() {
        // A panel row can be rebuilt with a fresh identity while still describing
        // the same timeline interval — the prepared bilingual track does exactly
        // that. The delete used to key on the row's UUID alone, so a rebuilt row
        // missed the lookup and the delete became a silent no-op with no error.
        // The cases above all resolve on the UUID fast path, so this is the only
        // test that covers the frame-interval fallback.
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "rebuilt-gap-row-delete.mp4"
        )
        model.subtitles = [first, second]

        guard let row = model.timelineSubtitles.first(where: { $0.isGap }) else {
            Issue.record("Expected the model to synthesise a silence row between the subtitles.")
            return
        }

        // Same frame interval, fresh identity: this is what makes the fast path miss.
        // Built from the memberwise init rather than `SubtitleTimelineRows.silenceSegment`
        // on purpose — that helper derives a *stable* id from the frame interval, so it
        // would reproduce the row's own id and never reach the fallback.
        let rebuilt = SubtitleSegment(
            id: UUID(),
            index: row.index,
            start: row.start,
            end: row.end,
            text: row.text,
            isGap: true,
            source: row.source
        )
        #expect(rebuilt.id != row.id, "The test only exercises the fallback while the identities differ.")
        #expect(model.timelineSubtitles.contains { $0.id == rebuilt.id } == false)

        model.deleteSilenceSegment(rebuilt)

        let updatedFirst = model.subtitles.first { $0.id == first.id }
        let updatedSecond = model.subtitles.first { $0.id == second.id }
        #expect(updatedFirst?.end == 3.0)
        #expect(updatedSecond?.start == 3.0)
        #expect(updatedSecond?.end == 4.0)
        #expect(model.timelineSubtitles.filter(\.isGap).isEmpty)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
    }

    @Test func deleteLeadingSilenceSegmentExtendsFollowingSubtitleToTimelineStart() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "leading-gap-delete.mp4"
        )
        model.subtitles = [segment]

        let leadingGap = model.timelineSubtitles.first { candidate in
            candidate.isGap && abs(candidate.start - 0.0) < 0.0001 && abs(candidate.end - 1.0) < 0.0001
        }
        #expect(leadingGap != nil)

        if let leadingGap {
            model.deleteSilenceSegment(leadingGap)
        }

        let updated = model.subtitles.first(where: { $0.id == segment.id })
        #expect(updated?.start == 0.0)
        #expect(updated?.end == 2.0)
        #expect(model.timelineSubtitles.first?.isGap == false)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func deleteTrailingSilenceSegmentExtendsPreviousSubtitleToTimelineEnd() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "trailing-gap-delete.mp4"
        )
        model.subtitles = [segment]

        let trailingGap = model.timelineSubtitles.first { candidate in
            candidate.isGap && abs(candidate.start - 2.0) < 0.0001 && abs(candidate.end - 4.0) < 0.0001
        }
        #expect(trailingGap != nil)

        if let trailingGap {
            model.deleteSilenceSegment(trailingGap)
        }

        let updated = model.subtitles.first(where: { $0.id == segment.id })
        #expect(updated?.start == 1.0)
        #expect(updated?.end == 4.0)
        #expect(model.timelineSubtitles.last?.isGap == false)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func deleteSubtitleRowPreservesSurvivorIndicesAndExportsContiguousCueNumbers() {
        let model = ContentViewModel(previewMode: true)
        let deletedSegment = model.subtitles[1]
        let trailingSegmentID = model.subtitles[2].id
        let expectedSurvivorIndices = model.subtitles
            .filter { $0.id != deletedSegment.id }
            .map(\.index)

        model.deleteSubtitleRow(for: deletedSegment.id)

        #expect(model.subtitles.count == SubtitleSegment.examples.count - 1)
        #expect(model.subtitles.map(\.index) == expectedSurvivorIndices)
        let exportIndices = SubtitleSegmentIndexing.exportCueIndexByID(for: model.subtitles)
        #expect(model.subtitles.compactMap { exportIndices[$0.id] } == Array(1...model.subtitles.count))
        #expect(model.subtitles.first?.id == SubtitleSegment.examples[0].id)
        #expect(model.subtitles[1].id == trailingSegmentID)
        #expect(model.statusMessage == AppUIStrings.subtitleRowDeletedMessage)
    }

    @Test func deleteSubtitleRowClearsSelectionWhenSelectedRowIsDeleted() {
        let model = ContentViewModel(previewMode: true)
        let deletedSegment = model.subtitles[1]

        model.selectSubtitle(deletedSegment.id)
        model.deleteSubtitleRow(for: deletedSegment.id)

        #expect(model.selectedSubtitleID == nil)
    }

    private func keyboardSilenceMergeFixture(fps: Double = 30) throws -> (
        model: ContentViewModel, previous: SubtitleSegment, silence: SubtitleSegment,
        next: SubtitleSegment, later: SubtitleSegment
    ) {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: FrameClockSync.time(for: 45, fps: fps),
            duration: FrameClockSync.time(for: 210, fps: fps),
            currentFrame: 45, totalFrames: 210, fps: fps,
            resolution: .zero, sourceName: "keyboard-silence.mp4"
        )
        func caption(_ index: Int, _ start: Int, _ end: Int, _ text: String) -> SubtitleSegment {
            SubtitleSegment(index: index,
                start: FrameClockSync.time(for: start, fps: fps),
                end: FrameClockSync.time(for: end, fps: fps),
                text: text, speaker: "S\(index)", source: "fixture")
        }
        let previous = caption(1, 0, 30, "Keep\nprevious")
        let next = caption(2, 90, 120, "Keep next")
        let later = caption(3, 180, 210, "Unchanged")
        model.subtitles = [previous, next, later]
        let silence = try #require(model.timelineSubtitles.first { $0.isGap && $0.start == previous.end })
        model.selectSubtitle(silence.id)
        return (model, previous, silence, next, later)
    }

    @Test func keyboardSilenceMergeAbsorbsOnlyTheRequestedSideAndPreservesCaptionMetadata() throws {
        for target in [SubtitleSegmentMergeProposal.Target.previous, .next] {
            let (model, previous, silence, next, later) = try keyboardSilenceMergeFixture()
            let keep = target == .previous ? previous : next
            let untouched = target == .previous ? next : previous
            let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: model.timelineSubtitles, segmentID: silence.id, target: target, fps: 30, totalFrames: 210
            ))
            model.mergeSubtitleSegments(proposal)
            let merged = try #require(model.subtitles.first { $0.id == keep.id })
            #expect(merged.text == keep.text)
            #expect(merged.speaker == keep.speaker)
            #expect(merged.source == keep.source)
            #expect(merged.index == keep.index)
            #expect(!merged.isGap)
            #expect(FrameClockSync.segmentFrameRange(for: merged, fps: 30) == (target == .previous ? 0...90 : 30...120))
            #expect(model.subtitles.first { $0.id == untouched.id } == untouched)
            #expect(model.subtitles.last == later)
            #expect(model.subtitles.count == 3)
            #expect(model.timelineSubtitles.filter(\.isGap).count == 1)
            #expect(model.selectedSubtitleID == keep.id)
            #expect(model.canUndoSubtitleEdit)
        }
    }

    @Test func keyboardSilenceProposalCancellationCreatesNoEditAndCanBeRequestedAgain() throws {
        let (model, _, silence, _, _) = try keyboardSilenceMergeFixture()
        let before = model.subtitles
        let timelineBefore = model.timelineSubtitles
        let first = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: timelineBefore, segmentID: silence.id, target: .next, fps: 30, totalFrames: 210
        ))
        // Cancelling drops the transient proposal without calling the document
        // owner. Re-requesting must still describe the same immutable targets.
        let again = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: model.timelineSubtitles, segmentID: silence.id, target: .next, fps: 30, totalFrames: 210
        ))
        #expect(first == again)
        #expect(model.subtitles == before)
        #expect(model.timelineSubtitles == timelineBefore)
        #expect(model.selectedSubtitleID == silence.id)
        #expect(!model.canUndoSubtitleEdit)
    }

    @Test func keyboardSilenceMergeUndoRedoRoundTripsGeneratedRowsAtNonintegerFPS() throws {
        let fps = 60_000.0 / 1001
        for target in [SubtitleSegmentMergeProposal.Target.previous, .next] {
            let (model, _, silence, _, _) = try keyboardSilenceMergeFixture(fps: fps)
            let before = model.subtitles
            let displayedBefore = model.timelineSubtitles
            let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: displayedBefore, segmentID: silence.id, target: target, fps: fps, totalFrames: 210
            ))
            model.mergeSubtitleSegments(proposal, mergeStyle: .multiLine)
            let after = model.subtitles
            let displayedAfter = model.timelineSubtitles
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == before)
            #expect(model.timelineSubtitles == displayedBefore)
            #expect(model.redoSubtitleEdit())
            #expect(model.subtitles == after)
            #expect(model.timelineSubtitles == displayedAfter)
            #expect(model.videoState.normalizedFPS == FrameClockSync.normalizeFPS(fps))
        }
    }

    @Test func keyboardSilenceMergePreservesOtherHalfOfASplitSilence() throws {
        for target in [SubtitleSegmentMergeProposal.Target.previous, .next] {
            let (model, previous, silence, next, later) = try keyboardSilenceMergeFixture()
            model.splitSilenceSegment(silence, splitFrame: 60)
            let selected = try #require(model.timelineSubtitles.first {
                $0.isGap && FrameClockSync.segmentFrameRange(for: $0, fps: 30) == (target == .previous ? 30...60 : 60...90)
            })
            let untouchedGap = try #require(model.timelineSubtitles.first { $0.isGap && $0.id != selected.id && $0.end <= next.start })
            let before = model.subtitles
            let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: model.timelineSubtitles, segmentID: selected.id, target: target, fps: 30, totalFrames: 210
            ))
            model.mergeSubtitleSegments(proposal)
            #expect(model.subtitles.first { $0.id == untouchedGap.id } == untouchedGap)
            #expect(model.subtitles.first { $0.id == (target == .previous ? previous.id : next.id) }.map {
                FrameClockSync.segmentFrameRange(for: $0, fps: 30)
            } == (target == .previous ? 0...60 : 60...120))
            #expect(model.subtitles.last == later)
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == before)
        }
    }

    @Test func keyboardSilenceMergeCombinesTwoSplitSilencesWithoutCreatingText() throws {
        for target in [SubtitleSegmentMergeProposal.Target.previous, .next] {
            let (model, previous, silence, next, later) = try keyboardSilenceMergeFixture()
            model.splitSilenceSegment(silence, splitFrame: 60)
            let selected = try #require(model.timelineSubtitles.first {
                $0.isGap && FrameClockSync.segmentFrameRange(for: $0, fps: 30) == (target == .previous ? 60...90 : 30...60)
            })
            let before = model.subtitles
            let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: model.timelineSubtitles, segmentID: selected.id, target: target, fps: 30, totalFrames: 210
            ))
            model.mergeSubtitleSegments(proposal)
            let merged = try #require(model.subtitles.first { $0.id == selected.id })
            #expect(merged.isGap)
            #expect(merged.text.isEmpty)
            #expect(FrameClockSync.segmentFrameRange(for: merged, fps: 30) == 30...90)
            #expect(model.subtitles.filter { !$0.isGap } == [previous, next, later])
            #expect(model.timelineSubtitles.filter { $0.isGap && $0.start < next.start }.count == 1)
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == before)
            #expect(model.redoSubtitleEdit())
            #expect(model.subtitles.first { $0.id == selected.id } == merged)
        }
    }

    @Test func keyboardSilenceMergeSupportsLeadingAndTrailingSilences() throws {
        for target in [SubtitleSegmentMergeProposal.Target.previous, .next] {
            let (model, _, _, _, _) = try keyboardSilenceMergeFixture()
            let caption = SubtitleSegment(index: 1, start: 1, end: 2, text: "Keep")
            model.videoState = VideoPresentationState(currentTime: 0, duration: 3, currentFrame: 0, totalFrames: 90, fps: 30, resolution: .zero, sourceName: "edges.mp4")
            model.subtitles = [caption]
            let silence = try #require(model.timelineSubtitles.first { $0.isGap && (target == .next ? $0.start == 0 : $0.end == 3) })
            let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: model.timelineSubtitles, segmentID: silence.id, target: target, fps: 30, totalFrames: 90
            ))
            model.mergeSubtitleSegments(proposal)
            #expect(model.subtitles[0].id == caption.id)
            #expect(model.subtitles[0].text == caption.text)
            #expect(FrameClockSync.segmentFrameRange(for: model.subtitles[0], fps: 30) == (target == .next ? 0...60 : 30...90))
        }
    }

    @Test func keyboardSilenceMergeRejectsAStaleProposalWithoutUndoOrMutation() throws {
        let (model, previous, silence, next, later) = try keyboardSilenceMergeFixture()
        let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: model.timelineSubtitles, segmentID: silence.id, target: .next, fps: 30, totalFrames: 210
        ))
        model.subtitles = [previous, next.updatingTiming(start: next.start + 1.0 / 30, end: next.end), later]
        let before = model.subtitles
        model.mergeSubtitleSegments(proposal)
        #expect(model.subtitles == before)
        #expect(!model.canUndoSubtitleEdit)
    }

    @Test func mergeSubtitleSegmentsCombinesTextTimingAndUndoState() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Hello")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "there\nworld")
        model.subtitles = [left, right]

        model.mergeSubtitleSegments(leftSegmentID: left.id, rightSegmentID: right.id)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == left.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Hello there world")
        #expect(model.selectedSubtitleID == left.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func mergeSubtitleSegmentsImmediatelyUndoAndRedoRoundTripsCanonicalRows() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Hello")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "world")
        let trailing = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Keep")
        let before = [left, right, trailing]
        model.subtitles = before

        model.mergeSubtitleSegments(leftSegmentID: left.id, rightSegmentID: right.id)
        let merged = model.subtitles
        #expect(merged.count == 2)
        #expect(merged[0].id == left.id)
        #expect(merged[1] == trailing)

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(model.canRedoSubtitleEdit)

        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles == merged)
        #expect(model.subtitles[1] == trailing)
    }

    @Test func mergeSubtitleSegmentsPreservesLargeTimelineOrderAndIndices() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = (0..<400).map { offset in
            SubtitleSegment(
                index: offset + 1,
                start: Double(offset),
                end: Double(offset) + 0.8,
                text: "S\(offset)"
            )
        }
        let left = model.subtitles[150]
        let right = model.subtitles[151]

        model.mergeSubtitleSegments(leftSegmentID: left.id, rightSegmentID: right.id)

        #expect(model.subtitles.count == 399)
        #expect(model.subtitles.map(\.index) == Array(1...151) + Array(153...400))
        #expect(model.subtitles[150].id == left.id)
        #expect(model.subtitles[150].start == left.start)
        #expect(model.subtitles[150].end == right.end)
        #expect(model.subtitles[150].text == "S150 S151")
        #expect(model.subtitles[151].text == "S152")
    }

    @Test func mergeSubtitleProposalKeepsDraggedCurrentWhileCombiningPreviousAndCurrentInTimelineOrder() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous", speaker: "S1")
        let current = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Current", speaker: "S2")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: previous.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [previous.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].index == 2)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Previous Current")
        #expect(model.subtitles[0].speaker == "S2")
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.last?.0 == "subtitle_segments_merged")
        #expect(recorder.events.last?.1["merged_segment_id"] == .string(current.id.uuidString))
        #expect(recorder.events.last?.1["target"] == .string("previous"))
        #expect(recorder.events.last?.1["dragged_segment_id"] == .string(current.id.uuidString))
        #expect(recorder.events.last?.1["covered_segment_id"] == .string(previous.id.uuidString))
        #expect(recorder.events.last?.1["proposed_start_frame"] == .int(0))
        #expect(recorder.events.last?.1["proposed_end_frame"] == .int(60))
        #expect(recorder.events.last?.1["presentation"] == .string("boundary"))
    }

    @Test func mergeSubtitleProposalKeepsDraggedCurrentWhileCombiningCurrentAndNextInTimelineOrder() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current", speaker: "S1")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next", speaker: "S2")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: current.id,
            rightSegmentID: next.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [next.id],
            draggedSegmentID: current.id,
            target: .next,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Current Next")
        #expect(model.subtitles[0].speaker == "S1")
        #expect(model.selectedSubtitleID == current.id)
    }

    @Test func deleteCoveredSubtitleSegmentKeepsDraggedSegmentAndExpandsTiming() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: previous.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [previous.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].index == 2)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Current")
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentOverwriteAppliedMessage)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func deleteCoveredSubtitleSegmentLogsLongPressPresentation() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: current.id,
            rightSegmentID: next.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [next.id],
            draggedSegmentID: current.id,
            target: .next,
            proposedStartFrame: 0,
            proposedEndFrame: 60,
            presentation: .segmentLongPress
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(recorder.events.last?.0 == "subtitle_segment_overwrite_applied")
        #expect(recorder.events.last?.1["target"] == .string("next"))
        #expect(recorder.events.last?.1["presentation"] == .string("segmentLongPress"))
    }

    @Test func mergeSubtitleProposalUsesPreviewRowsForMultiCoveredGrowthAndKeepsOuterTrim() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let current = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Current", speaker: "S3")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, current]
        let previewRows = [
            SubtitleSegment(
                id: current.id,
                index: 1,
                start: 0.0,
                end: 4.0,
                text: current.text,
                speaker: current.speaker
            )
        ]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id, second.id],
            selectedSegmentIDs: [first.id, second.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 120,
            previewSubtitles: previewRows
        )

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 4.0)
        #expect(model.subtitles[0].text == "First Second Current")
        #expect(model.subtitles[0].speaker == "S3")
    }

    @Test func mergeSubtitleProposalMultiLineKeepsOneLinePerMergedSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Subtitle 1")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Subtitle\n2")
        let current = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Subtitle 3")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id, second.id],
            selectedSegmentIDs: [first.id, second.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 120,
            previewSubtitles: [
                SubtitleSegment(id: current.id, index: 1, start: 0.0, end: 4.0, text: current.text)
            ]
        )

        model.mergeSubtitleSegments(proposal, mergeStyle: .multiLine)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].text == "Subtitle 1\nSubtitle 2\nSubtitle 3")
    }

    @Test func mergeSubtitleProposalMultiLinePreservesLineMetadataForFirstAndLastKeeper() {
        let firstPerformance = SpeakerAvatarCuePerformance(animationSeed: 101)
        let lastPerformance = SpeakerAvatarCuePerformance(animationSeed: 303)

        for keepLast in [false, true] {
            let model = ContentViewModel(previewMode: false)
            let first = SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "First",
                speaker: "S1",
                speakerLineAssignments: ["S1"],
                speakerAvatarLinePerformances: [firstPerformance],
                source: "first-source"
            )
            let middle = SubtitleSegment(
                index: 2,
                start: 1,
                end: 2,
                text: "Middle",
                source: "middle-source"
            )
            let last = SubtitleSegment(
                index: 3,
                start: 2,
                end: 3,
                text: "Last",
                speaker: "S3",
                speakerLineAssignments: ["S3"],
                speakerAvatarLinePerformances: [lastPerformance],
                source: "last-source"
            )
            let keep = keepLast ? last : first
            model.videoState = VideoPresentationState(
                currentTime: 0,
                duration: 4,
                currentFrame: 0,
                totalFrames: 120,
                fps: 30,
                resolution: .zero,
                sourceName: "sample.mp4"
            )
            model.subtitles = [first, middle, last]
            let before = model.subtitles
            let proposal = SubtitleSegmentMergeProposal(
                leftSegmentID: first.id,
                rightSegmentID: last.id,
                keepSegmentID: keep.id,
                coveredSegmentIDs: [first, middle, last].map(\.id).filter { $0 != keep.id },
                selectedSegmentIDs: [first.id, middle.id, last.id],
                draggedSegmentID: keep.id,
                target: keepLast ? .previous : .next,
                proposedStartFrame: 0,
                proposedEndFrame: 90,
                previewSubtitles: [SubtitleSegment(
                    id: keep.id,
                    index: keep.index,
                    start: 0,
                    end: 3,
                    text: keep.text,
                    speaker: keep.speaker,
                    source: keep.source
                )]
            )

            model.mergeSubtitleSegments(proposal, mergeStyle: .multiLine)

            let merged = model.subtitles[0]
            #expect(model.subtitles.count == 1)
            #expect(merged.id == keep.id)
            #expect(merged.index == keep.index)
            #expect(merged.source == keep.source)
            #expect(merged.text == "First\nMiddle\nLast")
            // The model derives scalar speaker from the first non-nil visible-line assignment.
            #expect(merged.speaker == "S1")
            #expect(merged.speakerLineAssignments == ["S1", nil, "S3"])
            #expect(merged.speakerAvatarLinePerformances == [firstPerformance, nil, lastPerformance])
            let after = model.subtitles
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == before)
            #expect(model.redoSubtitleEdit())
            #expect(model.subtitles == after)
        }
    }

    @Test func blankManualRowMergesIntoTouchingCaptionWithoutOverwritingIt() throws {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0, end: 1, text: "Previous", speaker: "00")
        let blank = SubtitleSegment(index: 2, start: 1, end: 2, text: "", source: SubtitleSegment.manualAddRowSource)
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 3, currentFrame: 0, totalFrames: 90,
            fps: 30, resolution: .zero, sourceName: "sample.mp4"
        )
        model.subtitles = [previous, blank]
        let proposal = try #require(SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: model.timelineSubtitles, segmentID: blank.id, target: .previous, fps: 30, totalFrames: 90
        ))
        model.deleteCoveredSubtitleSegment(proposal)
        #expect(model.subtitles == [previous, blank])
        model.mergeSubtitleSegments(proposal)
        #expect(model.subtitles == [previous.updatingTiming(start: 0, end: 2)])
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [previous, blank])
    }

    @Test func overwriteSubtitleProposalUsesPreviewRowsForCoveredGrowth() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let outer = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Outer")
        let current = SubtitleSegment(index: 4, start: 4.0, end: 5.0, text: "Current")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, outer, current]
        let previewRows = [
            SubtitleSegment(id: first.id, index: 1, start: 0.0, end: 1.5, text: "First"),
            SubtitleSegment(id: current.id, index: 2, start: 1.5, end: 5.0, text: "Current")
        ]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: second.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [second.id, outer.id],
            selectedSegmentIDs: [second.id, outer.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 45,
            proposedEndFrame: 150,
            previewSubtitles: previewRows
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.map(\.text) == ["First", "Current"])
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 1.5)
        #expect(model.subtitles[1].start == 1.5)
        #expect(model.subtitles[1].end == 5.0)
    }

    @Test func overwriteSubtitleProposalUsesFallbackForMultiCoveredGrowth() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let outer = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Outer")
        let current = SubtitleSegment(index: 4, start: 4.0, end: 5.0, text: "Current")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, outer, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: second.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [second.id, outer.id],
            selectedSegmentIDs: [second.id, outer.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 30,
            proposedEndFrame: 150,
            previewSubtitles: []
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.map(\.text) == ["First", "Current"])
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 1.0)
        #expect(model.subtitles[1].start == 1.0)
        #expect(model.subtitles[1].end == 5.0)
    }

    @Test func overwriteSubtitleSelectionCanExpandAcrossOnlyVirtualGapWithoutOverlap() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let gap = model.timelineSubtitles.first { $0.isGap && abs($0.start - 1.0) < 0.0001 && abs($0.end - 2.0) < 0.0001 }
        guard let gap else {
            Issue.record("Expected a virtual gap between current and next subtitle.")
            return
        }

        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id, gap.id],
            targetSegmentID: gap.id,
            direction: .next,
            startFrame: 0,
            endFrame: 60
        )

        model.overwriteSubtitleSelection(selection)

        #expect(model.subtitles.map(\.id) == [current.id, next.id])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles, fps: 30).isEmpty)
    }

    @Test func overwriteSubtitleProposalDropsVirtualGapPreviewRowsAndCoveredSubtitles() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let virtualGap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: current.id,
            rightSegmentID: next.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [virtualGap.id, next.id],
            selectedSegmentIDs: [current.id, virtualGap.id, next.id],
            draggedSegmentID: current.id,
            target: .next,
            proposedStartFrame: 0,
            proposedEndFrame: 90,
            previewSubtitles: [
                SubtitleSegment(id: current.id, index: 1, start: 0.0, end: 3.0, text: "Current"),
                virtualGap,
                next
            ]
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 3.0) < 0.0001)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles, fps: 30).isEmpty)
    }

    @Test func deleteSubtitleMergeProposalRemovesOnlyDeleteTargetSegment() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let trailing = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Trailing")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, current, trailing]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id],
            selectedSegmentIDs: [first.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 30,
            proposedEndFrame: 120,
            previewSubtitles: []
        )

        model.selectSubtitle(current.id)
        model.deleteSubtitleMergeProposal(proposal)

        #expect(model.subtitles.map(\.text) == ["Current", "Trailing"])
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSelectionDeletedMessage)
    }

    @Test func deleteSubtitleMergeProposalWithMultipleCoveredSegmentsDeletesAllCoveredSegments() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let current = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Current")
        let trailing = SubtitleSegment(index: 4, start: 3.0, end: 4.0, text: "Trailing")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, current, trailing]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id, second.id],
            selectedSegmentIDs: [first.id, second.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 120,
            previewSubtitles: []
        )

        model.selectSubtitle(current.id)
        model.deleteSubtitleMergeProposal(proposal)

        #expect(model.subtitles.map(\.text) == ["Current", "Trailing"])
        #expect(model.selectedSubtitleID == current.id)
    }

    @Test func mergeSubtitleSelectionCombinesSelectedRowsIntoAnchorSegment() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, third]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [first.id, second.id, third.id],
            targetSegmentID: third.id,
            direction: .next,
            startFrame: 0,
            endFrame: 90
        )

        model.mergeSubtitleSelection(selection)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == second.id)
        #expect(model.subtitles[0].index == 2)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 3.0)
        #expect(model.subtitles[0].text == "First Second Third")
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
        #expect(recorder.events.last?.0 == "subtitle_segments_merged")
        #expect(recorder.events.last?.1["anchor_segment_id"] == .string(second.id.uuidString))
        #expect(recorder.events.last?.1["selection_count"] == .int(3))
        #expect(recorder.events.last?.1["presentation"] == .string("segmentLongPressSelection"))
    }

    @Test func mergeSubtitleSelectionMultiLineKeepsOneLinePerSelectedSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Subtitle 1")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Subtitle\n2")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Subtitle 3")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, third]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [first.id, second.id, third.id],
            targetSegmentID: third.id,
            direction: .next,
            startFrame: 0,
            endFrame: 90
        )

        model.mergeSubtitleSelection(selection, mergeStyle: .multiLine)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == second.id)
        #expect(model.subtitles[0].text == "Subtitle 1\nSubtitle 2\nSubtitle 3")
    }

    @Test func mergeSubtitleSelectionMultiLinePreservesLineMetadataForFirstAndLastKeeper() {
        let firstPerformance = SpeakerAvatarCuePerformance(animationSeed: 111)
        let lastPerformance = SpeakerAvatarCuePerformance(animationSeed: 333)

        for keepLast in [false, true] {
            let model = ContentViewModel(previewMode: false)
            let first = SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "First",
                speaker: "S1",
                speakerLineAssignments: ["S1"],
                speakerAvatarLinePerformances: [firstPerformance],
                source: "first-source"
            )
            let middle = SubtitleSegment(
                index: 2,
                start: 1,
                end: 2,
                text: "Middle",
                source: "middle-source"
            )
            let last = SubtitleSegment(
                index: 3,
                start: 2,
                end: 3,
                text: "Last",
                speaker: "S3",
                speakerLineAssignments: ["S3"],
                speakerAvatarLinePerformances: [lastPerformance],
                source: "last-source"
            )
            let keep = keepLast ? last : first
            model.videoState = VideoPresentationState(
                currentTime: 0,
                duration: 4,
                currentFrame: 0,
                totalFrames: 120,
                fps: 30,
                resolution: .zero,
                sourceName: "sample.mp4"
            )
            model.subtitles = [first, middle, last]
            let before = model.subtitles
            let selection = SubtitleSegmentSelectionActionState(
                anchorSegmentID: keep.id,
                selectedSegmentIDs: [first.id, middle.id, last.id],
                targetSegmentID: keep.id,
                direction: keepLast ? .previous : .next,
                startFrame: 0,
                endFrame: 90
            )

            model.mergeSubtitleSelection(selection, mergeStyle: .multiLine)

            let merged = model.subtitles[0]
            #expect(model.subtitles.count == 1)
            #expect(merged.id == keep.id)
            #expect(merged.index == keep.index)
            #expect(merged.source == keep.source)
            #expect(merged.text == "First\nMiddle\nLast")
            // The model derives scalar speaker from the first non-nil visible-line assignment.
            #expect(merged.speaker == "S1")
            #expect(merged.speakerLineAssignments == ["S1", nil, "S3"])
            #expect(merged.speakerAvatarLinePerformances == [firstPerformance, nil, lastPerformance])
            let after = model.subtitles
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == before)
            #expect(model.redoSubtitleEdit())
            #expect(model.subtitles == after)
        }
    }

    @Test func overwriteSubtitleSelectionKeepsAnchorTextAndDeletesTheRest() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, third]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [first.id, second.id, third.id],
            targetSegmentID: first.id,
            direction: .previous,
            startFrame: 0,
            endFrame: 90
        )

        model.overwriteSubtitleSelection(selection)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == second.id)
        #expect(model.subtitles[0].text == "Second")
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 3.0)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentOverwriteAppliedMessage)
        #expect(recorder.events.last?.0 == "subtitle_segment_overwrite_applied")
        #expect(recorder.events.last?.1["deleted_segment_count"] == .int(2))
        #expect(recorder.events.last?.1["selection_count"] == .int(3))
        #expect(recorder.events.last?.1["presentation"] == .string("segmentLongPressSelection"))
    }

    @Test func deleteSubtitleSelectionRemovesSelectedRowsAndLogsDeletion() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.subtitles = [first, second, third]
        model.selectedSubtitleID = second.id
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [second.id, third.id],
            targetSegmentID: third.id,
            direction: .next,
            startFrame: 30,
            endFrame: 90
        )

        model.deleteSubtitleSelection(selection)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == first.id)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.statusMessage == AppUIStrings.subtitleSelectionDeletedMessage)
        #expect(recorder.events.last?.0 == "subtitle_selection_deleted")
        #expect(recorder.events.last?.1["selection_count"] == .int(2))
    }

    @Test func deleteSubtitleSelectionAlsoRemovesAnchorOnlySelectionWithoutException() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: first.id,
            selectedSegmentIDs: [first.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 0,
            endFrame: 30
        )

        model.deleteSubtitleSelection(selection)

        #expect(model.subtitles.map(\.id) == [second.id])
        #expect(model.selectedSubtitleID == nil)
        #expect(model.statusMessage == AppUIStrings.subtitleSelectionDeletedMessage)
    }

    @Test func undoSubtitleEditRestoresPreviousSubtitleState() {
        let hapticProvider = MockHapticFeedbackProvider()
        let model = ContentViewModel(previewMode: true, subtitleEditHapticProvider: hapticProvider)
        let originalSubtitles = model.subtitles
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "Undo target")
        #expect(model.subtitleUndoCount == 1)
        #expect(model.subtitleRedoCount == 0)
        let didUndo = model.undoSubtitleEdit()

        #expect(didUndo == true)
        #expect(model.subtitles == originalSubtitles)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.canRedoSubtitleEdit == true)
        #expect(model.subtitleUndoCount == 0)
        #expect(model.subtitleRedoCount == 1)
        #expect(model.statusMessage == AppUIStrings.subtitleUndoAppliedMessage)
        #expect(model.unsavedSubtitleChanges.isEmpty)
        #expect(hapticProvider.mediumFeedbackCount == 1)
    }

    @Test func undoSubtitleEditPublishesFocusTargetForChangedSegment() {
        let model = ContentViewModel(previewMode: true)
        let changedSegment = model.subtitles[0]
        model.selectedSubtitleID = model.subtitles.last?.id

        model.updateSubtitleText(for: changedSegment.id, to: "Undo target")
        model.undoSubtitleEdit()

        let expectedRange = FrameClockSync.segmentFrameRange(for: changedSegment, fps: model.videoState.normalizedFPS)
        #expect(model.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget?.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget.map { expectedRange.contains($0.frame) } == true)
        #expect(model.videoState.currentFrame == model.subtitleEditHistoryFocusTarget?.frame)
        #expect(model.lastLivePlaybackPositionPublishFrame == model.subtitleEditHistoryFocusTarget?.frame)
    }

    @Test func redoSubtitleEditRestoresUndoneSubtitleState() {
        let hapticProvider = MockHapticFeedbackProvider()
        let model = ContentViewModel(previewMode: true, subtitleEditHapticProvider: hapticProvider)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "Redo target")
        model.undoSubtitleEdit()
        let didRedo = model.redoSubtitleEdit()

        #expect(didRedo == true)
        #expect(model.subtitles[0].text == "Redo target")
        #expect(model.canUndoSubtitleEdit == true)
        #expect(model.canRedoSubtitleEdit == false)
        #expect(model.subtitleUndoCount == 1)
        #expect(model.subtitleRedoCount == 0)
        #expect(model.statusMessage == AppUIStrings.subtitleRedoAppliedMessage)
        #expect(model.unsavedSubtitleChanges.hasTextChange(for: segmentID))
        #expect(hapticProvider.mediumFeedbackCount == 2)
    }

    @Test func redoSubtitleEditPublishesFocusTargetForChangedSegment() {
        let model = ContentViewModel(previewMode: true)
        let changedSegment = model.subtitles[0]
        model.selectedSubtitleID = model.subtitles.last?.id

        model.updateSubtitleText(for: changedSegment.id, to: "Redo target")
        model.undoSubtitleEdit()
        model.redoSubtitleEdit()

        let expectedRange = FrameClockSync.segmentFrameRange(for: model.subtitles[0], fps: model.videoState.normalizedFPS)
        #expect(model.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget?.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget.map { expectedRange.contains($0.frame) } == true)
        #expect(model.videoState.currentFrame == model.subtitleEditHistoryFocusTarget?.frame)
        #expect(model.lastLivePlaybackPositionPublishFrame == model.subtitleEditHistoryFocusTarget?.frame)
    }

    @Test func undoSubtitleEditRestoresAddedAndDeletedRowsInOrder() {
        let model = ContentViewModel(previewMode: true)
        let originalSubtitles = model.subtitles
        let deletedID = model.subtitles[1].id

        model.addSubtitleRow()
        model.deleteSubtitleRow(for: deletedID)
        model.undoSubtitleEdit()
        #expect(model.subtitles.count == originalSubtitles.count + 1)
        #expect(model.subtitles.map(\.index) == Array(1...model.subtitles.count))

        model.undoSubtitleEdit()
        #expect(model.subtitles == originalSubtitles)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.canRedoSubtitleEdit == true)
    }

    @Test func undoSubtitleEditReportsEmptyHistory() {
        let hapticProvider = MockHapticFeedbackProvider()
        let model = ContentViewModel(previewMode: true, subtitleEditHapticProvider: hapticProvider)

        let didUndo = model.undoSubtitleEdit()

        #expect(didUndo == false)
        #expect(model.subtitles == SubtitleSegment.examples)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.subtitleUndoUnavailableMessage)
        #expect(hapticProvider.mediumFeedbackCount == 0)
    }

    @Test func redoSubtitleEditReportsEmptyHistory() {
        let hapticProvider = MockHapticFeedbackProvider()
        let model = ContentViewModel(previewMode: true, subtitleEditHapticProvider: hapticProvider)

        let didRedo = model.redoSubtitleEdit()

        #expect(didRedo == false)
        #expect(model.subtitles == SubtitleSegment.examples)
        #expect(model.canRedoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.subtitleRedoUnavailableMessage)
        #expect(hapticProvider.mediumFeedbackCount == 0)
    }

    @Test func newEditClearsRedoCountAndExplicitCheckpointClearsBothCounts() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "First edit")
        model.updateSubtitleText(for: segmentID, to: "Second edit")
        #expect(model.subtitleUndoCount == 2)

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitleUndoCount == 1)
        #expect(model.subtitleRedoCount == 1)

        model.updateSubtitleText(for: segmentID, to: "Replacement edit")
        #expect(model.subtitleUndoCount == 2)
        #expect(model.subtitleRedoCount == 0)

        model.establishExplicitSaveHistoryCheckpoint()
        #expect(model.subtitleUndoCount == 0)
        #expect(model.subtitleRedoCount == 0)
        #expect(!model.canUndoSubtitleEdit)
        #expect(!model.canRedoSubtitleEdit)
    }

    // MARK: - Edit Part 2 (originally lines 3544-3780)
    @Test func timelineInteractionPausesPlayback() {
        let model = ContentViewModel(previewMode: true)
        model.isPlaying = true

        model.pausePlaybackForTimelineInteraction()

        #expect(model.isPlaying == false)
    }

    @Test func backgroundEnergySavingPausesPlaybackState() {
        var events: [String] = []
        let model = ContentViewModel(previewMode: true, automationLogger: { event, _ in
            events.append(event)
        })
        model.isPlaying = true

        model.prepareForBackgroundEnergySaving()

        #expect(model.isPlaying == false)
        #expect(events.contains("video_playback_paused_for_energy_saving"))
    }

    @Test func selectedSubtitleLoopPlaybackTogglesFromTrackpadSpecialButton() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/loop-source.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "loop-video",
            displayName: "Loop Source.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.4, text: "Loop me")
        ]
        let segmentID = model.subtitles[0].id
        model.selectSubtitle(segmentID)

        model.toggleSelectedSubtitleLoopPlayback()

        #expect(model.isSelectedSubtitleLoopPlaybackActive)
        #expect(model.statusMessage == AppUIStrings.timelineTrackpadSegmentLoopStartedMessage)

        model.toggleSelectedSubtitleLoopPlayback()

        #expect(!model.isSelectedSubtitleLoopPlaybackActive)
        #expect(model.statusMessage == AppUIStrings.timelineTrackpadSegmentLoopStoppedMessage)
    }

    @Test func selectedSubtitleLoopPlaybackRequiresSelectedSubtitleSegment() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/loop-source-empty.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "loop-video-empty",
            displayName: "Loop Source Empty.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        model.subtitles = []
        model.selectedSubtitleID = nil

        model.toggleSelectedSubtitleLoopPlayback()

        #expect(!model.isSelectedSubtitleLoopPlaybackActive)
        #expect(model.statusMessage == AppUIStrings.timelineTrackpadSegmentLoopUnavailableMessage)
    }

    @Test func sharedPlayheadDragMovesByFrameAndPausesPlayback() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.isPlaying = true

        model.scrubTimelineNavigation(
            toFrame: 90,
            finished: true,
            avoidEdgeSubtitleSelection: true,
            bypassesVADSnapping: true
        )

        #expect(model.videoState.currentFrame == 90)
        #expect(abs(model.videoState.currentTime - 3.0) < 0.0001)
        #expect(model.isPlaying == false)
    }

    @Test func playbackTickDoesNotRepublishUnchangedPlayheadSnapState() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.silentVideoState = model.videoState
        model.isPlaying = true
        model.isPlayheadSnapped = false
        var publishedValues: [Bool] = []
        let cancellable = model.$isPlayheadSnapped
            .dropFirst()
            .sink { publishedValues.append($0) }

        model.syncPlaybackState(currentTime: 1)

        withExtendedLifetime(cancellable) {
            #expect(publishedValues.isEmpty)
            #expect(model.isPlayheadSnapped == false)
            #expect(model.silentVideoState.currentFrame == 30)
            #expect(model.videoState.currentFrame == 0)
        }
    }

    @Test func pausedExplicitSeekIgnoresStaleObserverTick() {
        var suppressedEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "paused_seek_stale_time_update_suppressed" {
                suppressedEvents.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 13.5,
            duration: 180,
            currentFrame: 405,
            totalFrames: 5400,
            fps: 30,
            resolution: .zero,
            sourceName: "paused-seek.mp4"
        )
        model.silentVideoState = model.videoState

        model.seek(toFrame: 5399, exact: true, clearsSelection: false)
        model.syncPlaybackState(currentTime: 13.5)

        #expect(model.videoState.currentFrame == 5399)
        #expect(model.silentVideoState.currentFrame == 5399)
        #expect(suppressedEvents.last?["observer_frame"] == .int(405))
        #expect(suppressedEvents.last?["explicit_seek_frame"] == .int(5399))
        #expect(suppressedEvents.last?["status"] == .string("suppressed"))
    }

    @Test func playbackTickPublishesLivePositionForFrameTimeWidgetsWithoutFullVideoStatePublish() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.silentVideoState = model.videoState
        model.isPlaying = true
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.syncPlaybackState(currentTime: 1)

        withExtendedLifetime(cancellable) {
            #expect(publishedPositions.last?.currentFrame == 30)
            #expect(abs((publishedPositions.last?.currentTime ?? 0) - 1.0) < 0.0001)
            #expect(model.silentVideoState.currentFrame == 30)
            #expect(model.videoState.currentFrame == 0)
        }
    }

    @Test func playbackFrameIntervalSamplingUsesBoundedRingWithoutShifting() {
        let model = ContentViewModel(previewMode: false)
        model.isPlaying = true

        for tick in 0...300 {
            model.recordPlaybackFrameIntervalSample(now: Double(tick) / 60)
        }

        #expect(model.playbackSyncDiagnostics.frameIntervalSamplesMS.count == 240)
        #expect(model.playbackSyncDiagnostics.frameIntervalSampleWriteIndex == 60)
        #expect(model.playbackSyncDiagnostics.frameIntervalSamplesMS.allSatisfy { $0 >= 0 && $0.isFinite })
    }

    @Test func playbackTickCoalescesDuplicateLivePositionFramePublisher() {
        var budgetEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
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
        model.silentVideoState = model.videoState
        model.isPlaying = true
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.syncPlaybackState(currentTime: 1)
        model.syncPlaybackState(currentTime: 1.01)
        model.syncPlaybackState(currentTime: 1.02)
        model.syncPlaybackState(currentTime: 1.02)
        model.syncPlaybackState(currentTime: 1.11)
        model.logPlaybackDiagnosticEvent(
            VideoPlaybackDiagnosticEvent(
                reason: "access_log",
                timeControlStatus: "playing",
                reasonForWaitingToPlay: "none",
                isPlaybackBufferEmpty: false,
                isPlaybackLikelyToKeepUp: true,
                isPlaybackBufferFull: false,
                sourceFPS: 30,
                observerFPS: 30,
                droppedVideoFrames: 2,
                stallCount: nil,
                observedBitrate: nil
            )
        )
        model.logPlaybackSwiftUIPublishBudgetSample()

        withExtendedLifetime(cancellable) {
            #expect(publishedPositions.map { $0.currentFrame } == [30, 31, 33])
            #expect(model.silentVideoState.currentFrame == 33)
            #expect(model.videoState.currentFrame == 0)
            #expect(budgetEvents.last?["current_frame"] == .int(33))
            #expect(budgetEvents.last?["playback_position_publish_count"] == .int(2))
            #expect(budgetEvents.last?["playback_position_publish_skip_count"] == .int(1))
            #expect(budgetEvents.last?["is_c109_playback_position_coalescing_active"] == .bool(true))
            #expect(budgetEvents.last?["c109_playback_position_publish_coalesced_count"] == .int(2))
            #expect(budgetEvents.last?["c109_boundary_position_publish_coalesced_count"] == .int(0))
            #expect(budgetEvents.last?["is_c117_boundary_position_publish_reducer_active"] == .bool(true))
            #expect(budgetEvents.last?["c117_playback_position_publish_count"] == .int(2))
            #expect(budgetEvents.last?["c117_boundary_position_publish_attempt_count"] == .int(0))
            #expect(budgetEvents.last?["c117_boundary_position_publish_suppressed_count"] == .int(0))
            #expect(budgetEvents.last?["frame_sample_count"] == .int(4))
            #expect(budgetEvents.last?["frame_time_source"] == .string("playback_time_observer_callback_interval"))
            #expect(budgetEvents.last?["source_fps"] == .double(30))
            // Observer cadence follows the display, not the source fps.
            #expect(budgetEvents.last?["observer_fps"] == .int(PlaybackRefreshClock.observerFPS(forSourceFPS: 30)))
            #expect(budgetEvents.last?["display_fps"] != nil)
            #expect(budgetEvents.last?["dropped_video_frames"] == .int(2))
            #expect(budgetEvents.last?["frame_drop_counter_source"] == .string("avplayer_access_log_latest"))
            #expect(budgetEvents.last?["layout_count"] == .int(0))
            #expect(budgetEvents.last?["layout_count_source"] == .string("swiftui_publish_pass_proxy"))
            #expect(budgetEvents.last?["avplayer_item_rebuild_count"] == .int(0))
            #expect(budgetEvents.last?["avplayer_item_rebuild_count_source"] == .string("video_playback_ux_controller"))
            if case .double(let frameTimeP95)? = budgetEvents.last?["frame_time_p95_ms"] {
                #expect(frameTimeP95 >= 0)
            } else {
                #expect(Bool(false))
            }
            if case .double(let frameTimeMax)? = budgetEvents.last?["frame_time_max_ms"] {
                #expect(frameTimeMax >= 0)
            } else {
                #expect(Bool(false))
            }
        }
    }

    @Test func playbackBoundaryTransactionLocalizesVisualActiveSubtitleWithoutVideoStatePublish() {
        var budgetEvents: [[String: AutomationLogValue]] = []
        var syncEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
            if event == "playback_active_subtitle_synced" {
                syncEvents.append(fields)
            }
        })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-c109-boundary.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = [first, second]
        model.isPlaying = true
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }
        var visualTransactions: [PlaybackActiveSubtitleVisualTransaction] = []
        let visualTransactionCancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .filter { $0.sourceName == "playback-c109-boundary.mp4" }
            .sink { visualTransactions.append($0) }

        model.syncPlaybackState(currentTime: 0.5)
        var rootPublishCount = 0
        let objectWillChangeCancellable = model.objectWillChange
            .sink { _ in rootPublishCount += 1 }
        model.syncPlaybackState(currentTime: 1.5)
        model.logPlaybackSwiftUIPublishBudgetSample()

        withExtendedLifetime((cancellable, objectWillChangeCancellable, visualTransactionCancellable)) {
            #expect(publishedPositions.map { $0.currentFrame } == [15, 45])
            #expect(model.silentVideoState.currentFrame == 45)
            // Entry (none→subtitle) publishes; only subtitle→subtitle boundaries stay localized.
            #expect(model.videoState.currentFrame == 15)
            #expect(model.activeSubtitleID == second.id)
            // Localized subtitle-boundary presentation rides the leaf
            // transaction bus and must not invalidate the root model.
            #expect(rootPublishCount == 0)
            #expect(visualTransactions.count == 1)
            #expect(visualTransactions.first?.previousSubtitleID == first.id)
            #expect(visualTransactions.first?.activeSubtitleID == second.id)
            #expect(visualTransactions.first?.activeSubtitleText == "Second")
            #expect(visualTransactions.first?.activeSubtitleSegment?.id == second.id)
            #expect(syncEvents.last?["is_c110_localized_boundary_visual_transaction_active"] == .bool(true))
            #expect(syncEvents.last?["c110_boundary_visual_transaction_kind"] == .string("subtitle_to_subtitle"))
            #expect(syncEvents.last?["c110_boundary_visual_transaction_cell_update_count"] == .int(2))
            #expect(syncEvents.last?["c110_active_highlight_localized_update_count"] == .int(2))
            #expect(syncEvents.last?["c110_active_highlight_previous_subtitle_id"] == .string(first.id.uuidString))
            #expect(syncEvents.last?["c110_active_highlight_next_subtitle_id"] == .string(second.id.uuidString))
            #expect(syncEvents.last?["c110_video_state_whole_surface_invalidation_count"] == .int(0))
            #expect(syncEvents.last?["is_c111_playback_visual_active_subtitle_publish_suppressed"] == .bool(true))
            #expect(syncEvents.last?["c111_root_active_subtitle_publish_count"] == .int(0))
            #expect(syncEvents.last?["c111_root_active_subtitle_publish_suppressed_count"] == .int(1))
            #expect(syncEvents.last?["c111_visual_transaction_bus_publish_count"] == .int(1))
            #expect(syncEvents.last?["c111_snap_state"] == .string("on"))
            #expect(syncEvents.last?["c111_boundary_near_visual_transaction_count"] == .int(1))
            #expect(syncEvents.last?["is_c117_boundary_position_publish_reducer_active"] == .bool(true))
            #expect(syncEvents.last?["c117_boundary_position_publish_attempt_count"] == .int(1))
            #expect(syncEvents.last?["c117_boundary_position_publish_owner_candidate"] == .string("boundary_publish_fanout"))
            #expect(budgetEvents.last?["playback_position_publish_count"] == .int(1))
            #expect(budgetEvents.last?["c109_playback_position_publish_coalesced_count"] == .int(1))
            #expect(budgetEvents.last?["c109_boundary_position_publish_coalesced_count"] == .int(1))
            #expect(budgetEvents.last?["c117_boundary_position_publish_attempt_count"] == .int(1))
            #expect(budgetEvents.last?["c117_boundary_position_publish_suppressed_count"] == .int(1))
            #expect(budgetEvents.last?["c117_boundary_position_publish_sent_count"] == .int(0))
            #expect(budgetEvents.last?["c117_boundary_position_publish_owner_candidate"] == .string("boundary_publish_fanout_reduced"))
            #expect(budgetEvents.last?["is_c110_localized_boundary_visual_transaction_active"] == .bool(true))
            #expect(budgetEvents.last?["c110_visual_active_subtitle_publish_count"] == .int(2))
            #expect(budgetEvents.last?["c110_localized_boundary_visual_transaction_count"] == .int(1))
            #expect(budgetEvents.last?["c110_boundary_video_state_publish_count"] == .int(0))
            #expect(budgetEvents.last?["c110_boundary_video_state_publish_elided_count"] == .int(1))
            #expect(budgetEvents.last?["c110_localized_boundary_segment_count_max"] == .int(2))
            #expect(budgetEvents.last?["is_c111_root_active_subtitle_publish_suppression_active"] == .bool(true))
            #expect(budgetEvents.last?["c111_budget_root_active_subtitle_publish_count"] == .int(0))
            #expect(budgetEvents.last?["c111_budget_root_active_subtitle_publish_suppressed_count"] == .int(1))
            #expect(budgetEvents.last?["c111_budget_visual_transaction_bus_publish_count"] == .int(1))
        }
    }

    @Test func playbackBoundaryReducerBypassesDuringTimelineDragSession() {
        var budgetEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
        })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-c109-drag-bypass.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = [first, second]
        model.timelineDragSession = .boundary(
            SubtitleBoundaryDragSession(
                segmentID: first.id,
                edge: .end,
                behavior: .pairedBoundary,
                originalSubtitles: [first, second],
                dragContext: SubtitleBoundaryDragContext(
                    rows: [first, second],
                    ranges: [
                        first.id: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30),
                        second.id: SubtitleBoundaryFrameRange(startFrame: 60, endFrame: 90)
                    ],
                    normalizedFPS: 30,
                    totalFrames: 120
                )
            )
        )
        model.isPlaying = true
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.syncPlaybackState(currentTime: 0.5)
        model.syncPlaybackState(currentTime: 1.5)
        model.logPlaybackSwiftUIPublishBudgetSample()

        withExtendedLifetime(cancellable) {
            #expect(publishedPositions.map { $0.currentFrame } == [15, 45])
            #expect(budgetEvents.last?["playback_position_publish_count"] == .int(2))
            #expect(budgetEvents.last?["c109_playback_position_publish_coalesced_count"] == .int(0))
            #expect(budgetEvents.last?["c109_boundary_position_publish_coalesced_count"] == .int(0))
            #expect(budgetEvents.last?["c117_boundary_position_publish_attempt_count"] == .int(1))
            #expect(budgetEvents.last?["c117_boundary_position_publish_suppressed_count"] == .int(0))
            #expect(budgetEvents.last?["c117_boundary_position_publish_sent_count"] == .int(1))
            #expect(budgetEvents.last?["c110_localized_boundary_visual_transaction_count"] == .int(0))
            #expect(budgetEvents.last?["c110_boundary_video_state_publish_count"] == .int(1))
            #expect(budgetEvents.last?["c110_boundary_video_state_publish_elided_count"] == .int(0))
        }
    }

    #if DEBUG
    @Test func debugAVOnlyCPUProbeFlagReadsEnvironment() {
        #expect(ContentViewModel.shouldRunDebugAVOnlyCPUProbe(environment: ["TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE": "1"]))
        #expect(!ContentViewModel.shouldRunDebugAVOnlyCPUProbe(environment: [:]))
    }

    @Test func playbackBudgetLogsDebugAVOnlyCPUProbeTicks() {
        var budgetEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
        })
        model.playbackDebugAVOnlyCPUProbeTickCount = 3

        model.logPlaybackSwiftUIPublishBudgetSample()

        #expect(budgetEvents.last?["debug_av_only_cpu_probe_tick_count"] == .int(3))
        #expect(model.playbackDebugAVOnlyCPUProbeTickCount == 0)
    }
    #endif

    @Test func playbackTickClearsActivePlayheadSnapOnce() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.silentVideoState = model.videoState
        model.isPlaying = true
        model.isPlayheadSnapped = true
        var publishedValues: [Bool] = []
        let cancellable = model.$isPlayheadSnapped
            .dropFirst()
            .sink { publishedValues.append($0) }

        model.syncPlaybackState(currentTime: 1)

        withExtendedLifetime(cancellable) {
            #expect(publishedValues == [false])
            #expect(model.isPlayheadSnapped == false)
            #expect(model.silentVideoState.currentFrame == 30)
            #expect(model.videoState.currentFrame == 0)
        }
    }

    @Test func togglePlaybackClearsStaleScrubPreviewSoObservedPlaybackTimeCanAdvancePlayhead() async {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/playback-preview.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "playback-preview",
            displayName: "Playback Preview.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        await waitForViewModelTasks()
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "Playback Preview.mov"
        )
        model.activeTimelineScrubPreviewFrame = 90

        model.togglePlayback()
        model.syncPlaybackState(currentTime: 2)

        #expect(model.player != nil)
        #expect(model.isPlaying == true)
        #expect(model.activeTimelineScrubPreviewFrame == nil)
        #expect(model.silentVideoState.currentFrame == 60)
        #expect(abs(model.silentVideoState.currentTime - 2.0) < 0.0001)
    }

    @Test func togglePlaybackCanPreserveSelectedSubtitleForEditingRoute() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/playback-editing-preview.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "playback-editing-preview",
            displayName: "Playback Editing Preview.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Edit")
        model.subtitles = [segment]
        model.selectedSubtitleID = segment.id
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "Playback Editing Preview.mov"
        )
        model.activeTimelineScrubPreviewFrame = 90

        model.togglePlayback(preservingSelectionForEditing: true)

        #expect(model.player != nil)
        #expect(model.isPlaying == true)
        #expect(model.activeTimelineScrubPreviewFrame == nil)
        #expect(model.selectedSubtitleID == segment.id)
    }

    @Test func editorSubtitlesShowSilenceRowsBetweenSubtitleRows() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "One"),
            SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Two")
        ]

        let rows = model.editorSubtitles

        #expect(rows.count == 4)
        #expect(rows[0].isGap)
        #expect(rows[2].isGap)
        #expect(rows[2].start == 2.0)
        #expect(rows[2].end == 4.0)
        #expect(rows.filter { !$0.isGap }.map(\.index) == [1, 2])
    }

    @Test func editorSubtitlesAppendTrailingSilenceWhenVideoIsLongerThanLastSubtitle() {
        let model = ContentViewModel(previewMode: false)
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
            SubtitleSegment(index: 1, start: 0.0, end: 3.0, text: "Only")
        ]

        let rows = model.editorSubtitles

        #expect(model.timelineTotalFrames == 300)
        #expect(model.timelineDurationFrameTime == 10.0)
        #expect(rows.count == 2)
        #expect(rows.last?.isGap == true)
        #expect(rows.last?.start == 3.0)
        #expect(rows.last?.end == 10.0)
    }

    @Test func timelineDurationExtendsWhenSubtitleRunsLongerThanVideo() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let longSubtitle = SubtitleSegment(index: 1, start: 0.0, end: 6.0, text: "Long tail")
        model.subtitles = [longSubtitle]

        #expect(model.timelineTotalFrames == 180)
        #expect(model.timelineDurationFrameTime == 6.0)
        #expect(model.timelineSubtitles == [longSubtitle])
        #expect(model.editorSubtitles == [longSubtitle])
    }

    @Test func subtitleBoundaryDragCanExtendPastVideoEndWhenSubtitleTailIsLonger() {
        let model = ContentViewModel(previewMode: false)
        let longSubtitle = SubtitleSegment(index: 1, start: 0.0, end: 6.0, text: "Long tail")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [longSubtitle]

        model.beginSubtitleBoundaryDrag(
            segmentID: longSubtitle.id,
            edge: .end,
            behavior: .singleEdge
        )
        model.finishSubtitleBoundaryDrag(
            segmentID: longSubtitle.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 170
        )

        let adjusted = try! #require(model.subtitles.first)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted, fps: 30).upperBound == 170)
    }

    @Test func previewFrameJumpPastVideoEndKeepsLastVideoFrameWhilePlayheadContinues() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 6.0, text: "Long tail")
        ]

        model.previewFrameJump(to: 150)

        #expect(model.videoState.currentFrame == 150)
        #expect(model.videoState.currentTime == 4)
    }

    @Test func overlappingSubtitleIDsExposeInvalidTimingRowsForEditorHighlight() {
        let model = ContentViewModel(previewMode: false)
        let long = SubtitleSegment(index: 1, start: 1.0, end: 10.0, text: "Long")
        let nested = SubtitleSegment(index: 2, start: 2.0, end: 5.0, text: "Nested")
        let clean = SubtitleSegment(index: 3, start: 10.0, end: 11.0, text: "Clean")
        model.subtitles = [long, nested, clean]

        #expect(model.overlappingSubtitleIDs == Set([long.id, nested.id]))
    }

    @Test func overlappingSilenceAndCaptionIDsReachEditorHighlight() {
        let model = ContentViewModel(previewMode: false)
        let silence = SubtitleSegment(
            index: 1,
            start: 16.17,
            end: 20.97,
            text: "",
            isGap: true
        )
        let caption = SubtitleSegment(
            index: 2,
            start: 19.85,
            end: 22.96,
            text: "Hello"
        )
        model.subtitles = [silence, caption]

        #expect(model.overlappingSubtitleIDs == Set([silence.id, caption.id]))
    }

    @Test func overlappingSubtitleIDsDoNotPaintRowsCoveredBySameStartLongError() {
        let model = ContentViewModel(previewMode: false)
        let shortError = SubtitleSegment(index: 1, start: 73.0, end: 75.0, text: "Ah")
        let longError = SubtitleSegment(index: 2, start: 73.0, end: 104.0, text: "Menu")
        let coveredClean = SubtitleSegment(index: 3, start: 75.0, end: 77.0, text: "Put it in the kickboard")
        let laterClean = SubtitleSegment(index: 4, start: 77.0, end: 79.0, text: "This is 100 won")
        model.subtitles = [shortError, longError, coveredClean, laterClean]

        #expect(model.overlappingSubtitleIDs == Set([shortError.id, longError.id]))
    }

    @Test func editorPanelSubtitlesKeepTemporalOrderEvenWhenRowsHaveErrors() {
        let model = ContentViewModel(previewMode: false)
        let clean = SubtitleSegment(index: 10, start: 12.0, end: 14.0, text: "Clean")
        let errorA = SubtitleSegment(index: 2, start: 1.0, end: 5.0, text: "Error A")
        let errorB = SubtitleSegment(index: 1, start: 3.0, end: 4.0, text: "Error B")
        let nonError = SubtitleSegment(index: 11, start: 10.0, end: 11.0, text: "Non-error")
        model.subtitles = [clean, errorA, errorB, nonError]

        let displayedSubtitles = model.editorPanelSubtitles
        #expect(model.overlappingSubtitleIDs == Set([errorA.id, errorB.id]))

        let orderedNonGapSubtitles = displayedSubtitles.filter { !$0.isGap }
        #expect(orderedNonGapSubtitles.map(\.id) == [errorA.id, errorB.id, nonError.id, clean.id])
    }
}

@MainActor
@Suite(.serialized)
struct UnifiedSubtitleGapTests {
    private func editor(_ rows: [SubtitleSegment], fps: Double = 30) -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 4, currentFrame: 0, totalFrames: Int((4 * fps).rounded()),
            fps: fps, resolution: .zero, sourceName: "gaps.mp4"
        )
        model.subtitles = rows
        return model
    }

    private let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "앞", speaker: "00")
    private let last = SubtitleSegment(index: 3, start: 3, end: 4, text: "뒤", speaker: "01")

    @Test func legacyEmptyDraftCancelAndKeyboardSeedPreserveTheDocument() throws {
        let old = SubtitleSegment(index: 2, start: 1, end: 3, text: " \u{200B}\u{FEFF}", speaker: "02")
        let model = editor([first, old, last])
        let original = model.subtitles
        #expect(model.addSubtitleFromSilenceSegment(old) == old.id)
        model.updateSubtitleText(for: old.id, to: "ㅎ", isComposing: true)
        model.updateSubtitleText(for: old.id, to: "")
        #expect(model.subtitles == original)
        #expect(model.subtitleUndoCount == 0)
        let literal = AppUIStrings.newSubtitleText
        let id = try #require(model.addSubtitleFromSilenceSegment(old.updatingText(literal, retainingGap: true)))
        let inserted = try #require(model.subtitles.first { $0.id == id })
        #expect(!inserted.isGap && inserted.text == literal && inserted.speaker == old.speaker)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == original)
        let data = try JSONEncoder().encode(old)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["isGap"] as? Bool == false)
        #expect(try JSONDecoder().decode(SubtitleSegment.self, from: data) == old)
    }

    @Test func recognitionPlaceholderCannotBeClosedOrTrimmed() {
        let pending = SubtitleSegment(index: 2, start: 1, end: 3, text: "", isGap: true,
                                      source: ContentViewModel.whisperProgressivePlaceholderSourceLabel)
        let model = editor([first, pending, last])
        model.whisperProgressivePlaceholderSegmentIDs = [pending.id]
        model.deleteSubtitleRow(for: pending.id)
        model.beginSubtitleBoundaryDrag(segmentID: pending.id, edge: .end, behavior: .singleEdge)
        model.finishSubtitleBoundaryDrag(segmentID: pending.id, edge: .end, behavior: .singleEdge, targetFrame: 70)
        #expect(model.addSubtitleFromSilenceSegment(pending) == nil)
        #expect(model.subtitles == [first, pending, last])
        #expect(model.subtitleUndoCount == 0)
    }

    @Test func implicitHoleAndLegacyEmptyRowsCloseTogetherUntilAnAuthoredSeam() throws {
        let manual = SubtitleSegment(index: 2, start: 1.5, end: 2, text: "\t")
        let model = editor([first, manual, last])
        let generated = try #require(model.timelineSubtitles.first { $0.isGap && $0.start == 1 })
        model.deleteSilenceSegment(generated)
        #expect(model.subtitles == [first.updatingTiming(start: 0, end: 3), last])
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, manual, last])

        let a = SubtitleSegment(index: 11, start: 1, end: 1.5, text: "", isGap: true)
        let b = SubtitleSegment(index: 12, start: 1.5, end: 2.5, text: "", isGap: true)
        let c = SubtitleSegment(index: 13, start: 2.5, end: 3, text: "", isGap: true)
        let split = editor([first, a, b, c, last])
        split.deleteSubtitleRow(for: b.id)
        #expect(split.subtitles == [first, a.updatingTiming(start: 1, end: 2.5), c, last])
        #expect(split.undoSubtitleEdit())
        #expect(split.subtitles == [first, a, b, c, last])
    }

    @Test func legacyVideoOnlyRowOpensCleanAndCannotBeClosedByItself() {
        let placeholder = SubtitleSegment(index: 1, start: 0, end: 4, text: "", source: "video_only_project_placeholder")
        let model = editor([placeholder])
        let baseline = SubtitleSavedChangeBaseline([placeholder])
        #expect(model.timelineSubtitles.count == 1)
        #expect(model.timelineSubtitles.first?.isGap == true)
        #expect(baseline.changes(in: model.timelineSubtitles).changedSegmentCount == 0)
        model.deleteSubtitleRow(for: placeholder.id)
        #expect(model.subtitles == [placeholder])
        #expect(model.subtitleUndoCount == 0)
    }

    @Test func trimmingOneVacancyDoesNotStoreDistantProjectedHoles() throws {
        let a = SubtitleSegment(index: 1, start: 0, end: 0.5, text: "A")
        let b = SubtitleSegment(index: 2, start: 0.7, end: 1, text: "B")
        let gap = SubtitleSegment(index: 3, start: 1, end: 3, text: "", isGap: true)
        let c = SubtitleSegment(index: 4, start: 3, end: 4, text: "C")
        let model = editor([a, b, gap, c])
        let original = model.subtitles
        let virtual = try #require(model.timelineSubtitles.first { $0.isGap && $0.id != gap.id })
        model.beginSubtitleBoundaryDrag(segmentID: gap.id, edge: .end, behavior: .singleEdge)
        model.finishSubtitleBoundaryDrag(segmentID: gap.id, edge: .end, behavior: .singleEdge, targetFrame: 70)
        #expect(model.subtitles == [a, b, gap.updatingTiming(startFrame: 30, endFrame: 70, fps: 30), c])
        #expect(model.timelineSubtitles.contains { $0.id == virtual.id })
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == original)
    }

    @Test func blankAndStoredAndAutomaticCloseTheSameRange() throws {
        for kind in 0...2 {
            let middle = SubtitleSegment(index: 2, start: 1, end: 3, text: kind == 1 ? " \n" : "", isGap: kind == 2)
            let model = editor(kind == 0 ? [first, last] : [first, middle, last])
            let before = model.subtitles
            let target = try #require(model.timelineSubtitles.first { $0.start == 1 })
            #expect(target.isGap)
            model.deleteSubtitleRow(for: target.id)
            #expect(model.subtitles == [first.updatingTiming(start: 0, end: 3), last])
            #expect(model.subtitleUndoCount == 1)
            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == before)
            #expect(model.redoSubtitleEdit())
            #expect(model.subtitles.first?.end == 3)
        }
    }

    @Test func clearThenResizeAndUndoPreservesTimingAndSpeaker() throws {
        let middle = SubtitleSegment(index: 2, start: 1, end: 3, text: "가운데", speaker: "02")
        let model = editor([first, middle, last])
        _ = model.timelineSubtitles
        model.updateSubtitleText(for: middle.id, to: "")
        let cleared = try #require(model.timelineSubtitles.first { $0.id == middle.id })
        #expect(cleared.isGap)
        #expect(cleared.speaker == middle.speaker)
        model.beginSubtitleBoundaryDrag(segmentID: middle.id, edge: .end, behavior: .singleEdge)
        model.finishSubtitleBoundaryDrag(segmentID: middle.id, edge: .end, behavior: .singleEdge, targetFrame: 70)
        let trimmed = try #require(model.subtitles.first { $0.id == middle.id })
        #expect(FrameClockSync.segmentFrameRange(for: trimmed, fps: 30) == 30...70)
        #expect(model.subtitles.last == last)
        #expect(model.timelineSubtitles.contains { $0.isGap && FrameClockSync.segmentFrameRange(for: $0, fps: 30) == 70...90 })
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles[1].isGap)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, middle, last])
    }

    @Test func oneFrameCloseNeverPadsAcrossNextCaption() throws {
        for fps in [24_000.0/1_001, 30_000.0/1_001, 30, 60_000.0/1_001] {
            let left = first.updatingTiming(startFrame: 0, endFrame: 1, fps: fps)
            let right = last.updatingTiming(startFrame: 2, endFrame: 60, fps: fps)
            let model = editor([left, right], fps: fps)
            let gap = try #require(model.timelineSubtitles.first { $0.isGap })
            model.deleteSubtitleRow(for: gap.id)
            #expect(model.subtitles.first?.end == right.start)
            #expect(model.subtitles.last == right)
        }
    }

    @Test func changingOnlyTheRoleIsDirtyInEveryComparison() {
        let gap = SubtitleSegment(id: first.id, index: 1, start: 0, end: 1, text: "", isGap: true)
        let saved = SubtitleSavedChangeBaseline([first])
        let comparisons = [
            saved.changes(in: [gap]),
            saved.changes(in: [gap], updating: .empty, changedSegmentIDs: [first.id]),
            saved.changes(from: [first], to: [gap], updating: .empty, beforeRange: 0..<1, afterRange: 0..<1),
            saved.changes(from: [first], updating: .empty, beforeRange: 0..<1, inserted: [gap])
        ]
        for change in comparisons { #expect(change.changedSegmentCount == 1) }
    }

    @Test func exportedTimesAndOmittedRowsMatchMetadata() throws {
        let rows = [first.updatingTiming(startFrame: 0, endFrame: 1, fps: 30),
                    SubtitleSegment(index: 2, start: 1, end: 2, text: "\u{200B}"), last]
        let model = editor(rows)
        let parsed = SRTParser.parse(model.srtExportContent(for: .plain))
        let metadata = try #require(model.subtitleMetadataSidecarSnapshot)
        #expect(parsed.count == 2)
        #expect(metadata.segments.count == 2)
        let restored = metadata.applying(to: parsed)
        #expect(restored.didApplySegmentMetadata)
        #expect(restored.subtitles.map(\.speaker) == [first.speaker, last.speaker])
        let bundle = try model.makeManualAIReviewBundle()
        let checked = model.validateManualAIReviewSRTImport(bundle.subtitlesSRT, projectChecksum: bundle.manifest.projectChecksum, manifest: bundle.manifest)
        #expect(checked.accepted)
    }
}
