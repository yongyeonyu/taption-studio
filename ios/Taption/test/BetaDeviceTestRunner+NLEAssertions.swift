import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics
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

        // Sub-case 3: close button deletes the selected clip only.
        seedForcedNLEMulticlipFixture(configuration: configuration)
        let closeSelectedBefore = selectedNLEClipID ?? ""
        closeVideoOrDeleteFocusedNLEClip()
        if nleTimelineClips.count != 1 { failures.append("close_clip_count_after") }
        if nleTimelineClips.contains(where: { $0.id == closeSelectedBefore }) {
            failures.append("close_selected_not_deleted")
        }

        if configuration.mediaURL.pathExtension.lowercased() == "fcpxml" {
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
        let reopenedForDelete = loadFCPXMLProject(from: projectURL)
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
        let reopenedForTrim = loadFCPXMLProject(from: projectURL)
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
