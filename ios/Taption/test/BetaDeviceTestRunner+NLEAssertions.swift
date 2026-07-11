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
