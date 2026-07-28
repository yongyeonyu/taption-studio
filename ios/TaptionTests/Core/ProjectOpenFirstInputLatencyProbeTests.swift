import XCTest
@testable import Taption

/// Pins the `project_open_to_first_pan_callback_ms` contract (660): the app
/// itself must own the "project open -> first product pan callback" number, it
/// must be reported exactly once, and it must never be restated by a later drag.
final class ProjectOpenFirstInputLatencyProbeTests: XCTestCase {

    func testReportsOneWindowMeasuredFromProjectOpenComplete() {
        var state = ProjectOpenFirstInputLatencyState()
        state.markProjectOpenComplete(now: 100)
        state.recordTouchDown(now: 100.25)
        state.recordFirstPanCallback(now: 100.4)

        let observation = state.consumeForSummary()
        XCTAssertEqual(observation.source, .firstDragAfterProjectOpen)
        XCTAssertEqual(observation.touchDownMilliseconds, 250, accuracy: 0.001)
        XCTAssertEqual(observation.panCallbackMilliseconds, 400, accuracy: 0.001)
    }

    func testASecondDragNeverRestatesAConsumedWindow() {
        var state = ProjectOpenFirstInputLatencyState()
        state.markProjectOpenComplete(now: 10)
        state.recordTouchDown(now: 11)
        state.recordFirstPanCallback(now: 11.5)
        _ = state.consumeForSummary()

        state.recordTouchDown(now: 30)
        state.recordFirstPanCallback(now: 30.1)
        let second = state.consumeForSummary()

        XCTAssertEqual(second.source, .alreadyReported)
        XCTAssertEqual(second.panCallbackMilliseconds, -1)
        XCTAssertEqual(second.touchDownMilliseconds, -1)
    }

    func testOnlyTheFirstPanCallbackOfTheWindowCounts() {
        var state = ProjectOpenFirstInputLatencyState()
        state.markProjectOpenComplete(now: 0)
        state.recordTouchDown(now: 1)
        state.recordTouchDown(now: 2)
        state.recordFirstPanCallback(now: 1.2)
        state.recordFirstPanCallback(now: 5)

        let observation = state.consumeForSummary()
        XCTAssertEqual(observation.touchDownMilliseconds, 1_000, accuracy: 0.001)
        XCTAssertEqual(observation.panCallbackMilliseconds, 1_200, accuracy: 0.001)
    }

    func testAGestureWithoutAPanCallbackLeavesTheWindowArmed() {
        var state = ProjectOpenFirstInputLatencyState()
        state.markProjectOpenComplete(now: 0)
        state.recordTouchDown(now: 0.5)

        let tapObservation = state.consumeForSummary()
        XCTAssertEqual(tapObservation.source, .noPanCallbackInSequence)
        XCTAssertEqual(tapObservation.panCallbackMilliseconds, -1)

        // The real first drag still reports the window.
        state.recordTouchDown(now: 2)
        state.recordFirstPanCallback(now: 2.1)
        let dragObservation = state.consumeForSummary()
        XCTAssertEqual(dragObservation.source, .firstDragAfterProjectOpen)
        XCTAssertEqual(dragObservation.touchDownMilliseconds, 2_000, accuracy: 0.001)
        XCTAssertEqual(dragObservation.panCallbackMilliseconds, 2_100, accuracy: 0.001)
    }

    func testWithoutAProjectOpenTheProbeReportsNoReference() {
        var state = ProjectOpenFirstInputLatencyState()
        state.recordTouchDown(now: 1)
        state.recordFirstPanCallback(now: 1.1)

        let observation = state.consumeForSummary()
        XCTAssertEqual(observation.source, .noProjectOpenReference)
        XCTAssertEqual(observation.panCallbackMilliseconds, -1)
    }

    func testReopeningAProjectRearmsTheWindow() {
        var state = ProjectOpenFirstInputLatencyState()
        state.markProjectOpenComplete(now: 0)
        state.recordTouchDown(now: 0.1)
        state.recordFirstPanCallback(now: 0.2)
        _ = state.consumeForSummary()

        state.markProjectOpenComplete(now: 50)
        state.recordTouchDown(now: 50.05)
        state.recordFirstPanCallback(now: 50.3)
        let observation = state.consumeForSummary()

        XCTAssertEqual(observation.source, .firstDragAfterProjectOpen)
        XCTAssertEqual(observation.panCallbackMilliseconds, 300, accuracy: 0.001)
    }

    func testSharedProbeEmitsTheContractFieldsExactlyOnce() {
        let probe = ProjectOpenFirstInputLatencyProbe()
        probe.markProjectOpenComplete(now: 1_000)
        probe.recordTouchDown(now: 1_000.2)
        probe.recordFirstPanCallback(now: 1_000.5)

        let first = probe.summaryFields()
        XCTAssertEqual(
            first["project_open_first_input_source"],
            .string("first_drag_after_project_open")
        )
        XCTAssertEqual(first["project_open_to_first_pan_callback_ms"], .double(500))
        XCTAssertEqual(first["project_open_to_first_touch_down_ms"], .double(200))

        let second = probe.summaryFields()
        XCTAssertEqual(
            second["project_open_first_input_source"],
            .string("already_reported")
        )
        XCTAssertEqual(second["project_open_to_first_pan_callback_ms"], .double(-1))
    }
}
