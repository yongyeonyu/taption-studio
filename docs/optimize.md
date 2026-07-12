# Taption runtime optimization — remaining work

Completed execution items were removed on `2026-07-13` after checking the
current source, Git history and retained validation artifacts. Re-add an item
only when a current-session regression or a new owner requirement reopens it.

## Acceptance baseline

- Source of truth for supported hardware:
  `docs/project_reference/COMPATIBLE_DEVICES.md`.
- Preserve the device's maximum refresh rate. Reduce preview resolution, LOD,
  effects, waveform detail and offscreen work before considering a frame-rate
  reduction. The only accepted exception is an OS-enforced limit such as Low
  Power Mode or a critical thermal state.
- Promote an optimization only when before/after evidence improves the target
  metric without breaking editing correctness, accessibility or export truth.

## 1. Oldest-supported-iPad profile gate

- Run `Scripts/run_oldest_ipad_instruments_ab.sh` on a real iPad 7th generation.
  A rehearsal on the current iPad Pro does not close this gate.
- Capture matching baseline/candidate SwiftUI and Time Profiler traces plus the
  retained scrub signposts and project-open/playback measurements.
- Classify the dominant cost before implementation:
  - SwiftUI per-segment layout or text measurement;
  - media decode/thumbnail/waveform work;
  - memory pressure;
  - another measured main-thread owner.
- Acceptance: scrub FPS up, hitch milliseconds per second down, CPU p95 down,
  open/playback remain smooth, and device-max refresh is held.

## 2. Device-tier adaptive quality

- Extend `DeviceResourceManager` / `AdaptiveResourceGovernor` so low and medium
  tiers reduce render scale, preview resolution, timeline LOD, overlay effects,
  shadows and waveform detail while keeping maximum device refresh.
- Verify serious/critical thermal state, Low Power Mode and memory pressure
  transitions without changing subtitle document or export quality.
- Keep original media as project/export truth; only editor presentation may use
  reduced-quality derived surfaces.

## 3. Conditional timeline render-surface work

Start only if the oldest-device profile identifies timeline rendering as the
dominant cost and a measured candidate improves it.

- Keep segments as sorted 1D frame intervals with one viewport transform.
- Cull visible intervals by binary search and draw dense segment visuals in one
  retained primitive pass. Reuse existing frame-X and render-surface owners.
- Keep Korean IME, selection, VoiceOver, Dynamic Type and RTL editing in native
  UIKit/SwiftUI controls; only dense non-editing visuals may move to Canvas or
  Metal.
- Add zoom LOD, local-origin rebasing and in-memory waveform/thumbnail tiles
  only where profiling identifies a measurable benefit.
- Do not convert the whole UI or dynamic segments into SVG/PDF assets.

## 4. Remaining media and scheduling work

- Audit thumbnail, waveform and compatibility decode call sites for main-thread
  work; move measured heavy work to utility/background queues without priority
  inversion.
- Use tolerant seeks during scrub and exact seeks on release when behavior tests
  confirm frame-accurate final placement.
- Downsample thumbnails during decode, cancel offscreen generation and prefetch
  by scroll direction.
- Time-slice heavy batches and use bounded, cost-aware caches that purge on
  memory pressure.
- Consider derived-data disk caches for waveform/thumbnail/frame maps only with
  source-version invalidation and storage accounting.
- Add autorelease pools or mapped reads only where memory profiling shows a
  retained peak reduction.

## 5. Touch and Apple Pencil latency

- Measure current physical touch-to-photon p50/p95 for scrub, boundary drag,
  selection and Pencil before changing capture behavior.
- Evaluate coalesced touches first; evaluate predicted touches only with
  correction-on-real-arrival and overshoot measurements.
- Keep touch handlers to local interaction state; document commit, undo,
  autosave and global cache work belongs at release.
- Use model-interval hit testing for dense tracks instead of expanding the view
  tree.
- Evaluate Pencil estimated properties and hover only on supported hardware and
  without changing direct-touch behavior.
- Acceptance includes gesture correctness, popup/snap behavior and zero model
  mutation on cancellation.

## 6. Array and cache usage

Extends the ACTION_ITEMS data-structure policy (contiguous arrays, binary search,
ID dictionaries, retained viewport caches).

- Store segments and frame ranges as **sorted `ContiguousArray`s of 1D intervals**;
  `reserveCapacity` on load/build to avoid reallocation; look up and cull by
  **binary search over ordered start frames**, never `firstIndex`; keep an
  **ID→index dictionary** for O(1) lookup.
- In the per-frame draw/scan loop, prefer **struct-of-arrays** for the few fields
  read each frame (start, end, style) for cache locality; apply Accelerate/SIMD
  only to measured numeric kernels; keep the editable document as source of truth.
- **No per-tick allocation** in gesture/scroll/draw hot paths — reuse preallocated
  buffers, use index loops over allocating `map`/`filter`, and keep a single owner
  during mutation to avoid accidental copy-on-write copies.
- **Memoize expensive derived data** keyed by (input identity + version): text
  measurement `(string, width, font) → size`, `frame→X` map, visible-window layout.
  Invalidate precisely on edit.
- **Bounded, evictable caches only:** `NSCache` (`totalCostLimit`/`countLimit`) or
  purgeable memory for thumbnails/decoded tiles so they drop under memory pressure —
  never an unbounded dictionary (that recreates the storage-bloat problem). Keep LOD
  levels for waveform/thumbnails and a retained viewport cache reused across frames
  with delta-only recompute on scroll/zoom.
- **Persist** waveform/thumbnail/frame maps to disk keyed by (source id, version)
  with invalidation and storage accounting (see section 4) for instant reopen.
- Discipline: cache only expensive + reused data, measure hit rate (a low-hit cache
  is pure overhead), and treat exact invalidation as mandatory.

## Evidence retained outside this worklist

Historical completed proof remains in Git history, release notes and
`docs/validation_evidence/`. In particular, the current-device rehearsal and
the latest implemented media paths remain available at:

- `docs/validation_evidence/optimize_instruments_harness_rehearsal_20260713.md`
- `docs/validation_evidence/optimize_preview_proxy_20260713.md`
- `docs/validation_evidence/optimize_av1_enc_cache_20260713.md`
- `docs/validation_evidence/optimize_vp8_vp9_inspection_20260713.md`
- `docs/validation_evidence/optimize_webm_hevc_execution_20260713.md`
- `docs/validation_evidence/optimize_empty_text_pass_experiment_20260713.md`

## References — verified iOS APIs (deep-research 2026-07-12)

Concrete API references backing the media / adaptive / concurrency work above
(26 primary sources; re-verify against current Apple docs before use).

- **Proxy / low-res scrub:** downscale via `AVAssetReader`/`AVAssetWriter`
  (`kCVPixelBufferWidthKey`/`kCVPixelBufferHeightKey`) or `AVVideoComposition.renderSize`,
  or a low-res `AVAssetExportSession` preset. ⚠️ `AVPlayerItem.preferredMaximumResolution`
  does **not** do this — it limits *download* resolution over expensive networks
  (refuted as a proxy mechanism).
- **Off-main thumbnails:** `AVAssetImageGenerator.generateCGImagesAsynchronously(forTimes:)`
  + `maximumSize` (decode downscaled) + loose `requestedTimeToleranceBefore/After`;
  cancel offscreen. Still images: `CGImageSourceCreateThumbnailAtIndex` +
  `kCGImageSourceThumbnailMaxPixelSize`.
- **HW decode probe:** `VTIsHardwareDecodeSupported(_:)`. Hardware **AV1 decode
  exists only on ~A17 Pro / M3 and later**; older chips fall back to software AV1
  decode (expensive) — so proxy/`_enc`/off-main matter most on the oldest devices.
- **Adaptive (device-max FPS held):** `ProcessInfo.thermalState` +
  `thermalStateDidChangeNotification`, `isLowPowerModeEnabled`;
  `CADisplayLink.preferredFrameRateRange` targets the device maximum.
- **Concurrency:** QoS (`userInteractive` UI/touch; `utility`/`background` media/export);
  `DispatchQueue.concurrentPerform` for data-parallel batches (watch priority
  inversion); actors for shared state; run AVFoundation reading/generation off-main.

Primary sources:
[generateCGImagesAsynchronously](https://developer.apple.com/documentation/avfoundation/avassetimagegenerator/generatecgimagesasynchronously(fortimes:completionhandler:)) ·
[AVAssetImageGenerator.maximumSize](https://developer.apple.com/documentation/avfoundation/avassetimagegenerator/maximumsize) ·
[VTIsHardwareDecodeSupported](https://developer.apple.com/documentation/videotoolbox/vtishardwaredecodesupported(_:)) ·
[ProcessInfo.thermalState](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.enum) ·
[isLowPowerModeEnabled](https://developer.apple.com/documentation/foundation/processinfo/islowpowermodeenabled) ·
[CADisplayLink.preferredFrameRateRange](https://developer.apple.com/documentation/quartzcore/cadisplaylink/preferredframeraterange) ·
[AVPlayerItem.preferredMaximumResolution](https://developer.apple.com/documentation/avfoundation/avplayeritem/preferredmaximumresolution) (refuted use) ·
[WWDC21 "Swift concurrency: Behind the scenes" (10254)](https://developer.apple.com/videos/play/wwdc2021/10254/) ·
[Apple AV1 support overview](https://bitmovin.com/blog/apple-av1-support/)
