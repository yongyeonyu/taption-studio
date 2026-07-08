import Foundation

/// Pure, device-free core for edit-mode per-segment selection/edit invalidation.
///
/// Research (WWDC25 306, verified in the edit-mode deep-research): when each
/// segment view reads a shared selection collection — e.g. `selectedIDs.contains(id)`
/// or a `firstIndex` lookup — the `@Observable` macro creates a dependency on the
/// *whole* collection for every view, so changing one selection re-runs all 300+
/// segment bodies. That whole-collection invalidation is a primary driver of the
/// edit-mode entry lag (and, by occupying the main thread, the keyboard delay).
///
/// The fix is a per-item model whose `isSelected` / `isEditing` only the owning
/// segment reads, so a selection or edit change invalidates only the affected
/// segments. This type computes exactly which segment IDs change between two
/// interaction states — the minimal set of per-item models the wiring must update
/// — so the isolation property can be unit-tested without a device. The SwiftUI
/// wiring (per-item `@Observable` models, Dex lane) mutates precisely this set.
nonisolated enum SegmentInteractionInvalidation {
    /// The interaction state that drives per-segment `isSelected` / `isEditing`.
    nonisolated struct State: Equatable, Sendable {
        let selected: Set<UUID>
        let editing: UUID?

        nonisolated init(selected: Set<UUID> = [], editing: UUID? = nil) {
            self.selected = selected
            self.editing = editing
        }
    }

    /// Segment IDs whose `(isSelected | isEditing)` differs between `old` and
    /// `new`. These are the only per-item models that must update; every other
    /// segment's body must stay stable. A selection toggle touches the symmetric
    /// difference of the selected sets; an editing change touches the previously
    /// and newly edited segments.
    nonisolated static func changedSegmentIDs(from old: State, to new: State) -> Set<UUID> {
        var changed = old.selected.symmetricDifference(new.selected)
        if old.editing != new.editing {
            if let previous = old.editing {
                changed.insert(previous)
            }
            if let current = new.editing {
                changed.insert(current)
            }
        }
        return changed
    }

    /// True when the transition invalidates at most `limit` segments — the
    /// isolation property the per-item model must preserve so large (300+
    /// segment) timelines do not re-evaluate every body on a single change.
    nonisolated static func isIsolated(from old: State, to new: State, within limit: Int) -> Bool {
        changedSegmentIDs(from: old, to: new).count <= limit
    }
}
