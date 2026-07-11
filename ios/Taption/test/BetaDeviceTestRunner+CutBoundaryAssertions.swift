import Foundation

#if DEBUG

extension ContentViewModel {
    /// In-process re-expression of the timeline cut-boundary pin adjustments that
    /// the ruler exposes as long-press / drag gestures (see TimelineRulerView /
    /// TimelineRulerCutBoundaryPin, KPD-084). Drives `ContentViewModel` directly
    /// instead of `XCUIApplication` gestures so the in-app Test Console covers the
    /// pure state assertions of the three ruler adjustments:
    ///   - move a boundary pin to a new frame (pin drag)
    ///   - delete a boundary pin (long-press delete)
    ///   - add a boundary pin on empty ruler (long-press add)
    ///
    /// All three seams are callable in-process on `ContentViewModel`:
    /// `adjustCutBoundary(fromFrame:toFrame:)`, `deleteCutBoundary(atFrame:)`, and
    /// `addManualCutBoundary(atFrame:)` — the same methods the ruler pin
    /// drag/long-press closures invoke. Cut boundaries are stored in the
    /// `@Published var timelineCutBoundaryCandidates: TimelineCutBoundaryCandidateStore`,
    /// a `[TimelineCutBoundaryCandidate]` (each a `frame` + `.exact`/`.detected`
    /// kind); the plan seeds that store directly with `.detected` boundaries so the
    /// move/delete sub-cases have adjustable pins (`.exact` pins are protected from
    /// delete by `TimelineRulerCutBoundaryHandlePolicy.canDelete`).
    ///
    /// The assertions are intentionally strict: if the ruler adjustment path is
    /// broken (owner report "컷 경계 조절이 안되는데"), these sub-cases fail on
    /// device, which is the desired diagnostic.
    func performCutBoundaryAdjustmentAssertionsBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var failures: [String] = []

        // DEX-190: this is an assertion-only plan — it seeds
        // `timelineCutBoundaryCandidates` directly and never plays the video, so
        // it must NOT fail on missing staged media (the catalog marks it
        // `requiresStagedMedia: false`). `prepareBetaDeviceTestMedia` is called
        // best-effort only to initialize fps/frame state; a missing media file is
        // not a failure here and the move/delete/add assertions still run.
        _ = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 200_000_000)

        let fps = canvasVideoState.normalizedFPS
        let frameOne = FrameClockSync.frame(for: 1.0, fps: fps, mode: .nearest)
        let frameTwo = FrameClockSync.frame(for: 2.0, fps: fps, mode: .nearest)
        let frameThree = FrameClockSync.frame(for: 3.0, fps: fps, mode: .nearest)
        let moveTargetFrame = FrameClockSync.frame(for: 1.5, fps: fps, mode: .nearest)
        let addFrame = FrameClockSync.frame(for: 4.0, fps: fps, mode: .nearest)
        let seedFrames = [frameOne, frameTwo, frameThree]

        // Sub-case (a): move one boundary pin to a new frame (pin drag).
        seedCutBoundaryAdjustmentFixture(frames: seedFrames, addFrame: addFrame)
        let movedOK = adjustCutBoundary(fromFrame: frameOne, toFrame: moveTargetFrame)
        if !movedOK { failures.append("move_returned_false") }
        if timelineCutBoundaryCandidates.count != seedFrames.count {
            failures.append("move_count_changed")
        }
        if cutBoundaryFrames().contains(frameOne) {
            failures.append("move_source_still_present")
        }
        if !cutBoundaryFrames().contains(moveTargetFrame) {
            failures.append("move_target_missing")
        }
        proofLogger.log(
            "cut_boundary_move_committed",
            fields: [
                "workflow": .string("cut_boundary_adjustment_assertions"),
                "sub_case": .string("move"),
                "from_frame": .int(frameOne),
                "to_frame": .int(moveTargetFrame),
                "boundary_count": .int(timelineCutBoundaryCandidates.count),
                "status": .string(movedOK ? "moved" : "refused")
            ]
        )

        // Sub-case (b): delete one boundary pin (long-press delete).
        seedCutBoundaryAdjustmentFixture(frames: seedFrames, addFrame: addFrame)
        let countBeforeDelete = timelineCutBoundaryCandidates.count
        let deletedOK = deleteCutBoundary(atFrame: frameTwo)
        if !deletedOK { failures.append("delete_returned_false") }
        if timelineCutBoundaryCandidates.count != countBeforeDelete - 1 {
            failures.append("delete_count_not_decreased")
        }
        if cutBoundaryFrames().contains(frameTwo) {
            failures.append("delete_boundary_still_present")
        }
        proofLogger.log(
            "cut_boundary_delete_committed",
            fields: [
                "workflow": .string("cut_boundary_adjustment_assertions"),
                "sub_case": .string("delete"),
                "frame": .int(frameTwo),
                "count_before": .int(countBeforeDelete),
                "boundary_count": .int(timelineCutBoundaryCandidates.count),
                "status": .string(deletedOK ? "deleted" : "refused")
            ]
        )

        // Sub-case (c): add a new boundary pin on empty ruler (long-press add).
        seedCutBoundaryAdjustmentFixture(frames: seedFrames, addFrame: addFrame)
        let countBeforeAdd = timelineCutBoundaryCandidates.count
        let addedOK = addManualCutBoundary(atFrame: addFrame)
        if !addedOK { failures.append("add_returned_false") }
        if timelineCutBoundaryCandidates.count != countBeforeAdd + 1 {
            failures.append("add_count_not_increased")
        }
        if !cutBoundaryFrames().contains(addFrame) {
            failures.append("add_boundary_missing")
        }
        proofLogger.log(
            "cut_boundary_add_committed",
            fields: [
                "workflow": .string("cut_boundary_adjustment_assertions"),
                "sub_case": .string("add"),
                "frame": .int(addFrame),
                "count_before": .int(countBeforeAdd),
                "boundary_count": .int(timelineCutBoundaryCandidates.count),
                "status": .string(addedOK ? "added" : "refused")
            ]
        )

        emitCutBoundaryAdjustmentAssertionsCompletion(
            configuration: configuration,
            proofLogger: proofLogger,
            startedUptime: startedUptime,
            failures: failures
        )
    }

    /// Frames of the currently stored cut-boundary pins.
    private func cutBoundaryFrames() -> [Int] {
        timelineCutBoundaryCandidates.candidates.map(\.frame)
    }

    /// Seeds the cut-boundary store with `.detected` pins so each sub-case starts
    /// from the same adjustable state. `.detected` (not `.exact`) so the delete
    /// sub-case is permitted (exact pins are protected). `totalFrames` is sized so
    /// the seed frames and the manual-add frame are all in range.
    private func seedCutBoundaryAdjustmentFixture(frames: [Int], addFrame: Int) {
        let maxFrame = ((frames + [addFrame]).max() ?? 0)
        let totalFrames = max(videoState.totalFrames, maxFrame + 60)
        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.detected(
            frames: frames,
            totalFrames: totalFrames
        )
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
    }

    private func emitCutBoundaryAdjustmentAssertionsCompletion(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        startedUptime: TimeInterval,
        failures: [String]
    ) {
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("cut_boundary_adjustment_assertions")
        fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        fields["boundary_count"] = .int(timelineCutBoundaryCandidates.count)
        fields["failure_count"] = .int(failures.count)
        fields["failures"] = .string(failures.joined(separator: ","))
        fields["status"] = .string(failures.isEmpty ? "ok" : "failed")
        // DEX-192: emit the standard workflow-completed row (matching
        // editor_workflow) so the zero-execution gate counts this assertion plan
        // as having executed units. The custom `cut_boundary_*_committed` proof
        // rows above are not in the gate's counted set; this one is.
        logAutomation("beta_device_test_cut_boundary_adjustment_assertions_completed", fields: fields)
        proofLogger.log("beta_device_test_cut_boundary_adjustment_assertions_completed", fields: fields)
        logAutomation("beta_device_test_completed", fields: fields)
        proofLogger.log("beta_device_test_completed", fields: fields)
    }
}
#endif
