import Foundation

/// Diagnostic only (BUG-006, PLHPRB1126): detects when the playback
/// content-window refresh that `TimelineViewportCanvas` defers with
/// `DispatchQueue.main.async` lands after a synchronous committed-frame write
/// scheduled later. It never changes what is written.
///
/// A reference type on purpose: bumping the counter must not invalidate the
/// SwiftUI body the way a `@State` value would.
@MainActor
final class TimelineDeferredPlayheadWriteProbe {
    private(set) var committedWriteGeneration = 0
    private(set) var reorderedWriteCount = 0

    /// Call at every synchronous write of the committed frame
    /// (`onChange(of: videoState.currentFrame)`, `onAppear`).
    func noteCommittedWrite() {
        committedWriteGeneration &+= 1
    }

    /// The token a deferred write captures when it is scheduled.
    var token: Int { committedWriteGeneration }

    /// True when a committed write happened between scheduling and running,
    /// so the deferred value overwrites a newer frame.
    func isReordered(scheduledToken: Int, deferredFrame: Int, currentLocalFrame: Double) -> Bool {
        guard scheduledToken != committedWriteGeneration,
              Double(deferredFrame) != currentLocalFrame else { return false }
        reorderedWriteCount += 1
        return true
    }
}
