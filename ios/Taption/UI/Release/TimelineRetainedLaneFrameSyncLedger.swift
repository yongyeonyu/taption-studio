import Combine
import SwiftUI
import TaptionCoreEngine
import UIKit

/// Release-safe drag/pan evidence that every retained lane presented the same
/// project frame.
///
/// The evaluation is deliberately deferred with `DispatchQueue.main.async`: a
/// render-clock tick fans the same `TimelineFrameInput` to its lanes one after
/// another, so comparing inside a lane's own callback would read the lanes that
/// have not run yet at the previous frame and report a mismatch on a healthy
/// tick. By the time the deferred block runs, the tick has completed.
@MainActor
final class TimelineRetainedLaneFrameSyncLedger {
    static let shared = TimelineRetainedLaneFrameSyncLedger()

    /// Threshold logging only. A passing sample is emitted at most this often
    /// so the field log carries proof of health without per-frame writes.
    static let passSampleInterval: TimeInterval = 5
    static let mismatchLogInterval: TimeInterval = 0.25
    /// A-2: playback is now evaluated too, but at a hard-throttled cadence.
    /// Paused input keeps its per-tick scheduling (one coalesced async block);
    /// playback schedules at most four comparisons per second so the check can
    /// never enter the vsync budget it exists to protect.
    static let playbackEvaluationInterval: TimeInterval = 0.25
    /// The video-preview lane is event-driven (one sample per issued seek), not
    /// tick-driven. Outside this window its last requested frame no longer
    /// describes the current interaction, so it is reported but not compared.
    static let videoPreviewLaneFreshnessWindow: TimeInterval = 0.25

    private var lanes: [String: TimelineRetainedLaneFrameSample] = [:]
    /// Per-lane record identity. Build 657's heavy-drag records showed
    /// `subtitle_frame_track` advancing 48106 -> 48242 while `waveform_panel`
    /// and `waveform_clip_overlay` held **exactly** 48106 across 0.78 s and 67
    /// samples. A plain sampling lag cannot stay constant while the leader
    /// advances, so the two answers left are:
    ///   1. that canvas's render clock stopped ticking (its lane record count
    ///      stops rising too), or
    ///   2. it keeps ticking from a frozen `fallbackTime` (its record count
    ///      keeps rising while its frame does not).
    /// These two counters make the next device log answer that in one read,
    /// instead of another round of inference.
    private var laneRecordCounts: [String: UInt64] = [:]
    private var laneUptimes: [String: TimeInterval] = [:]
    private var evaluationScheduleUptime: TimeInterval = 0
    private var maxEvaluationLatencyMs: Double = 0
    private var evaluationCount: UInt64 = 0
    /// Lanes whose retained host is currently mounted. `mounted - recorded` is
    /// the only reading that separates "this lane fell off the shared tick"
    /// from "this project has no such lane" — build 657's field records showed
    /// `lane_count = 2` with no way to tell those apart.
    private var mountedLaneRoles: Set<String> = []
    private var isEvaluationScheduled = false
    private var isPlaying = false
    private var lastPassLogUptime: TimeInterval = 0
    private var lastMismatchLogUptime: TimeInterval = 0
    private var lastPlaybackScheduleUptime: TimeInterval = 0
    private var mismatchCount = 0
    private var playbackMismatchCount = 0
    private var suppressedMismatchCount = 0
    private var sampleCount: UInt64 = 0
    private var videoPreviewRequestCount: UInt64 = 0
    private var videoPreviewSampleUptime: TimeInterval = 0
    private var videoPreviewRequestedFrame = -1
    private var videoPreviewCompletedFrame = -1
    private var videoPreviewCompletionCount: UInt64 = 0
    private var videoPreviewCancelledCompletionCount: UInt64 = 0
    private var videoPreviewLaneIsMounted = false
    // MARK: - A-2 contract 3, playback boundary-crossing window
    private var boundaryCrossingWindowIsOpen = false
    private var boundaryCrossingWindowFrame = -1
    private var boundaryCrossingWindowPreSpan = 0
    private var boundaryCrossingWindowPreOffsetCount = 0
    private var boundaryCrossingWindowLaneFrames = ""
    private var boundaryCrossingWindowPendingRecords = 0
    private var boundaryCrossingWindowDeadline: TimeInterval = 0
    private var boundaryCrossingCount = 0
    private var boundaryCrossingWindowCompletedCount = 0
    private var boundaryCrossingWindowTimeoutCount = 0
    private var boundaryCrossingOverToleranceCount = 0
    private var lastBoundaryCrossingSpan = -1
    private var boundaryCrossingSpanMax = -1
    // MARK: - A-2 contract 3, playback video-lane honesty
    /// The last frame the AVPlayer timebase itself reported while playing.
    /// This is NOT a lane: no seek is issued during playback, so the
    /// video-preview lane's requested frame is stale by construction and is
    /// excluded from the playing comparison. This value is the honest
    /// substitute and is reported next to that exclusion, never inside
    /// `surface_frame_match`.
    private var observedPlayerFrame = -1
    private var observedPlayerFrameUptime: TimeInterval = 0
    private var observedPlayerFrameDeltaUptime: TimeInterval = 0
    private var observedPlayerFrameSampleCount: UInt64 = 0
    private var observedPlayerFrameLaneDelta = -1
    private var observedPlayerFrameLaneDeltaMax = -1
    // MARK: - A-2 contract 4, seek settle window
    private var seekSettleWindowIsOpen = false
    private var seekSettleTargetFrame = -1
    private var seekSettleReason = ""
    private var seekSettleIsExact = false
    private var seekSettleBeginUptime: TimeInterval = 0
    private var seekSettleDeadline: TimeInterval = 0
    private var seekSettleGeneration: UInt64 = 0
    private var seekSettleBaselineRecordCounts: [String: UInt64] = [:]
    private var seekSettleRecordBudget = 0
    private var seekSettleDecoderSettleMs: Double = -1
    private var seekSettleDecoderCompleted = false
    private var seekSettleCount = 0
    private var seekSettleSettledCount = 0
    private var seekSettleTimeoutCount = 0
    private var seekSettleSupersededCount = 0
    private var seekSettleAlreadyAtTargetCount = 0
    private var seekSettleSkippedWhilePlayingCount = 0
    private var seekSettleLaneSpanMax = -1
    private var seekSettleLaneMsMax: Double = -1

    init() {}

    func registerMountedLane(role: String) {
        guard !role.isEmpty else { return }
        mountedLaneRoles.insert(role)
        if role == TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole {
            videoPreviewLaneIsMounted = true
        }
    }

    func unregisterMountedLane(role: String) {
        guard !role.isEmpty else { return }
        mountedLaneRoles.remove(role)
        lanes[role] = nil
        laneUptimes[role] = nil
        if role == TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole {
            videoPreviewLaneIsMounted = false
        }
    }

    /// Contract 3 (A-2). The video preview joins the per-lane comparison as a
    /// fourth lane.
    ///
    /// HONESTY BOUND: `frame` is the frame handed to AVPlayer's seek queue in
    /// this same input callback, NOT the frame the player's layer is currently
    /// displaying — AVFoundation exposes no such read. The lane therefore
    /// proves "the video preview was asked for the same project frame as the
    /// timeline lanes in the same tick"; it does not prove the pixels landed.
    /// The paired `video_preview_completed_frame` is the strongest available
    /// display evidence and only exists for seeks that carry a completion.
    func recordVideoPreviewSeekRequest(frame: Int, isPlaying: Bool) {
        videoPreviewRequestCount &+= 1
        videoPreviewRequestedFrame = frame
        let now = ProcessInfo.processInfo.systemUptime
        videoPreviewSampleUptime = now
        if !videoPreviewLaneIsMounted {
            registerMountedLane(
                role: TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole
            )
        }
        record(
            role: TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole,
            projectFrame: frame,
            contentOffsetX: 0,
            isPlaying: isPlaying,
            participatesInTranslationComparison: false,
            // The seek request is issued before the retained timeline clocks
            // consume the same input. Recording it may therefore update the
            // fourth lane, but it must not compare that new request against
            // the retained lanes' previous input. The first retained-lane
            // callback below schedules the existing end-of-tick comparison.
            schedulesEvaluation: false,
            sampleUptime: now
        )
    }

    /// AVPlayer reports `false` when a later seek superseded this one, which is
    /// normal during a drag. Recorded for readout only; it never changes the
    /// lane comparison.
    func noteVideoPreviewSeekCompleted(frame: Int, completed: Bool) {
        if completed {
            videoPreviewCompletionCount &+= 1
            videoPreviewCompletedFrame = frame
        } else {
            videoPreviewCancelledCompletionCount &+= 1
        }
        guard seekSettleWindowIsOpen, seekSettleDecoderSettleMs < 0 else {
            return
        }
        // Contract 4: the DECODER settle. Recorded separately from the lane
        // settle below and never used as a substitute for it.
        seekSettleDecoderSettleMs = round2(
            (ProcessInfo.processInfo.systemUptime - seekSettleBeginUptime)
                * 1_000
        )
        seekSettleDecoderCompleted = completed
    }

    // MARK: - A-2 contract 3: playback boundary crossing

    /// Called from the playback active-subtitle sync at the exact tick where the
    /// active subtitle changed. Arms the ±2-tick lane-agreement window.
    ///
    /// Paused crossings are ignored on purpose: a paused crossing belongs to the
    /// drag or seek arm, both of which are already exact.
    func notePlaybackSubtitleBoundaryCrossing(frame: Int, isPlaying: Bool) {
        guard isPlaying else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if boundaryCrossingWindowIsOpen {
            // A second crossing before the first window completed. Close the
            // first one with what it can answer for instead of silently
            // dropping it.
            closeBoundaryCrossingWindow(now: now, timedOut: true)
        }
        boundaryCrossingCount += 1
        let tickLanes = boundaryCrossingComparableLanes()
        let pre = TimelinePlaybackBoundaryCrossingSyncPolicy.frameSpan(tickLanes)
        boundaryCrossingWindowIsOpen = true
        boundaryCrossingWindowFrame = frame
        boundaryCrossingWindowPreSpan = pre.span
        boundaryCrossingWindowPreOffsetCount = pre.comparedOffsetCount
        // The lane-frame string is built once, at close. A boundary tick is
        // already the busiest playing tick there is; it does not also pay for
        // report formatting.
        boundaryCrossingWindowPendingRecords =
            TimelinePlaybackBoundaryCrossingSyncPolicy.pendingRecordBudget(
                laneCount: tickLanes.count
            )
        boundaryCrossingWindowDeadline = now
            + TimelinePlaybackBoundaryCrossingSyncPolicy.windowDeadline
        if boundaryCrossingWindowPendingRecords <= 0 {
            // No tick-driven lane is recording at all: there is nothing the
            // post half can add, so close immediately as a timeout rather than
            // leaving a window open forever.
            closeBoundaryCrossingWindow(now: now, timedOut: true)
        }
    }

    /// Lanes eligible for the crossing window: tick-driven only. The
    /// video-preview lane is event-driven and issues no seek during playback,
    /// so including it would compare a stale requested frame.
    private func boundaryCrossingComparableLanes()
        -> [TimelineRetainedLaneFrameSample] {
        lanes.values.filter { sample in
            sample.role
                != TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole
                && sample.projectFrame >= 0
        }
    }

    private func advanceBoundaryCrossingWindow(now: TimeInterval) {
        boundaryCrossingWindowPendingRecords -= 1
        if boundaryCrossingWindowPendingRecords <= 0 {
            closeBoundaryCrossingWindow(now: now, timedOut: false)
        } else if now > boundaryCrossingWindowDeadline {
            closeBoundaryCrossingWindow(now: now, timedOut: true)
        }
    }

    private func closeBoundaryCrossingWindow(now _: TimeInterval, timedOut: Bool) {
        guard boundaryCrossingWindowIsOpen else { return }
        boundaryCrossingWindowIsOpen = false
        let tickLanes = boundaryCrossingComparableLanes()
        let post = TimelinePlaybackBoundaryCrossingSyncPolicy
            .frameSpan(tickLanes)
        let span = TimelinePlaybackBoundaryCrossingSyncPolicy.windowSpan(
            preSpan: boundaryCrossingWindowPreSpan,
            postSpan: post.span
        )
        let comparedOffsetCount =
            boundaryCrossingWindowPreOffsetCount + post.comparedOffsetCount
        lastBoundaryCrossingSpan = span
        boundaryCrossingSpanMax = max(boundaryCrossingSpanMax, span)
        if timedOut {
            boundaryCrossingWindowTimeoutCount += 1
        } else {
            boundaryCrossingWindowCompletedCount += 1
        }
        // Fail-closed: a window that could not compare two lanes at any offset
        // proves nothing, so it counts against the gate exactly like a span
        // that exceeded the playback tolerance.
        if comparedOffsetCount == 0
            || !TimelinePlaybackBoundaryCrossingSyncPolicy
                .isWithinTolerance(span: span) {
            boundaryCrossingOverToleranceCount += 1
        }
        boundaryCrossingWindowLaneFrames =
            TimelineRetainedLaneFrameSyncPolicy.laneFieldValue(tickLanes)
    }

    /// The AVPlayer timebase frame observed in the current playback tick.
    ///
    /// HONESTY BOUND: this is the player's reported time quantized to a project
    /// frame, not a proof that the video layer displayed it. It exists because
    /// during playback the video-preview LANE is stale by construction (no seek
    /// is issued), so the report would otherwise have no video-side number at
    /// all for the playing arm.
    func notePlaybackObservedPlayerFrame(_ frame: Int, isPlaying: Bool) {
        guard isPlaying, frame >= 0 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        observedPlayerFrame = frame
        observedPlayerFrameUptime = now
        observedPlayerFrameSampleCount &+= 1
        // Two stores per playback tick. The cross-lane comparison itself reuses
        // the same 4 Hz budget as the sampled playback arm, so this can never
        // add per-vsync work to the path it measures.
        guard now - observedPlayerFrameDeltaUptime
            >= Self.playbackEvaluationInterval else {
            return
        }
        observedPlayerFrameDeltaUptime = now
        var worst = -1
        for sample in lanes.values
        where sample.role
            != TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole
            && sample.projectFrame >= 0 {
            worst = max(worst, abs(sample.projectFrame - frame))
        }
        observedPlayerFrameLaneDelta = worst
        observedPlayerFrameLaneDeltaMax = max(
            observedPlayerFrameLaneDeltaMax,
            worst
        )
    }

    // MARK: - A-2 contract 4: seek settle

    /// One discrete seek (timeline tap, transport jump, `<<`/`>>`, scrub
    /// release) opened a settle window. Exactly one
    /// `timeline_seek_settle_frame_sync` record is emitted per opened window.
    func beginSeekSettle(
        targetFrame: Int,
        reason: String,
        exact: Bool,
        isPlaying: Bool
    ) {
        let now = ProcessInfo.processInfo.systemUptime
        if seekSettleWindowIsOpen {
            closeSeekSettleWindow(now: now, outcome: .superseded)
        }
        guard !isPlaying else {
            // While playing there is no settle to observe: the player keeps
            // advancing past the target immediately. Counted, never silent.
            seekSettleSkippedWhilePlayingCount += 1
            return
        }
        seekSettleCount += 1
        seekSettleWindowIsOpen = true
        seekSettleTargetFrame = targetFrame
        seekSettleReason = reason
        seekSettleIsExact = exact
        seekSettleBeginUptime = now
        seekSettleDeadline = now + TimelineSeekSettleFrameSyncPolicy.settleDeadline
        seekSettleDecoderSettleMs = -1
        seekSettleDecoderCompleted = false
        seekSettleGeneration &+= 1
        seekSettleBaselineRecordCounts = laneRecordCounts
        seekSettleRecordBudget = TimelineSeekSettleFrameSyncPolicy
            .recordBudget(laneCount: mountedLaneRoles.count)
        let generation = seekSettleGeneration
        // Fail-closed emission: if the lanes stop recording before they reach
        // the target, the record still appears — as a timeout naming them.
        DispatchQueue.main.asyncAfter(
            deadline: .now() + TimelineSeekSettleFrameSyncPolicy.settleDeadline
        ) { [weak self] in
            guard let self, self.seekSettleWindowIsOpen,
                  self.seekSettleGeneration == generation else {
                return
            }
            self.closeSeekSettleWindow(
                now: ProcessInfo.processInfo.systemUptime,
                outcome: .timedOut
            )
        }
    }

    private enum SeekSettleOutcome: String {
        case settled
        case timedOut = "timeout"
        case superseded
        /// The lanes were already presenting the target frame and the seek
        /// therefore published nothing for them to re-record. Reported apart
        /// from both `settled` and `timeout`: it is not proof the lanes moved,
        /// and it is not evidence that they failed to.
        case alreadyAtTarget = "already_at_target"
    }

    private func advanceSeekSettleWindow(now: TimeInterval) {
        seekSettleRecordBudget -= 1
        let settleLanes = seekSettleComparableLanes()
        if TimelineSeekSettleFrameSyncPolicy.isSettled(
            settleLanes,
            targetFrame: seekSettleTargetFrame,
            recordCountsByRole: laneRecordCounts,
            baselineRecordCountsByRole: seekSettleBaselineRecordCounts
        ) {
            closeSeekSettleWindow(now: now, outcome: .settled)
        } else if seekSettleRecordBudget <= 0 || now > seekSettleDeadline {
            // The budget, not the wall clock, is what keeps a drag that starts
            // right after a seek from paying this check on every input frame.
            closeSeekSettleWindow(now: now, outcome: .timedOut)
        }
    }

    /// The seek target is a timeline position, so the settle is judged on the
    /// tick-driven timeline lanes. The video-preview lane carries the same
    /// requested frame by construction (it is recorded from the same seek), so
    /// including it would make the window self-confirming.
    private func seekSettleComparableLanes()
        -> [TimelineRetainedLaneFrameSample] {
        lanes.values.filter { sample in
            sample.role
                != TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole
                && mountedLaneRoles.contains(sample.role)
        }
    }

    private func closeSeekSettleWindow(
        now: TimeInterval,
        outcome: SeekSettleOutcome
    ) {
        guard seekSettleWindowIsOpen else { return }
        seekSettleWindowIsOpen = false
        let settleLanes = seekSettleComparableLanes()
        let laneMs = round2(max(0, now - seekSettleBeginUptime) * 1_000)
        let unsettledRoles = TimelineSeekSettleFrameSyncPolicy.unsettledRoles(
            settleLanes,
            targetFrame: seekSettleTargetFrame,
            recordCountsByRole: laneRecordCounts,
            baselineRecordCountsByRole: seekSettleBaselineRecordCounts
        )
        let span = TimelineRetainedLaneFrameSyncPolicy.frameSpan(settleLanes)
        // A deadline that expires while every lane already shows the target is
        // not a synchronization failure: the seek asked for the frame the lanes
        // were already on, so nothing was published for them to re-record.
        let allLanesOnTarget = !settleLanes.isEmpty
            && settleLanes.allSatisfy { $0.projectFrame == seekSettleTargetFrame }
        let resolvedOutcome: SeekSettleOutcome =
            outcome == .timedOut && allLanesOnTarget
                ? .alreadyAtTarget
                : outcome
        switch resolvedOutcome {
        case .settled:
            seekSettleSettledCount += 1
            seekSettleLaneMsMax = max(seekSettleLaneMsMax, laneMs)
        case .timedOut:
            seekSettleTimeoutCount += 1
        case .superseded:
            seekSettleSupersededCount += 1
        case .alreadyAtTarget:
            seekSettleAlreadyAtTargetCount += 1
        }
        seekSettleLaneSpanMax = max(seekSettleLaneSpanMax, span)
        AutomationLogger.shared.log(
            "timeline_seek_settle_frame_sync",
            fields: [
                "seek_target_frame": .int(seekSettleTargetFrame),
                "seek_reason": .string(seekSettleReason),
                "seek_exact": .bool(seekSettleIsExact),
                "lane_count": .int(settleLanes.count),
                "lane_roles": .string(
                    TimelineRetainedLaneFrameSyncPolicy
                        .roleFieldValue(settleLanes)
                ),
                "lane_frames": .string(
                    TimelineRetainedLaneFrameSyncPolicy
                        .laneFieldValue(settleLanes)
                ),
                "lane_frame_span": .int(span),
                "allowed_frame_span": .int(
                    TimelineSeekSettleFrameSyncPolicy.allowedFrameSpan
                ),
                "lane_settled": .bool(resolvedOutcome == .settled),
                "lane_frames_already_on_target": .bool(allLanesOnTarget),
                // The two settles are reported side by side and never fused:
                // `lane_settle_ms` is every retained lane presenting the target
                // frame; `decoder_settle_ms` is AVPlayer reporting the seek
                // finished, and only exists for the seek arms that carry a
                // completion handler (the plain transport seek does not).
                "lane_settle_ms": .double(laneMs),
                "decoder_settle_ms": .double(seekSettleDecoderSettleMs),
                "decoder_settle_observed": .bool(seekSettleDecoderSettleMs >= 0),
                "decoder_settle_completed": .bool(seekSettleDecoderCompleted),
                "unsettled_lane_roles": .string(
                    unsettledRoles.joined(separator: ",")
                ),
                "mounted_lane_count": .int(mountedLaneRoles.count),
                "seek_settle_count": .int(seekSettleCount),
                "seek_settle_settled_count": .int(seekSettleSettledCount),
                "seek_settle_timeout_count": .int(seekSettleTimeoutCount),
                "seek_settle_superseded_count": .int(seekSettleSupersededCount),
                "seek_settle_already_at_target_count": .int(
                    seekSettleAlreadyAtTargetCount
                ),
                "seek_settle_skipped_while_playing_count": .int(
                    seekSettleSkippedWhilePlayingCount
                ),
                "settle_tick_budget": .int(
                    TimelineSeekSettleFrameSyncPolicy.settleTickBudget
                ),
                "status": .string(resolvedOutcome.rawValue)
            ]
        )
    }

    /// Hot path: one dictionary store plus one scheduling flag check.
    ///
    /// IMPORTANT!! Playback keeps a separate tolerance and separate counters,
    /// not because it is exempt but because each `TimelineViewportCanvas` owns
    /// its own `TimelineRenderClock` and during playback those clocks free-run
    /// on separate `CADisplayLink` callbacks, so two lanes can legitimately
    /// quantize adjacent sample times to adjacent frames near a boundary. While
    /// paused — which is every drag, pan, scrub and seek — both clocks are
    /// driven synchronously from the same model update, so an exact match is
    /// the contract and any difference is a real defect. Folding playback into
    /// the exact arm would bury the drag signal in expected noise, so A-2's
    /// playback coverage is reported as its own evaluation mode instead.
    func record(
        role: String,
        projectFrame: Int,
        contentOffsetX: CGFloat,
        isPlaying: Bool,
        clockInstanceID: UInt64 = 0,
        presentationGeneration: UInt64 = 0,
        participatesInTranslationComparison: Bool = true,
        schedulesEvaluation: Bool = true,
        sampleUptime: TimeInterval? = nil
    ) {
        guard !role.isEmpty else { return }
        let now = sampleUptime ?? ProcessInfo.processInfo.systemUptime
        // One hash lookup, same as the previous plain assignment: the `default:`
        // subscript yields the slot in place, and the sample carries its own
        // two-tick frame history forward for the A-2 boundary window.
        lanes[
            role,
            default: TimelineRetainedLaneFrameSample.unrecorded(role: role)
        ].advance(
            projectFrame: projectFrame,
            contentOffsetX: contentOffsetX,
            clockInstanceID: clockInstanceID,
            // Contract 8: the shared value's identity, carried with the frame it
            // produced. One extra scalar store in the existing slot write.
            presentationGeneration: presentationGeneration,
            participatesInTranslationComparison:
                participatesInTranslationComparison,
            // Per-lane, not one shared flag: at a playback edge one clock can
            // still be extrapolating while another has already stopped.
            isPlaying: isPlaying
        )
        laneRecordCounts[role] = (laneRecordCounts[role] ?? 0) &+ 1
        laneUptimes[role] = now
        self.isPlaying = isPlaying
        sampleCount &+= 1
        // Both windows are closed by default, so a tick outside a crossing or a
        // seek settle pays exactly two boolean tests here and nothing else.
        if boundaryCrossingWindowIsOpen {
            advanceBoundaryCrossingWindow(now: now)
        }
        if seekSettleWindowIsOpen {
            advanceSeekSettleWindow(now: now)
        }
        guard schedulesEvaluation else { return }
        guard !isEvaluationScheduled else { return }
        if isPlaying {
            // Hard-throttled: playback must never pay a per-vsync dispatch.
            guard now - lastPlaybackScheduleUptime
                >= Self.playbackEvaluationInterval else {
                return
            }
            lastPlaybackScheduleUptime = now
        }
        isEvaluationScheduled = true
        evaluationScheduleUptime = now
        DispatchQueue.main.async { [weak self] in
            self?.evaluate()
        }
    }

    func reset() {
        lanes.removeAll(keepingCapacity: true)
        laneRecordCounts.removeAll(keepingCapacity: true)
        laneUptimes.removeAll(keepingCapacity: true)
        mountedLaneRoles.removeAll(keepingCapacity: true)
        videoPreviewLaneIsMounted = false
        evaluationScheduleUptime = 0
        maxEvaluationLatencyMs = 0
        evaluationCount = 0
        isEvaluationScheduled = false
        isPlaying = false
        lastPassLogUptime = 0
        lastMismatchLogUptime = 0
        lastPlaybackScheduleUptime = 0
        mismatchCount = 0
        playbackMismatchCount = 0
        suppressedMismatchCount = 0
        sampleCount = 0
        videoPreviewRequestCount = 0
        videoPreviewSampleUptime = 0
        videoPreviewRequestedFrame = -1
        videoPreviewCompletedFrame = -1
        videoPreviewCompletionCount = 0
        videoPreviewCancelledCompletionCount = 0
        boundaryCrossingWindowIsOpen = false
        boundaryCrossingWindowFrame = -1
        boundaryCrossingWindowPreSpan = 0
        boundaryCrossingWindowPreOffsetCount = 0
        boundaryCrossingWindowLaneFrames = ""
        boundaryCrossingWindowPendingRecords = 0
        boundaryCrossingWindowDeadline = 0
        boundaryCrossingCount = 0
        boundaryCrossingWindowCompletedCount = 0
        boundaryCrossingWindowTimeoutCount = 0
        boundaryCrossingOverToleranceCount = 0
        lastBoundaryCrossingSpan = -1
        boundaryCrossingSpanMax = -1
        observedPlayerFrame = -1
        observedPlayerFrameUptime = 0
        observedPlayerFrameDeltaUptime = 0
        observedPlayerFrameSampleCount = 0
        observedPlayerFrameLaneDelta = -1
        observedPlayerFrameLaneDeltaMax = -1
        seekSettleWindowIsOpen = false
        seekSettleTargetFrame = -1
        seekSettleReason = ""
        seekSettleIsExact = false
        seekSettleBeginUptime = 0
        seekSettleDeadline = 0
        seekSettleGeneration &+= 1
        seekSettleBaselineRecordCounts.removeAll(keepingCapacity: true)
        seekSettleRecordBudget = 0
        seekSettleDecoderSettleMs = -1
        seekSettleDecoderCompleted = false
        seekSettleCount = 0
        seekSettleSettledCount = 0
        seekSettleTimeoutCount = 0
        seekSettleSupersededCount = 0
        seekSettleAlreadyAtTargetCount = 0
        seekSettleSkippedWhilePlayingCount = 0
        seekSettleLaneSpanMax = -1
        seekSettleLaneMsMax = -1
    }

    /// A-2 verification readout for the on-device harness. Counters only: the
    /// harness gates on these instead of parsing its own log back, so a gate can
    /// never disagree with the record the device emitted.
    var playbackSeekVerificationSnapshot:
        TimelineLaneFrameSyncPlaybackSeekSnapshot {
        TimelineLaneFrameSyncPlaybackSeekSnapshot(
            boundaryCrossingCount: boundaryCrossingCount,
            boundaryCrossingWindowCompletedCount:
                boundaryCrossingWindowCompletedCount,
            boundaryCrossingWindowTimeoutCount:
                boundaryCrossingWindowTimeoutCount,
            boundaryCrossingOverToleranceCount:
                boundaryCrossingOverToleranceCount,
            boundaryCrossingSpanMax: boundaryCrossingSpanMax,
            lastBoundaryCrossingSpan: lastBoundaryCrossingSpan,
            observedPlayerFrameSampleCount: Int(
                clamping: observedPlayerFrameSampleCount
            ),
            observedPlayerFrameLaneDeltaMax: observedPlayerFrameLaneDeltaMax,
            seekSettleCount: seekSettleCount,
            seekSettleSettledCount: seekSettleSettledCount,
            seekSettleTimeoutCount: seekSettleTimeoutCount,
            seekSettleSupersededCount: seekSettleSupersededCount,
            seekSettleAlreadyAtTargetCount: seekSettleAlreadyAtTargetCount,
            seekSettleSkippedWhilePlayingCount:
                seekSettleSkippedWhilePlayingCount,
            seekSettleLaneSpanMax: seekSettleLaneSpanMax,
            seekSettleLaneMsMax: seekSettleLaneMsMax
        )
    }

    #if DEBUG
    var laneSamplesForTesting: [TimelineRetainedLaneFrameSample] {
        Array(lanes.values)
    }

    /// Last emitted record's reading mode: `true` compared two or more lanes,
    /// `false` reported a single lane without a verdict, `nil` means nothing
    /// was emitted yet.
    private(set) var lastEmittedComparisonPerformedForTesting: Bool?

    var isBoundaryCrossingWindowOpenForTesting: Bool {
        boundaryCrossingWindowIsOpen
    }

    var isSeekSettleWindowOpenForTesting: Bool { seekSettleWindowIsOpen }

    var isEvaluationScheduledForTesting: Bool { isEvaluationScheduled }

    func evaluateForTesting() {
        evaluate()
    }

    /// Deterministic replacement for the production `asyncAfter` deadline.
    func expireSeekSettleWindowForTesting() {
        closeSeekSettleWindow(
            now: ProcessInfo.processInfo.systemUptime,
            outcome: .timedOut
        )
    }
    #endif

    private func evaluate() {
        isEvaluationScheduled = false
        // The scheduling throttle keeps using the last recorder's flag; the
        // comparison arm below is derived from the compared samples themselves.
        let schedulingIsPlaying = self.isPlaying
        let now = ProcessInfo.processInfo.systemUptime
        evaluationCount &+= 1
        if evaluationScheduleUptime > 0 {
            // Main-queue starvation inflates apparent lane skew: 657's heavy
            // drag produced 67 records but only ~5 evaluations in 0.78 s.
            // Report the schedule-to-run latency so a skew explanation can be
            // confirmed or ruled out from the log instead of inferred.
            maxEvaluationLatencyMs = max(
                maxEvaluationLatencyMs,
                (now - evaluationScheduleUptime) * 1_000
            )
        }
        // IMPORTANT!! The retained lanes are tick-driven: they re-record their
        // presented frame on every tick, so a stale value there is a real
        // defect and must stay in the comparison. The video preview is
        // event-driven — it only records when a seek is issued — so it is
        // included ONLY while its sample belongs to the current interaction.
        // During playback the preview follows the AVPlayer timebase and no
        // seeks are issued at all, so its last requested frame is stale by
        // construction and must not manufacture a failure.
        let videoPreviewIsFresh =
            !schedulingIsPlaying
            && videoPreviewSampleUptime > 0
            && now - videoPreviewSampleUptime <= Self.videoPreviewLaneFreshnessWindow
        let samples = Array(lanes.values).filter { sample in
            sample.role != TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole
                || videoPreviewIsFresh
        }
        // A-2 (663): the arm follows the compared lanes, not the last recorder.
        // Tolerance now requires EVERY compared lane to have been sampled while
        // playing, so a mixed start/stop edge stays exact.
        let isPlaying = TimelineRetainedLaneFrameSyncPolicy
            .usesPlaybackTolerance(samples)
        let lanePlaybackStateMixed = TimelineRetainedLaneFrameSyncPolicy
            .hasMixedPlaybackState(samples)
        // Age is reported, never excused: a retained lane that has not been
        // re-driven is still displaying that frame right now.
        var laneAgeMillisecondsByRole: [String: Double] = [:]
        laneAgeMillisecondsByRole.reserveCapacity(samples.count)
        for sample in samples {
            guard let laneUptime = laneUptimes[sample.role] else { continue }
            laneAgeMillisecondsByRole[sample.role] = (now - laneUptime) * 1_000
        }
        let staleLaneRoles = TimelineRetainedLaneFrameSyncPolicy
            .staleLaneRoles(ageMillisecondsByRole: laneAgeMillisecondsByRole)
        // IMPORTANT!! A cross-lane comparison needs two lanes, but the report
        // itself must not disappear when a device configuration leaves only one
        // recording lane. Build 653's whole physical session emitted ZERO
        // `timeline_drag_surface_frame_sync` records — the Metal waveform scene
        // does not record here, so `subtitle_frame_track` was alone and this
        // guard silenced the only per-lane record-count/clock evidence exactly
        // when the playback acknowledgement question needed it. A single lane is
        // now reported and explicitly marked as not compared; it can never be
        // read as a passing comparison.
        guard !samples.isEmpty else { return }
        let isComparable = samples.count > 1
        let isSynchronized = isComparable
            ? TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                samples,
                isPlaying: isPlaying
            )
            : false
        if !isComparable {
            guard now - lastPassLogUptime >= Self.passSampleInterval else {
                return
            }
            lastPassLogUptime = now
        } else if isSynchronized {
            guard now - lastPassLogUptime >= Self.passSampleInterval else {
                return
            }
            lastPassLogUptime = now
        } else {
            if isPlaying {
                playbackMismatchCount += 1
            } else {
                mismatchCount += 1
            }
            guard now - lastMismatchLogUptime >= Self.mismatchLogInterval else {
                suppressedMismatchCount += 1
                return
            }
            lastMismatchLogUptime = now
        }
        let frames = samples.map(\.projectFrame)
        #if DEBUG
        lastEmittedComparisonPerformedForTesting = isComparable
        #endif
        AutomationLogger.shared.log(
            "timeline_drag_surface_frame_sync",
            fields: [
                "lane_count": .int(samples.count),
                // Build 657 field records reported only `lane_count = 2` with
                // no way to name the absent lane. These three fields make the
                // next device log answer it directly:
                //   lane_roles      — actually compared this evaluation
                //   mounted_lane_roles — retained hosts currently on screen
                //   missing_lane_roles — mounted but silent = the real defect
                "lane_roles": .string(
                    TimelineRetainedLaneFrameSyncPolicy.roleFieldValue(samples)
                ),
                // Every canvas owns its own `TimelineRenderClock`. 660's
                // frozen waveform lanes and its live subtitle lane were on two
                // different instances, and no field record could say so. This
                // names the clock behind each lane's frame; `0` is a lane with
                // no clock (the event-driven video preview). Reporting only —
                // it never enters `surface_frame_match`.
                "lane_clock_ids": .string(
                    TimelineRetainedLaneFrameSyncPolicy.clockFieldValue(samples)
                ),
                // Owner contract 8: name the shared published value each lane
                // consumed, not only the frame it landed on. Before this the
                // Metal scene's `presented_generation` was the ONLY generation
                // evidence in the app, so "this lane is one generation behind"
                // and "this lane is frozen" read identically. The span is
                // computed per clock (see `sameClockGenerationSpan`) and is
                // reporting-only — it never enters `surface_frame_match`.
                "lane_generations": .string(
                    TimelineRetainedLaneFrameSyncPolicy
                        .generationFieldValue(samples)
                ),
                "lane_same_clock_generation_span": .int(
                    Int(
                        clamping: TimelineRetainedLaneFrameSyncPolicy
                            .sameClockGenerationSpan(samples)
                    )
                ),
                // 663: `subtitle_frame_track=50923` (clock still extrapolating
                // past the stop) vs `waveform_panel=50892` (already stopped)
                // was reported as a plain paused mismatch. These two fields name
                // that edge directly instead of leaving it inside a span.
                "lane_playing_states": .string(
                    TimelineRetainedLaneFrameSyncPolicy
                        .playbackStateFieldValue(samples)
                ),
                "lane_playback_state_mixed": .bool(lanePlaybackStateMixed),
                // Which compared lanes had not been re-driven recently, and the
                // worst age among them. Reporting only: a frozen lane still
                // fails, it is just no longer anonymous.
                "stale_lane_roles": .string(
                    staleLaneRoles.joined(separator: ",")
                ),
                "lane_max_age_ms": .double(
                    round2(laneAgeMillisecondsByRole.values.max() ?? 0)
                ),
                "mounted_lane_roles": .string(
                    mountedLaneRoles.sorted().joined(separator: ",")
                ),
                "mounted_lane_count": .int(mountedLaneRoles.count),
                "missing_lane_roles": .string(
                    mountedLaneRoles
                        .subtracting(lanes.keys)
                        .sorted()
                        .joined(separator: ",")
                ),
                // `waveform_panel=418;subtitle_frame_track=421` — a lane whose
                // count is frozen stopped being ticked at all; a lane whose
                // count rises while `lane_frames` does not is being ticked from
                // a stale time source. Those are the only two explanations for
                // 657's constant-follower record, and this field picks one.
                "lane_record_counts": .string(
                    laneRecordCounts
                        .sorted { $0.key < $1.key }
                        .map { "\($0.key)=\($0.value)" }
                        .joined(separator: ";")
                ),
                "lane_ages_ms": .string(
                    laneUptimes
                        .sorted { $0.key < $1.key }
                        .map {
                            "\($0.key)=\(round2((now - $0.value) * 1_000))"
                        }
                        .joined(separator: ";")
                ),
                "evaluation_count": .int(Int(clamping: evaluationCount)),
                "evaluation_latency_max_ms": .double(
                    round2(maxEvaluationLatencyMs)
                ),
                "lane_frames": .string(
                    TimelineRetainedLaneFrameSyncPolicy.laneFieldValue(samples)
                ),
                "lane_frame_min": .int(frames.min() ?? -1),
                "lane_frame_max": .int(frames.max() ?? -1),
                "lane_frame_span": .int(
                    TimelineRetainedLaneFrameSyncPolicy.frameSpan(samples)
                ),
                "lane_content_offset_span": .double(
                    Double(
                        TimelineRetainedLaneFrameSyncPolicy
                            .contentOffsetSpan(samples)
                    )
                ),
                // The span alone cannot be acted on: 664 failed with an
                // agreeing frame and a 46,636 pt span, and nothing said which
                // lane was the outlier. `*` marks a lane outside the
                // translation comparison.
                "lane_content_offsets": .string(
                    TimelineRetainedLaneFrameSyncPolicy
                        .contentOffsetFieldValue(samples)
                ),
                "surface_frame_match": .bool(isSynchronized),
                // Fail-closed reading aid: `surface_frame_match` is only a
                // verdict when two or more lanes were compared. A single-lane
                // record reports the lane's own record count, clock and frame
                // and nothing else.
                "lane_comparison_performed": .bool(isComparable),
                "is_playing": .bool(isPlaying),
                // A-2: drag/pan/scrub/seek are the exact arm; playback is the
                // tolerant arm. The two never share a counter.
                "evaluation_mode": .string(
                    isPlaying ? "playback_tolerant" : "paused_exact"
                ),
                "allowed_frame_span": .int(
                    TimelineRetainedLaneFrameSyncPolicy
                        .allowedFrameSpan(isPlaying: isPlaying)
                ),
                "mismatch_count": .int(mismatchCount),
                "playback_mismatch_count": .int(playbackMismatchCount),
                "suppressed_mismatch_count": .int(suppressedMismatchCount),
                "sample_count": .int(Int(clamping: sampleCount)),
                // Contract 3 lane. `requested` is the literal truth: it is the
                // frame handed to AVPlayer's seek queue, not the frame the
                // player layer is displaying (AVFoundation exposes no such
                // read). `completed` is the last seek AVPlayer reported as
                // finished, which is the closest available display evidence.
                "video_preview_lane_compared": .bool(videoPreviewIsFresh),
                "video_preview_requested_frame": .int(videoPreviewRequestedFrame),
                "video_preview_completed_frame": .int(videoPreviewCompletedFrame),
                "video_preview_frame_semantics": .string(
                    "seek_request_issued_not_displayed_frame"
                ),
                "video_preview_request_count": .int(
                    Int(clamping: videoPreviewRequestCount)
                ),
                "video_preview_completion_count": .int(
                    Int(clamping: videoPreviewCompletionCount)
                ),
                "video_preview_superseded_completion_count": .int(
                    Int(clamping: videoPreviewCancelledCompletionCount)
                ),
                // A-2 contract 3, video-lane honesty on the playing arm. During
                // playback no seek is issued, so the video-preview lane's
                // requested frame is stale BY CONSTRUCTION and is dropped from
                // the comparison. That exclusion used to be implicit in a
                // `false`; it is now named, and paired with the only video-side
                // number that exists while playing: the AVPlayer timebase frame
                // the playback tick itself observed.
                "video_preview_lane_exclusion_reason": .string(
                    videoPreviewLaneExclusionReason(
                        isPlaying: schedulingIsPlaying,
                        isFresh: videoPreviewIsFresh,
                        now: now
                    )
                ),
                // `outside_freshness_window` is the most common exclusion, and
                // 664 had no way to tell "the preview is legitimately silent
                // because no seek belongs to this moment" from "the window is
                // too tight to ever compare a real drag". The window itself is
                // now in the record next to the lane's own age in
                // `lane_ages_ms`, so that reading needs no source lookup.
                "video_preview_lane_freshness_window_ms": .double(
                    round2(Self.videoPreviewLaneFreshnessWindow * 1_000)
                ),
                "playback_observed_player_frame": .int(observedPlayerFrame),
                "playback_observed_player_frame_semantics": .string(
                    "avplayer_timebase_sample_not_displayed_frame"
                ),
                "playback_observed_player_frame_age_ms": .double(
                    observedPlayerFrameUptime > 0
                        ? round2((now - observedPlayerFrameUptime) * 1_000)
                        : -1
                ),
                "playback_observed_player_lane_delta_frames": .int(
                    observedPlayerFrameLaneDelta
                ),
                "playback_observed_player_lane_delta_frames_max": .int(
                    observedPlayerFrameLaneDeltaMax
                ),
                "playback_observed_player_sample_count": .int(
                    Int(clamping: observedPlayerFrameSampleCount)
                ),
                // A-2 contract 3, boundary window. The sampled playing arm above
                // is throttled to 4 Hz and can miss the one tick that matters —
                // the active-subtitle change. These are the ±2-tick windows
                // around every crossing: `over_tolerance_count == 0` with
                // `crossing_count >= N` is the whole playback gate.
                "playback_boundary_crossing_lane_span": .int(
                    lastBoundaryCrossingSpan
                ),
                "playback_boundary_crossing_lane_span_max": .int(
                    boundaryCrossingSpanMax
                ),
                "playback_boundary_crossing_lane_frames": .string(
                    boundaryCrossingWindowLaneFrames
                ),
                "playback_boundary_crossing_frame": .int(
                    boundaryCrossingWindowFrame
                ),
                "playback_boundary_crossing_count": .int(boundaryCrossingCount),
                "playback_boundary_crossing_window_complete_count": .int(
                    boundaryCrossingWindowCompletedCount
                ),
                "playback_boundary_crossing_window_timeout_count": .int(
                    boundaryCrossingWindowTimeoutCount
                ),
                "playback_boundary_crossing_over_tolerance_count": .int(
                    boundaryCrossingOverToleranceCount
                ),
                "playback_boundary_crossing_window_tick_radius": .int(
                    TimelinePlaybackBoundaryCrossingSyncPolicy.windowTickRadius
                ),
                "playback_boundary_crossing_allowed_frame_span": .int(
                    TimelinePlaybackBoundaryCrossingSyncPolicy.allowedFrameSpan
                ),
                // A-2 contract 4 aggregate. The per-seek detail lives in
                // `timeline_seek_settle_frame_sync`, one record per seek.
                "seek_settle_count": .int(seekSettleCount),
                "seek_settle_settled_count": .int(seekSettleSettledCount),
                "seek_settle_timeout_count": .int(seekSettleTimeoutCount),
                "seek_settle_lane_span_max": .int(seekSettleLaneSpanMax),
                "seek_settle_lane_ms_max": .double(seekSettleLaneMsMax),
                // 664 field reading aid, reporting only. A mismatch sampled
                // while a discrete seek is still unsettled is a lane that has
                // not adopted that seek's target yet — not an anonymous skew.
                // Both fields are read from state the settle window already
                // owns, and neither enters `surface_frame_match`, so a stale
                // lane still fails exactly as before.
                "seek_settle_window_open": .bool(seekSettleWindowIsOpen),
                "seek_settle_open_target_frame": .int(
                    seekSettleWindowIsOpen ? seekSettleTargetFrame : -1
                ),
                "is_interaction_active": .bool(
                    BackgroundAnalysisInteractionGate.shared.isInteractionActive
                ),
                "status": .string(
                    isComparable
                        ? (isSynchronized ? "pass" : "fail")
                        : "single_lane_report"
                )
            ]
        )
    }

    /// Why the video-preview lane was not part of this comparison. Empty means
    /// it WAS compared; every other value names the reason instead of leaving a
    /// bare `false` to be interpreted.
    private func videoPreviewLaneExclusionReason(
        isPlaying: Bool,
        isFresh: Bool,
        now: TimeInterval
    ) -> String {
        if isFresh { return "" }
        if isPlaying {
            return "playing_no_seek_issued_lane_stale_by_construction"
        }
        guard videoPreviewSampleUptime > 0 else {
            return "no_seek_recorded_yet"
        }
        guard now - videoPreviewSampleUptime
            <= Self.videoPreviewLaneFreshnessWindow else {
            return "outside_freshness_window"
        }
        return "not_recorded_this_interaction"
    }

    private func round2(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return (value * 100).rounded() / 100
    }
}
