import XCTest
@testable import Taption

/// A-2 (contracts 3 and 4). The drag path proved one shared project frame
/// across every retained lane on 661. Playback and seek were wired into the
/// same ledger but had no gate of their own:
///
///  * the playing arm is sampled at 4 Hz, so it can miss the single tick that
///    matters — the subtitle boundary crossing, where the boundary transaction
///    publishes selection/highlight/text work into the same run-loop pass the
///    lanes tick in; and
///  * a settled seek had no record at all, so "every lane landed on the seek
///    target" was never asserted anywhere.
///
/// These tests pin the two windows that close those holes.
final class TimelinePlaybackSeekLaneFrameSyncTests: XCTestCase {

    // MARK: - Contract 3: playback boundary crossing window

    func testBoundaryCrossingWindowCoversTwoTicksOnEitherSideOfTheCrossing() {
        XCTAssertEqual(
            TimelinePlaybackBoundaryCrossingSyncPolicy.windowTickRadius,
            2
        )
        XCTAssertEqual(
            TimelinePlaybackBoundaryCrossingSyncPolicy
                .requiredLaneFrameHistoryDepth,
            3,
            "the crossing tick plus two earlier ticks must be readable"
        )
        XCTAssertEqual(
            TimelinePlaybackBoundaryCrossingSyncPolicy.allowedFrameSpan,
            TimelineRetainedLaneFrameSyncPolicy.allowedPlaybackFrameSpan,
            "the window may never be more forgiving than the sampled arm"
        )
        XCTAssertEqual(
            TimelinePlaybackBoundaryCrossingSyncPolicy
                .pendingRecordBudget(laneCount: 3),
            6,
            "three lanes owe two further ticks each"
        )
        XCTAssertEqual(
            TimelinePlaybackBoundaryCrossingSyncPolicy
                .pendingRecordBudget(laneCount: 0),
            0
        )
        XCTAssertTrue(
            TimelinePlaybackBoundaryCrossingSyncPolicy
                .isWithinTolerance(span: 1)
        )
        XCTAssertFalse(
            TimelinePlaybackBoundaryCrossingSyncPolicy
                .isWithinTolerance(span: 2)
        )
        XCTAssertEqual(
            TimelinePlaybackBoundaryCrossingSyncPolicy
                .windowSpan(preSpan: 0, postSpan: 4),
            4,
            "the verdict is the worst half, not an average"
        )
    }

    func testBoundaryCrossingWindowReadsEveryTickOffsetItCanAnswerFor() {
        let leader = TimelineRetainedLaneFrameSample(
            role: "subtitle_frame_track",
            projectFrame: 102,
            contentOffsetX: 0,
            isPlaying: true,
            previousProjectFrame: 101,
            secondPreviousProjectFrame: 100
        )
        let followerInStep = TimelineRetainedLaneFrameSample(
            role: "waveform_panel",
            projectFrame: 102,
            contentOffsetX: 0,
            isPlaying: true,
            previousProjectFrame: 101,
            secondPreviousProjectFrame: 100
        )
        let agreed = TimelinePlaybackBoundaryCrossingSyncPolicy
            .frameSpan([leader, followerInStep])
        XCTAssertEqual(agreed.span, 0)
        XCTAssertEqual(agreed.comparedOffsetCount, 3)

        // The lanes agree NOW and disagreed one tick ago. A single sampled
        // record at the crossing tick reports 0; the window must report 3.
        let followerThatLagged = TimelineRetainedLaneFrameSample(
            role: "waveform_panel",
            projectFrame: 102,
            contentOffsetX: 0,
            isPlaying: true,
            previousProjectFrame: 98,
            secondPreviousProjectFrame: 100
        )
        let lagged = TimelinePlaybackBoundaryCrossingSyncPolicy
            .frameSpan([leader, followerThatLagged])
        XCTAssertEqual(lagged.span, 3)
        XCTAssertEqual(lagged.comparedOffsetCount, 3)

        // A lane with no history yet contributes only the offsets it has.
        let freshLane = TimelineRetainedLaneFrameSample(
            role: "waveform_clip_overlay",
            projectFrame: 102,
            contentOffsetX: 0,
            isPlaying: true
        )
        let partial = TimelinePlaybackBoundaryCrossingSyncPolicy
            .frameSpan([freshLane, freshLane])
        XCTAssertEqual(partial.span, 0)
        XCTAssertEqual(
            partial.comparedOffsetCount,
            1,
            "offsets nobody recorded must not manufacture a verdict"
        )
        XCTAssertEqual(
            TimelinePlaybackBoundaryCrossingSyncPolicy
                .frameSpan([leader]).comparedOffsetCount,
            0,
            "one lane cannot disagree with anything"
        )
    }

    @MainActor
    func testPlayingBoundaryCrossingWindowPassesWhenEveryLaneStaysInStep() {
        let ledger = TimelineRetainedLaneFrameSyncLedger()
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.registerMountedLane(role: "waveform_panel")
        for frame in [100, 101, 102] {
            recordPlayingTick(ledger, frames: [
                "subtitle_frame_track": frame,
                "waveform_panel": frame
            ])
        }
        ledger.notePlaybackSubtitleBoundaryCrossing(frame: 102, isPlaying: true)
        XCTAssertTrue(ledger.isBoundaryCrossingWindowOpenForTesting)
        for frame in [103, 104] {
            recordPlayingTick(ledger, frames: [
                "subtitle_frame_track": frame,
                "waveform_panel": frame
            ])
        }
        XCTAssertFalse(
            ledger.isBoundaryCrossingWindowOpenForTesting,
            "two lanes owe two ticks each; the window closes on the fourth"
        )
        let snapshot = ledger.playbackSeekVerificationSnapshot
        XCTAssertEqual(snapshot.boundaryCrossingCount, 1)
        XCTAssertEqual(snapshot.boundaryCrossingWindowCompletedCount, 1)
        XCTAssertEqual(snapshot.boundaryCrossingWindowTimeoutCount, 0)
        XCTAssertEqual(snapshot.lastBoundaryCrossingSpan, 0)
        XCTAssertEqual(snapshot.boundaryCrossingOverToleranceCount, 0)
    }

    /// MUTATION GUARD. Disabling the window's span check (or dropping the
    /// per-lane frame history that makes the pre-crossing half readable) makes
    /// this assertion fail: the lanes are back in step by the crossing tick, so
    /// only the window can see the divergence.
    @MainActor
    func testPlayingBoundaryCrossingWindowCatchesALaneThatDivergedBeforeTheCrossingTick() {
        let ledger = TimelineRetainedLaneFrameSyncLedger()
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.registerMountedLane(role: "waveform_panel")
        recordPlayingTick(ledger, frames: [
            "subtitle_frame_track": 100,
            "waveform_panel": 100
        ])
        // One tick before the crossing the waveform lane fell four frames
        // behind, then caught up.
        recordPlayingTick(ledger, frames: [
            "subtitle_frame_track": 101,
            "waveform_panel": 97
        ])
        recordPlayingTick(ledger, frames: [
            "subtitle_frame_track": 102,
            "waveform_panel": 102
        ])
        ledger.notePlaybackSubtitleBoundaryCrossing(frame: 102, isPlaying: true)
        for frame in [103, 104] {
            recordPlayingTick(ledger, frames: [
                "subtitle_frame_track": frame,
                "waveform_panel": frame
            ])
        }
        let snapshot = ledger.playbackSeekVerificationSnapshot
        XCTAssertEqual(snapshot.boundaryCrossingCount, 1)
        XCTAssertEqual(
            snapshot.lastBoundaryCrossingSpan,
            4,
            "the pre-crossing half of the window is the whole point"
        )
        XCTAssertEqual(snapshot.boundaryCrossingOverToleranceCount, 1)
        XCTAssertEqual(snapshot.boundaryCrossingSpanMax, 4)
    }

    /// The tolerant playback arm exists for free-running per-canvas display
    /// links quantizing to adjacent frames. One frame is that quantization;
    /// two is a defect.
    @MainActor
    func testPlayingBoundaryCrossingWindowAcceptsOneFrameAndRejectsTwo() {
        let oneFrame = TimelineRetainedLaneFrameSyncLedger()
        oneFrame.registerMountedLane(role: "subtitle_frame_track")
        oneFrame.registerMountedLane(role: "waveform_panel")
        recordPlayingTick(oneFrame, frames: [
            "subtitle_frame_track": 200,
            "waveform_panel": 199
        ])
        oneFrame.notePlaybackSubtitleBoundaryCrossing(
            frame: 200,
            isPlaying: true
        )
        for frame in [201, 202] {
            recordPlayingTick(oneFrame, frames: [
                "subtitle_frame_track": frame,
                "waveform_panel": frame - 1
            ])
        }
        XCTAssertEqual(
            oneFrame.playbackSeekVerificationSnapshot
                .boundaryCrossingOverToleranceCount,
            0
        )
        XCTAssertEqual(
            oneFrame.playbackSeekVerificationSnapshot.lastBoundaryCrossingSpan,
            1
        )

        let twoFrames = TimelineRetainedLaneFrameSyncLedger()
        twoFrames.registerMountedLane(role: "subtitle_frame_track")
        twoFrames.registerMountedLane(role: "waveform_panel")
        recordPlayingTick(twoFrames, frames: [
            "subtitle_frame_track": 200,
            "waveform_panel": 198
        ])
        twoFrames.notePlaybackSubtitleBoundaryCrossing(
            frame: 200,
            isPlaying: true
        )
        for frame in [201, 202] {
            recordPlayingTick(twoFrames, frames: [
                "subtitle_frame_track": frame,
                "waveform_panel": frame - 2
            ])
        }
        XCTAssertEqual(
            twoFrames.playbackSeekVerificationSnapshot
                .boundaryCrossingOverToleranceCount,
            1
        )
        XCTAssertEqual(
            twoFrames.playbackSeekVerificationSnapshot
                .lastBoundaryCrossingSpan,
            2
        )
    }

    /// A paused crossing belongs to the drag/seek arm, which is already exact.
    /// Arming a tolerant window there would weaken the exact contract.
    @MainActor
    func testPausedBoundaryCrossingNeverArmsTheTolerantWindow() {
        let ledger = TimelineRetainedLaneFrameSyncLedger()
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.record(
            role: "subtitle_frame_track",
            projectFrame: 100,
            contentOffsetX: 0,
            isPlaying: false
        )
        ledger.notePlaybackSubtitleBoundaryCrossing(frame: 100, isPlaying: false)
        XCTAssertFalse(ledger.isBoundaryCrossingWindowOpenForTesting)
        XCTAssertEqual(
            ledger.playbackSeekVerificationSnapshot.boundaryCrossingCount,
            0
        )
    }

    /// Fail-closed: a crossing where no two lanes could be compared at any tick
    /// offset proves nothing and must count against the gate.
    @MainActor
    func testBoundaryCrossingWithNoComparableLanesFailsClosed() {
        let ledger = TimelineRetainedLaneFrameSyncLedger()
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.notePlaybackSubtitleBoundaryCrossing(frame: 100, isPlaying: true)
        let snapshot = ledger.playbackSeekVerificationSnapshot
        XCTAssertEqual(snapshot.boundaryCrossingCount, 1)
        XCTAssertEqual(snapshot.boundaryCrossingWindowTimeoutCount, 1)
        XCTAssertEqual(
            snapshot.boundaryCrossingOverToleranceCount,
            1,
            "an unanswerable window is not a pass"
        )
        XCTAssertFalse(ledger.isBoundaryCrossingWindowOpenForTesting)
    }

    /// Contract 3's video side while playing. The video-preview LANE records
    /// only when a seek is issued and no seek is issued during playback, so the
    /// honest substitute is the AVPlayer timebase frame the playback tick
    /// observed. Reported, never gated.
    @MainActor
    func testPlaybackObservedPlayerFrameIsComparedAgainstTheRetainedLanes() {
        let inStep = TimelineRetainedLaneFrameSyncLedger()
        inStep.registerMountedLane(role: "subtitle_frame_track")
        inStep.registerMountedLane(role: "waveform_panel")
        recordPlayingTick(inStep, frames: [
            "subtitle_frame_track": 900,
            "waveform_panel": 900
        ])
        inStep.notePlaybackObservedPlayerFrame(900, isPlaying: true)
        XCTAssertEqual(
            inStep.playbackSeekVerificationSnapshot
                .observedPlayerFrameLaneDeltaMax,
            0
        )
        XCTAssertEqual(
            inStep.playbackSeekVerificationSnapshot
                .observedPlayerFrameSampleCount,
            1
        )

        let drifted = TimelineRetainedLaneFrameSyncLedger()
        drifted.registerMountedLane(role: "subtitle_frame_track")
        recordPlayingTick(drifted, frames: ["subtitle_frame_track": 900])
        drifted.notePlaybackObservedPlayerFrame(893, isPlaying: true)
        XCTAssertEqual(
            drifted.playbackSeekVerificationSnapshot
                .observedPlayerFrameLaneDeltaMax,
            7
        )

        let paused = TimelineRetainedLaneFrameSyncLedger()
        paused.notePlaybackObservedPlayerFrame(900, isPlaying: false)
        XCTAssertEqual(
            paused.playbackSeekVerificationSnapshot
                .observedPlayerFrameSampleCount,
            0,
            "a paused tick has a seek-driven video lane instead"
        )
    }

    // MARK: - Contract 4: seek settle window

    func testSeekSettleIsExactAndNamesEveryLaneThatDidNotLand() {
        XCTAssertEqual(
            TimelineSeekSettleFrameSyncPolicy.allowedFrameSpan,
            0,
            "a settled seek is a paused position: the exact arm applies"
        )
        let samples = [
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: 500,
                contentOffsetX: 0
            ),
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: 499,
                contentOffsetX: 0
            )
        ]
        let counts: [String: UInt64] = [
            "subtitle_frame_track": 12,
            "waveform_panel": 12
        ]
        let baseline: [String: UInt64] = [
            "subtitle_frame_track": 11,
            "waveform_panel": 11
        ]
        XCTAssertEqual(
            TimelineSeekSettleFrameSyncPolicy.unsettledRoles(
                samples,
                targetFrame: 500,
                recordCountsByRole: counts,
                baselineRecordCountsByRole: baseline
            ),
            ["waveform_panel"]
        )
        XCTAssertFalse(
            TimelineSeekSettleFrameSyncPolicy.isSettled(
                samples,
                targetFrame: 500,
                recordCountsByRole: counts,
                baselineRecordCountsByRole: baseline
            )
        )
        // A lane already sitting on the target that then froze has NOT settled:
        // without the record-count check a frozen lane would pass every seek.
        let frozenOnTarget = [
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: 500,
                contentOffsetX: 0
            )
        ]
        XCTAssertEqual(
            TimelineSeekSettleFrameSyncPolicy.unsettledRoles(
                frozenOnTarget,
                targetFrame: 500,
                recordCountsByRole: ["waveform_panel": 11],
                baselineRecordCountsByRole: ["waveform_panel": 11]
            ),
            ["waveform_panel"]
        )
        XCTAssertFalse(
            TimelineSeekSettleFrameSyncPolicy.isSettled(
                [],
                targetFrame: 500,
                recordCountsByRole: [:],
                baselineRecordCountsByRole: [:]
            ),
            "no lane at all is not a settled seek"
        )
    }

    @MainActor
    func testSeekSettleWindowClosesOnceEveryLaneRerecordsTheTargetFrame() {
        let ledger = TimelineRetainedLaneFrameSyncLedger()
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.registerMountedLane(role: "waveform_panel")
        recordPausedTick(ledger, frames: [
            "subtitle_frame_track": 100,
            "waveform_panel": 100
        ])
        ledger.beginSeekSettle(
            targetFrame: 500,
            reason: "transport_next_boundary",
            exact: true,
            isPlaying: false
        )
        XCTAssertTrue(ledger.isSeekSettleWindowOpenForTesting)
        ledger.record(
            role: "subtitle_frame_track",
            projectFrame: 500,
            contentOffsetX: 0,
            isPlaying: false
        )
        XCTAssertTrue(
            ledger.isSeekSettleWindowOpenForTesting,
            "one lane on the target is not a settled seek"
        )
        ledger.record(
            role: "waveform_panel",
            projectFrame: 500,
            contentOffsetX: 0,
            isPlaying: false
        )
        XCTAssertFalse(ledger.isSeekSettleWindowOpenForTesting)
        let snapshot = ledger.playbackSeekVerificationSnapshot
        XCTAssertEqual(snapshot.seekSettleCount, 1)
        XCTAssertEqual(snapshot.seekSettleSettledCount, 1)
        XCTAssertEqual(snapshot.seekSettleTimeoutCount, 0)
        XCTAssertEqual(
            snapshot.seekSettleLaneSpanMax,
            0,
            "a settled seek has one exact shared frame"
        )
        XCTAssertGreaterThanOrEqual(snapshot.seekSettleLaneMsMax, 0)
    }

    /// MUTATION GUARD for contract 4: a lane that never reaches the target must
    /// leave a timeout record, not a silent pass.
    @MainActor
    func testSeekSettleWindowTimesOutWhenALaneNeverReachesTheTarget() {
        let ledger = TimelineRetainedLaneFrameSyncLedger()
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.registerMountedLane(role: "waveform_panel")
        recordPausedTick(ledger, frames: [
            "subtitle_frame_track": 100,
            "waveform_panel": 100
        ])
        ledger.beginSeekSettle(
            targetFrame: 500,
            reason: "scrub_release",
            exact: true,
            isPlaying: false
        )
        ledger.record(
            role: "subtitle_frame_track",
            projectFrame: 500,
            contentOffsetX: 0,
            isPlaying: false
        )
        ledger.expireSeekSettleWindowForTesting()
        let snapshot = ledger.playbackSeekVerificationSnapshot
        XCTAssertEqual(snapshot.seekSettleCount, 1)
        XCTAssertEqual(snapshot.seekSettleSettledCount, 0)
        XCTAssertEqual(snapshot.seekSettleTimeoutCount, 1)
        XCTAssertEqual(
            snapshot.seekSettleAlreadyAtTargetCount,
            0,
            "the frozen lane is not on the target, so this is a real timeout"
        )
        XCTAssertEqual(snapshot.seekSettleLaneSpanMax, 400)
    }

    /// 240 Hz bound. A seek followed immediately by a new drag must not leave
    /// the settle check running on every input frame for the whole wall-clock
    /// deadline: the window closes itself after a fixed number of ticks.
    @MainActor
    func testSeekSettleWindowStopsCostingTicksAfterItsRecordBudget() {
        XCTAssertEqual(
            TimelineSeekSettleFrameSyncPolicy.recordBudget(laneCount: 2),
            2 * TimelineSeekSettleFrameSyncPolicy.settleTickBudget
        )
        XCTAssertEqual(
            TimelineSeekSettleFrameSyncPolicy.recordBudget(laneCount: 0),
            TimelineSeekSettleFrameSyncPolicy.settleTickBudget,
            "a window with no mounted lane still has to end"
        )
        let ledger = TimelineRetainedLaneFrameSyncLedger()
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.registerMountedLane(role: "waveform_panel")
        recordPausedTick(ledger, frames: [
            "subtitle_frame_track": 100,
            "waveform_panel": 100
        ])
        ledger.beginSeekSettle(
            targetFrame: 500,
            reason: "scrub_release",
            exact: true,
            isPlaying: false
        )
        // A new drag: the lanes move somewhere else entirely and never land on
        // the seek target.
        var frame = 101
        for _ in 0 ..< TimelineSeekSettleFrameSyncPolicy.settleTickBudget {
            recordPausedTick(ledger, frames: [
                "subtitle_frame_track": frame,
                "waveform_panel": frame
            ])
            frame += 1
        }
        XCTAssertFalse(
            ledger.isSeekSettleWindowOpenForTesting,
            "the window must close on its own budget, not on the 1 s deadline"
        )
        XCTAssertEqual(
            ledger.playbackSeekVerificationSnapshot.seekSettleTimeoutCount,
            1
        )
    }

    /// A seek whose target is the frame the lanes already present publishes
    /// nothing for them to re-record. That is neither a settle proof nor a
    /// failure, and fusing it into either would corrupt both counters.
    @MainActor
    func testSeekToTheFrameEveryLaneAlreadyPresentsIsReportedSeparately() {
        let ledger = TimelineRetainedLaneFrameSyncLedger()
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.registerMountedLane(role: "waveform_panel")
        recordPausedTick(ledger, frames: [
            "subtitle_frame_track": 500,
            "waveform_panel": 500
        ])
        ledger.beginSeekSettle(
            targetFrame: 500,
            reason: "transport_frame_jump",
            exact: true,
            isPlaying: false
        )
        ledger.expireSeekSettleWindowForTesting()
        let snapshot = ledger.playbackSeekVerificationSnapshot
        XCTAssertEqual(snapshot.seekSettleCount, 1)
        XCTAssertEqual(snapshot.seekSettleAlreadyAtTargetCount, 1)
        XCTAssertEqual(snapshot.seekSettleTimeoutCount, 0)
        XCTAssertEqual(snapshot.seekSettleSettledCount, 0)
    }

    @MainActor
    func testSeekSettleWindowIsSkippedWhilePlayingAndSupersededByTheNextSeek() {
        let playing = TimelineRetainedLaneFrameSyncLedger()
        playing.registerMountedLane(role: "subtitle_frame_track")
        playing.beginSeekSettle(
            targetFrame: 500,
            reason: "discrete_seek",
            exact: true,
            isPlaying: true
        )
        XCTAssertFalse(playing.isSeekSettleWindowOpenForTesting)
        XCTAssertEqual(
            playing.playbackSeekVerificationSnapshot.seekSettleCount,
            0
        )
        XCTAssertEqual(
            playing.playbackSeekVerificationSnapshot
                .seekSettleSkippedWhilePlayingCount,
            1,
            "a seek issued while playing has no settle to observe, and the "
                + "report must say so instead of dropping it"
        )

        let superseded = TimelineRetainedLaneFrameSyncLedger()
        superseded.registerMountedLane(role: "subtitle_frame_track")
        recordPausedTick(superseded, frames: ["subtitle_frame_track": 10])
        superseded.beginSeekSettle(
            targetFrame: 500,
            reason: "transport_next_boundary",
            exact: true,
            isPlaying: false
        )
        superseded.beginSeekSettle(
            targetFrame: 900,
            reason: "transport_next_boundary",
            exact: true,
            isPlaying: false
        )
        let snapshot = superseded.playbackSeekVerificationSnapshot
        XCTAssertEqual(snapshot.seekSettleCount, 2)
        XCTAssertEqual(snapshot.seekSettleSupersededCount, 1)
        XCTAssertTrue(superseded.isSeekSettleWindowOpenForTesting)
    }

    // MARK: - Wiring

    /// The ledger cannot arm either window on its own: the crossing is known
    /// only to the playback active-subtitle sync, the observed player frame
    /// only to the playback tick, and the seek target only to the seek entry
    /// point. A missing call site is exactly the "wired but never evaluated"
    /// gap A-2 is about.
    func testPlaybackAndSeekPathsAreWiredIntoTheLaneLedger() throws {
        let subtitleSync = try sourceText(
            "Taption/UI/Release/ContentViewModel+PlaybackSubtitleSync.swift"
        )
        XCTAssertTrue(
            subtitleSync.contains("notePlaybackSubtitleBoundaryCrossing("),
            "the crossing window must be armed at the boundary transaction"
        )
        let playback = try sourceText(
            "Taption/UI/Release/ContentViewModel+Playback.swift"
        )
        XCTAssertTrue(
            playback.contains("notePlaybackObservedPlayerFrame("),
            "the playing arm needs the AVPlayer timebase frame it observed"
        )
        XCTAssertTrue(
            playback.contains("beginSeekSettle("),
            "every discrete seek must open exactly one settle window"
        )
        XCTAssertTrue(
            playback.contains("if !usesScrubCoalescing {"),
            "coalesced drag ticks are the drag arm and must not open windows"
        )
        for reason in [
            "\"frame_step\"",
            "\"transport_frame_jump\"",
            "\"transport_previous_boundary\"",
            "\"transport_next_boundary\"",
            "\"scrub_release\""
        ] {
            XCTAssertTrue(
                playback.contains(reason),
                "the seek record must name which control issued it: \(reason)"
            )
        }
    }

    /// 664 root cause. The lanes' only paused time anchor is the narrow
    /// live-position bus, and the discrete-seek arm of `seek(toFrame:)` was the
    /// one seek path that never wrote to it: the player and the video-preview
    /// lane took the target instantly while `subtitle_frame_track`,
    /// `waveform_clip_overlay` and `waveform_panel` kept presenting the
    /// pre-seek frame (`timeline_seek_settle_frame_sync` recorded 260-1033 ms
    /// unsettled for `transport_next_boundary`, `transport_previous_boundary`,
    /// `transport_frame_jump` and the project-open restore).
    ///
    /// The publish must live AFTER the coalesced-drag arm returns, so a drag
    /// input frame can never pay for a second publish.
    func testDiscreteSeekPublishesItsCommittedFrameOnTheLivePositionBus() throws {
        let playback = try sourceText(
            "Taption/UI/Release/ContentViewModel+Playback.swift"
        )
        let publishRange = try XCTUnwrap(
            playback.range(
                of: "PlaybackSeekPolicy.discreteSeekPublishesLivePosition("
            ),
            "the discrete seek arm must publish its committed frame"
        )
        XCTAssertTrue(
            playback.contains("reason: \"discrete_seek_commit\""),
            "the publish must name itself in the position-publisher log"
        )
        let coalescedScrub = try XCTUnwrap(
            playback.range(of: "playbackController.scrubSeek(")
        )
        XCTAssertTrue(
            coalescedScrub.upperBound < publishRange.lowerBound,
            "the coalesced drag arm returns before the discrete publish; a "
                + "drag input frame must never publish twice"
        )
        let commit = try XCTUnwrap(
            playback.range(of: "videoState = targetState")
        )
        XCTAssertTrue(
            commit.upperBound < publishRange.lowerBound,
            "the bus must carry the frame the model just committed"
        )
    }

    /// Reporting-only classification for the same defect: a lane mismatch
    /// sampled while a discrete seek is still unsettled is that seek's target
    /// not yet adopted, and must be named instead of read as anonymous skew.
    /// It may never soften the verdict.
    func testSurfaceSyncRecordNamesAnUnsettledSeekWithoutExcusingIt() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineRetainedLaneFrameSyncLedger.swift"
        )
        let ledger = try XCTUnwrap(
            source.range(of: "final class TimelineRetainedLaneFrameSyncLedger")
        )
        let body = String(source[ledger.lowerBound ..< source.endIndex])
        XCTAssertTrue(body.contains("\"seek_settle_window_open\""))
        XCTAssertTrue(body.contains("\"seek_settle_open_target_frame\""))
        // An excluded video lane must be readable without a source lookup:
        // its own age is already in `lane_ages_ms`, the window is here.
        XCTAssertTrue(
            body.contains("\"video_preview_lane_freshness_window_ms\"")
        )
        let synchronized = try XCTUnwrap(
            body.range(of: "let isSynchronized = isComparable")
        )
        let verdict = String(
            body[synchronized.lowerBound ..< body.endIndex]
        ).prefix(600)
        XCTAssertFalse(
            verdict.contains("seekSettleWindowIsOpen"),
            "an open settle window may never enter the pass/fail verdict"
        )
    }

    func testLaneLedgerRecordCarriesThePlaybackAndSeekFields() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineRetainedLaneFrameSyncLedger.swift"
        )
        let ledger = try XCTUnwrap(
            source.range(of: "final class TimelineRetainedLaneFrameSyncLedger")
        )
        let body = String(source[ledger.lowerBound ..< source.endIndex])
        for field in [
            "\"playback_boundary_crossing_lane_span\"",
            "\"playback_boundary_crossing_lane_span_max\"",
            "\"playback_boundary_crossing_count\"",
            "\"playback_boundary_crossing_over_tolerance_count\"",
            "\"playback_boundary_crossing_window_timeout_count\"",
            "\"playback_boundary_crossing_window_tick_radius\"",
            "\"video_preview_lane_exclusion_reason\"",
            "\"playback_observed_player_frame\"",
            "\"playback_observed_player_lane_delta_frames\"",
            "\"seek_settle_count\"",
            "\"seek_settle_timeout_count\""
        ] {
            XCTAssertTrue(body.contains(field), "missing field \(field)")
        }
        XCTAssertTrue(
            body.contains("\"timeline_seek_settle_frame_sync\""),
            "contract 4 needs its own per-seek record"
        )
        for field in [
            "\"lane_settle_ms\"",
            "\"decoder_settle_ms\"",
            "\"decoder_settle_observed\"",
            "\"unsettled_lane_roles\"",
            "\"seek_target_frame\"",
            "\"seek_reason\""
        ] {
            XCTAssertTrue(body.contains(field), "missing field \(field)")
        }
        XCTAssertTrue(
            body.contains(
                "\"playing_no_seek_issued_lane_stale_by_construction\""
            ),
            "the playing arm must name why the video lane is excluded"
        )
        XCTAssertTrue(
            body.contains(
                "\"avplayer_timebase_sample_not_displayed_frame\""
            ),
            "the observed player frame must never claim to be a displayed frame"
        )
        // 240 Hz: neither window may cost anything on a tick that has no open
        // window, and the crossing window may not be evaluated per vsync.
        XCTAssertTrue(body.contains("if boundaryCrossingWindowIsOpen {"))
        XCTAssertTrue(body.contains("if seekSettleWindowIsOpen {"))
    }

    @MainActor
    func testDeviceHarnessGatesOnTheNewPlaybackAndSeekCounters() throws {
        let harness = try sourceText(
            "Taption/test/BetaDeviceTestRunner+InteractionPerformance.swift"
        )
        XCTAssertTrue(
            harness.contains(
                "measureInteractionProjectPlaybackBoundaryLaneSync()"
            )
        )
        XCTAssertTrue(
            harness.contains("measureInteractionProjectSeekSettleLaneSync()")
        )
        XCTAssertTrue(
            harness.contains(
                "interaction_project_playback_boundary_lane_sync"
            )
        )
        XCTAssertTrue(
            harness.contains("interaction_project_seek_settle_lane_sync")
        )
        XCTAssertTrue(
            harness.contains(
                "delta.boundaryCrossingOverToleranceCount == 0"
            ),
            "every observed crossing must be within the playback tolerance"
        )
        XCTAssertTrue(
            harness.contains("delta.seekSettleTimeoutCount == 0")
        )
        XCTAssertTrue(
            harness.contains("&& boundaryCrossingPassed")
                && harness.contains("&& seekSettlePassed"),
            "the lane verdict must reach the acceptance record"
        )
        XCTAssertTrue(
            harness.contains(
                "static let interactionProjectRequiredBoundaryCrossings = 2"
            ),
            "a run that crossed no boundary proved nothing about playback"
        )
        XCTAssertTrue(
            harness.contains(
                "static let interactionProjectRequiredSeekSettles = 4"
            )
        )
    }

    // MARK: - Helpers

    @MainActor
    private func recordPlayingTick(
        _ ledger: TimelineRetainedLaneFrameSyncLedger,
        frames: [String: Int]
    ) {
        for role in frames.keys.sorted() {
            ledger.record(
                role: role,
                projectFrame: frames[role] ?? 0,
                contentOffsetX: 0,
                isPlaying: true
            )
        }
    }

    @MainActor
    private func recordPausedTick(
        _ ledger: TimelineRetainedLaneFrameSyncLedger,
        frames: [String: Int]
    ) {
        for role in frames.keys.sorted() {
            ledger.record(
                role: role,
                projectFrame: frames[role] ?? 0,
                contentOffsetX: 0,
                isPlaying: false
            )
        }
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
