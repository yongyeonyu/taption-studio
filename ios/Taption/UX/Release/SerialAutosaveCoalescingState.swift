import Foundation

/// Owner B3: the serial-coalescing state machine behind the instant durable
/// autosave. Saves must never overlap (a durable FCPXML write in flight while
/// another starts would race the on-disk project), so at most one save runs at
/// a time; any number of save requests that arrive mid-flight collapse into a
/// single pending re-run scheduled once the in-flight save finishes. Kept as a
/// pure value type so the coalescing guarantee is unit-testable without a live
/// save.
nonisolated struct SerialAutosaveCoalescingState: Equatable, Sendable {
    private(set) var isInFlight = false
    private(set) var hasPendingRerun = false

    nonisolated enum RequestOutcome: Equatable, Sendable {
        /// No save is in flight — start one now.
        case run
        /// A save is already running — coalesced into the single pending re-run.
        case coalesceIntoPending
    }

    nonisolated init() {}

    /// A save was requested. Returns whether to start it now or coalesce it into
    /// the pending re-run behind the in-flight save.
    nonisolated mutating func requestSave() -> RequestOutcome {
        guard !isInFlight else {
            hasPendingRerun = true
            return .coalesceIntoPending
        }
        isInFlight = true
        return .run
    }

    /// The in-flight save finished. Returns `true` when a re-run should be
    /// scheduled (edits arrived during the save), consuming the pending flag.
    nonisolated mutating func finishSave() -> Bool {
        isInFlight = false
        guard hasPendingRerun else { return false }
        hasPendingRerun = false
        return true
    }
}
