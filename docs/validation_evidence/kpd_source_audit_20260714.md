# KPD source audit — 2026-07-14 (Phase 1, findings only)

Device-free static audit per `docs/planning_queue/kpd_action_item.md` Phase 1.
**No source is modified by this document.** Findings are ranked candidates;
Phase 2 surgical edits start only after owner/Dex prioritization. Top target is
the cold-timeline p95 residual that Dex handed off
(`docs/handoff/KPD_handoff.md` §3: `ContentViewModel.timelineDerivedState()`).

Baseline (Dex, v33 flag-on session `AAD279D9-...`): cold timeline p95
`12.090 ms`, above the `8.33 ms` (120 Hz) budget; the harness nulls
`timelineCache` each iteration and times `timelineDerivedState()` synchronously,
so this is a pure full-rebuild cost — not SwiftUI body or block-collection cache.

## A. `timelineDerivedState()` cold rebuild — pass / allocation inventory

Scale: 1,000 source captions → 2,000 timeline rows (source + synthesized gap
rows). The rebuild is **not one hot function**; it is ~8 full traversals of the
1,000/2,000 arrays, each allocating. Confirmed by reading each helper:

| # | Step (line) | N | Complexity (sorted/common case) | Allocations |
|---|---|---:|---|---|
| 1 | `correctingQuantizationOverlaps` (1317) | 1,000 | `areSortedByStartTime` O(n) + O(n) sweep | `var corrected` COW copy |
| 2 | `displayedSubtitleIndexByID` build (1323) | 1,000 | O(n) | 1 dict |
| 3 | `FrameClockSync.maxUpperFrame` (1328) | 1,000 | O(n) scan | — |
| 4 | `SubtitleTimelineRows.rows` (1336) | 1,000→2,000 | `areSortedByStartTime` O(n) **again** + O(n) build | 2,000-row array + per-gap `silenceSegment` |
| 5 | `overlappingSegmentIDs` (1344) | 1,000 | `filter` O(n) + `areSortedByStartTime` O(n) **again** + `sameStartConflicts` + sweep O(n·active) | filtered array + conflict map + `active` + Set |
| 6 | `FrameClockSegmentIndex(displayed)` (1351) | 1,000 | O(n) build + `sorted` O(n log n) + prefix O(n) | entries + prefix + idMap dict |
| 7 | `FrameClockSegmentIndex(timeline)` (1355) | **2,000** | O(n) build + `sorted` O(n log n) + prefix O(n) | entries + prefix + idMap dict |
| 8 | `SubtitleSegmentIndexSnapshot` (1372) | 1,000 | O(n) | 1 dict |

`FrameClockSegmentIndex.init` sorts unless `alreadyOrdered` (FrameClockSync.swift:91:
`alreadyOrdered ? entries : entries.sorted(by: entryOrder)`), builds a prefix
array (:94) and an ID dict (:59). `rows` and `overlappingSegmentIDs` each re-run
`areSortedByStartTime` on data the source already guarantees ordered.

### Ranked cost hypothesis (static — Dex confirms with scoped Time Profiler)

1. **#7 `timelineSubtitleFrameIndex` over 2,000 rows** — largest N, includes a
   sort + three allocations. Single biggest owner.
2. **#4 `rows` building the 2,000-row array** — allocates 2,000 segments + gap
   fills; feeds #7.
3. **#5 `overlappingSegmentIDs`** — most sub-passes/allocations (filter +
   conflict map + sweep + set), even though each pass is ~O(n).
4. **#6 `displayedSubtitleFrameIndex` over 1,000** — sort + three allocations.
5. **#1 `correctingQuantizationOverlaps`** — v33 already de-duplicated ordering;
   O(n) in the sorted case. Lowest of the five.

## B. Reduction candidates (Phase 2 — pending prioritization)

- **R1 — Thread a `sortedByStart` assertion through the pipeline.** SRT is
  time-ordered (verified once on load); yet `areSortedByStartTime` (O(n)) re-runs
  in steps 1, 4, 5 and each frame index sorts unless told otherwise. Pass a
  known-sorted flag so all four skip the check **and** the sort. Generalizes
  v33's "redundant ordering pass" removal. Behavior-identical, low risk, pure win.
- **R2 — Fuse steps 1 + 5 into one neighbor sweep.** Both walk the sorted
  segments comparing adjacent boundaries (one trims 1-frame overlaps, the other
  detects overlaps). One sweep can correct-then-detect, removing a full pass and
  the `filter` allocation. Medium risk (shared invariant), high clarity cost —
  needs careful tests.
- **R3 — Share build work between the two frame indexes.** Timeline rows =
  displayed segments + deterministic gap fills. Investigate building the 2,000
  timeline index by merging gap entries into the already-sorted displayed index
  (O(n) merge) instead of a fresh O(n log n) sort over 2,000. Both consumers are
  live (playback `displayedSubtitleFrameIndex` at `+Playback.swift:561`; timeline
  at `:1033/1059/1471`) so neither can be dropped, but the build can be shared.
- **R4 — (biggest, highest risk) Question full 2,000-row eager materialization on
  the cold path.** Dex windowed the *view* to ~75 rows, but `timelineDerivedState`
  still eagerly builds all 2,000 rows **and** a 2,000-element frame index. Ties to
  the open "structural publish / canonical array still full" item (§ C below).
  If the timeline frame index only needs real segments for boundary lookup (gap
  rows being visual fill), the 2,000-element structure may be reducible. Needs
  consumer analysis before any change.
- **R5 — (Phase 4 micro) Merge the two 1,000-entry ID dicts.**
  `displayedSubtitleIndexByID` (step 2) and `SubtitleSegmentIndexSnapshot`
  (step 8) both map the same 1,000 IDs→index; one may derive from the other.

Recommended sequence: **R1 first** (safe, measurable, unblocks the sorted-hint
for R3), then Dex measures which of #4/#5/#7 dominates before R2/R3/R4.

## B-2. Execution outcomes (same day — verify-before-edit results)

Owner directed executing all recommendations; each was re-verified against
source first. Outcomes:

- **R1 IMPLEMENTED** (`309cebc76`): one `areSortedByStartTime` check per cold
  rebuild, threaded as `assumeSortedByStartTime` through
  `correctingQuantizationOverlaps` / `rows` / `overlappingSegmentIDs`
  (default `false` = legacy). Equivalence tests added
  (`SubtitleTimelineRowsSortedHintTests`). Verification note: gap rows already
  use `stableSilenceID` (no per-rebuild UUID generation — earlier hypothesis
  wrong), and `FrameClockSegmentIndex.init` already skips its sort when input
  is ordered, so R1's win is the removed re-checks, not removed sorts.
- **R5 IMPLEMENTED** (`964c9141a`): `SubtitleSegmentIndexSnapshot.displayIndexByID`
  had **zero production consumers** (value ≡ `displayOffsetByID + 1`; one test
  updated) and the static helper `displayIndexByID(for:)` had zero callers.
  Removed both — saves one 2,000-entry UUID dictionary per cold rebuild.
- **R2 REJECTED after verification**: with R1 landed, the remaining fusion
  benefit is one O(n) `filter` allocation; the overlap sweep's
  `sameStartConflicts` invariants make fusion risky for that marginal gain.
- **R3 REJECTED after verification**: `FrameClockSegmentIndex.init` already
  skips sorting for ordered input, and a merge constructor must renumber
  `sourceOrder` across all 2,000 entries anyway — the merge would save only
  trivial per-entry frame math while adding a risky parallel constructor.
- **R4 ANALYSIS CONCLUDED — eager build stays**: playback consumes gap entries
  (`timelineSubtitleFrameIndex.segment(id:)` for selection sync,
  `activeSubtitleProjection` boundary lookups at `+Playback.swift:1033/1059/1471`),
  so the 2,000-row timeline index is semantically required. Deferring its build
  out of `timelineDerivedState()` would only move the cost out of the measured
  window, not remove it — rejected as metric-gaming.
- **Dense hit-test binary search DEFERRED with rationale** (Dex handoff item 2
  residual): the single caller (`SubtitleFrameTrackView:2245`) already operates
  on the windowed `c114HitTestOnlyBlockLayouts` (viewport-bounded, ~dozens), and
  at dense zoom the mixed `startX`/`visualX` boxes may overlap neighbors, so a
  binary search cannot exactly preserve the linear scan's first-match semantics
  without a neighborhood scan. Cost is O(visible window) → not measurable;
  keep linear until a measurement says otherwise.
- **New Phase 4 candidates recorded during verification**:
  `FrameClockSegmentIndex.Entry` embeds the full `SubtitleSegment` (3,000 struct
  copies per rebuild across both indexes); `lastEntry = entries.max` is an extra
  O(n) closure pass per index build; the snapshot offset dictionary still spans
  all 2,000 rows though its lone consumer targets one ID at a time.

Expected effect: R1+R5 remove real work but the dominant owners (#7/#4 array +
dictionary builds) remain — cold p95 should improve modestly, not to budget.
Dex A/B on the 30-min/1,000 lane decides the next step (Phase 4 batch vs
structural change).

## C. Remaining Phase 1 audit passes (not yet done — next)

Per the queue, still to sweep and report before any Phase 2 edit:
- **Structural-edit whole-array publish** (Dex handoff item 4 = partial): the
  canonical `ContentViewModel.subtitles` array is still replaced wholesale by
  add/delete/merge/split in `ContentViewModel+SubtitleSegmentEdit.swift`,
  `+SubtitleMerge.swift`, `+SilenceSegmentEdit.swift`. Audit for a window-scoped /
  leaf-bus publish (extends the P1 waveform-leaf pattern).
- **Dense hit-test residual** (item 2 = partial): `SegmentTimelineChromeStyleResolver.swift`
  `SegmentTimelineDenseHitTestOverlayPolicy.targetIndex` is a linear scan inside
  the visible window — convert to interval binary search.
- **Undo registration O(n) cost** (item 7 = partial): `registerSubtitleEdit(before:)`
  call sites in `+SubtitleMerge`/`+SilenceSegmentEdit`/`+SubtitleEdit` still do
  prefix/suffix O(n) compare and `let before = subtitles` COW copies.
- **Dead code**: libVLC/SwiftVLC cutover residue, discarded experiment flags
  (retained-tile), unused caches/routes.

## Guardrails honored

Audit only; no edits. No blanket changes. Every Phase 2 fix will be per-file with
tests, `build-unverified` tagged, and batched for Dex gating. 120 Hz and
edit/undo/accessibility behavior are invariant. The v33 A/B switch default
(`AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING`, shipping = ON) will not be touched.
