# KPD OSS pattern study — 2026-07-14 (Phase 3)

Subsystem-level comparison against four mature open-source editors, per
`kpd_action_item.md` Phase 3. Method: four parallel research passes (Aegisub
grid/audio, Kdenlive timeline/preview cache, Olive render-graph invalidation,
Audacity/Ardour/JUCE/FFmpeg waveform kernels), each primed with Taption's
already-implemented list so only deltas return. License boundary respected:
patterns/ideas only, no GPL/LGPL code or structure copied.

Bottom line: Taption's measurement-driven work has already converged on most of
the industry patterns (windowing, multi-res waveform cache, publish coalescing,
latest-wins async, off-main prep). The genuinely new, adoptable ideas cluster
around **invalidation granularity** — exactly where our open D1 design sits.

## Net-new adoptable findings

### N1 (HIGH) — Invalidation as a range set with neighbor-bounded holes
Sources: Olive `GetRangeAroundIndex`/`InvalidateFromKeyframeTimeChange`/
`PlaybackCache.validated_` (TimeRangeList); Kdenlive `TrackModel` (snap points
`removePoint(old)+addPoint(new)`, range-query collision checks, one-row model
signals); Kdenlive `PreviewManager` chunk-aligned dirty diffing.
- A structural edit's invalidation should be bounded to the gap between the
  edited item's untouched neighbors — not the whole document.
- A move that crosses a neighbor is TWO disjoint holes (vacated + entered), so
  validity should be a **coverage set of ranges**, not a single stamp or a
  single splice window.
- Auxiliary indices update at the touched index only (remove-old/add-new), and
  edit bursts coalesce behind a short debounce before any recompute.
**Adoption: fold into the D1 design** (single-segment splice maintenance of
`TimelineCache`) as its invalidation model: per-edit hole = (prev real
neighbor boundary, next real neighbor boundary); moves produce two holes;
rapid bursts (multi-delete, fast typing commits) debounce into one splice pass.

### N2 (MED) — Same-row undo coalescing during rapid edits
Source: Aegisub `SubsController::OnCommit` — consecutive commits to the same
dialogue line mutate the top-of-stack undo frame in place; a new frame only at
a line/commit boundary.
- Our diff undo stores one record per commit; fast per-keystroke text commits
  can still grow the stack one splice per keystroke.
**Adoption candidate (verify-before-edit first):** coalesce consecutive
text-only edits to the same segment ID into the current undo frame. Small,
standalone, testable.

### N3 (MED) — Waveform ladder: derive coarser tiers from finer cached tiers
Sources: Audacity summary256/summary64k (64k built FROM the 256 tier, ratio
256 so tier2 = tier1²; two tiers cover the zoom range); Kdenlive caches the
normalization peak alongside samples so redraw never rescans for max; Ardour/
JUCE validate runtime aggregation of the finer cached tier between stored tiers.
**Adoption candidate (verify current `WaveformLowResolutionCache.build`):** if
our levels are each computed from raw peaks, switch to coarser-from-finer
derivation (O(N) total across tiers) and store the global max alongside.

### N4 (LOW — Phase 4 input) — SIMD peak-kernel shape validated
Sources: Ardour `arm_neon_find_peaks` (4x-unrolled `vminq/vmaxq_f32` running
accumulators, horizontal reduce), JUCE `FloatVectorOperations::findMinAndMax`.
- Validates the planned vDSP shape: chunked wide-vector min/max accumulate +
  horizontal reduce, no per-sample branching. Note: vDSP has no fused min+max —
  benchmark two passes (`vDSP_minv`+`vDSP_maxv`) vs one hand-rolled loop.
**Adoption: attach to the tier-3 batch item as its kernel spec.**

### N5 (parked — owner visual call) — min/max+RMS dual envelope
Audacity stores RMS beside min/max for the filled loudness-inside-peak look;
Ardour/JUCE store min/max only. If the owner ever wants the dual-envelope
waveform aesthetic, it costs one more accumulate-square pass per bucket. Parked
as a product/visual decision, not a perf item.

## Converged — verified no action (kept to prevent re-derivation)

- Row/segment windowing, visible-only painting: Aegisub's grid paints visible
  rows only — same concept as our viewport windowing (theirs lacks our
  hysteresis/prewarm). CONVERGED.
- Latest-wins async + storm suppression: Aegisub's version-stamped provider ≈
  our publish coalescing/suppression counters + seek policy. CONVERGED.
- Off-main waveform generation piggybacked on decode + leaf-store handoff:
  Olive does the same shape; their multi-res cache stayed an open request while
  ours ships. CONVERGED (we are ahead).
- No-cache baseline: FFmpeg showwaves recomputes per render. CONVERGED.
- Proxy policy: Kdenlive's two-knob (trigger size vs target size) + HW fallback
  templating + monitor-only scrub resolution ≈ our `_enc` transcode +
  `VTIsHardwareDecodeSupported` probe + LOD/preview-proxy direction. Minor
  note: their auto-trigger threshold and output size are independently tunable
  — worth keeping in mind if our proxy heuristics ever grow knobs. CONVERGED.
- Rendered-pixel tile caches (Aegisub bitmap tiles, macroblock LRU): supports
  our retained-surface item's **full-replacement-only** condition — Aegisub
  paints tiles as THE renderer, no SwiftUI-coexistence analogue. Evidence for
  the existing conditional item, not a new action.
- Kdenlive undo-indexed disk render cache: heavy machinery tied to their
  chunked preview renders; our revision-keyed in-memory caches + `_enc` disk
  cache cover our actual needs. NOT ADOPTED (complexity ≫ benefit here).
- Aegisub column-scoped repaint rects: wx-style rect invalidation doesn't map
  onto SwiftUI; our leaf text/caret publishes already scope the equivalent.
  NOT ADOPTED.

## Disposition

- N1 → merged into the D1 design inputs (audit doc `kpd_source_audit_20260714.md`).
- N2, N3 → **closed as converged after verify-before-edit (same day)**:
  - N2: editor text commits are already debounced (`SubtitleEditorRowView.scheduleTextCommit`
    with `textCommitDebounceNanoseconds`; same in `SegmentTimelineBlockView`),
    so undo records accumulate per typing pause, not per keystroke — growth is
    already bounded. Aegisub-style same-row coalescing would change undo UX
    granularity (one undo wiping a whole row session), a product call, not perf.
  - N3: `WaveformLowResolutionCache.build` already derives each coarser tier
    from the previous tier (`maxPool(currentPeaks, 2)` chained), i.e.
    coarser-from-finer is already implemented; peaks are normalized up front so
    the global max is computed once per build. Nothing to adopt.
- N4 → attached to the Phase 4 tier-3 batch spec.
- N5 → parked pending owner visual preference.
