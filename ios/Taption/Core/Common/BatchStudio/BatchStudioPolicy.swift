import Foundation

/// Why a `start` / `Start All` request was refused. Surfaced so the UI can tell
/// the owner exactly what to fix (plug in, check some items, …).
enum BatchStudioStartBlockReason: Equatable, Sendable {
    /// 시작=전원연결 필수 — the device must be charging to begin a run.
    case powerNotConnected
    /// No checked, runnable items.
    case noRunnableItems
    /// A run is already in progress.
    case alreadyRunning
    /// No folder has been opened yet.
    case noFolder
}

/// Why an in-progress run stopped or paused after finishing the current item.
enum BatchStudioStopReason: Equatable, Sendable {
    /// Every runnable item finished.
    case completedAll
    /// 배터리≤30% — ran down on battery after the charger was removed mid-run.
    case lowBattery
    /// 백그라운드 진입 — app backgrounded; the queue finishes the current item
    /// then pauses (resumable), it does not abandon it.
    case enteredBackground
    /// The owner cancelled.
    case cancelled

    /// A pause is resumable; a stop is terminal for this run.
    var isResumablePause: Bool {
        self == .enteredBackground
    }
}

/// Pure decision functions for the Batch Studio run policy. Static and
/// value-only so they are trivially unit-testable without a device, a battery,
/// or the app lifecycle.
enum BatchStudioPolicy {
    /// Owner rule: stop after the current item once battery falls to 30% or
    /// below. Expressed as a fraction to match `UIDevice.batteryLevel` (0...1).
    static let lowBatteryStopThreshold = 0.30

    /// Decides whether a run may start. `nil` means "go".
    ///
    /// - Parameters:
    ///   - isPowerConnected: charging / plugged-in (`UIDevice.batteryState`).
    ///   - hasFolder: a security-scoped folder has been opened.
    ///   - runnableItemCount: checked, not-yet-done items.
    ///   - isRunning: a run is already active.
    static func startBlockReason(
        isPowerConnected: Bool,
        hasFolder: Bool,
        runnableItemCount: Int,
        isRunning: Bool
    ) -> BatchStudioStartBlockReason? {
        if isRunning { return .alreadyRunning }
        if !hasFolder { return .noFolder }
        if runnableItemCount == 0 { return .noRunnableItems }
        if !isPowerConnected { return .powerNotConnected }
        return nil
    }

    /// Decides whether the queue should stop/pause *after the current item
    /// finishes*. Called at each item boundary. `nil` means "continue".
    ///
    /// Precedence: an explicit cancel wins, then a background pause (resumable),
    /// then the low-battery safety stop. Backgrounding is checked before battery
    /// so a backgrounded-and-low device pauses (resumable) rather than hard-stops.
    ///
    /// Low-battery only triggers `!isPowerConnected`: while charging the queue
    /// keeps running per the keep-awake policy, so starting a plugged-in run at,
    /// say, 25% does not immediately halt after item one. The stop fires when the
    /// charger is pulled mid-run and the battery is at/under the threshold.
    static func stopReasonAfterCurrentItem(
        isCancelled: Bool,
        hasEnteredBackground: Bool,
        isPowerConnected: Bool,
        batteryLevel: Double
    ) -> BatchStudioStopReason? {
        if isCancelled { return .cancelled }
        if hasEnteredBackground { return .enteredBackground }
        if !isPowerConnected,
           batteryLevel >= 0,
           batteryLevel <= lowBatteryStopThreshold {
            return .lowBattery
        }
        return nil
    }

    /// Keep-awake (`isIdleTimerDisabled`) should be held only while a run is
    /// actually active, and released the moment it stops/pauses.
    static func shouldKeepAwake(isRunning: Bool) -> Bool {
        isRunning
    }
}
