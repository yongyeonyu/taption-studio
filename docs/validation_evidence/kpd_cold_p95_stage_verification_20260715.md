# KPD cold-p95 stage-owner verification sweep — 2026-07-15

Device-free verification of every remaining cold-rebuild (`timelineDerivedState()`)
stage owner, using consumer analysis + allocation reasoning (NOT Mac timing —
overlap/snapshot measure `~0.06 ms` on Mac but `~1.1 ms` on device, an ~18×
allocation-bound gap, so Mac microbenchmarks cannot predict the device cost).

Baseline: Dex `01.02.43 (275)` cold p95 `9.542 ms` (target `8.33`, **OPEN**).
Stage owners: rows `2.538`, timeline frame index `2.493`, displayed frame index
`1.265`, overlap `1.122`, subtitle index snapshot `1.101 ms`.

## Verdicts

| Stage | Verdict | Basis |
|---|---|---|
| snapshot `exportCueIndexByID` | **LANDED (`40d7def7e`)** | Zero readers — `SRTFormatter` recomputes its own cue map at export; the cached dict was dead. Removed the ~1000-entry build from every cold pass. Twin of `964c9141a`. |
| overlap detection `1.122` | **rejected — already optimal** | Cold caller (`ContentViewModel.swift:1476-1480`) threads `alreadyCorrectedForQuantization: true` + `assumeSortedByStartTime`, so no redundant quantization copy or re-sort. Residual = necessary `realSegments` filter alloc + O(n) sweep; `sameStartConflicts` dict stays empty when no same-start groups exist. No safe device-free lever. |
| timeline / displayed frame index `2.493`/`1.265` | **rejected — segment embed is required; restructure is a flagged Dex candidate (below)** | `FrameClockSegmentIndex.Entry.segment` is genuinely consumed: playback reads `activeSegment.text` to display the active subtitle (`ContentViewModel+PlaybackSubtitleSync.swift:32-74`), `segment(id:) -> SubtitleSegment?` (`FrameClockSync.swift:351`) is a public accessor returning the whole value, and diagnostics read `.segment.index/.isGap`. Cannot slim `Entry` to scalars. Dex's own `01.02.42 (274)` offset-map restructure already regressed cold p95 to `10.091 ms` and was removed. |
| rows `2.538` | **Dex-owned** | Dex already removed formatted-String alloc + UUID parsing + reserved capacity (`4.960 → 2.538`). Further reduction needs a row data-model change (SoA), device-verified — Dex scale. |
| `.onChange(of: context.subtitles)` (`SubtitleFrameTrackView.swift:2619`) | **rejected — not a real cost** | Swift `Array.==` has a buffer-identity fast path: O(1) when the COW backing is unchanged, O(n) only when subtitles actually changed (i.e. exactly when the refresh is wanted). Not a hidden per-frame O(n). |

## Conclusion: the cold-rebuild is at its device-free floor

Every pure-compute stage is either already minimal, or dominated by ARC/allocation
of data the design genuinely requires (segments embedded in the frame index; rows
built as `SubtitleSegment`s). The `9.542 → 8.33 ms` gap is inherent device
allocation cost, not algorithmic slack. Closing it needs one of:
- **Dex device profile** (Instruments Allocations / Time Profiler) to find
  non-obvious allocation the source read cannot reveal — the standing cold-p95
  owner; or
- a **wide data-model restructure** whose correctness is device-verify-only.

## Flagged Dex candidate (NOT a KPD land — marginal + risky + device-verified)

**Frame-index shared-segment store.** `Entry` embeds a full `SubtitleSegment`, and
both `entriesByLowerBound` and `entriesByID` hold `Entry` values, so each rebuild
pays ~2N segment retains (COW-shared buffer, but 2N ARC retain/release ops). Storing
segments once in a single `[SubtitleSegment]` and having entries reference by index
would cut that to ~N — an estimated `~0.5–1 ms` device saving across the two frame
index stages.

Why this is a Dex design item, not a KPD build-unverified commit:
- **Correctness is device-verified**: the active-subtitle text shown during playback
  resolves through `Entry.segment`; a mis-indexed store silently shows the wrong
  caption — only confirmable by watching playback on-device.
- **Wide + intricate**: `sourceOrder` is the *input* order, but `entriesByLowerBound`
  is sorted by `(lowerBound, segmentIndex, sourceOrder)` and the splice paths
  reassign positions (`rebuildingTail` sets `sourceOrder = entries.count`), so entry→
  segment is not a stable array index. A shared store must be threaded consistently
  through all four constructors: `replacingContiguousEntries` (`:187`), `rebuildingTail`
  (`:243-268`, which also mints fresh segments), `replacingText` (`:308`, mints via
  `updatingText`), and `replacingSegment` (`:330`), plus the `entriesByID` lookup and
  the `projection` API.
- **Prior regression**: Dex already restructured this index once (offset-map, `274`)
  and it regressed. Risk/reward here is marginal.

Recommendation: **park unless the Dex device profile shows the frame-index stages are
the dominant remaining allocation source.** If pursued, Dex implements + device-verifies
with the existing D1 splice-equivalence harness and a playback active-text on-device check.

## KPD next-direction note

KPD's device-free lane has largely exhausted the timeline cold/interaction hot path
(Dex owns the render surface; the residual is device ARC). Higher-yield KPD lands now
live on **pure-logic surfaces** that are testable device-free and safe to commit:
export policy/settings, SRT/FCPXML/VTT formatters, the Subtitle Learning engine.
Timeline hot-path changes should be handed to Dex as design docs (this file + the
god-object STEP 1 doc), not landed build-unverified.
