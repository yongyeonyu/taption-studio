# Array and cache optimization disposition — 2026-07-13

## Decision

This closes the array/cache execution item removed from the runtime optimization
section now owned by `docs/planning_queue/ACTION_ITEMS.md`.
The audit retained measured production structures and rejected type-only or
storage-only rewrites with no demonstrated gain.

## Current hot-path structure

- The editable subtitle document remains the source-of-truth Swift `Array`.
  Swift Array already uses contiguous element storage; a blanket public-model
  conversion to `ContiguousArray` would add conversion/API churn without a
  measured layout or cache-locality improvement.
- Timeline block snapshots are sorted once, reserve capacity, retain an ID to
  block/index dictionary, and cull the visible frame window by upper-bound
  binary search. Pinned rows are inserted by binary search.
- `TimelineIntervalIndex` provides immutable `O(log n + k)` range/stabbing
  queries where an interval query owner is needed. The frame-to-X path uses an
  O(1) affine calculation from the retained viewport geometry; a dictionary
  frame map would use more memory for no lookup improvement.
- Playback/scroll cache-hit paths reuse retained block collections, visible
  layout, text-layout pass, waveform columns, ruler data and static raster/fill
  surfaces. Allocating maps/signatures are rebuilt only when their precise
  generation/input key changes, not on an unchanged tick.
- Expensive static-text/fill dictionaries retain only active visible/page keys.
  Other render caches are single-entry retained snapshots. Waveform/VAD memory
  memoizers have entry bounds and now purge on governor pressure; their disk
  stores have source/version keys plus byte/file LRU limits.
- Cache diagnostics expose lookup, hit, miss, rebuild and eviction counts. An
  unmeasured struct-of-arrays rewrite and blanket Accelerate/SIMD conversion are
  not promoted; those remain appropriate only for a profiler-identified numeric
  kernel.
- Waveform/VAD derived data is persisted for fast reopen. There is no editor
  thumbnail owner, and cheap frame/layout maps remain versioned in memory rather
  than creating storage with weak reuse economics.

## Automated proof

- Focused suites: `TimelineIntervalIndexTests`,
  `SubtitleSegmentRenderWindowTests`,
  `SubtitleFrameTrackBlockCollectionCacheTests`,
  `SubtitleFrameTrackTextLayoutPassCacheTests`,
  `TimelineRenderSurfaceStaticCacheTests`,
  `TimelineRulerRenderDataCacheTests`, and
  `WaveformColumnRenderCacheTests` — `94/94 PASS`, failures `0`, skipped `0`.
- Test log: `ios/Reports/Logs/optimize-array-cache-focused-tests.log`.
- Final combined generic iOS build: PASS; log:
  `ios/Reports/Logs/optimize-execution-final-generic-build.log`.

## Proof boundary

These tests prove ordering/query correctness and deterministic cache
hit/invalidation behavior. They do not substitute for a current physical-device
allocation trace or the oldest-supported-iPad Instruments A/B gate.
