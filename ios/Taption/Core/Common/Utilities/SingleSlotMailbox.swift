import Foundation
import os

/// A lock-guarded single-slot mailbox that hands the *latest* value from a
/// producer to a consumer with no per-delivery heap allocation and no actor hop.
///
/// Motivation (perf-technique research B1/J5): the reactive-body re-eval audit
/// flagged a per-tick `Task { @MainActor in … }` on the playback time-observer
/// path — each vsync allocates a heap task and hops the executor. When only the
/// newest value matters for the next display frame, a single-slot mailbox removes
/// both costs: the producer (AVPlayer's background time observer / a decode task)
/// `post`s the latest transport/playhead value into the one slot, overwriting any
/// value the consumer hasn't taken yet, and the `CADisplayLink` consumer
/// `takeLatest()`s it once per vsync.
///
/// Backed by `OSAllocatedUnfairLock` (iOS 16+; this target is iOS 18) whose
/// critical section is a couple of instructions — the research's recommended
/// primitive for hot *synchronous* hand-offs where an actor `await` would risk
/// missing the frame deadline. Keep the critical section tiny (never call out
/// under the lock) to avoid priority inversion.
nonisolated final class SingleSlotMailbox<Value: Sendable>: Sendable {
    private let slot: OSAllocatedUnfairLock<Value?>

    init(initialValue: Value? = nil) {
        slot = OSAllocatedUnfairLock(initialState: initialValue)
    }

    /// Overwrite the slot with the latest value, dropping any previously-posted
    /// value the consumer has not yet taken (only the newest matters per frame).
    func post(_ value: Value) {
        slot.withLock { $0 = value }
    }

    /// Atomically take and clear the latest value, or `nil` if nothing new has
    /// been posted since the last take.
    func takeLatest() -> Value? {
        slot.withLock { stored in
            let value = stored
            stored = nil
            return value
        }
    }

    /// Read the latest value without clearing it (e.g. a correction/peek read).
    func peek() -> Value? {
        slot.withLock { $0 }
    }

    /// Whether an un-taken value is currently pending.
    var hasPending: Bool {
        slot.withLock { $0 != nil }
    }

    /// Clear the slot without reading.
    func clear() {
        slot.withLock { $0 = nil }
    }
}
