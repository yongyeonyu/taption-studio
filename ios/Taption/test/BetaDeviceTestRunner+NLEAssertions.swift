import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics
import TaptionCoreEngine
import UIKit

extension ContentViewModel {
    /// In-process re-expression of the assertion-class (non-physical-gesture)
    /// NLE forced-fixture XCUITests. Drives `ContentViewModel` directly instead of
    /// `XCUIApplication` taps so the in-app Test Console covers the pure
    /// state/diagnostics assertions of:
    ///   - testNLEClipControlsAndMergePopupForcedFixture (merge-proposal + confirm merge)
    ///   - testNLEClipMergePopupDeleteActionForcedFixture (merge-proposal delete action)
    ///   - testNLECloseButtonDeletesSelectedClipOnlyForcedFixture (close deletes selected clip)
    ///   - a saved FCPXML cut seam survives reopen and can be deleted through the
    ///     same join commit the clip-strip ✕ invokes
    ///   - the reopened final clip can shorten and extend back without changing
    ///     unrelated subtitle rows or losing the subtitle touching its edge
    ///
    /// The trim-handle staged-arm XCUITest is intentionally NOT covered here: the
    /// "Armed" state is View-owned `@State` produced by `NLEClipTrimStagedInteractionPolicy.arm`
    /// off a physical tap gesture; `ContentViewModel` exposes no callable arm
    /// handler, so re-expressing it would require inventing one (see handoff notes).
    func performNLEClipEditingAssertionsBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var failures: [String] = []

        guard FileManager.default.fileExists(atPath: configuration.mediaURL.path) else {
            emitNLEClipEditingAssertionsCompletion(
                configuration: configuration,
                proofLogger: proofLogger,
                startedUptime: startedUptime,
                failures: ["media_missing"]
            )
            return
        }

        _ = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 500_000_000)

        // Sub-case 1: merge-proposal popup + confirm merge.
        seedForcedNLEMulticlipFixture(configuration: configuration)
        if nleTimelineClips.count != 2 {
            failures.append("merge_fixture_clip_count")
        }
        if let proposal = selectedNLEClipMergeProposal(edge: .trailing) {
            if !proposal.allowsMerge { failures.append("merge_proposal_allows_merge") }
            if proposal.target.rawValue != "next" { failures.append("merge_proposal_target") }
            proofLogger.log(
                "nle_clip_merge_proposal_popup_presented",
                fields: [
                    "workflow": .string("nle_clip_editing_assertions"),
                    "sub_case": .string("merge"),
                    "clip_id": .string(proposal.clipID),
                    "covered_clip_id": .string(proposal.coveredClipID),
                    "allows_merge": .bool(proposal.allowsMerge),
                    "target": .string(proposal.target.rawValue),
                    "status": .string("presented")
                ]
            )
            if !mergeNLEClipProposal(proposal) { failures.append("merge_confirm") }
            if nleTimelineClips.count != 1 { failures.append("merge_clip_count_after") }
        } else {
            failures.append("merge_proposal_nil")
        }

        // Sub-case 2: merge-proposal delete action.
        seedForcedNLEMulticlipFixture(configuration: configuration)
        let deleteSelectedBefore = selectedNLEClipID ?? ""
        if let proposal = selectedNLEClipMergeProposal(edge: .trailing) {
            proofLogger.log(
                "nle_clip_merge_proposal_popup_presented",
                fields: [
                    "workflow": .string("nle_clip_editing_assertions"),
                    "sub_case": .string("delete"),
                    "clip_id": .string(proposal.clipID),
                    "covered_clip_id": .string(proposal.coveredClipID),
                    "status": .string("presented")
                ]
            )
            if !deleteNLEClipMergeProposal(proposal) { failures.append("merge_delete_action") }
            if nleTimelineClips.count != 1 { failures.append("merge_delete_clip_count_after") }
            if selectedNLEClipID != deleteSelectedBefore { failures.append("merge_delete_selected_after") }
            if nleTimelineClips.contains(where: { $0.id == proposal.coveredClipID }) {
                failures.append("merge_delete_covered_still_present")
            }
        } else {
            failures.append("merge_delete_proposal_nil")
        }

        // Sub-case 3: the close button hides the selected clip. FEAT-027 keeps the
        // clip in the project at its frames, so the checks are on the drawn
        // timeline and on the tombstone — the stored clip is still there on
        // purpose, which is what makes the hide reversible.
        seedForcedNLEMulticlipFixture(configuration: configuration)
        let closeSelectedBefore = selectedNLEClipID ?? ""
        closeVideoOrHideFocusedNLEClip()
        if nleTimelineDrawnClips.count != 1 { failures.append("close_drawn_clip_count_after") }
        if !nleTimelineClips.contains(where: { $0.id == closeSelectedBefore && $0.isDeleted }) {
            failures.append("close_selected_not_hidden")
        }
        // A hidden clip has no drawn width, so the strip cannot draw it or hit it.
        // The marker at the collapse point is the only thing left on screen that
        // leads back to it; this is that picture.
        if nleTimelineHiddenMarkers.isEmpty {
            failures.append("hidden_marker_missing")
        }
        if configuration.visualSnapshotsEnabled {
            await captureBetaDeviceTestVisualSnapshot(
                label: "nle_clip_hidden_marker",
                configuration: configuration,
                proofLogger: proofLogger,
                skipsWhenEditorNotFrontSurface: true
            )
        }

        // Sub-case 3b: restore goes back through the marker, which is exactly what
        // the chip's tap calls. Nothing about the clip moved while it was hidden,
        // so the only observable changes are the flag and the drawn length.
        if let marker = nleTimelineHiddenMarkers.first,
           let hiddenClipID = marker.clipIDs.first {
            if marker.displayFrame < 0
                || marker.displayFrame > nleTimelineDrawnTotalFrames {
                failures.append("hidden_marker_off_drawn_timeline")
            }
            if !restoreHiddenNLEClip(id: hiddenClipID) {
                failures.append("hidden_clip_restore_rejected")
            }
            if nleTimelineDrawnClips.count != 2 { failures.append("restore_drawn_clip_count") }
            if nleTimelineClips.contains(where: { $0.id == hiddenClipID && $0.isDeleted }) {
                failures.append("restored_clip_still_hidden")
            }
            if !nleTimelineHiddenMarkers.isEmpty {
                failures.append("restore_marker_left_behind")
            }
            if configuration.visualSnapshotsEnabled {
                await captureBetaDeviceTestVisualSnapshot(
                    label: "nle_clip_restored",
                    configuration: configuration,
                    proofLogger: proofLogger,
                    skipsWhenEditorNotFrontSurface: true
                )
            }
        } else {
            failures.append("hidden_clip_restore_target_missing")
        }

        // Sub-case 4: a real multisource player item must share one frame
        // projection with subtitle ripple for add, resize, delete and multiple
        // adjacent dissolves.
        await verifyDissolveSubtitleProjectionRuntime(
            configuration: configuration,
            proofLogger: proofLogger,
            failures: &failures
        )

        if configuration.mediaURL.pathExtension.lowercased() == "finalier" {
            await verifySavedFCPXMLCutAndTrimRoundTrip(
                configuration: configuration,
                proofLogger: proofLogger,
                failures: &failures
            )
        }

        emitNLEClipEditingAssertionsCompletion(
            configuration: configuration,
            proofLogger: proofLogger,
            startedUptime: startedUptime,
            failures: failures
        )
    }

    /// Rebuilds the deterministic two-clip forced-fixture in-process, mirroring the
    /// `AISS_FORCE_NLE_MULTICLIP_FIXTURE` path (`prepareForcedNLEMulticlipFixtureIfNeeded`
    /// → `applyForcedNLEMulticlipFixtureIfNeeded`). Resets the one-shot guards and
    /// clears the timeline first so each sub-case starts from a clean two-clip state.
    private func seedForcedNLEMulticlipFixture(
        configuration: BetaDeviceTestConfiguration
    ) {
        didForceNLEMulticlipFixture = false
        didForceNLEClipTrimAdjust = false
        clearNLETimeline()

        let fps: Double = 30
        let requestID = UUID()
        let runtimeAsset = ContentViewModel.previewAsset(for: configuration.mediaURL)
        let metadata = VideoFileMetadata(
            duration: configuration.duration,
            fps: fps,
            resolution: videoState.resolution,
            details: .empty,
            sourceTimecode: nil
        )
        beginPendingNLETimelineMediaOpen(
            requestID: requestID,
            source: .file(configuration.mediaURL),
            sourceName: configuration.mediaURL.lastPathComponent,
            runtimeAsset: runtimeAsset
        )
        metadataRequestID = requestID
        applyPendingNLETimelineMediaOpenIfNeeded(
            requestID: requestID,
            metadata: metadata,
            sourceName: configuration.mediaURL.lastPathComponent
        )
        applyForcedNLEMulticlipFixtureIfNeeded(
            environment: ["AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1"]
        )
    }

    /// This is deliberately an in-process commit-path proof, not touch
    /// injection. It opens the persisted owner fixture through the shipped
    /// FCPXML loader before exercising the exact model actions wired to the
    /// clip-strip controls.
    private func verifySavedFCPXMLCutAndTrimRoundTrip(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        failures: inout [String]
    ) async {
        let projectURL = configuration.mediaURL
        let reopenedForDelete = loadFinalierProject(from: projectURL)
        try? await Task.sleep(nanoseconds: 200_000_000)

        let reopenedClipCount = nleTimelineClips.count
        let deleteRuntimeReady = await waitForSavedProjectRuntime(
            timeoutSeconds: 5
        )
        let reopenedSeamFrames =
            NLEClipCutBoundaryMergeDisplayPolicy.mergeEligibleSeamFrames(
                in: nleTimelineClips
            )
        let savedSeamFrame = reopenedSeamFrames.first
        if !reopenedForDelete { failures.append("saved_cut_project_reopen") }
        if !deleteRuntimeReady { failures.append("saved_cut_runtime_not_ready") }
        if reopenedClipCount < 2 { failures.append("saved_cut_reopen_clip_count") }
        if reopenedSeamFrames.count != 1 { failures.append("saved_cut_reopen_seam_count") }

        let deletedSavedCut = savedSeamFrame.map {
            joinNLEClipBoundaryNearFrame(
                $0,
                toleranceFrames: 0,
                source: "beta_device_saved_cut_reopen"
            )
        } ?? false
        if !deletedSavedCut { failures.append("saved_cut_delete") }
        if nleTimelineClips.count != max(1, reopenedClipCount - 1) {
            failures.append("saved_cut_delete_clip_count")
        }
        if let savedSeamFrame,
           NLEClipCutBoundaryMergeDisplayPolicy.mergeEligibleSeamFrames(
                in: nleTimelineClips
           ).contains(savedSeamFrame) {
            failures.append("saved_cut_delete_seam_still_present")
        }
        proofLogger.log(
            "nle_saved_cut_reopen_delete_committed",
            fields: [
                "workflow": .string("nle_clip_editing_assertions"),
                "project_filename": .string(projectURL.lastPathComponent),
                "project_reopened": .bool(reopenedForDelete),
                "runtime_ready": .bool(deleteRuntimeReady),
                "seam_frame": .int(savedSeamFrame ?? -1),
                "seam_count_before": .int(reopenedSeamFrames.count),
                "clip_count_before": .int(reopenedClipCount),
                "clip_count_after": .int(nleTimelineClips.count),
                "status": .string(deletedSavedCut ? "deleted" : "failed")
            ]
        )

        await waitForNLECompositionWorkToSettle(timeoutSeconds: 5)
        let reopenedForTrim = loadFinalierProject(from: projectURL)
        try? await Task.sleep(nanoseconds: 200_000_000)
        let trimRuntimeReady = await waitForSavedProjectRuntime(
            timeoutSeconds: 5
        )
        let clipsBeforeTrim = nleTimelineClips
        let realSubtitlesBeforeTrim = subtitles.filter { !$0.isGap }
        let touchingSubtitleBeforeTrim = realSubtitlesBeforeTrim.max { left, right in
            FrameClockSync.segmentFrameRange(
                for: left,
                fps: nleTimelinePrimaryFPS
            ).upperBound < FrameClockSync.segmentFrameRange(
                for: right,
                fps: nleTimelinePrimaryFPS
            ).upperBound
        }
        let unrelatedSubtitlesBeforeTrim = realSubtitlesBeforeTrim.filter {
            $0.id != touchingSubtitleBeforeTrim?.id
        }
        guard reopenedForTrim,
              trimRuntimeReady,
              let trailingClip = clipsBeforeTrim.last(where: \.isVideoTimelineClip) else {
            failures.append("saved_trim_project_reopen")
            proofLogger.log(
                "nle_saved_clip_trim_round_trip",
                fields: [
                    "workflow": .string("nle_clip_editing_assertions"),
                    "project_filename": .string(projectURL.lastPathComponent),
                    "status": .string("project_reopen_failed")
                ]
            )
            return
        }

        selectedNLEClipID = trailingClip.id
        let trimFrameDelta = min(
            60,
            max(1, (trailingClip.timelineEndFrame - trailingClip.timelineStartFrame) / 4)
        )
        let shortened = adjustSelectedNLEClip(
            edge: .trailing,
            direction: .shorten,
            frameDelta: trimFrameDelta,
            minimumFrameCount: 2
        )
        let shortenedClip = nleTimelineClips.first { $0.id == trailingClip.id }
        let shortenedByExpectedFrames =
            shortenedClip?.timelineEndFrame
                == trailingClip.timelineEndFrame - trimFrameDelta
            && shortenedClip?.sourceEndFrame
                == trailingClip.sourceEndFrame - trimFrameDelta

        await waitForNLECompositionWorkToSettle(timeoutSeconds: 5)
        let lengthened = adjustSelectedNLEClip(
            edge: .trailing,
            direction: .lengthen,
            frameDelta: trimFrameDelta,
            minimumFrameCount: 2
        )
        await waitForNLECompositionWorkToSettle(timeoutSeconds: 5)
        let clipFrameTruthRestored =
            nleTimelineClips.count == clipsBeforeTrim.count
            && zip(nleTimelineClips, clipsBeforeTrim).allSatisfy {
                savedProjectClipFrameTruthMatches($0, $1)
            }
        let derivedTimeMetadataChanged = nleTimelineClips != clipsBeforeTrim
        let realSubtitlesAfterTrim = subtitles.filter { !$0.isGap }
        let realSubtitlesAfterTrimByID = Dictionary(
            realSubtitlesAfterTrim.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var unrelatedSubtitleMissingCount = 0
        var unrelatedSubtitleIndexChangedCount = 0
        var unrelatedSubtitleTimingChangedCount = 0
        var unrelatedSubtitleContentChangedCount = 0
        for original in unrelatedSubtitlesBeforeTrim {
            guard let current = realSubtitlesAfterTrimByID[original.id] else {
                unrelatedSubtitleMissingCount += 1
                continue
            }
            if original.index != current.index {
                unrelatedSubtitleIndexChangedCount += 1
            }
            if FrameClockSync.segmentFrameRange(
                for: original,
                fps: nleTimelinePrimaryFPS
            ) != FrameClockSync.segmentFrameRange(
                for: current,
                fps: nleTimelinePrimaryFPS
            ) {
                unrelatedSubtitleTimingChangedCount += 1
            }
            if original.text != current.text
                || original.speaker != current.speaker
                || original.speakerLineAssignments != current.speakerLineAssignments
                || original.speakerAvatarLinePerformances
                    != current.speakerAvatarLinePerformances
                || original.source != current.source {
                unrelatedSubtitleContentChangedCount += 1
            }
        }
        let unrelatedSubtitlesPreserved = unrelatedSubtitlesBeforeTrim.allSatisfy {
            realSubtitlesAfterTrim.contains($0)
        }
        let touchingSubtitlePreserved = touchingSubtitleBeforeTrim.map { original in
            realSubtitlesAfterTrim.contains {
                $0.id == original.id && $0.text == original.text
            }
        } ?? false

        if !shortened { failures.append("saved_trim_shorten") }
        if !shortenedByExpectedFrames { failures.append("saved_trim_shorten_frames") }
        if !lengthened { failures.append("saved_trim_lengthen") }
        if !clipFrameTruthRestored {
            failures.append("saved_trim_clip_frame_round_trip")
        }
        if !unrelatedSubtitlesPreserved {
            failures.append("saved_trim_unrelated_subtitles_changed")
        }
        if !touchingSubtitlePreserved {
            failures.append("saved_trim_touching_subtitle_lost")
        }
        proofLogger.log(
            "nle_saved_clip_trim_round_trip",
            fields: [
                "workflow": .string("nle_clip_editing_assertions"),
                "project_filename": .string(projectURL.lastPathComponent),
                "clip_id": .string(trailingClip.id),
                "trim_frame_delta": .int(trimFrameDelta),
                "shortened": .bool(shortened),
                "shortened_by_expected_frames": .bool(shortenedByExpectedFrames),
                "lengthened": .bool(lengthened),
                "clip_frame_truth_restored": .bool(clipFrameTruthRestored),
                "derived_time_metadata_changed": .bool(derivedTimeMetadataChanged),
                "unrelated_subtitle_count": .int(unrelatedSubtitlesBeforeTrim.count),
                "unrelated_subtitles_preserved": .bool(unrelatedSubtitlesPreserved),
                "unrelated_subtitle_missing_count": .int(unrelatedSubtitleMissingCount),
                "unrelated_subtitle_index_changed_count": .int(
                    unrelatedSubtitleIndexChangedCount
                ),
                "unrelated_subtitle_timing_changed_count": .int(
                    unrelatedSubtitleTimingChangedCount
                ),
                "unrelated_subtitle_content_changed_count": .int(
                    unrelatedSubtitleContentChangedCount
                ),
                "touching_subtitle_preserved": .bool(touchingSubtitlePreserved),
                "status": .string(
                    shortened
                        && shortenedByExpectedFrames
                        && lengthened
                        && clipFrameTruthRestored
                        && unrelatedSubtitlesPreserved
                        && touchingSubtitlePreserved
                        ? "ok"
                        : "failed"
                )
            ]
        )
    }

    private func waitForSavedProjectRuntime(
        timeoutSeconds: TimeInterval
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime
            + max(0, timeoutSeconds)
        repeat {
            let clips = nleTimelineClips.filter(\.isVideoTimelineClip)
            let allRuntimeAssetsAttached = !clips.isEmpty && clips.allSatisfy {
                nleRuntimeAssetByClipID[$0.id] != nil
            }
            if allRuntimeAssetsAttached,
               player?.currentItem?.status == .readyToPlay {
                return true
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        } while ProcessInfo.processInfo.systemUptime < deadline
        return false
    }

    private func waitForNLECompositionWorkToSettle(
        timeoutSeconds: TimeInterval
    ) async {
        let deadline = ProcessInfo.processInfo.systemUptime
            + max(0, timeoutSeconds)
        while nleMultisourceCompositionTask != nil,
              ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    private func verifyDissolveSubtitleProjectionRuntime(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        failures: inout [String]
    ) async {
        let fps: Double = 30
        seedForcedNLEMulticlipFixture(configuration: configuration)
        await waitForNLECompositionWorkToSettle(timeoutSeconds: 5)
        let initialClips = nleTimelineClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard initialClips.count == 2 else {
            failures.append("dissolve_fixture_clip_count")
            return
        }

        let pair = NLEClipTransitionPair(
            leftClipID: initialClips[0].id,
            rightClipID: initialClips[1].id
        )
        let canonicalTotalFrames = initialClips.map(\.timelineEndFrame).max() ?? 0
        let seamFrame = initialClips[0].timelineEndFrame
        subtitles = dissolveAssertionSubtitles(
            seamFrames: [seamFrame],
            totalFrames: canonicalTotalFrames,
            fps: fps
        )
        let originalSubtitles = subtitles
        let originalIDs = originalSubtitles.map(\.id)

        beginNLEClipTransitionEdit(pair: pair)
        setNLEClipTransitionEffect(.dissolve)
        setNLEClipTransitionDuration(seconds: 0.5)
        applyNLEClipTransitionEdit()
        let subtitlesAfterAdd = subtitles
        let addProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: nleClipTransitions
        )
        let addRuntime = await waitForDissolveRuntime(
            expectedTotalFrames: addProjection.totalFrames,
            fps: fps,
            timeoutSeconds: 8
        )
        let addDurationFrames = nleClipTransitions.first(where: {
            $0.pair == pair
        })?.durationFrames ?? 0
        let addExpectedTotalFrames = canonicalTotalFrames - addDurationFrames
        let addEditPoint = addProjection.overlaps.first(where: {
            $0.transition.pair == pair
        })?.editPointFrame
        let addActiveSubtitleSynced = addEditPoint.map {
            dissolveActiveSubtitleContains(frame: $0, fps: fps)
        } ?? false
        let addSubtitlesChanged = subtitlesAfterAdd != originalSubtitles
        let addIDsPreserved = subtitlesAfterAdd.map(\.id) == originalIDs
        let addProjectionValid = addProjection.totalFrames == addExpectedTotalFrames
            && videoState.totalFrames == addExpectedTotalFrames
            && addProjection.overlaps.count == 1
        let addPlayheadCentered = addEditPoint == videoState.currentFrame

        let requestedResizeFrames = min(
            24,
            max(addDurationFrames + 1, addDurationFrames * 2)
        )
        resizeNLEClipTransition(
            pair: pair,
            durationFrames: requestedResizeFrames,
            finished: false
        )
        let resizePreviewPreserved = subtitles == subtitlesAfterAdd
        resizeNLEClipTransition(
            pair: pair,
            durationFrames: requestedResizeFrames,
            finished: true
        )
        let resizeProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: nleClipTransitions
        )
        let resizeRuntime = await waitForDissolveRuntime(
            expectedTotalFrames: resizeProjection.totalFrames,
            fps: fps,
            timeoutSeconds: 8
        )
        let committedResizeFrames = nleClipTransitions.first(where: {
            $0.pair == pair
        })?.durationFrames ?? 0
        let resizeExpectedTotalFrames = canonicalTotalFrames - committedResizeFrames
        let resizeSubtitleIDsPreserved = subtitles.map(\.id) == originalIDs
        let resizeSubtitlesReprojected = subtitles != subtitlesAfterAdd
        let resizeProjectionValid = resizeProjection.totalFrames == resizeExpectedTotalFrames
            && videoState.totalFrames == resizeExpectedTotalFrames

        removeNLEClipTransition(pair: pair)
        let deleteProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: nleClipTransitions
        )
        let deleteRuntime = await waitForDissolveRuntime(
            expectedTotalFrames: deleteProjection.totalFrames,
            fps: fps,
            timeoutSeconds: 8
        )
        let deleteRestored = subtitles == originalSubtitles
            && nleClipTransitions.isEmpty
            && deleteProjection.totalFrames == canonicalTotalFrames
            && videoState.totalFrames == canonicalTotalFrames

        let roundTripOK = addSubtitlesChanged
            && addIDsPreserved
            && addProjectionValid
            && addPlayheadCentered
            && addActiveSubtitleSynced
            && addRuntime.matchesExpectedDuration
            && resizePreviewPreserved
            && resizeSubtitleIDsPreserved
            && resizeSubtitlesReprojected
            && resizeProjectionValid
            && resizeRuntime.matchesExpectedDuration
            && deleteRestored
            && deleteRuntime.matchesExpectedDuration
        if !roundTripOK { failures.append("dissolve_subtitle_round_trip") }
        let roundTripFields: [String: AutomationLogValue] = [
            "workflow": .string("nle_clip_editing_assertions"),
            "add_duration_frames": .int(addDurationFrames),
            "add_total_frames": .int(addProjection.totalFrames),
            "add_player_duration_frames": .int(addRuntime.playerDurationFrames ?? -1),
            "add_subtitles_changed": .bool(addSubtitlesChanged),
            "add_subtitle_ids_preserved": .bool(addIDsPreserved),
            "add_playhead_centered": .bool(addPlayheadCentered),
            "add_active_subtitle_synced": .bool(addActiveSubtitleSynced),
            "resize_duration_frames": .int(committedResizeFrames),
            "resize_total_frames": .int(resizeProjection.totalFrames),
            "resize_player_duration_frames": .int(resizeRuntime.playerDurationFrames ?? -1),
            "resize_preview_subtitles_unchanged": .bool(resizePreviewPreserved),
            "resize_subtitle_ids_preserved": .bool(resizeSubtitleIDsPreserved),
            "resize_subtitles_reprojected": .bool(resizeSubtitlesReprojected),
            "delete_total_frames": .int(deleteProjection.totalFrames),
            "delete_player_duration_frames": .int(deleteRuntime.playerDurationFrames ?? -1),
            "delete_subtitles_restored": .bool(deleteRestored),
            "status": .string(roundTripOK ? "ok" : "failed")
        ]
        logAutomation("nle_dissolve_subtitle_round_trip", fields: roundTripFields)
        proofLogger.log("nle_dissolve_subtitle_round_trip", fields: roundTripFields)

        seedForcedNLEMulticlipFixture(configuration: configuration)
        await waitForNLECompositionWorkToSettle(timeoutSeconds: 5)
        subtitles = []
        let twoClips = nleTimelineClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard let clipToSplit = twoClips.last else {
            failures.append("multiple_dissolve_split_fixture")
            return
        }
        let splitFrame = (clipToSplit.timelineStartFrame + clipToSplit.timelineEndFrame) / 2
        guard splitNLEClip(clipToSplit.id, atFrame: splitFrame) else {
            failures.append("multiple_dissolve_split")
            return
        }
        let threeClips = nleTimelineClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard threeClips.count == 3 else {
            failures.append("multiple_dissolve_clip_count")
            return
        }
        let multipleCanonicalTotal = threeClips.map(\.timelineEndFrame).max() ?? 0
        let pairs = [
            NLEClipTransitionPair(
                leftClipID: threeClips[0].id,
                rightClipID: threeClips[1].id
            ),
            NLEClipTransitionPair(
                leftClipID: threeClips[1].id,
                rightClipID: threeClips[2].id
            )
        ]
        subtitles = dissolveAssertionSubtitles(
            seamFrames: [
                threeClips[0].timelineEndFrame,
                threeClips[1].timelineEndFrame
            ],
            totalFrames: multipleCanonicalTotal,
            fps: fps
        )
        let multipleOriginalSubtitles = subtitles
        let multipleOriginalIDs = subtitles.map(\.id)
        for transitionPair in pairs {
            beginNLEClipTransitionEdit(pair: transitionPair)
            setNLEClipTransitionEffect(.dissolve)
            setNLEClipTransitionDuration(seconds: 0.5)
            applyNLEClipTransitionEdit()
        }
        let multipleProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: nleClipTransitions
        )
        let multipleRuntime = await waitForDissolveRuntime(
            expectedTotalFrames: multipleProjection.totalFrames,
            fps: fps,
            timeoutSeconds: 8
        )
        let totalTransitionFrames = nleClipTransitions.reduce(0) {
            $0 + $1.durationFrames
        }
        let multipleExpectedTotal = multipleCanonicalTotal - totalTransitionFrames
        let multipleEditPoint = multipleProjection.overlaps.last?.editPointFrame
        let multipleActiveSubtitleSynced = multipleEditPoint.map {
            dissolveActiveSubtitleContains(frame: $0, fps: fps)
        } ?? false
        let multipleIDsPreserved = subtitles.map(\.id) == multipleOriginalIDs
        let multipleApplied = nleClipTransitions.count == 2
            && multipleProjection.overlaps.count == 2
            && multipleProjection.totalFrames == multipleExpectedTotal
            && videoState.totalFrames == multipleExpectedTotal
            && subtitles.count == multipleOriginalSubtitles.count
            && multipleIDsPreserved
            && multipleActiveSubtitleSynced
            && multipleRuntime.matchesExpectedDuration

        for transitionPair in pairs.reversed() {
            removeNLEClipTransition(pair: transitionPair)
        }
        let multipleDeleteProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: nleClipTransitions
        )
        let multipleDeleteRuntime = await waitForDissolveRuntime(
            expectedTotalFrames: multipleDeleteProjection.totalFrames,
            fps: fps,
            timeoutSeconds: 8
        )
        let multipleRestored = nleClipTransitions.isEmpty
            && subtitles == multipleOriginalSubtitles
            && multipleDeleteProjection.totalFrames == multipleCanonicalTotal
            && videoState.totalFrames == multipleCanonicalTotal
            && multipleDeleteRuntime.matchesExpectedDuration
        let multipleOK = multipleApplied && multipleRestored
        if !multipleOK { failures.append("multiple_dissolve_projection") }
        let multipleFields: [String: AutomationLogValue] = [
            "workflow": .string("nle_clip_editing_assertions"),
            "transition_count": .int(multipleProjection.acceptedTransitions.count),
            "total_transition_frames": .int(totalTransitionFrames),
            "projected_total_frames": .int(multipleProjection.totalFrames),
            "expected_total_frames": .int(multipleExpectedTotal),
            "player_duration_frames": .int(multipleRuntime.playerDurationFrames ?? -1),
            "subtitle_count": .int(multipleOriginalSubtitles.count),
            "subtitle_ids_preserved": .bool(multipleIDsPreserved),
            "active_subtitle_synced": .bool(multipleActiveSubtitleSynced),
            "delete_subtitles_restored": .bool(multipleRestored),
            "status": .string(multipleOK ? "ok" : "failed")
        ]
        logAutomation("nle_multiple_dissolve_projection", fields: multipleFields)
        proofLogger.log("nle_multiple_dissolve_projection", fields: multipleFields)
    }

    private func dissolveAssertionSubtitles(
        seamFrames: [Int],
        totalFrames: Int,
        fps: Double
    ) -> [SubtitleSegment] {
        seamFrames.enumerated().map { index, seamFrame in
            let startFrame = max(0, seamFrame - 20)
            let endFrame = max(
                startFrame + 1,
                min(totalFrames, seamFrame + 10)
            )
            return SubtitleSegment(
                index: index + 1,
                start: FrameClockSync.time(for: startFrame, fps: fps),
                end: FrameClockSync.time(for: endFrame, fps: fps),
                text: "Dissolve assertion \(index + 1)",
                source: "Beta Device Test"
            )
        }
    }

    private func dissolveActiveSubtitleContains(
        frame: Int,
        fps: Double
    ) -> Bool {
        let cache = timelineDerivedState()
        guard let activeID = activeSubtitleID(using: cache),
              let active = subtitles.first(where: { $0.id == activeID }) else {
            return false
        }
        return FrameClockSync.segmentFrameRange(for: active, fps: fps)
            .contains(frame)
    }

    private func waitForDissolveRuntime(
        expectedTotalFrames: Int,
        fps: Double,
        timeoutSeconds: TimeInterval
    ) async -> (matchesExpectedDuration: Bool, playerDurationFrames: Int?) {
        let deadline = ProcessInfo.processInfo.systemUptime
            + max(0, timeoutSeconds)
        repeat {
            if nleMultisourceCompositionTask == nil,
               player?.currentItem?.status == .readyToPlay,
               let durationSeconds = player?.currentItem?.duration.seconds,
               durationSeconds.isFinite,
               durationSeconds > 0 {
                let durationFrames = FrameClockSync.frame(
                    for: durationSeconds,
                    fps: fps
                )
                if abs(durationFrames - expectedTotalFrames) <= 1 {
                    return (true, durationFrames)
                }
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        } while ProcessInfo.processInfo.systemUptime < deadline

        let durationSeconds = player?.currentItem?.duration.seconds
        let durationFrames = durationSeconds.flatMap { seconds -> Int? in
            guard seconds.isFinite, seconds > 0 else { return nil }
            return FrameClockSync.frame(for: seconds, fps: fps)
        }
        return (
            durationFrames.map { abs($0 - expectedTotalFrames) <= 1 } ?? false,
            durationFrames
        )
    }

    /// Frame fields are the persisted editing authority. FCPXML rational
    /// seconds may differ by a floating-point ulp after a trim reconstructs
    /// them from those same frames, so derived `TimeInterval` fields are
    /// intentionally diagnostic rather than round-trip identity.
    private func savedProjectClipFrameTruthMatches(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        lhs.id == rhs.id
            && lhs.timelineTrackID == rhs.timelineTrackID
            && lhs.timelineTrackType == rhs.timelineTrackType
            && lhs.timelineTrackOrder == rhs.timelineTrackOrder
            && lhs.order == rhs.order
            && lhs.kind == rhs.kind
            && lhs.sourceURL == rhs.sourceURL
            && lhs.displayName == rhs.displayName
            && lhs.timelineStartFrame == rhs.timelineStartFrame
            && lhs.timelineEndFrame == rhs.timelineEndFrame
            && lhs.sourceFrameCount == rhs.sourceFrameCount
            && lhs.sourceStartFrame == rhs.sourceStartFrame
            && lhs.sourceEndFrame == rhs.sourceEndFrame
            && lhs.sourceMediaFrameCount == rhs.sourceMediaFrameCount
            && lhs.fps == rhs.fps
            && lhs.sourceSize == rhs.sourceSize
            && lhs.sourceInstanceID == rhs.sourceInstanceID
    }

    private func emitNLEClipEditingAssertionsCompletion(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        startedUptime: TimeInterval,
        failures: [String]
    ) {
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("nle_clip_editing_assertions")
        fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        fields["clip_count"] = .int(nleTimelineClips.count)
        fields["failure_count"] = .int(failures.count)
        fields["failures"] = .string(failures.joined(separator: ","))
        fields["status"] = .string(failures.isEmpty ? "ok" : "failed")
        // DEX-192: emit the standard workflow-completed row (matching
        // editor_workflow) so the zero-execution gate counts this assertion plan
        // as having executed units. The custom `nle_clip_*` proof rows above are
        // not in the gate's counted set; this one is.
        logAutomation("beta_device_test_nle_clip_editing_assertions_completed", fields: fields)
        proofLogger.log("beta_device_test_nle_clip_editing_assertions_completed", fields: fields)
        logAutomation("beta_device_test_completed", fields: fields)
        proofLogger.log("beta_device_test_completed", fields: fields)
    }
}
#endif
