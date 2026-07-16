import Foundation

/// Phase 3 (A4): pure placement mutations for the drag-and-drop palette. Kept
/// separate from the view so the insert / move / remove rules are unit-testable.
/// Every operation preserves the catalog's invariants — a button is placed at
/// most once, and the rail never exceeds `placementSlotCount` slots.
nonisolated enum SpecialButtonPlacementEditor {
    /// Places `button` at `slotIndex`, first removing any existing occurrence
    /// (so a drag also reorders), then clamping the index into range. Trailing
    /// overflow beyond the slot budget is dropped.
    nonisolated static func placing(
        _ button: SpecialButtonCatalog,
        at slotIndex: Int,
        in placements: [SpecialButtonCatalog]
    ) -> [SpecialButtonCatalog] {
        var result = placements.filter { $0 != button }
        let index = max(0, min(slotIndex, result.count))
        result.insert(button, at: index)
        return Array(result.prefix(SpecialButtonCatalog.placementSlotCount))
    }

    /// Appends `button` to the first free slot; no-op when already placed or the
    /// rail is full.
    nonisolated static func appending(
        _ button: SpecialButtonCatalog,
        to placements: [SpecialButtonCatalog]
    ) -> [SpecialButtonCatalog] {
        guard !placements.contains(button) else { return placements }
        guard placements.count < SpecialButtonCatalog.placementSlotCount else { return placements }
        return placements + [button]
    }

    /// Removes `button` from the rail (no-op when absent).
    nonisolated static func removing(
        _ button: SpecialButtonCatalog,
        from placements: [SpecialButtonCatalog]
    ) -> [SpecialButtonCatalog] {
        placements.filter { $0 != button }
    }

    /// Catalog entries not yet placed, in catalog order — the palette's
    /// "available" section.
    nonisolated static func available(
        given placements: [SpecialButtonCatalog]
    ) -> [SpecialButtonCatalog] {
        let placed = Set(placements)
        return SpecialButtonCatalog.catalogOrder.filter { !placed.contains($0) }
    }
}
