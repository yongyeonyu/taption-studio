import Foundation
import QuartzCore

/// Pure accumulator for "how long after a project opened did the product first
/// answer a real pan callback".
///
/// Background (660): `testPhysicalHowToFilterProjectOpenAndImmediateTimelineDrag`
/// measured 6413 ms for the XCUI drag *action*, which mixes harness-side
/// accessibility snapshots with app-side responsiveness. The app never emitted
/// its own number for the same contract, so the failure could not be attributed
/// to product code from the device log alone. This state machine produces that
/// number: project-open completion arms it, the first touch-down and the first
/// pan callback of the next gesture close it, and the drag summary carries both
/// milliseconds exactly once.
nonisolated struct ProjectOpenFirstInputLatencyState: Equatable, Sendable {
    enum Source: String, Equatable, Sendable {
        /// Measured against this session's most recent project open.
        case firstDragAfterProjectOpen = "first_drag_after_project_open"
        /// No project open happened before this gesture (cold editor or a
        /// media import rather than a project open).
        case noProjectOpenReference = "no_project_open_reference"
        /// The window was already reported by an earlier drag summary.
        case alreadyReported = "already_reported"
        /// This gesture never produced a pan callback (tap, pinch, playhead
        /// drag, aborted touch). The window stays armed for the real drag.
        case noPanCallbackInSequence = "no_pan_callback_in_sequence"
    }

    private(set) var openedUptime: CFTimeInterval?
    private(set) var touchDownMilliseconds: Double?
    private(set) var panCallbackMilliseconds: Double?
    private(set) var didReport = false

    /// Arms the window. A second project open re-arms it: the contract is
    /// always "the most recent open".
    mutating func markProjectOpenComplete(now: CFTimeInterval) {
        openedUptime = now
        touchDownMilliseconds = nil
        panCallbackMilliseconds = nil
        didReport = false
    }

    mutating func recordTouchDown(now: CFTimeInterval) {
        guard let openedUptime, !didReport, touchDownMilliseconds == nil else { return }
        touchDownMilliseconds = Self.milliseconds(from: openedUptime, to: now)
    }

    mutating func recordFirstPanCallback(now: CFTimeInterval) {
        guard let openedUptime, !didReport, panCallbackMilliseconds == nil else { return }
        panCallbackMilliseconds = Self.milliseconds(from: openedUptime, to: now)
    }

    /// Reads the window for one drag summary and latches it closed, so a later
    /// drag in the same session cannot restate a stale project-open number.
    mutating func consumeForSummary() -> (
        source: Source,
        touchDownMilliseconds: Double,
        panCallbackMilliseconds: Double
    ) {
        guard openedUptime != nil else {
            return (.noProjectOpenReference, -1, -1)
        }
        guard !didReport else {
            return (.alreadyReported, -1, -1)
        }
        // Only a gesture that actually produced a pan callback closes the
        // window. A tap or an aborted touch leaves it armed for the real
        // first drag instead of consuming the measurement.
        guard let panCallbackMilliseconds else {
            touchDownMilliseconds = nil
            return (.noPanCallbackInSequence, -1, -1)
        }
        didReport = true
        return (
            .firstDragAfterProjectOpen,
            touchDownMilliseconds ?? -1,
            panCallbackMilliseconds
        )
    }

    private static func milliseconds(
        from start: CFTimeInterval,
        to end: CFTimeInterval
    ) -> Double {
        guard start.isFinite, end.isFinite else { return -1 }
        return max(0, (end - start) * 1_000)
    }
}

/// Process-wide holder for `ProjectOpenFirstInputLatencyState`.
///
/// Touched from the main actor only (project-open completion and the UIKit
/// touch surface both run there); the lock exists so a diagnostic read can
/// never trap if a future caller lands off-main.
nonisolated final class ProjectOpenFirstInputLatencyProbe: @unchecked Sendable {
    static let shared = ProjectOpenFirstInputLatencyProbe()

    private let lock = NSLock()
    private var state = ProjectOpenFirstInputLatencyState()

    init() {}

    func markProjectOpenComplete(now: CFTimeInterval = CACurrentMediaTime()) {
        lock.lock()
        state.markProjectOpenComplete(now: now)
        lock.unlock()
    }

    func recordTouchDown(now: CFTimeInterval = CACurrentMediaTime()) {
        lock.lock()
        state.recordTouchDown(now: now)
        lock.unlock()
    }

    func recordFirstPanCallback(now: CFTimeInterval = CACurrentMediaTime()) {
        lock.lock()
        state.recordFirstPanCallback(now: now)
        lock.unlock()
    }

    /// Fields for one `input_touch_trackpad_drag_summary` row.
    func summaryFields() -> [String: AutomationLogValue] {
        lock.lock()
        let observation = state.consumeForSummary()
        lock.unlock()
        return [
            "project_open_to_first_pan_callback_ms":
                .double((observation.panCallbackMilliseconds * 100).rounded() / 100),
            "project_open_to_first_touch_down_ms":
                .double((observation.touchDownMilliseconds * 100).rounded() / 100),
            "project_open_first_input_source": .string(observation.source.rawValue)
        ]
    }

    /// Test seam.
    func resetForTesting() {
        lock.lock()
        state = ProjectOpenFirstInputLatencyState()
        lock.unlock()
    }
}
