# KPD follow-up design proposals (read-only) — 2026-07-15

Off `main` after P0/P1 landed (`306241a80`). **Design only — no source changed,
owner approval required before any implementation.** Both changes are rendering /
interaction-timing sensitive, so correctness is device-confirmable and both are
**Dex-owned to implement + device-verify**. KPD supplies the consumer map, the
minimal-change shape, and the risk boundary.

---

## A. `TimelineViewportCanvas` body-eval cascade (cross-cutting felt lag)

**Observed.** `timelineViewportCanvas` is the top `logReactiveBodyEval` surface in
every instrumented latency case (`TimelineViewportCanvas.swift:1093`). P0 already
cut it (`308/333/336 → 282/293/309` on D1/D2/D3) by removing scrub `videoState`
publishes, which confirms the surface re-evaluates as a function of root
`@Published` churn — not of its own render needing to change.

**Why it re-evaluates.** The canvas is a value `View` constructed by its parents
`SubtitleFrameTrackView` and `WaveformPanelView`, which pass `videoState`
(`TimelineViewportCanvas.swift:889-971`, plain stored property, not observed).
Each time a parent body re-evaluates — which it does on every `ContentViewModel`
`@Published videoState` / `subtitles` emission it observes — it reconstructs
`TimelineViewportCanvas`, re-running its `body`. Structural edits (E5–E9) and
undo/redo still churn `subtitles`, so the cascade persists after P0/P1.

**Proposed direction (Dex).** Narrow the canvas's re-evaluation trigger to a
**leaf observable store** that publishes only the render-relevant slice (viewport
frame window, zoom, the visible render blocks, the live playhead frame) — the same
pattern that converted the waveform-load heartbeat (root invalidation → leaf
store, 116→75 ms). Concretely, audit which inputs to `TimelineViewportCanvas.body`
actually change per interaction vs which are stable:
1. Confirm the parent passes a whole `videoState` where the canvas needs only
   `currentFrame` / `totalFrames` / `fps` — a change to an unrelated `videoState`
   field then forces a re-eval the render did not need.
2. If so, either make `TimelineViewportCanvas` `Equatable` over its true render
   inputs (so SwiftUI short-circuits unchanged reconstructions) **or** feed it a
   dedicated leaf `ObservableObject` that emits only when the render slice changes.
3. The live playhead already flows through `playTimePublisher` (STEP 1); the badge
   layer is publisher-ready. Extend that boundary so the canvas frame does not
   ride root `videoState`.

**Risk / why device-verified.** This changes what forces a timeline redraw. A too-
narrow store drops a legitimate update (stale playhead / missing block / wrong
zoom); the pure narrowing is inspectable but "does the timeline still paint every
real change" is only confirmable on-device. Recommend Dex verify against the same
35-case matrix (Tier-B dropped-interval + body-eval delta) plus a visual scrub /
edit pass. Highest-value item — it is the shared cause of the "Tier-A passes but
frames drop" cases.

---

## B. E9 multi-select move — 33.15 ms Tier-A (largest single exceeder)

**Observed.** E9 whole-selection move is the biggest Tier-A over-budget case
(`33.15 ms` p95 vs `8.33`), ~4× the single-subtitle move.

**Path.** `updateSelectionMove` (per tick,
`SubtitleFrameTrackGestureManager+Move.swift:514`) →
`SubtitleBoundaryAdjustment.movedSelectionFrameRanges` →
`resolvedSelectionFrameMove(context: selectionMoveContext)`
(`SubtitleBoundaryDragging.swift:340-360`). A `selectionMoveContext` session cache
exists, but the per-tick cost still scales with both selection size N and document
M.

**Two compounding costs (hypotheses to confirm).**
1. **Session-invariant recompute per tick** — the same defect already documented
   for the single-move path in
   `docs/validation_evidence/kpd_interaction_path_audit_20260715.md`
   ("move cursor-constraint session cache"): boundary / snap-candidate structures
   that depend only on the frozen source document are rebuilt every tick instead of
   once at move-begin. At N-selected this is paid N× or over the whole doc.
2. **Selection-scaled range solve** — `resolvedSelectionFrameMove` computes moved
   ranges + ripple/magnet snapping for all N selected against the document each
   tick.

**Proposed direction (Dex).**
- First land the move-session cache (proposal already flagged) — precompute the
  frozen-document boundary / snap structures once at selection-move-begin (extend
  `selectionMoveContext`) and read them per tick; turns the per-tick solve from
  O(doc) to O(log doc) for the constraint lookups.
- Then, if still over budget, make the N-selected range solve incremental: only
  the moving span's edges interact with neighbors; interior selected rows shift by
  a constant delta and need no per-tick re-derivation.
- Measure after each step; do not replace the whole structure speculatively.

**Risk / why device-verified.** Move snapping is visual (does the selection snap to
the right boundary, do neighbors ripple correctly). The precompute-vs-recompute
equivalence is unit-testable (parity over random cursors / selections), but the
cache lifecycle lives in the stateful gesture manager and the felt result is
device-confirmed. Owner-gated; Dex implements + verifies on the 35-case matrix
(E9 Tier-A p95 + dropped intervals).

---

## Sequencing (per owner)
E8 was closed by P1 — re-measure first to confirm it dropped out of the exceeder
list. Then, by value: **A (`TimelineViewportCanvas` leaf store)** as the cross-
cutting felt-lag fix, then **B (E9 move)**, then the remaining F3/F4 undo-redo
(whole-document restore → cold rebuild; candidate: changed-range undo splice) and
the E5/E6/E7 + F2 band. None started; each needs its own owner-approved branch.
