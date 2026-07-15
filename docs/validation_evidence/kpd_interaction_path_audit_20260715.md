# KPD interaction-path (drag / move) per-tick audit — 2026-07-15

Owner-directed audit of the editing-interaction gesture paths (the next cost
tier after the cold rebuild — Dex device A/B measured boundary length `4.797`,
subtitle drag `4.960`, edit-mode drag `4.979`, edit-mode boundary `5.037 ms`,
all under the `8.33 ms` budget). Goal: remove per-tick O(n)/allocation waste
from the live drag loop, device-free, behavior-preserving.

## Dex migration result

- The two code changes and both KPD evidence documents are now migrated to
  canonical `main`; merge scaffolding was intentionally excluded.
- Focused boundary/move tests passed `168/168`, generic Debug/Release passed, and
  connected-iPad `01.02.48 (280)` stayed within the 120-Hz frame budget.
- Candidate triangle p95 was boundary `5.412 ms`, whole move `5.210 ms`,
  edit-mode move `5.217 ms`, edit-mode boundary `5.425 ms`. These remain safe but
  are higher than the historical `01.02.41` values. Because the samples span many
  intervening commits and different preceding device load, they prove no behavior
  regression or budget failure but do not prove the expected micro-gain.
- Accepted device session: `2F6FBC29-92F8-430A-80AC-A9A89E6B5A8D`. The separate
  move cursor-constraint session cache below remains unimplemented.

## Landed on `kpd/consolidated-20260715` (build-unverified; Dex build-gates + device A/B)

1. **`29dc87495` — snap-candidate cut count memoized off the boundary-drag tick.**
   The boundary-drag summary reads the `cut_`-kind candidate count every tick
   (`recordSnapCandidateCacheReused`, always-on during a drag), and did so via
   `cache.candidates.filter { $0.kind.hasPrefix("cut_") }.count` — an O(n) scan +
   heap array allocation per tick over the full candidate set (~2N for N
   subtitles). The snap-candidate cache is a per-drag-session snapshot whose
   candidates never change, so the count is constant. Memoized once at cache
   build (`SubtitleBoundarySnapCandidateCache.init`); a parity test asserts it
   equals the former filter expression.

2. **`0f9156e04` — move-preview diagnostic fields deferred past the dedup gate.**
   `updateSegmentMove` built its diagnostic field dictionary every tick, but the
   log it feeds is signature-deduplicated. `segmentMoveFields` runs 3× O(n) over
   the full source (`first(where:)` + two `filter{}.count`) + allocations + three
   merges. Moved the whole construction inside the signature-change guard, so a
   paused / micro-moving finger pays nothing per tick. Behavior-preserving (log
   payload, event name, firing condition, and return value all identical).

## Verified already-optimal (no action)

- **Boundary-drag preview log** (`updateBoundaryDrag`, `SubtitleFrameTrackGesture
  Manager+Drag.swift:361-395`) already builds `baseBoundaryDragFields` *inside*
  the `lastBoundaryDragDiagnosticSignature` dedup guard — the same deferral this
  audit applied to the move path. No change needed.
- **Snap-candidate cache** (`resolvedBoundaryDragSnapCandidateCache`) is a proper
  per-session snapshot: built once, reused per tick, cleared at drag begin/end.
- **`logBoundaryDragDecision`** runs only on the paired-boundary-detached
  rejection branch (`:126`) and one other decision branch (`:428`), not the
  common per-tick path.

## Flagged Dex candidate (higher value; needs session-cache wiring; move-snap is device-verified)

**Move cursor-constraint session cache.** During a subtitle move drag,
`constrainedSegmentMoveCursorFrame` and `coveredSegmentMoveRowEndFrame`
(`SubtitleFrameTrackGestureManager+Move.swift:291-387`, reached per tick from
`updateSegmentMove` → `resolveSegmentMove`) recompute **session-invariant**
structures every tick — only the cursor frame changes:
- `constrainedSegmentMoveCursorFrame`: `subtitleBoundaries` = `sourceRows.filter{…}
  .flatMap{…}` (all non-excluded subtitle start/end frames) → O(n) + 2 allocations
  per tick, then a directional `.filter` + `.min(by:)`.
- `coveredSegmentMoveRowEndFrame`: `sourceRows.filter{…}.compactMap{…}.sorted{…}
  .first{…}` → an **O(n log n) sort + allocations per tick**.

Both depend only on `sourceRows` / `sourceFrameRanges` (frozen at move-begin via
`segmentMoveOriginalSubtitles` / `segmentMoveContext`) / `segmentID` / `totalFrames`
/ `includingGapRows` — none of which change during the drag. They should be
precomputed once at move-begin (extend the existing `segmentMoveContext`) into:
- `subtitleBoundaries: [Int]` (sorted; nearest-by-cursor via binary search),
- sorted `[SubtitleBoundaryFrameRange]` for gap-inclusive and gap-exclusive,
and read per tick, turning the per-tick cost from O(n log n) to O(log n).

Why this is a Dex design item, not a KPD build-unverified land:
- **Move-snap correctness is visual + device-confirmable**: a stale/mis-scoped
  cache makes the dragged subtitle snap to the wrong boundary — only catchable by
  dragging on-device. The pure precompute-vs-recompute equivalence is unit-testable
  (parity over random cursors), but the cache lifecycle lives in the stateful
  gesture manager.
- **Wider**: threads a new cached structure through `resolveSegmentMove` →
  `constrainedSegmentMoveCursorFrame` / `coveredSegmentMoveRowEndFrame` and the
  begin/finish lifecycle.
- Path is already under the `8.33 ms` budget, so this is a smoothness margin, not
  a correctness fix. Recommend Dex batch it with the two landed micro-opts for one
  device A/B rather than a standalone pass.
