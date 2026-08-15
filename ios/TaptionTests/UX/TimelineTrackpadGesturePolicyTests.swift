import Foundation
import CoreGraphics
import TaptionCoreEngine
import Testing
@testable import Taption

struct TimelineTrackpadGesturePolicyTests {
    @Test func pinchFlingRequiresTravelTerminalVelocityAndDirectionForFitWhileZoomInStaysContinuous() {
        let travel = TimelineTrackpadPinchFlingPolicy.minimumCumulativeScaleTravel
        let velocity = TimelineTrackpadPinchFlingPolicy.minimumTerminalScaleVelocity
        for direction: CGFloat in [-1, 1] {
            let magnification = 1 + direction * (travel + 0.02)
            let terminalVelocity = direction * velocity
            let expected: TimelineTrackpadPinchFlingDestination = direction < 0
                ? .fitToView
                : .continuous
            #expect(TimelineTrackpadPinchFlingPolicy.destination(
                for: TimelineTrackpadPinchReleaseMetrics(
                    magnification: magnification,
                    cumulativeScaleTravel: travel,
                    terminalScaleVelocity: terminalVelocity,
                    terminalDirectionIsConsistent: true
                )
            ) == expected)
            #expect(TimelineTrackpadPinchFlingPolicy.destination(
                for: TimelineTrackpadPinchReleaseMetrics(
                    magnification: magnification,
                    cumulativeScaleTravel: travel - 0.001,
                    terminalScaleVelocity: terminalVelocity * 2,
                    terminalDirectionIsConsistent: true
                )
            ) == .continuous)
            #expect(TimelineTrackpadPinchFlingPolicy.destination(
                for: TimelineTrackpadPinchReleaseMetrics(
                    magnification: magnification,
                    cumulativeScaleTravel: travel * 2,
                    terminalScaleVelocity: direction * (velocity - 0.001),
                    terminalDirectionIsConsistent: true
                )
            ) == .continuous)
            #expect(TimelineTrackpadPinchFlingPolicy.destination(
                for: TimelineTrackpadPinchReleaseMetrics(
                    magnification: magnification,
                    cumulativeScaleTravel: travel * 2,
                    terminalScaleVelocity: terminalVelocity * 2,
                    terminalDirectionIsConsistent: false
                )
            ) == .continuous)
        }
    }

    @Test func pinchMotionTrackerRejectsLateReversalAndAStationaryLift() {
        var tracker = TimelineTrackpadPinchMotionTracker()
        tracker.reset(timestamp: 10)
        tracker.record(magnification: 0.70, timestamp: 10.10)
        tracker.record(magnification: 0.78, timestamp: 10.14)
        let reversed = tracker.release(magnification: 0.78, timestamp: 10.15)

        #expect(reversed.cumulativeScaleTravel >= 0.38)
        #expect(reversed.terminalScaleVelocity > 0)
        #expect(!reversed.terminalDirectionIsConsistent)
        #expect(TimelineTrackpadPinchFlingPolicy.destination(for: reversed) == .continuous)

        tracker.reset(timestamp: 20)
        tracker.record(magnification: 0.70, timestamp: 20.10)
        let stationary = tracker.release(magnification: 0.70, timestamp: 20.20)

        #expect(stationary.terminalScaleVelocity == 0)
        #expect(TimelineTrackpadPinchFlingPolicy.destination(for: stationary) == .continuous)
    }

    @Test func pinchMotionTrackerRejectsReversalAcrossTheOriginInBothDirections() {
        var inwardThenOutward = TimelineTrackpadPinchMotionTracker()
        inwardThenOutward.reset(timestamp: 50)
        inwardThenOutward.record(magnification: 0.70, timestamp: 50.10)
        inwardThenOutward.record(magnification: 1.30, timestamp: 50.20)
        let outwardRelease = inwardThenOutward.release(
            magnification: 1.34,
            timestamp: 50.21
        )

        #expect(outwardRelease.terminalScaleVelocity > 0)
        #expect(!outwardRelease.terminalDirectionIsConsistent)
        #expect(
            TimelineTrackpadPinchFlingPolicy.destination(for: outwardRelease)
                == .continuous
        )

        var outwardThenInward = TimelineTrackpadPinchMotionTracker()
        outwardThenInward.reset(timestamp: 60)
        outwardThenInward.record(magnification: 1.30, timestamp: 60.10)
        outwardThenInward.record(magnification: 0.70, timestamp: 60.20)
        let inwardRelease = outwardThenInward.release(
            magnification: 0.66,
            timestamp: 60.21
        )

        #expect(inwardRelease.terminalScaleVelocity < 0)
        #expect(!inwardRelease.terminalDirectionIsConsistent)
        #expect(
            TimelineTrackpadPinchFlingPolicy.destination(for: inwardRelease)
                == .continuous
        )
    }

    @Test func pinchMotionTrackerFailsClosedWhenReleaseTimestampMovesBackward() {
        var tracker = TimelineTrackpadPinchMotionTracker()
        tracker.reset(timestamp: 70)
        tracker.record(magnification: 0.70, timestamp: 70.10)
        let release = tracker.release(magnification: 0.68, timestamp: 70.09)

        #expect(release.magnification == 0.68)
        #expect(release.terminalScaleVelocity == 0)
        #expect(!release.terminalDirectionIsConsistent)
        #expect(TimelineTrackpadPinchFlingPolicy.destination(for: release) == .continuous)
    }

    @Test func pinchMotionTrackerPreservesRecentTerminalMotionForRelease() {
        var tracker = TimelineTrackpadPinchMotionTracker()
        tracker.reset(timestamp: 30)
        tracker.record(magnification: 0.88, timestamp: 30.04)
        tracker.record(magnification: 0.76, timestamp: 30.08)
        tracker.record(magnification: 0.64, timestamp: 30.12)
        let inward = tracker.release(magnification: 0.60, timestamp: 30.13)

        #expect(inward.cumulativeScaleTravel >= 0.40)
        #expect(inward.terminalScaleVelocity < 0)
        #expect(inward.terminalDirectionIsConsistent)
        #expect(TimelineTrackpadPinchFlingPolicy.destination(for: inward) == .fitToView)

        tracker.reset(timestamp: 40)
        tracker.record(magnification: 1.12, timestamp: 40.04)
        tracker.record(magnification: 1.24, timestamp: 40.08)
        tracker.record(magnification: 1.36, timestamp: 40.12)
        let outward = tracker.release(magnification: 1.40, timestamp: 40.13)

        #expect(outward.cumulativeScaleTravel >= 0.39)
        #expect(outward.terminalScaleVelocity > 0)
        #expect(outward.terminalDirectionIsConsistent)
        #expect(TimelineTrackpadPinchFlingPolicy.destination(for: outward) == .continuous)
    }

    @Test func pinchMotionTrackerRejectsShortOrSlowTerminalRuns() {
        var shortRun = TimelineTrackpadPinchMotionTracker()
        shortRun.reset(timestamp: 80)
        shortRun.record(magnification: 1.20, timestamp: 80.04)
        let shortRelease = shortRun.release(
            magnification: 1.40,
            timestamp: 80.05
        )
        #expect(!shortRelease.terminalDirectionIsConsistent)
        #expect(
            TimelineTrackpadPinchFlingPolicy.destination(for: shortRelease)
                == .continuous
        )

        var slowRun = TimelineTrackpadPinchMotionTracker()
        slowRun.reset(timestamp: 90)
        slowRun.record(magnification: 0.88, timestamp: 90.10)
        slowRun.record(magnification: 0.76, timestamp: 90.20)
        slowRun.record(magnification: 0.64, timestamp: 90.30)
        let slowRelease = slowRun.release(
            magnification: 0.60,
            timestamp: 90.34
        )
        #expect(slowRelease.terminalDirectionIsConsistent)
        #expect(
            TimelineTrackpadPinchFlingPolicy.destination(for: slowRelease)
                == .continuous
        )
    }

    @Test func trackpadPinchReleaseKeepsOutwardFlingContinuous() throws {
        let source = try Self.sourceFile("Taption/UI/Release/TimelineTrackpadView.swift")
        let finish = try Self.sourceSlice(
            source,
            from: "private func finishPinch(",
            to: "private func pinchScaleX("
        )

        #expect(finish.contains("TimelineTrackpadPinchFlingPolicy.destination(for: metrics)"))
        #expect(finish.contains("== .fitToView"))
        #expect(!finish.contains("case .trianglePreset"))
        #expect(!finish.contains("TimelineZoomState.triangleZoomScale("))
        #expect(!finish.contains("zoomState.setVisibleDuration("))
        #expect(!finish.contains("timeline_trackpad_outward_fling"))
        #expect(Self.occurrences(of: "fitThreshold: 0", in: finish) == 2)
        #expect(!finish.contains("TouchWidgetTrackpadPinchPolicy.shouldFitToView"))
    }

    @Test func touchDragSummaryFieldsStayCompactAndSessionMarked() {
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: 42,
            beganUptime: 100
        )
        diagnostic.recordTwoFingerPending(at: 100.004)
        diagnostic.recordTwoFingerDecisionTrace(
            TimelineTrackpadGesturePolicy.twoFingerDecisionTrace(
                startCentroid: CGPoint(x: 0, y: 0),
                currentCentroid: CGPoint(x: 4, y: 2),
                startDistance: 96,
                currentDistance: 98
            ),
            at: 100.010
        )
        diagnostic.recordTwoFingerDecisionTrace(
            TimelineTrackpadGesturePolicy.twoFingerDecisionTrace(
                startCentroid: CGPoint(x: 0, y: 0),
                currentCentroid: CGPoint(x: 2, y: 1),
                startDistance: 96,
                currentDistance: 99
            ),
            at: 100.012
        )

        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 2,
            predictedTouchCount: 3,
            at: 100.010
        )
        diagnostic.recordGestureIntentLock(lockedUptime: 100.012)
        diagnostic.recordVisualCallback(
            mode: "pan",
            moveBeganUptime: 100.010,
            callbackCompletedUptime: 100.018,
            countsAsModelCommit: true
        )
        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 1,
            predictedTouchCount: 0,
            at: 100.030
        )
        diagnostic.recordVisualCallback(
            mode: "pan",
            moveBeganUptime: 100.030,
            callbackCompletedUptime: 100.036,
            countsAsModelCommit: true
        )
        diagnostic.recordModelCommit(mode: "pan")
        diagnostic.recordSwiftUIPublish()
        diagnostic.recordTouchIndicatorLayerUpdate()

        let fields = diagnostic.fields(
            endedUptime: 100.050,
            phase: "ended",
            touchCount: 0,
            mode: "pan",
            inputKind: "touch",
            screenMode: "editor",
            location: CGPoint(x: 12, y: 8),
            allowsTwoFingerSlice: true,
            preservesKeyboard: false
        )

        #expect(fields["touch_sequence_id"] == .int(42))
        #expect(fields["current_session_marker"] == .bool(true))
        #expect(fields["has_current_session_marker"] == .bool(true))
        #expect(fields["touch_move_event_count"] == .int(2))
        #expect(fields["touch_sample_count"] == .int(5))
        #expect(fields["coalesced_touch_count"] == .int(3))
        #expect(fields["predicted_touch_count"] == .int(3))
        #expect(diagnostic.maxChangedTouchCount == 1)
        #expect(fields["visual_callback_count_per_drag"] == .int(2))
        #expect(fields["model_commit_count_per_drag"] == .int(3))
        #expect(fields["snap_candidate_lookup_count"] == .int(0))
        #expect(fields["render_packet_rebuild_count"] == .int(0))
        #expect(fields["swiftui_publish_count_per_drag"] == .int(1))
        #expect(fields["touch_indicator_layer_update_count_per_drag"] == .int(1))
        let gestureIntentLockMS = Self.doubleValue(fields["gesture_intent_lock_ms"]) ?? -1
        #expect(gestureIntentLockMS > 11.9)
        #expect(gestureIntentLockMS < 12.1)
        #expect(Self.doubleValue(fields["touch_down_to_two_finger_pending_ms"]) == 4)
        #expect(Self.doubleValue(fields["two_finger_pending_to_first_move_ms"]) == 6)
        #expect(Self.doubleValue(fields["first_move_to_mode_lock_ms"]) == 2)
        #expect(Self.doubleValue(fields["two_finger_pending_to_mode_lock_ms"]) == 8)
        #expect(Self.doubleValue(fields["mode_lock_to_first_preview_ms"]) == 6)
        #expect(Self.doubleValue(fields["first_move_to_first_preview_ms"]) == 8)
        #expect(Self.doubleValue(fields["gesture_arbitration_wait_ms"]) == 6)
        #expect(Self.doubleValue(fields["gesture_classification_window_ms"]) == 2)
        #expect(Self.doubleValue(fields["visual_callback_after_lock_ms"]) == 6)
        #expect(fields["two_finger_decision_sample_count"] == .int(2))
        #expect(fields["two_finger_first_decision"] == .string("pending"))
        #expect(fields["two_finger_first_pinch_distance_met"] == .bool(false))
        #expect(fields["two_finger_locked_decision"] == .string("pinch"))
        #expect(fields["two_finger_locked_pinch_distance_met"] == .bool(true))
        #expect(Self.doubleValue(fields["first_move_to_pinch_scale_0p5_ms"]) == 2)
        #expect(Self.doubleValue(fields["first_move_to_pinch_scale_1p0_ms"]) == 2)
        #expect(Self.doubleValue(fields["first_move_to_pinch_scale_1p5_ms"]) == 2)
        #expect(Self.doubleValue(fields["first_move_to_pinch_scale_2p0_ms"]) == 2)
        let firstPreviewMS = Self.doubleValue(fields["touch_down_to_first_preview_ms"]) ?? -1
        let firstPreviewAliasMS = Self.doubleValue(fields["touch_first_preview_latency_ms"]) ?? -1
        #expect(firstPreviewMS > 17.9)
        #expect(firstPreviewMS < 18.1)
        #expect(firstPreviewAliasMS > 17.9)
        #expect(firstPreviewAliasMS < 18.1)
        #expect(fields["touch_down_to_first_preview_source"] == .string("first_visual_callback"))
        #expect(Self.doubleValue(fields["touch_move_to_visual_ms"]) ?? 0 > 7.9)
        let moveToVisualP50MS = Self.doubleValue(fields["touch_move_to_visual_p50_ms"]) ?? -1
        let moveToVisualP95MS = Self.doubleValue(fields["touch_move_to_visual_p95_ms"]) ?? -1
        #expect(moveToVisualP50MS > 6.9)
        #expect(moveToVisualP50MS < 7.1)
        #expect(moveToVisualP95MS > 7.89)
        #expect(moveToVisualP95MS < 7.91)
        let visualCallbackGapMaxMS = Self.doubleValue(fields["touch_visual_callback_gap_max_ms"]) ?? -1
        #expect(visualCallbackGapMaxMS > 17.9)
        #expect(visualCallbackGapMaxMS < 18.1)
        #expect(Self.doubleValue(fields["touch_sample_rate_hz"]) ?? 0 > 249)
    }

    @Test func touchDragSummaryTracksMaxChangedTouchesSeparatelyFromAggregateCount() {
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: 43,
            beganUptime: 200
        )

        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            at: 200.010
        )
        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            at: 200.020
        )

        #expect(diagnostic.changedTouchCount == 2)
        #expect(diagnostic.maxChangedTouchCount == 1)

        diagnostic.recordMove(
            changedTouchCount: 2,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            at: 200.030
        )

        #expect(diagnostic.changedTouchCount == 4)
        #expect(diagnostic.maxChangedTouchCount == 2)
    }

    @Test func calayerTouchIndicatorDoesNotPublishSwiftUIState() {
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: 44,
            beganUptime: 300
        )
        diagnostic.recordTouchIndicatorLayerUpdate()

        let fields = diagnostic.fields(
            endedUptime: 300.010,
            phase: "ended",
            touchCount: 0,
            mode: "pan",
            inputKind: "touch",
            screenMode: "editor",
            location: .zero,
            allowsTwoFingerSlice: true,
            preservesKeyboard: false
        )

        #expect(fields["swiftui_publish_count_per_drag"] == .int(0))
        #expect(
            fields["swiftui_publish_count_source"]
                == .string("trackpad_touch_indicator_calayer")
        )
        #expect(fields["touch_indicator_layer_update_count_per_drag"] == .int(1))
        #expect(
            fields["touch_indicator_layer_update_source"]
                == .string("trackpad_touch_indicator_calayer")
        )
    }

    @Test func touchLatencyDiagnosticFieldsExposeTimingAndPredictionCounters() {
        let fields = TimelineTrackpadLatencyDiagnostic.fields(
            sequenceID: 7,
            beganUptime: 10,
            now: 10.125,
            phase: "latency",
            touchCount: 1,
            changedTouchCount: 1,
            coalescedTouchCount: 2,
            predictedTouchCount: 3,
            mode: "pan",
            inputKind: "touch",
            screenMode: "editor",
            location: CGPoint(x: 40, y: 12),
            allowsTwoFingerSlice: true,
            preservesKeyboard: false,
            latencyKind: "first_preview_pan_changed"
        )

        #expect(fields["touch_sequence_id"] == .int(7))
        #expect(fields["touch_down_elapsed_ms"] == .double(125))
        #expect(fields["coalesced_touch_count"] == .int(2))
        #expect(fields["predicted_touch_count"] == .int(3))
        #expect(fields["latency_kind"] == .string("first_preview_pan_changed"))
    }

    @Test func predictedTouchLeadsPreviewButFallsBackDeterministically() {
        let actual = CGPoint(x: 10, y: 20)
        let coalesced = CGPoint(x: 12, y: 22)
        let predicted = CGPoint(x: 15, y: 25)

        #expect(
            TimelineTrackpadPredictedTouchPolicy.previewPoint(
                actual: actual,
                coalesced: coalesced,
                predicted: predicted
            ) == predicted
        )
        #expect(
            TimelineTrackpadPredictedTouchPolicy.previewPoint(
                actual: actual,
                coalesced: coalesced,
                predicted: nil
            ) == coalesced
        )
        #expect(
            TimelineTrackpadPredictedTouchPolicy.previewPoint(
                actual: actual,
                coalesced: nil,
                predicted: nil
            ) == actual
        )
    }

    @Test func realCoalescedSamplesAreConsumedInTimestampOrder() {
        let samples = [
            TimelineTrackpadMeasuredTouchSample(
                timestamp: 3,
                location: CGPoint(x: 30, y: 0)
            ),
            TimelineTrackpadMeasuredTouchSample(
                timestamp: 1,
                location: CGPoint(x: 10, y: 0)
            ),
            TimelineTrackpadMeasuredTouchSample(
                timestamp: 2,
                location: CGPoint(x: 20, y: 0)
            ),
            TimelineTrackpadMeasuredTouchSample(
                timestamp: 2,
                location: CGPoint(x: 21, y: 0)
            )
        ]

        #expect(
            TimelineTrackpadMeasuredTouchPolicy.chronological(samples).map(\.location) == [
                CGPoint(x: 10, y: 0),
                CGPoint(x: 20, y: 0),
                CGPoint(x: 21, y: 0),
                CGPoint(x: 30, y: 0)
            ]
        )
    }

    @Test func predictedSamplesStayOutsideTheMeasuredSequence() {
        let measured = TimelineTrackpadMeasuredTouchPolicy.chronological([
            TimelineTrackpadMeasuredTouchSample(
                timestamp: 1,
                location: CGPoint(x: 10, y: 20)
            )
        ])
        let preview = TimelineTrackpadPredictedTouchPolicy.previewPoint(
            actual: measured[0].location,
            coalesced: nil,
            predicted: CGPoint(x: 15, y: 25)
        )

        #expect(measured.map(\.location) == [CGPoint(x: 10, y: 20)])
        #expect(preview == CGPoint(x: 15, y: 25))
    }

    private static func doubleValue(_ value: AutomationLogValue?) -> Double? {
        guard case .double(let number) = value else { return nil }
        return number
    }

    @Test func singleFingerHoldArmsPlayheadDragAfterDelay() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 123, y: 42),
            elapsedTime: 0.18
        )

        #expect(decision == .playheadDrag)
    }

    @Test func singleFingerHoldNoLongerWaitsForTwoTenthsBeforePlayheadDrag() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 123, y: 42),
            elapsedTime: 0.179
        )

        #expect(decision == .pending)
    }

    @Test func singleFingerLargeTranslationStartsPanInsteadOfArmingPlayhead() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 137, y: 44),
            elapsedTime: 0.08
        )

        #expect(decision == .pan)
    }

    @Test func singleFingerLargeTranslationAfterHoldRecognizedAsPan() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 137, y: 44),
            elapsedTime: 0.45
        )

        #expect(decision == .pan)
    }

    @Test func singleFingerHighVelocityImmediatelyPromotesToPan() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 150, y: 40), // distance = 30 >= 24
            elapsedTime: 0.50
        )

        #expect(decision == .pan)
    }

    @Test func singleFingerSmallMotionWaitsForClearPanOrHoldIntent() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 124, y: 42),
            elapsedTime: 0.08
        )

        #expect(decision == .pending)
    }

    @Test func twoFingerDistanceChangeKeepsPinchZoomMode() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 41),
            startDistance: 96,
            currentDistance: 132
        )

        #expect(decision == .pinch)
    }

    @Test func smallTwoFingerMotionWaitsForClearPinchIntent() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 124, y: 42),
            startDistance: 96,
            currentDistance: 98
        )

        #expect(decision == .pending)
    }

    @Test func productionHalfPercentPinchLocksWhenAllDominanceGuardsPass() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 121, y: 40),
            startDistance: 800,
            currentDistance: 804.1
        )

        #expect(decision == .pinch)
    }

    @Test func halfPercentDistanceNoiseWithCentroidDriftStaysPending() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 132, y: 40),
            startDistance: 800,
            currentDistance: 806
        )

        #expect(decision == .pending)
    }

    @Test func halfPercentDistanceNoiseDoesNotStealVerticalSlice() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 121, y: 80),
            startDistance: 800,
            currentDistance: 804
        )

        #expect(decision == .slice)
    }

    @Test func twoFingerDecisionTraceExposesPendingPinchBlockers() {
        let trace = TimelineTrackpadGesturePolicy.twoFingerDecisionTrace(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 124, y: 42),
            startDistance: 96,
            currentDistance: 98
        )

        #expect(trace.decision == .pending)
        #expect(trace.pinchScaleMet)
        #expect(!trace.pinchDistanceMet)
        #expect(!trace.pinchCentroidDominanceMet)
        #expect(!trace.pinchVerticalDominanceMet)
    }

    @Test func twoFingerDecisionTraceLocksAllPinchConditions() {
        let trace = TimelineTrackpadGesturePolicy.twoFingerDecisionTrace(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 122, y: 41),
            startDistance: 96,
            currentDistance: 99
        )

        #expect(trace.decision == .pinch)
        #expect(trace.pinchScaleMet)
        #expect(trace.pinchDistanceMet)
        #expect(trace.pinchCentroidDominanceMet)
        #expect(trace.pinchVerticalDominanceMet)
    }

    @Test func shortStillTwoFingerGestureQualifiesAsTapTimingCommand() {
        #expect(
            TimelineTrackpadGesturePolicy.isTwoFingerTap(
                startCentroid: CGPoint(x: 120, y: 40),
                currentCentroid: CGPoint(x: 124, y: 43),
                startDistance: 96,
                currentDistance: 99,
                elapsedTime: 0.18
            )
        )
    }

    @Test func twoFingerTapRejectsVerticalSliceMotionAndSlowHold() {
        #expect(
            !TimelineTrackpadGesturePolicy.isTwoFingerTap(
                startCentroid: CGPoint(x: 120, y: 40),
                currentCentroid: CGPoint(x: 123, y: 58),
                startDistance: 96,
                currentDistance: 101,
                elapsedTime: 0.18
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.isTwoFingerTap(
                startCentroid: CGPoint(x: 120, y: 40),
                currentCentroid: CGPoint(x: 121, y: 41),
                startDistance: 96,
                currentDistance: 97,
                elapsedTime: 0.45
            )
        )
    }

    @Test func onlyASecondNearbyTwoFingerTapQualifiesForTabTiming() {
        let firstCentroid = CGPoint(x: 120, y: 80)
        #expect(!TimelineTrackpadGesturePolicy.isDoubleTwoFingerTap(
            currentTime: 100,
            lastTapTime: 0,
            currentCentroid: firstCentroid,
            lastTapCentroid: .zero
        ))
        #expect(TimelineTrackpadGesturePolicy.isDoubleTwoFingerTap(
            currentTime: 100.25,
            lastTapTime: 100,
            currentCentroid: CGPoint(x: 126, y: 84),
            lastTapCentroid: firstCentroid
        ))
        #expect(!TimelineTrackpadGesturePolicy.isDoubleTwoFingerTap(
            currentTime: 100.5,
            lastTapTime: 100,
            currentCentroid: firstCentroid,
            lastTapCentroid: firstCentroid
        ))
        #expect(!TimelineTrackpadGesturePolicy.isDoubleTwoFingerTap(
            currentTime: 100.2,
            lastTapTime: 100,
            currentCentroid: CGPoint(x: 200, y: 180),
            lastTapCentroid: firstCentroid
        ))
    }

    @Test func simpleDoubleTapActionRequiresReleaseWithoutShuttle() {
        #expect(TimelineTrackpadGesturePolicy.completesSingleFingerDoubleTapAction(
            recognizesTap: true,
            didEngageShuttle: false
        ))
        #expect(!TimelineTrackpadGesturePolicy.completesSingleFingerDoubleTapAction(
            recognizesTap: false,
            didEngageShuttle: false
        ))
        #expect(!TimelineTrackpadGesturePolicy.completesSingleFingerDoubleTapAction(
            recognizesTap: true,
            didEngageShuttle: true
        ))
    }

    @Test func modestTwoFingerScaleChangeNowStartsPinchSooner() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 122, y: 41),
            startDistance: 96,
            currentDistance: 99
        )

        #expect(decision == .pinch)
    }

    @Test func pinchStillWinsWhenCentroidAlsoMoves() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 126, y: 42),
            startDistance: 96,
            currentDistance: 138
        )

        #expect(decision == .pinch)
    }

    @Test func pinchUsesInjectedCentroidDominanceRatioWithoutChangingThreshold() {
        let defaultDecision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 135, y: 40),
            startDistance: 100,
            currentDistance: 110,
            pinchDominanceRatio: 0.60
        )
        let stricterDecision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 135, y: 40),
            startDistance: 100,
            currentDistance: 110,
            pinchDominanceRatio: 0.70
        )

        #expect(defaultDecision == .pinch)
        #expect(stricterDecision == .pending)
    }

    @Test func twoFingerDownwardDragStartsSliceInsteadOfPinch() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 58),
            startDistance: 96,
            currentDistance: 101
        )

        #expect(decision == .slice)
    }

    @Test func twoFingerUpwardDragStartsSliceInsteadOfPinch() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 22),
            startDistance: 96,
            currentDistance: 101
        )

        #expect(decision == .slice)
    }

    @Test func twoFingerVerticalDragStaysPendingWhenSliceIsDisabled() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 58),
            startDistance: 96,
            currentDistance: 101,
            allowsSlice: false
        )

        #expect(decision == .pending)
    }

    @Test func twoFingerSliceCallbacksAreBlockedDuringSubtitleEditing() {
        #expect(TimelineTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(isEditingSubtitle: true))
        #expect(TimelineTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(isEditingSubtitle: false))
    }

    @Test func trackpadFocusFrameViewportWritesSkipOnlyDuplicateUnfinishedFrames() {
        #expect(
            TimelineTrackpadGesturePolicy.shouldWriteViewportForTrackpadFocusFrame(
                lastNotifiedFrame: nil,
                targetFrame: 42,
                finished: false
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldWriteViewportForTrackpadFocusFrame(
                lastNotifiedFrame: 42,
                targetFrame: 42,
                finished: false
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldWriteViewportForTrackpadFocusFrame(
                lastNotifiedFrame: 42,
                targetFrame: 42,
                finished: true
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldWriteViewportForTrackpadFocusFrame(
                lastNotifiedFrame: 42,
                targetFrame: 43,
                finished: false
            )
        )
    }

    @Test func fixedCenterTrackpadPersistsViewportAfterPerInputVisualCommands() {
        #expect(
            !TimelineTrackpadGesturePolicy.shouldPersistViewportStateForTrackpadFocusFrame(
                finished: false
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldPersistViewportStateForTrackpadFocusFrame(
                finished: true
            )
        )
    }

    @Test func ordinaryTrackpadPanKeepsFullSurfaceVisualActiveUntilRelease() {
        #expect(
            TimelineTrackpadGesturePolicy.isFullSurfaceVisualActive(
                finished: false
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.isFullSurfaceVisualActive(
                finished: true
            )
        )
    }

    @Test func trackpadFocusFrameCommandNotificationsKeepEveryChangedFrame() {
        #expect(
            TimelineTrackpadGesturePolicy.shouldNotifyCommandForTrackpadFocusFrame(
                lastNotifiedFrame: nil,
                targetFrame: 100,
                finished: false
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldNotifyCommandForTrackpadFocusFrame(
                lastNotifiedFrame: 100,
                targetFrame: 101,
                finished: false
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldNotifyCommandForTrackpadFocusFrame(
                lastNotifiedFrame: 100,
                targetFrame: 102,
                finished: false
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldNotifyCommandForTrackpadFocusFrame(
                lastNotifiedFrame: 100,
                targetFrame: 100,
                finished: false
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldNotifyCommandForTrackpadFocusFrame(
                lastNotifiedFrame: 100,
                targetFrame: 100,
                finished: true
            )
        )
    }

    @Test func twoFingerPinchStillWorksWhenSliceIsDisabled() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 58),
            startDistance: 96,
            currentDistance: 126,
            allowsSlice: false
        )

        #expect(decision == .pinch)
    }

    @Test func strongScaleChangeStillKeepsPinchIntent() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 58),
            startDistance: 96,
            currentDistance: 126
        )

        #expect(decision == .pinch)
    }

    @Test func singleFingerSmallMotionStillWaitsBelowTheNewPanThreshold() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 124.25, y: 41.25),
            elapsedTime: 0.08
        )

        #expect(decision == .pending)
    }

    @Test func singleFingerPanStartsWithSmallerTravelThanBefore() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 124.6, y: 41.5),
            elapsedTime: 0.08
        )

        #expect(decision == .pan)
    }

    @Test func pendingToPanPromotionKeepsOverflowBeyondDeadZone() {
        let translation = TimelineTrackpadGesturePolicy.panTranslationWhenPromotingFromPending(
            pendingTranslationX: 18
        )

        #expect(translation == 13.5)
    }

    @Test func pendingToPanPromotionPreservesDirectionForReverseDrags() {
        let translation = TimelineTrackpadGesturePolicy.panTranslationWhenPromotingFromPending(
            pendingTranslationX: -14
        )

        #expect(translation == -9.5)
    }

    @Test func twoFingerSliceVisualOffsetFollowsCentroidMotion() {
        #expect(
            TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
                startCentroid: CGPoint(x: 120, y: 40),
                currentCentroid: CGPoint(x: 90, y: 64)
            ) == 24
        )
        #expect(
            TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
                startCentroid: CGPoint(x: 120, y: 40),
                currentCentroid: CGPoint(x: 140, y: 32)
            ) == -8
        )
        #expect(
            TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
                startCentroid: CGPoint(x: 120, y: 40),
                currentCentroid: CGPoint(x: 120, y: 200)
            ) == SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold * 1.25
        )
    }

    @Test func playheadHandleDragWaitsUntilAxisIntentIsClear() {
        #expect(
            TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
                translation: CGSize(width: 4, height: 5)
            ) == .pending
        )
        #expect(
            TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
                translation: CGSize(width: 10, height: 9)
            ) == .pending
        )
    }

    @Test func playheadHandleHorizontalIntentOwnsDirectPlayheadDrag() {
        let decision = TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: CGSize(width: 18, height: 4)
        )

        #expect(decision == .playheadDrag)
    }

    @Test func playheadHandleDownwardIntentOwnsSliceReveal() {
        let decision = TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: CGSize(width: 4, height: 18)
        )

        #expect(decision == .slice)
    }

    @Test func playheadHandleUpwardVerticalMotionDoesStartSliceReveal() {
        let decision = TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: CGSize(width: 4, height: -18)
        )

        #expect(decision == .slice)
    }

    @Test func playheadDragFrameFilterSuppressesSingleFrameReverseJitter() {
        var filter = PlayheadDragFrameJitterFilter()
        filter.reset(anchorFrame: 100)

        #expect(filter.filteredFrame(101, finished: false) == 101)
        #expect(filter.filteredFrame(100, finished: false) == 101)
    }

    @Test func playheadDragFrameFilterAcceptsConfirmedReverseScrub() {
        var filter = PlayheadDragFrameJitterFilter()
        filter.reset(anchorFrame: 100)

        _ = filter.filteredFrame(101, finished: false)

        #expect(filter.filteredFrame(100, finished: false) == 101)
        #expect(filter.filteredFrame(100, finished: false) == 100)
    }

    @Test func playheadDragFrameFilterDoesNotDelayReleaseFrame() {
        var filter = PlayheadDragFrameJitterFilter()
        filter.reset(anchorFrame: 100)

        _ = filter.filteredFrame(101, finished: false)

        #expect(filter.filteredFrame(100, finished: true) == 100)
        #expect(filter.filteredFrame(80, finished: false) == 80)
    }

    @Test func playheadImmediateFrameFilterTracksSingleFrameReverseWithoutHolding() {
        var filter = PlayheadDragFrameJitterFilter.immediateResponse()
        filter.reset(anchorFrame: 100)

        #expect(filter.filteredFrame(101, finished: false) == 101)
        #expect(filter.filteredFrame(100, finished: false) == 100)
    }

    @Test func editingDismissNoLongerConsumesTrackpadTouchWhenEitherEditorIsFocused() {
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: true,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func editingDismissAlsoStaysDisabledWhenFocusIDsRemainDuringKeyboardTearDown() {
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func videoWidgetDismissNoLongerConsumesSubtitleEditorEditingState() {
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
                isSubtitleEditorTextFocused: true,
                editingSubtitleEditorID: nil
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: UUID()
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: nil
            )
        )
    }

    @Test func doubleTapIsSuppressedForAShortWindowAfterMultiTouch() {
        #expect(
            !TimelineTrackpadGesturePolicy.allowsDoubleTap(
                currentTime: 10.1,
                lastMultiTouchInteractionTime: 10.0
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.allowsDoubleTap(
                currentTime: 10.5,
                lastMultiTouchInteractionTime: 10.0
            )
        )
    }

    @Test func twoFingerSwipeUpWithMinimalZoomIsSlice() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 121, y: 80), // translationY = -20, translationX = 1
            startDistance: 96,
            currentDistance: 98 // distanceDelta = 2, scaleDelta = 0.02
        )
        #expect(decision == .slice)
    }

    @Test func twoFingerZoomWithSlightVerticalWiggleIsPinch() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 132, y: 108), // translationY = 8, translationX = 12
            startDistance: 96,
            currentDistance: 126 // distanceDelta = 30, scaleDelta = 0.3125
        )
        #expect(decision == .pinch)
    }

    @Test func twoFingerDiagonalMotionWithoutDominanceIsPending() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 135, y: 115), // translationY = 15, translationX = 15
            startDistance: 96,
            currentDistance: 110 // distanceDelta = 14, scaleDelta = 0.1458
        )
        #expect(decision == .pending)
    }

    @Test func twoFingerSliceUsesInjectedVerticalDominanceRatio() {
        let strictDecision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 130, y: 116), // translationY = 16, translationX = 10
            startDistance: 100,
            currentDistance: 101,
            sliceVerticalDominanceRatio: 1.8
        )
        let relaxedDecision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 130, y: 116),
            startDistance: 100,
            currentDistance: 101,
            sliceVerticalDominanceRatio: 1.5
        )

        #expect(strictDecision == .pending)
        #expect(relaxedDecision == .slice)
    }

    @Test func twoFingerSliceUsesInjectedDistanceDominanceRatio() {
        let strictDecision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 121, y: 118), // translationY = 18, translationX = 1
            startDistance: 100,
            currentDistance: 111,
            sliceVerticalDominanceRatio: 1.8,
            sliceMaximumScaleDelta: 0.12
        )
        let relaxedDecision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 121, y: 118),
            startDistance: 100,
            currentDistance: 111,
            sliceVerticalDominanceRatio: 1.5,
            sliceMaximumScaleDelta: 0.12
        )

        #expect(strictDecision == .pending)
        #expect(relaxedDecision == .slice)
    }

    @Test func twoFingerSliceUsesInjectedMaximumScaleDelta() {
        let strictDecision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 121, y: 120), // translationY = 20, translationX = 1
            startDistance: 100,
            currentDistance: 108,
            sliceMaximumScaleDelta: 0.07
        )
        let relaxedDecision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 121, y: 120),
            startDistance: 100,
            currentDistance: 108,
            sliceMaximumScaleDelta: 0.09
        )

        #expect(strictDecision == .pending)
        #expect(relaxedDecision == .slice)
    }

    // MARK: - 240 Hz intent lock (owner 2026-07-25, gesture_intent_lock_ms p95 44.4)

    @Test func singleFingerDecisionPointPrefersTheFurthestMeasuredSample() {
        let start = CGPoint(x: 100, y: 100)
        // Touch events arrive at the display cadence; the digitizer measured
        // these four positions inside one event.
        let point = TimelineTrackpadGesturePolicy.singleFingerDecisionPoint(
            startPoint: start,
            actualPoint: CGPoint(x: 103, y: 100),
            coalescedPoints: [
                CGPoint(x: 101, y: 100),
                CGPoint(x: 106.5, y: 100),
                CGPoint(x: 102, y: 100),
                CGPoint(x: 103, y: 100)
            ]
        )

        #expect(point == CGPoint(x: 106.5, y: 100))
    }

    @Test func singleFingerDecisionPointFallsBackToTheActualLocation() {
        let start = CGPoint(x: 100, y: 100)
        let actual = CGPoint(x: 104, y: 100)

        #expect(
            TimelineTrackpadGesturePolicy.singleFingerDecisionPoint(
                startPoint: start,
                actualPoint: actual,
                coalescedPoints: []
            ) == actual
        )
        // Coalesced samples that never went further than the actual point leave
        // the decision exactly where it was.
        #expect(
            TimelineTrackpadGesturePolicy.singleFingerDecisionPoint(
                startPoint: start,
                actualPoint: actual,
                coalescedPoints: [CGPoint(x: 101, y: 100), CGPoint(x: 102.5, y: 100)]
            ) == actual
        )
    }

    @Test func measuredSamplesLockPanIntentOneEventEarlier() {
        let start = CGPoint(x: 100, y: 100)
        // Finger is at 3pt when the event is delivered — under the 4.5pt pan
        // threshold — but it physically crossed 6pt mid-event.
        let actual = CGPoint(x: 103, y: 100)
        let coalesced = [CGPoint(x: 106, y: 100), CGPoint(x: 103, y: 100)]

        let actualOnlyDecision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: start,
            currentPoint: actual,
            elapsedTime: 0.02
        )
        let measuredDecision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: start,
            currentPoint: TimelineTrackpadGesturePolicy.singleFingerDecisionPoint(
                startPoint: start,
                actualPoint: actual,
                coalescedPoints: coalesced
            ),
            elapsedTime: 0.02
        )

        #expect(actualOnlyDecision == .pending)
        #expect(measuredDecision == .pan)
    }

    @Test func aRestingFingerStillResolvesToPlayheadDragAfterTheHoldDelay() {
        // Accuracy guard: contact jitter inside the dead zone must not be
        // promoted to a pan just because coalesced samples are now consulted.
        let start = CGPoint(x: 100, y: 100)
        let actual = CGPoint(x: 100.4, y: 100.2)
        let jitter = [
            CGPoint(x: 100.9, y: 100.1),
            CGPoint(x: 99.7, y: 99.8),
            CGPoint(x: 100.4, y: 100.2)
        ]
        let decisionPoint = TimelineTrackpadGesturePolicy.singleFingerDecisionPoint(
            startPoint: start,
            actualPoint: actual,
            coalescedPoints: jitter
        )

        #expect(
            TimelineTrackpadGesturePolicy.singleFingerDecision(
                startPoint: start,
                currentPoint: decisionPoint,
                elapsedTime: 0.05
            ) == .pending
        )
        #expect(
            TimelineTrackpadGesturePolicy.singleFingerDecision(
                startPoint: start,
                currentPoint: decisionPoint,
                elapsedTime: TimelineTrackpadGesturePolicy.singleFingerPlayheadHoldDelay
            ) == .playheadDrag
        )
    }

    @Test func twoFingerArbitrationIsUnchangedByTheSingleFingerSampleChange() {
        // The two-finger path is selected by touch count before the single-finger
        // decision runs, so pinch/slice classification must be bit-identical.
        let pinch = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 100, y: 100),
            currentCentroid: CGPoint(x: 101, y: 100),
            startDistance: 100,
            currentDistance: 140
        )
        let slice = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 100, y: 100),
            currentCentroid: CGPoint(x: 101, y: 130),
            startDistance: 100,
            currentDistance: 100
        )

        #expect(pinch == .pinch)
        #expect(slice == .slice)
    }

    // MARK: - Mid-sequence pending re-entry (touch_visual_callback_gap_max_ms 155)

    @Test func continuationResumesMotionFarSoonerThanAFreshTouch() {
        let start = CGPoint(x: 200, y: 100)
        // 2pt of travel: not enough to start a fresh gesture, but the sequence
        // already locked once, so motion must resume immediately.
        let moved = CGPoint(x: 202, y: 100)

        #expect(
            TimelineTrackpadGesturePolicy.singleFingerDecision(
                startPoint: start,
                currentPoint: moved,
                elapsedTime: 0.01
            ) == .pending
        )
        #expect(
            TimelineTrackpadGesturePolicy.singleFingerContinuationDecision(
                startPoint: start,
                currentPoint: moved
            ) == .pan
        )
        #expect(
            TimelineTrackpadGesturePolicy.singleFingerContinuationPanTranslationThreshold
                < TimelineTrackpadGesturePolicy.singleFingerPanTranslationThreshold
        )
    }

    @Test func continuationNeverAutoLocksAPlayheadMoveOnAStillFinger() {
        // Lifting one finger of a pinch leaves the other resting. A fresh touch
        // would auto-lock to playheadDrag after the hold delay and move the
        // playhead; a continuation must stay inert until the finger travels.
        let start = CGPoint(x: 200, y: 100)
        let still = CGPoint(x: 200.3, y: 100.2)

        #expect(
            TimelineTrackpadGesturePolicy.singleFingerDecision(
                startPoint: start,
                currentPoint: still,
                elapsedTime: TimelineTrackpadGesturePolicy.singleFingerPlayheadHoldDelay
            ) == .playheadDrag
        )
        #expect(
            TimelineTrackpadGesturePolicy.singleFingerContinuationDecision(
                startPoint: start,
                currentPoint: still
            ) == .pending
        )
    }

    @Test func dragSummaryReportsTheMidSequenceBlindWindow() {
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: 7,
            beganUptime: 100
        )
        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 1,
            predictedTouchCount: 0,
            at: 100.010
        )
        diagnostic.recordVisualCallback(
            mode: "pinch",
            moveBeganUptime: 100.010,
            callbackCompletedUptime: 100.014,
            countsAsModelCommit: false
        )
        // One finger lifts at +20 ms; nothing is drawn again until +175 ms.
        diagnostic.recordPendingReentry(at: 100.020)
        diagnostic.recordVisualCallback(
            mode: "pan",
            moveBeganUptime: 100.170,
            callbackCompletedUptime: 100.175,
            countsAsModelCommit: false
        )

        let fields = diagnostic.fields(
            endedUptime: 100.200,
            phase: "ended",
            touchCount: 1,
            mode: "pan",
            inputKind: "touch",
            screenMode: "editor",
            location: CGPoint(x: 10, y: 10),
            allowsTwoFingerSlice: true,
            preservesKeyboard: false
        )

        #expect(fields["pending_reentry_count"] == .int(1))
        #expect(fields["pending_visual_blind_window_source"] == .string("mid_sequence_pending_reentry"))
        if case .double(let blindMS)? = fields["pending_visual_blind_window_max_ms"] {
            #expect(abs(blindMS - 155) < 0.5)
        } else {
            Issue.record("pending_visual_blind_window_max_ms missing")
        }
        // The blind window is a real part of the reported callback gap.
        if case .double(let gapMS)? = fields["touch_visual_callback_gap_max_ms"] {
            #expect(abs(gapMS - 161) < 0.5)
        } else {
            Issue.record("touch_visual_callback_gap_max_ms missing")
        }
    }

    @Test func aDragWithNoPendingReentryReportsNoBlindWindow() {
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: 8,
            beganUptime: 200
        )
        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 1,
            predictedTouchCount: 0,
            at: 200.008
        )
        diagnostic.recordVisualCallback(
            mode: "pan",
            moveBeganUptime: 200.008,
            callbackCompletedUptime: 200.011,
            countsAsModelCommit: false
        )

        let fields = diagnostic.fields(
            endedUptime: 200.050,
            phase: "ended",
            touchCount: 1,
            mode: "pan",
            inputKind: "touch",
            screenMode: "editor",
            location: CGPoint(x: 10, y: 10),
            allowsTwoFingerSlice: true,
            preservesKeyboard: false
        )

        #expect(fields["pending_reentry_count"] == .int(0))
        #expect(fields["pending_visual_blind_window_max_ms"] == .double(-1))
        #expect(
            fields["pending_visual_blind_window_source"]
                == .string("no_mid_sequence_pending_reentry")
        )
    }

    // MARK: - Begin-callback wall/CPU split

    /// The starvation verdict: the begin callback held the main actor for
    /// 112.5 ms but only spent 3.25 ms of it on CPU.
    @Test func beginCallbackCostReportsWallCPUAndDescheduledMilliseconds() {
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: 61,
            beganUptime: 400
        )
        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            at: 400.120
        )
        diagnostic.recordBeginCallbackCost(
            wallMilliseconds: 112.5,
            cpuMilliseconds: 3.25
        )

        #expect(diagnostic.beginCallbackDescheduledMilliseconds == 109.25)

        let fields = Self.summaryFields(of: diagnostic, endedUptime: 400.200)

        #expect(fields["pan_begin_callback_wall_ms"] == .double(112.5))
        #expect(fields["pan_begin_callback_cpu_ms"] == .double(3.25))
        #expect(fields["pan_begin_callback_descheduled_ms"] == .double(109.25))
        #expect(fields["pan_begin_callback_source"] == .string("measured"))
    }

    /// The synchronous-work verdict: CPU time accounts for the whole wall
    /// interval, so nothing descheduled the main thread.
    @Test func beginCallbackCostReportsNoDescheduledTimeWhenCPUMatchesWall() {
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: 62,
            beganUptime: 500
        )
        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            at: 500.050
        )
        diagnostic.recordBeginCallbackCost(
            wallMilliseconds: 41.004,
            cpuMilliseconds: 41.0
        )

        let fields = Self.summaryFields(of: diagnostic, endedUptime: 500.100)

        #expect(fields["pan_begin_callback_wall_ms"] == .double(41.0))
        #expect(fields["pan_begin_callback_cpu_ms"] == .double(41.0))
        #expect(fields["pan_begin_callback_descheduled_ms"] == .double(0))
        #expect(fields["pan_begin_callback_source"] == .string("measured"))
    }

    /// A gesture with no begin callback must not read as "0 ms, instant".
    @Test func beginCallbackCostDefaultsToNotObserved() {
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: 63,
            beganUptime: 600
        )
        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            at: 600.010
        )

        #expect(diagnostic.beginCallbackDescheduledMilliseconds == nil)

        let fields = Self.summaryFields(of: diagnostic, endedUptime: 600.050)

        #expect(fields["pan_begin_callback_wall_ms"] == .double(-1))
        #expect(fields["pan_begin_callback_cpu_ms"] == .double(-1))
        #expect(fields["pan_begin_callback_descheduled_ms"] == .double(-1))
        #expect(fields["pan_begin_callback_source"] == .string("not_observed"))
    }

    /// One gesture reports one begin sample. A pending re-entry that re-locks
    /// pan or pinch must not overwrite the measured first begin.
    @Test func beginCallbackCostKeepsTheFirstBeginOfTheGesture() {
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: 64,
            beganUptime: 700
        )
        diagnostic.recordMove(
            changedTouchCount: 1,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            at: 700.010
        )
        diagnostic.recordBeginCallbackCost(
            wallMilliseconds: 88.0,
            cpuMilliseconds: 1.5
        )
        diagnostic.recordBeginCallbackCost(
            wallMilliseconds: 0.4,
            cpuMilliseconds: 0.4
        )
        diagnostic.recordBeginCallbackCost(
            wallMilliseconds: .nan,
            cpuMilliseconds: .nan
        )

        let fields = Self.summaryFields(of: diagnostic, endedUptime: 700.200)

        #expect(fields["pan_begin_callback_wall_ms"] == .double(88.0))
        #expect(fields["pan_begin_callback_cpu_ms"] == .double(1.5))
        #expect(fields["pan_begin_callback_descheduled_ms"] == .double(86.5))
        #expect(fields["pan_begin_callback_source"] == .string("measured"))
    }

    /// Every begin callback the surface can fire is wrapped by exactly one
    /// clock pair, and the pair exists only on the begin path — never on the
    /// 240 Hz move path.
    @Test func beginPathMeasuresEachBeginCallbackExactlyOnce() throws {
        let source = try Self.sourceFile(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )

        #expect(Self.occurrences(of: "onPanBegan(location)", in: source) == 1)
        #expect(Self.occurrences(of: "onPinchBegan()", in: source) == 1)
        #expect(Self.occurrences(of: "measuringBeginCallbackCost {", in: source) == 2)
        #expect(
            Self.occurrences(of: "recordBeginCallbackCost(", in: source) == 1
        )
        #expect(
            Self.occurrences(
                of: "clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)",
                in: source
            ) == 2
        )

        let panBegin = try Self.sourceSlice(
            source,
            from: "private func emitMeasuredPanBegan(",
            to: "private func emitMeasuredPinchBegan("
        )
        #expect(panBegin.contains("measuringBeginCallbackCost {"))
        #expect(panBegin.contains("onPanBegan(location)"))

        let pinchBegin = try Self.sourceSlice(
            source,
            from: "private func emitMeasuredPinchBegan(",
            to: "private func measuringBeginCallbackCost("
        )
        #expect(pinchBegin.contains("measuringBeginCallbackCost {"))
        #expect(pinchBegin.contains("onPinchBegan()"))

        // `MainActorStallProbe` reports only the widest scope of the worst
        // pass. A scope wrapping the whole begin callback would outlast every
        // scope inside `beginPan`, so the finer ones could never reach the log.
        #expect(!panBegin.contains("MainActorStallProbe.measure"))
        #expect(!pinchBegin.contains("MainActorStallProbe.measure"))

        let moveHandler = try Self.sourceSlice(
            source,
            from: "private func handleSingleFingerMove(",
            to: "private func resolvedPanVisualTranslationX("
        )
        #expect(!moveHandler.contains("clock_gettime_nsec_np"))
        #expect(!moveHandler.contains("recordBeginCallbackCost"))
    }

    /// `beginPan` reports its three named scopes through the existing stall
    /// probe, so a stalled begin names the part of the body that stalled.
    @Test func beginPanSubdividesItsBodyIntoNamedStallProbeScopes() throws {
        let source = try Self.sourceFile(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )
        let body = try Self.sourceSlice(
            source,
            from: "private func beginPan(",
            to: "private func resolvedTrackpadInteractionAnchorFrame("
        )

        try Self.expect(
            "MainActorStallProbe.measure(\"pan_begin_user_navigation\")",
            before: "MainActorStallProbe.measure(\"pan_begin_release_playback_follow\")",
            in: body
        )
        try Self.expect(
            "MainActorStallProbe.measure(\"pan_begin_release_playback_follow\")",
            before: "MainActorStallProbe.measure(\"pan_begin_anchor_frame\")",
            in: body
        )
        #expect(body.contains("onUserNavigationStarted()"))
        #expect(body.contains("viewportState.releasePlaybackFollow()"))
        #expect(body.contains("resolvedTrackpadInteractionAnchorFrame()"))
    }

    private static func summaryFields(
        of diagnostic: TimelineTrackpadDragSummaryDiagnostic,
        endedUptime: CFTimeInterval
    ) -> [String: AutomationLogValue] {
        diagnostic.fields(
            endedUptime: endedUptime,
            phase: "ended",
            touchCount: 1,
            mode: "pan",
            inputKind: "touch",
            screenMode: "editor_text_editing",
            location: CGPoint(x: 40, y: 20),
            allowsTwoFingerSlice: true,
            preservesKeyboard: true
        )
    }

    /// Owner (build 38, device): "자막 분할모드에서 … 싱글탭 취소 안됨. 터치위젯
    /// 부분에서". The pad forces precise-scrub mode for the whole 자막 분할 dialog,
    /// so a plain tap locks `.singleFingerPlayheadDrag` on touch-DOWN. It is
    /// still a tap when the finger did not travel.
    @Test func forcedPlayheadMovementModeStillRecognizesAStationaryTap() {
        // Stationary lift inside the dialog: a tap.
        #expect(
            TimelineTrackpadGesturePolicy.recognizesTapWhilePlayheadMovementForced(
                forcesPlayheadMovementMode: true,
                presentationClaimsTaps: true,
                travelDistanceSquared: 0
            )
        )
        // The shipped `.singleFingerPending` radius, unchanged: 6 pt.
        #expect(TimelineTrackpadGesturePolicy.singleFingerTapMaximumTravel == 6)
        #expect(
            TimelineTrackpadGesturePolicy.recognizesTapWhilePlayheadMovementForced(
                forcesPlayheadMovementMode: true,
                presentationClaimsTaps: true,
                travelDistanceSquared: 35
            )
        )
        // A travelled finger is a scrub, not a tap — at the radius and beyond.
        #expect(
            !TimelineTrackpadGesturePolicy.recognizesTapWhilePlayheadMovementForced(
                forcesPlayheadMovementMode: true,
                presentationClaimsTaps: true,
                travelDistanceSquared: 36
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.recognizesTapWhilePlayheadMovementForced(
                forcesPlayheadMovementMode: true,
                presentationClaimsTaps: true,
                travelDistanceSquared: 400
            )
        )
        // No presentation claims the pad's taps -> the plain force-lock keeps
        // its shipped tap-free behavior.
        #expect(
            !TimelineTrackpadGesturePolicy.recognizesTapWhilePlayheadMovementForced(
                forcesPlayheadMovementMode: true,
                presentationClaimsTaps: false,
                travelDistanceSquared: 0
            )
        )
        // Not forced -> the shipped `.singleFingerPending` path owns the answer;
        // this predicate must never claim it.
        #expect(
            !TimelineTrackpadGesturePolicy.recognizesTapWhilePlayheadMovementForced(
                forcesPlayheadMovementMode: false,
                presentationClaimsTaps: true,
                travelDistanceSquared: 0
            )
        )
    }

    /// Owner (build 39, device): in 자막 분할 모드 a handle drag → release sometimes
    /// CANCELLED the dialog ("갑자기 잘 됨" when the taps happened to land close
    /// together). The claiming presentation gets its own, wider tap window; no
    /// other surface may move.
    @Test func splitTapWindowIsWiderThanTheShippedOneAndScopedToTheClaimingPresentation() {
        #expect(TimelineTrackpadGesturePolicy.presentationTapDecisionInterval == 0.60)
        #expect(
            TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
                presentationClaimsTaps: true
            ) == TimelineTrackpadGesturePolicy.presentationTapDecisionInterval
        )
        // The global window every other surface reads is untouched: Marker &
        // Memo, 프레임 이동 and the two-finger timing tap keep 0.35 s.
        #expect(TimelineTrackpadGesturePolicy.doubleTapInterval == 0.35)
        #expect(
            TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
                presentationClaimsTaps: false
            ) == TimelineTrackpadGesturePolicy.doubleTapInterval
        )
        #expect(
            TimelineTrackpadGesturePolicy.presentationTapDecisionInterval
                > TimelineTrackpadGesturePolicy.doubleTapInterval
        )

        // A double tap the shipped window would have split apart — the device
        // session's confirms landed 112-130 ms apart, so 450 ms is a human
        // slow pair, not a decision to discard the work.
        let slowPairInterval: TimeInterval = 0.45
        #expect(slowPairInterval > TimelineTrackpadGesturePolicy.doubleTapInterval)
        #expect(
            slowPairInterval <= TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
                presentationClaimsTaps: true
            )
        )
        // Beyond the widened window the pair is two separate taps again.
        #expect(
            0.61 > TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
                presentationClaimsTaps: true
            )
        )
    }

    /// Device evidence (build 39): the cancels came from 740 ms and 1 457 ms
    /// contacts that happened to end back inside the 6 pt tap radius — a handle
    /// drag that returned near its start. Real taps in the same session lasted
    /// 36-81 ms.
    @Test func aHeldContactInsideTheClaimingPresentationIsAScrubNotATap() {
        #expect(TimelineTrackpadGesturePolicy.presentationTapMaximumContactDuration == 0.50)
        for heldDuration in [0.501, 0.740, 1.457, 3.246] {
            #expect(
                TimelineTrackpadGesturePolicy.presentationTapDecision(
                    presentationClaimsTaps: true,
                    contactDuration: heldDuration,
                    secondsSinceScrubEnded: nil
                ) == .notATap
            )
        }
        for tapDuration in [0.0, 0.036, 0.081, 0.5] {
            #expect(
                TimelineTrackpadGesturePolicy.presentationTapDecision(
                    presentationClaimsTaps: true,
                    contactDuration: tapDuration,
                    secondsSinceScrubEnded: nil
                ) == .tapAction
            )
        }
        // No presentation claims the pad's taps -> the shipped answer, whatever
        // the contact lasted.
        #expect(
            TimelineTrackpadGesturePolicy.presentationTapDecision(
                presentationClaimsTaps: false,
                contactDuration: 1.457,
                secondsSinceScrubEnded: nil
            ) == .tapAction
        )
    }

    /// Defense for the same report: the device log shows a 3.2 s handle drag,
    /// then a 59 ms tap 174 ms later, then 취소. A brush that soon after an
    /// adjustment must not discard it — but it must still be able to complete
    /// 확인.
    @Test func aTapLandingRightAfterAHandleScrubKeepsTheAdjustment() {
        #expect(TimelineTrackpadGesturePolicy.presentationTapPostScrubCancelGrace == 0.75)
        for graceInterval in [0.0, 0.174, 0.559, 0.75] {
            #expect(
                TimelineTrackpadGesturePolicy.presentationTapDecision(
                    presentationClaimsTaps: true,
                    contactDuration: 0.059,
                    secondsSinceScrubEnded: graceInterval
                ) == .doubleTapCandidateOnly
            )
        }
        // Past the grace a lone tap is a deliberate 취소 again.
        #expect(
            TimelineTrackpadGesturePolicy.presentationTapDecision(
                presentationClaimsTaps: true,
                contactDuration: 0.059,
                secondsSinceScrubEnded: 0.751
            ) == .tapAction
        )
        // Never scrubbed in this dialog -> nothing to protect.
        #expect(
            TimelineTrackpadGesturePolicy.presentationTapDecision(
                presentationClaimsTaps: true,
                contactDuration: 0.059,
                secondsSinceScrubEnded: nil
            ) == .tapAction
        )
        // The grace is presentation-scoped like the window.
        #expect(
            TimelineTrackpadGesturePolicy.presentationTapDecision(
                presentationClaimsTaps: false,
                contactDuration: 0.059,
                secondsSinceScrubEnded: 0.1
            ) == .tapAction
        )
        // A held contact is not rescued by the grace: it is still no tap, so it
        // arms nothing either.
        #expect(
            TimelineTrackpadGesturePolicy.presentationTapDecision(
                presentationClaimsTaps: true,
                contactDuration: 1.457,
                secondsSinceScrubEnded: 0.2
            ) == .notATap
        )
    }

    /// The tap timing the pad publishes is what the device row must carry, and
    /// an unmeasured interval stays unmeasured instead of becoming a fake 0.
    @Test func tapTimingCarriesTheMeasuredIntervalsOrNothing() {
        let measured = TimelineTrackpadTapTiming(
            secondsSincePreviousTap: 0.13,
            secondsSinceScrubEnded: 0.174,
            decisionWindow: TimelineTrackpadGesturePolicy.presentationTapDecisionInterval
        )
        #expect(measured.secondsSincePreviousTap == 0.13)
        #expect(measured.secondsSinceScrubEnded == 0.174)
        #expect(measured.decisionWindow == 0.60)
        #expect(TimelineTrackpadTapTiming.notObserved.secondsSincePreviousTap == nil)
        #expect(TimelineTrackpadTapTiming.notObserved.secondsSinceScrubEnded == nil)
        #expect(
            TimelineTrackpadTapTiming.notObserved.decisionWindow
                == TimelineTrackpadGesturePolicy.doubleTapInterval
        )
    }

    /// The touch surface must ASK that predicate from the one mode the forced
    /// lock produces, and must keep the two shipped cases measured against the
    /// same radius.
    @Test func touchSurfaceClassifiesForcedModeLiftsThroughThePolicy() throws {
        let source = try Self.sourceFile("Taption/UI/Release/TimelineTrackpadTouchSurface.swift")
        let classifier = try Self.sourceSlice(
            source,
            from: "private func updateSingleTapCandidateIfNeeded(candidateOnly: Bool = false) {",
            to: "private func cancelPendingSingleTapCandidate"
        )
        #expect(classifier.contains("case .singleFingerPlayheadDrag:"))
        #expect(
            classifier.contains(
                "TimelineTrackpadGesturePolicy.recognizesTapWhilePlayheadMovementForced("
            )
        )
        #expect(classifier.contains("forcesPlayheadMovementMode: forcesPlayheadMovementMode"))
        #expect(
            classifier.contains(
                "presentationClaimsTaps: recognizesTapsWhilePlayheadMovementForced"
            )
        )
        // One radius for every one-finger tap decision — no re-invented literal.
        #expect(
            classifier.contains(
                "TimelineTrackpadGesturePolicy.singleFingerTapMaximumTravel"
            )
        )
        #expect(!classifier.contains("< 36"))

        // Owner (build 39): the held-contact and post-scrub answers come from
        // the policy, and the debounce waits the presentation's own window
        // instead of the global double-tap interval.
        #expect(classifier.contains("TimelineTrackpadGesturePolicy.presentationTapDecision("))
        #expect(
            classifier.contains(
                "presentationClaimsTaps: recognizesTapsWhilePlayheadMovementForced"
            )
        )
        #expect(classifier.contains("guard decision != .notATap else {"))
        #expect(classifier.contains("noteHandleScrubEnded(at: now)"))
        #expect(
            classifier.contains(
                "TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval("
            )
        )
        #expect(classifier.contains("deadline: .now() + decisionWindow"))
        #expect(!classifier.contains("deadline: .now() + Self.doubleTapInterval"))
        // The candidate still expires on schedule — only the ACTION is withheld
        // — so a much later tap can never latch 확인.
        try Self.expect(
            "self.tapSequenceState.consumeSingleTapCandidate(token: token) != nil",
            before: "guard deliversTapAction else { return }",
            in: classifier
        )
        try Self.expect(
            "guard deliversTapAction else { return }",
            before: "self.onSingleTap(location, timing)",
            in: classifier
        )

        // The second touch-DOWN is classified before any mode is begun. UIKit
        // may cancel the first short contact while waiting for that second
        // touch, so shipping code retains it as a candidate only and never as
        // a completed single-tap action.
        let doubleTap = try Self.sourceSlice(
            source,
            from: "private func handlePossibleDoubleTap(",
            to: "/// Horizontal updates while the second tap remains held."
        )
        #expect(doubleTap.contains("tapSequenceState.consumePendingDoubleTap("))
        #expect(doubleTap.contains("pendingSingleTapWorkItem?.cancel()"))
        // The acceptance test reads the SAME window the candidate was scheduled
        // with; a narrower literal here would eat the widened 확인.
        #expect(
            doubleTap.contains(
                "TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval("
            )
        )
        #expect(doubleTap.contains("decisionWindow: decisionWindow"))
        #expect(source.contains("TAPTION_XCUI_TRACKPAD_DOUBLE_TAP_INTERVAL"))
        #expect(!source.contains("TAPTION_XCUI_TRACKPAD_CANCELLED_TAP_AS_ENDED"))
        #expect(source.contains("value >= shipped"))
        #expect(source.contains("value <= 1"))
        #expect(source.contains(
            "phase: \"cancelled\",\n            recognizesTap: false"
        ))
        #expect(source.contains(
            "let candidateOnly = !recognizesTapsWhilePlayheadMovementForced"
        ))
        #expect(source.contains(
            "updateSingleTapCandidateIfNeeded(candidateOnly: candidateOnly)"
        ))
        #expect(source.contains("completedDoubleTapRecognizer.state == .possible"))
        #expect(source.contains("UIApplication.shared.applicationState == .active"))
        #expect(source.contains(
            "let deliversTapAction = !candidateOnly && decision == .tapAction"
        ))
    }

    private static func occurrences(of needle: String, in source: String) -> Int {
        source.components(separatedBy: needle).count - 1
    }

    private static func sourceFile(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static func sourceSlice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }

    private static func expect(
        _ earlier: String,
        before later: String,
        in source: String
    ) throws {
        let earlierRange = try #require(source.range(of: earlier))
        let laterRange = try #require(source.range(of: later))
        #expect(earlierRange.lowerBound < laterRange.lowerBound)
    }
}
