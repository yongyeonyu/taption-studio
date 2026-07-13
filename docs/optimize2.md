# Taption source cost-reduction findings (2026-07-13)

Source survey of current `main` for per-update CPU work and peak-memory cost that
can be reduced **without touching the display frame rate** (120Hz is held). The
codebase is already heavily optimized — the waveform/media pipeline is off-main
with autoreleasepool + cancellation + decode-time downsampling, the playhead is a
frame-quantized `PassthroughSubject`, and the timeline is fronted by
revision-gated `@StateObject` caches — so these are **incremental** wins. Each is
grounded in `file:line`; verify and A/B (per-path main-thread time / body-eval
count / peak RSS) before promoting, and keep behavior + accessibility unchanged.

## Execution status

The eight source changes were implemented on 2026-07-13 together with AI
Subtitle Studio-compatible read-only dense visual aggregation. Focused simulator
tests and generic iOS build pass. Current-session physical p50/p95, body-count
and peak-RSS A/B remain open and are tracked in
`docs/validation_evidence/optimize2_execution_20260713.md` and the live action
queue; those device gates are not replaced by simulator evidence.

## Ranked findings

### 1. ★★ Boundary drag recomputes renumber + ranges 6–8× per tick (biggest win)

- `SubtitleFrameTrackGestureManager+Drag.swift:74-330` — `updateBoundaryDrag(...)`
  runs on every drag finger-tick and independently re-derives the full source
  array 6–8×: `SubtitleTimelineRows.renumber(_:)` (full `.sorted()`, O(n log n),
  `SubtitleTimelineRows.swift:90`), `SubtitleBoundaryAdjustment.frameRangesByID(...)`
  (O(n) dict, `SubtitleBoundaryAdjustment+Common.swift:4`), and `first(where:)`
  (O(n)) — via `isAttachedBoundary` (`:91`), `resolveForDrag` ×2 (`:126,192`),
  `SnapFeedback.resolve` ×3 (`:142,162,246`), `singleGapAttachmentFrameIfNearOneGapClose`
  (`:179`), `adjustedFrameRanges` (`:206`), `wholeSegmentInsertionCursorPreview` (`:228`).
- The source subtitles are invariant for the whole drag, and a per-session
  `SubtitleBoundaryDragContext` (prebuilt `rows` + `ranges`) already exists
  (`SubtitleBoundaryDragging.swift:44`, built at `+SubtitleDrag.swift:24-29`) but
  the per-tick path does not thread it through.
- **Fix:** pass `dragContext.rows`/`.ranges` into `resolveForDrag`,
  `SnapFeedback.resolve`, `isAttachedBoundary`, `singleGapAttachmentFrameIfNearOneGapClose`
  and `adjustedFrameRanges` → per-tick re-derivation drops to zero. This is the
  concrete realization of the ACTION_ITEMS "visible-window local preview" design
  (implementation not started).

### 2. ★ Editor row & timeline block views are not `Equatable`

- `SubtitleEditorRowView` (`SubtitleEditorRowView.swift:14`) with
  `ForEach(subtitles)` and per-row `isActive`/`isSelected` derived inside the
  closure (`SubtitleEditorPanelView.swift:91,243`). `activeSubtitleID` changes at
  every subtitle boundary during playback, so **every realized editor row body
  re-runs** though only two rows change.
- `SegmentTimelineBlockView` (`SegmentTimelineBlockView.swift:24`) with
  `ForEach(c114InteractiveBlockLayouts)` and per-block flags computed in-closure
  (`SubtitleFrameTrackView.swift:1983,2011`) — every visible block re-evaluates on
  each boundary.
- **Fix:** conform both to `Equatable` (segment/block + the handful of bool flags)
  so SwiftUI skips unchanged rows/blocks; or drive the active highlight from a
  per-row `@State` ID bus (the timeline already uses
  `PlaybackActiveSubtitleVisualTransactionBus`).

### 3. ★ O(subtitles) linear scans on the playhead per frame-boundary tick

- `TimelinePlayheadOverlayComponents.swift:127` (`for segment in timelineSubtitles`
  in `resolvePlayheadSliceTargets`), `:408` (`timelineSubtitles.first { $0.id == … }`),
  `:395` (`nleTimelineClips.first(where:)`) — full-array walks on every distinct
  frame-boundary tick during playback to find the segment/clip under the playhead.
- **Fix:** precompute a sorted `[frame → segmentID]` interval index once per
  `subtitlesRevision` and binary-search it; share the same index with finding 1.

### 4. `SubtitleGlobalCanvasView` missing `.equatable()`

- `VideoTimelinePanels.swift:241` passes the whole `subtitles` array + ~15 context
  fields to `SubtitleGlobalCanvasView` with **no** `.equatable()`, while the sibling
  `subtitleFrameTrack(...)` at `:231` applies `.equatable()`. `SubtitleGlobalCanvasView`
  (`SubtitleGlobalCanvasView.swift:4`) is not `Equatable`, so every
  `TimelinePresentationContext` regeneration re-evaluates its body even when inputs
  are unchanged (its per-frame playhead is already isolated via `onReceive`).
- **Fix:** conform to `Equatable` (subtitles revision + scalar fields) and add
  `.equatable()` at the call site, matching line 231.

### 5. Snap-candidate cache key includes the volatile `requestedFrame`

- `SubtitleBoundarySnapFeedback.swift:33-62` folds the live `requestedFrame` into
  `resolvedTotalFrames`, so `candidateCache.candidates(matching:)`
  (`SubtitleBoundarySnapping.swift:47-52`) misses as the finger moves past the
  timeline end and rebuilds the O(n) candidate list (allocates+sorts+dedups,
  `:403-478`) 3× per tick.
- **Fix:** exclude `requestedFrame` from the cache-key total (clamp candidates to
  the timeline instead) so the per-session cache always hits.

### 6. Per-tick diagnostics rows/ranges rebuild, mostly discarded

- `SubtitleFrameTrackGestureManager+Drag.swift:974-1015` — `baseBoundaryDragFields`
  does `renumber(source)` + `frameRangesByID` + three `source.filter { … isGap }`
  scans + `first(where:)` on every tick to populate a log dictionary that is only
  emitted when the signature changes (`:321`).
- **Fix:** compute the fields lazily only when the diagnostic signature actually
  changes; reuse the session `dragContext`; cache gap/real counts once at drag start.

### 7. AV1 frame-generator transcoder decodes at full resolution (memory)

- `AV1ImageGeneratorHEVCTranscoder.swift:72-134` — `AVAssetImageGenerator` with
  `requestedTimeTolerance = .zero` but **no `generator.maximumSize`**; each frame is
  decoded at native (e.g. 4K) resolution (`:101`) then scaled down with
  `CIImage.transformed(by:)` (`:117-122`), and the `for frameIndex` loop has no
  `autoreleasepool`.
- **Fix:** set `generator.maximumSize = configuration.targetSize` to downsample at
  decode (drop the CIImage rescale) and wrap each loop iteration in `autoreleasepool`.

### 8. Cut-boundary detector missing `autoreleasepool` in per-frame callback (memory)

- `VideoCutBoundaryBackgroundDetector.swift:915-957` — `generateCGImagesAsynchronously`
  callback runs `features(from:)`, which allocates a `CGContext` + `[UInt8]` buffer
  and draws each `CGImage` with no `autoreleasepool`; for long videos this fires
  thousands of times and accumulates between autorelease drains. (Downsampling is
  already correct — `maximumSize = 144x81` at `:904`.)
- **Fix:** wrap the callback body in `autoreleasepool`; reuse a single scratch
  `[UInt8]`/`CGContext` across calls instead of reallocating `pixels` each time.

## Notes

- Findings 1–6 reduce **how many closures/derivations run per state change** (not
  the refresh rate); findings 7–8 reduce **peak memory** in background transcode/
  detection loops. None change the display frame rate — 120Hz is held.
- Highest value: **#1** (drag context threading — aligns with the accepted
  visible-window design) and **#2/#3** (Equatable views + frame→segment index cut
  body re-evals during playback). The media/waveform subsystem is already clean;
  #7/#8 are minor memory wins.
- Acceptance per item: A/B on the affected path (drag-tick main-thread time,
  body-eval count, or peak RSS), device-max refresh held, no behavior/accessibility
  regression.

## Compute placement — GPU vs SIMD vs ANE vs algorithm

Guidance for "if compute is the bottleneck, use a compute-optimized core — and
isn't the GPU faster for simple math?"

- The measured hot-path costs above are **redundant work, allocations, O(n) scans
  and SwiftUI re-evals — algorithmic, not compute-bound.** Fix by doing the work
  once, binary search, and `Equatable` views; the GPU does not help a cheap
  operation that is simply called too many times.
- The GPU wins **only at large N + high arithmetic intensity**, where the
  transfer + kernel-launch + sync overhead is amortized. Small-N, latency-sensitive,
  branchy work (timeline math over a few hundred segments) is **faster on CPU / SIMD**
  than a separate GPU compute dispatch. "Simple compute → GPU" holds only at scale.
- Route each workload to its right unit:
  - Dense timeline segment **visuals** → **GPU as rendering** (instanced quads; the
    viewport transform rides along with drawing — not a separate compute pass).
  - Pixel / image work (thumbnail scale, filters, color, compositing) → **Metal /
    Core Image / vImage / MPS**.
  - Audio / waveform DSP (peaks, FFT, resample) → **Accelerate `vDSP` (CPU SIMD)** —
    1D signal data rarely justifies the GPU transfer.
  - ML (STT / denoise) → **Core ML / Neural Engine**.
  - Hot-path scans / re-derivation / re-eval (findings 1–6) → **CPU algorithm**
    (binary search, cache / context reuse, batching).
- Policy: use Accelerate / SIMD only on measured numeric kernels; do not add a GPU
  compute pass for small timeline math, and do not blanket-vectorize SwiftUI or
  document-mutation code.

## Reducing repeated operations — math / algorithm techniques

Most repeated cost in this app is "recomputing already-sorted / rarely-changing
data from scratch every tick." The fix is "compute once → O(1)/O(log n) reads."

### Top 3 dramatic wins (this app)

1. **Revision-keyed memoization + incremental maintenance** — turn `renumber`,
   `frameRangesByID`, overlap detection and snap candidates from "recompute every
   tick" into "compute once per change" (keyed on the existing `subtitlesRevision`).
   Directly fixes finding #1; largest felt gain.
2. **Sorted array + binary search / interval index** — make every "frame → segment"
   lookup O(log n).
3. **Prefix sums / summed-area tables** — make waveform and cumulative-range
   computation O(1) range queries.

### Repeated op → technique (Big-O)

| Repeated op | Current | Technique | After |
| --- | --- | --- | --- |
| Segment/clip at frame X (per tick) | O(n) scan | sorted start-frame binary search / interval index; bounded range → `frame→bucket` array | O(log n) / O(1) |
| `renumber` (sort) | O(n log n) | already-sorted check + insert-in-order on edit + revision memoize | O(1) read |
| `frameRangesByID` (dict rebuild) | O(n) | incremental maintenance or revision-keyed cache | O(1) read |
| Overlap detection | O(n log n) sweep | sweep once per revision + cache; neighbor-only check on edit (non-overlapping invariant) | O(1)/edit |
| Snap candidates + nearest | O(n) rebuild+scan/tick | compute once per drag + binary-search nearest | O(log n) |
| `autoSplit` clip lookup | O(frames·clips) | two-pointer merge sweep | O(frames+clips) |
| Waveform window energy/peak | O(window)/query | prefix-sum / summed-area (sparse table for range-max) | O(1) |
| `frame→x` per segment/frame | recompute | single affine transform; scroll = translation delta; scale once per zoom | O(1)/segment |
| Scene/cut frame diff | O(pixels) | downsample + perceptual hash (DCT pHash) | O(1) compare |

### Math toolbox (reusable principles)

1. **Binary search / interval trees** — exploit the sorted invariant, O(n)→O(log n)
   (frame→segment, snap-nearest).
2. **Prefix sums / summed-area tables / sparse tables** — range queries (waveform
   energy, cumulative length/offset) in O(1). The key "dramatic" lever for
   waveform/cumulative math.
3. **Incremental update + revision-keyed memoization** — compute once per change,
   reuse across all frames/reads (`subtitlesRevision` already exists → wire
   renumber/ranges/overlap/candidates to it).
4. **Two-pointer / merge sweep** — nested loops O(n·m) → linear O(n+m).
5. **Multi-resolution pyramids (mip / decimation)** — coarse level when zoomed out
   (waveform already has 8 levels).
6. **SIMD (Accelerate `vDSP`)** — genuine numeric kernels only (waveform
   RMS/peak/FFT). Note: the compiler already emits shifts for power-of-2 mul/div and
   out-schedules hand assembly on ARM64 — reach for SIMD/Metal, not hand asm or
   manual shift substitution.
7. **Integer / fixed-point frame arithmetic** — the timeline is frame-quantized; use
   integer frame math instead of float time (exact, fast, removes recompute/precision
   issues).
8. **Affine transform reuse + dirty-flag lazy + coalesce** — positions in model space
   with one matrix; recompute only when a dependency is dirty; coalesce per-tick
   triggers to one per frame.

## Optimization priority (and the hand-assembly caution)

Apply in this order — earlier tiers dominate:

1. **Algorithm** (O(n)→O(log n), memoization, dedup) — **10–100×**. Start here.
2. **Memory / cache locality** (struct-of-arrays, contiguous arrays) — large;
   a cache miss (~100+ cycles) dwarfs any arithmetic op (~1 cycle).
3. **SIMD on numeric kernels only** (`vDSP` / Metal) — 4–16×, portable.
4. **Hand assembly / manual shift substitution** — **almost never.** LLVM already
   does strength reduction (power-of-2 mul/div → shifts) and out-schedules hand
   assembly on ARM64; manual `>>` can even change signed rounding and introduce
   bugs. Reach for tiers 1–3, not raw asm.

## iPhone-specific optimization (low-end phone tier)

Public v1 is iPad + iPhone, and iPhone is disproportionately slow. The cause is
**not render count** (smaller screen = fewer visible segments) but **thermal
throttling, memory pressure, weaker sustained silicon, and iPad-first code paths**.
Ties directly to the open low-end-iPhone gate in `ACTION_ITEMS.md`.

Diagnosis (profile on the actual lowest supported iPhone — the bottleneck differs
from iPad):

- Thermal: the small chassis throttles far sooner under sustained decode/STT/transcode.
- Memory: base iPhones ~4–6 GB vs iPad ~8–16 GB; 4K decode + timeline + waveform →
  memory pressure / jetsam termination.
- Weaker sustained clock, fewer performance cores.
- AV1 software decode (most iPhones have no hardware AV1 decoder) is especially costly.

Levers (priority):

1. **Profile on the actual lowest supported iPhone** (the ACTION_ITEMS low-end gate
   is open; only iPhone 14 Pro is currently connected, which is high-end).
2. **iPhone device tier** in `DeviceResourceManager`/`AdaptiveResourceGovernor`:
   lower preview resolution, aggressive proxy, reduced overlay effects / shadows /
   waveform detail / thumbnail tiles — a lower tier than iPad. Still **hold the
   device max refresh** (60 on non-Pro, 120 on Pro).
3. **Memory (top priority on iPhone):** downsampled decode (`maximumSize`),
   `autoreleasepool` in batch loops, lower `NSCache` cost limits on iPhone, purgeable
   memory, respond to memory-pressure notifications, avoid full-res 4K decode.
4. **Real-time preview without re-encoding, when possible:** probe
   `VTIsHardwareDecodeSupported`. If the source is hardware-decodable at full res,
   scrub the original with `maximumSize` + keyframe/tolerant seek (no proxy needed).
   If **decode itself is the wall** (4K AV1 software decode on iPhone), generate the
   `_enc`/proxy **once** in the background, then scrub the proxy in real time.
   `maximumSize` reduces output/memory only — it does **not** reduce full-resolution
   decode cost (you cannot decode HEVC/AV1 below native resolution).
5. **Thermal:** react earlier (at `.serious`) on iPhone — back off transcode/STT/
   effects sooner than on iPad.
6. **Concurrency:** scale `concurrentPerform` width / background worker count to the
   iPhone's fewer performance cores; respect Low Power Mode (caps ProMotion to 60 and
   reduces CPU).
7. Keep the iPhone layout tight (already a 3-row editor cap) to minimize realized bodies.

The algorithmic wins (findings + math toolbox above) help all devices, but on iPhone
**memory + thermal dominate** — the answer is resource adaptation, not a render rewrite.

## Real-time proxy vs one-time encode (decode-probe rule)

Whether a low-res scrub preview needs a pre-encoded proxy is decided per source per
device by probing `VTIsHardwareDecodeSupported`:

- **Source is hardware-decodable at full res** → **no proxy / no encode.** Scrub the
  original in real time with `AVAssetImageGenerator.maximumSize` (downsized output +
  memory win) and keyframe/tolerant seek (decode only I-frames while scrubbing).
- **Decode itself is the wall** (e.g. 4K AV1 software decode on iPhones without a
  hardware AV1 decoder) → **encode a `_enc`/proxy once** in the background (to a
  cheap-to-decode HEVC), then scrub the proxy in real time. The encode is a one-time
  cost, not per-frame; every later scrub is real time.
- **Key fact:** `maximumSize` / `AVVideoComposition.renderSize` reduce only the
  **output** buffer size / scaling / memory — the decoder still runs at native
  resolution (HEVC/AV1 cannot decode below native). So output-downsampling never
  fixes a decode-bound source; only a proxy does.

## Remaining optimization axes (not yet profiled)

The render / media / memory / compute / device axes above are mapped. These axes
are not yet covered and are the next places to look — each behind a profile.

1. **Launch & first-caption latency** — cold start (defer heavy init, prune static
   initializers, lazy-load), and WhisperKit model load time (the first STT latency).
2. **Document I/O — autosave + save/load** — frequent autosave can be a real cost:
   debounce + incremental/diff save (not full rewrite), background atomic write, and
   faster/lazy/streaming FCPXML/JSON serialization (Codable is slow on large docs).
3. **Undo/redo memory** — command/diff-based history instead of full document
   snapshots (ties to the undo-batching in ACTION_ITEMS).
4. **Export / burn-in render** — GPU compositing (Core Image/Metal), hardware encode,
   removing redundant CIFilter passes, parallelization (some paths are device-blocked
   by the AV1 reader/writer route).
5. **App lifecycle** — release caches and pause timers/work on background / not-visible;
   speculative prefetch on idle.
6. **Observation / Combine graph** — debounce/coalesce publisher storms; remove
   redundant `@Published`; prune over-broad dependencies.
7. **Precise cache invalidation** — narrow invalidation instead of broad invalidation
   that triggers recompute storms.

**Meta (honest):** ideas are now plentiful across every axis; the binding constraint
is **measurement**. The highest-value next step is not more ideas — it is to profile
the oldest supported iPad and a low-end iPhone (Instruments SwiftUI / Time Profiler /
Allocations) and let data pick which of this backlog is a real cost, then implement
findings #1–#3 above first. (Ties to the profile-first gate in `ACTION_ITEMS.md`.)

## Dawn device-profiling runbook

Batch one connected session to capture before/after for the findings above. Order:
**oldest supported iPad first, then a low-end iPhone.**

**Setup**
- Devices: oldest supported iPad (`docs/project_reference/COMPATIBLE_DEVICES.md`) and
  one low-end supported iPhone. (iPhone 14 Pro does NOT satisfy the low-end gate.)
- Build: current source candidate; use `Scripts/run_oldest_ipad_instruments_ab.sh`
  where applicable.
- Fixture: the representative large project (dense subtitles + long/4K, and an AV1
  source if available).
- Instruments: SwiftUI template (Update Groups / Long View Body Updates), Time
  Profiler, Allocations/VM Tracker, plus the retained scrub-signpost / hitch analyzer.

**Capture matrix (per device)**

| Item | Drive this scenario | Instrument | Record (before → after) |
| --- | --- | --- | --- |
| Finding #1 (drag context) | subtitle boundary drag on the large project | Time Profiler + os_signpost | drag-tick main-thread ms; renumber/`frameRangesByID` calls per tick |
| Finding #2 (Equatable rows/blocks) | play across many subtitle boundaries | SwiftUI (Long View Body Updates) | body-eval count per active-subtitle boundary |
| Finding #3 (frame→segment index) | playback scrub + slice overlay | Time Profiler | per-tick scan time in `resolvePlayheadSliceTargets` |
| Finding #4 (globalCanvas equatable) | trigger context regeneration via state changes | SwiftUI | globalCanvas body evals per regeneration |
| Scrub smoothness (overall) | 5-iteration global-canvas scrub | signpost / hitch analyzer | mean fps, hitch ms/s, render-spine CPU p95; device-max refresh held |
| Memory (esp. iPhone) | open 4K/large + waveform + scrub | Allocations / VM Tracker | peak RSS; memory-pressure / jetsam events |
| Findings #7/#8 (transcode/detect memory) | run AV1 transcode + clip analysis | Allocations | peak RSS during the loop |
| Decode-probe | open an AV1 source on this device | log `VTIsHardwareDecodeSupported` | HW vs SW decode path; scrub fps on original vs `_enc`/proxy |
| Thermal (iPhone) | sustained decode/STT ~a few minutes | `ProcessInfo.thermalState` log | time-to-`.serious`; fps/quality under throttle |

**Order**
1. Oldest iPad: baseline scrub / open / playback → classify dominant cost (SwiftUI vs
   decode vs memory).
2. Low-end iPhone: the same, plus thermal + memory-pressure + decode-probe (AV1).
3. After a finding fix lands, re-capture the same metric on the same fixture for the
   A/B "after".

**Acceptance (per finding):** target metric improves, **device-max refresh held**, no
behavior/accessibility regression. Save traces + numbers under
`docs/validation_evidence/` per the existing pattern.
