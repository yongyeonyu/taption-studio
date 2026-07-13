# Taption source cost-reduction findings (2026-07-13)

Source survey of current `main` for per-update CPU work and peak-memory cost that
can be reduced **without touching the display frame rate** (120Hz is held). The
codebase is already heavily optimized — the waveform/media pipeline is off-main
with autoreleasepool + cancellation + decode-time downsampling, the playhead is a
frame-quantized `PassthroughSubject`, and the timeline is fronted by
revision-gated `@StateObject` caches — so these are **incremental** wins. Each is
grounded in `file:line`; verify and A/B (per-path main-thread time / body-eval
count / peak RSS) before promoting, and keep behavior + accessibility unchanged.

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
