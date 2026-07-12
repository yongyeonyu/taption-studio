# Taption runtime optimization execution

KPD의 2026-07-11 성능 본문, 부록 A 자동화 리서치, 부록 B 통합
체크리스트를 현재 `main`에서 실제 코드·테스트·빌드·iPad 증거로 실행한
결과입니다. 최종 설치 후보는 `01.01.71 (203)`이며, 기존 종합 behavior
baseline `01.01.65 (197)`과 이번 basic-feature proof를 분리해 기록합니다.

## Current measured baseline

- dense 320-subtitle paired run at 120Hz: frame drops `0/0`; render-spine
  off/on CPU p95 `100.1% -> 98.9%`.
- physical pinch: first preview `186.23ms -> 40.55ms`; first-move-to-mode-lock
  `158.78ms -> 10.45ms`.
- managed 320-subtitle project open: prefetch `14ms`, tap-to-shell `33ms`,
  first paint/media ready and open complete `39ms`.
- subtitle-only export `1.789s`; burned export `24.118s`; both retained proofs
  pass duration/decode/visual/Photos checks.
- iPad AppLaunch five-run mean `0.827s`, median `0.806s`, range
  `0.804–0.902s`.
- 4K AV1 cold/warm retained peak RSS `507.0/509.3MB`, elapsed
  `13.104/13.087s`; cancellation leaves `0` temp files.
- real global-canvas scrub, five iterations: mean `47.73fps`, hitch ratio
  `6.80ms/s`, duration `2.208s`.

## Performance body execution

| Research item | Execution result |
| --- | --- |
| CADisplayLink scrub/playhead clock | Already implemented through `PlaybackRefreshClock` and the timeline visual clock; retained real-iPad signpost evidence remains the acceptance source. |
| ProMotion and frame budget | iPad 120Hz path is active. Phone-only `CADisableMinimumFrameDurationOnPhone` remains correctly gated behind public iPhone enablement. |
| Per-segment observation and dense reducer | Already implemented through the dense primitive reducer and idle/fit-zoom extension; retained 320-row proof remains non-regressing. |
| Replace large editor stack with `List` | Rejected by the prior `7b3ad8314` experiment because it regressed the editor surface. |
| Launch/dyld audit | Five physical launches are retained. SnapshotTesting links only to `TaptionTests`; the production app binary contains no SnapshotTesting/XCTest linkage. No runtime code loader was added. |
| Large-media memory | Retained 4K AV1/large HEVC cold, warm and cancellation artifacts cover peak RSS, pressure, cleanup and thermal fields. |
| VideoToolbox route | Existing `MediaCodecRouteOwner`/`CodecRouteDiagnostics` retains hardware HEVC encode and AV1 software-fallback truth. |
| Export/transcode/STT QoS | Non-real-time subtitle-only and burned exports now use the live governor's explicit utility/background priority. Whisper already owns its governed background lane. AV1 top-level QoS lowering was rejected after three physical failures because its VLC fallback captures a real-time frame stream. |
| Export track parallelization | Experimental AV1 audio/video track pumps were removed after three failed device runs. The current iPad cannot enter the AVFoundation AV1 reader/writer route (`AVFoundationErrorDomain -11833`), so no unproved parallel code was promoted. |
| Thermal response | Existing `DeviceResourceManager` and `AdaptiveResourceGovernor` hooks remain authoritative; serious/critical budgets already reduce workers and caches. |
| Hitch regression gate | Existing signpost analyzer accepts configurable mean FPS/hitch thresholds. Retained proof passes `>=45fps` and `<=10ms/s` at `47.732fps` and `6.797ms/s`; the research's `<5ms/s` target is not misrepresented as the current baseline. |

## Appendix A — automation execution

| Automation item | Execution result |
| --- | --- |
| Named simulator privacy pregrant | `run_all_simulator_xcui_tests.sh` grants only `photos` and `microphone`; `grant all` is not used. |
| Build reuse | Full simulator runner uses `build-for-testing` once and `test-without-building` for execution. |
| Parallel clones | Default simulator execution enables two Xcode workers. A two-class proof ran on Clone 1/Clone 2 and passed `2/2` (launch dynamic repetitions `8/8`). |
| Timing sharding | Optional retained-duration manifest support uses longest-processing-time balancing through `shard_xcui_test_filters.py`; invalid/duplicate manifests fail closed. |
| Visual regression | Official `swift-snapshot-testing` `1.19.2` is linked only to `TaptionTests`. The Auto Caption 50% progress and Premium crown snapshot passes deterministically. |
| Random crash hunting | Archived SwiftMonkey is not embedded. `RandomizedInteractionSmokeUITests` provides a public-XCUI, seeded, replayable substitute with a JSON trace and final screenshot. Seed `20260712`: `32/32` actions, three action kinds, failures `0`, app foreground retained. |
| App-internal vs physical input | Deterministic app/model seams and Mac-hosted XCUITest remain separate. No private touch injection is shipped and Mac-free physical touch is not claimed. |

## Appendix B — consolidated checklist

### P0

- [x] Adaptive QoS for non-real-time subtitle exports; AV1 exception proven and
  documented.
- [x] SnapshotTesting package and stable bottom-menu visual snapshot.
- [x] Hitch/FPS analyzer gate with an honest retained baseline.
- [x] Named simulator privacy preflight.

### P1

- [x] Dense/per-segment render reduction disposition and retained proof.
- [x] CADisplayLink scrub-clock audit and retained signpost proof.
- [x] Large-media peak-memory/cancellation evidence.
- [x] Deterministic app lane and Mac-hosted physical-XCUITest boundary.

### P2

- [x] `List` experiment disposition: rejected with prior regression evidence.
- [x] Export parallelization disposition: rejected after failed physical proof;
  no experimental AV1 implementation remains in the final candidate.
- [x] Thermal hooks, launch/dyld and VideoToolbox route audited.
- [x] SwiftMonkey objective adapted to deterministic public XCUI randomized
  smoke because the upstream project is archived.
- [x] Build reuse, two-worker parallel clones and optional timing sharding.

## Final candidate proof

- focused policy + visual snapshot tests: `18/18` PASS,
  `ios/Reports/TestResults/optimize-final-policy-snapshot-202.xcresult`.
- automation/analyzer/runner/sharding tests: `19/19` PASS.
- deterministic randomized smoke:
  `ios/Reports/BetaDeviceTest/optimize-randomized-runner-198/`.
- parallel clone proof:
  `ios/Reports/TestResults/optimize-parallel-sharding-198.xcresult`.
- generic iOS build: PASS,
  `ios/Reports/Logs/optimize-generic-ios-203.log`.
- connected iPad `01.01.71 (203)` basic features: `23/23` assertions, four
  visual snapshots, waveform/VAD idle and workflow failures `0`,
  `ios/Reports/BetaDeviceTest/optimize-final-basic-features-203/`.
- current iPad subtitle-only export: `task_priority=utility`, 360 frames,
  `2060.8ms`, `174.7fps`, memory start/end and render status `ok`,
  `ios/Reports/BetaDeviceTest/optimize-subtitle-only-export-qos-203/`.
- current burned-export launch was blocked by the intentional
  `hidden_in_current_surface` product gate before a render Task started. It is
  not counted as a failure or a current changed-feature pass; the retained
  `24.118s` burned proof plus policy/unit/generic evidence remains the boundary.
- AV1 rejected experiments and failure artifacts are retained under builds
  `199–201`; they are evidence for non-promotion, not product completion.
- Final Cut validation is deferred by owner direction.

## Reopen rule

No owner-free optimization item remains. Reopen a body/appendix item only with
a failing current-session measurement, a newly supported hardware route, or an
explicit owner gate in `docs/planning_queue/ACTION_ITEMS.md`.

## Runtime optimization backlog execution (started 2026-07-13)

Owner-directed consolidation of the rendering / media / oldest-device / core
discussion. The body + Appendix A/B above remains the original completed batch.
The items below are now being converted from planning into measured implementation
batches; an item is complete only when its own code, test/build and required-device
evidence are recorded. Profiling-first: do not rewrite before measuring.

### Goal & baseline

- Feel snappy on the **oldest iOS-supported device** in scope
  (`docs/project_reference/COMPATIBLE_DEVICES.md` is the source of truth). Other
  video apps feel instant; the current-iPad baseline is scrub `47.73fps /
  6.80ms-s hitch / render-spine CPU p95 ~99%`, and will be worse on the oldest.

### Profile-first gate (mandatory)

- Profile scrub / open / playback on the actual oldest iPad with the Instruments
  SwiftUI instrument (Long View Body Updates) + Time Profiler. Classify the
  dominant cost: (a) SwiftUI per-segment view/layout, (b) text measurement,
  (c) AVFoundation decode/thumbnail (esp. AV1 software decode on chips without a
  hardware AV1 decoder), (d) memory pressure. Do not build a render engine before
  profiling confirms (a).

Harness status (`01.02.13 (245)`):
`Scripts/run_oldest_ipad_instruments_ab.sh` now records same-device baseline /
candidate SwiftUI + Time Profiler traces, drives a 320-subtitle NLE playback
fixture, and fails closed on non-iPad-7 hardware unless explicitly run as a
rehearsal. `Scripts/analyze_instruments_trace.py` extracts Taption CPU/main-thread,
P/E-core, SwiftUI update, hitch/hang and dominant-stack categories. Current
iPad Pro 12.9-inch (6th generation) rehearsal classified the workload as
`swiftui_layout`, but the candidate did not improve it: sampled CPU `+1.452pp`,
main-thread CPU `+0.332pp`, SwiftUI updates `+8,660`, hitches/hangs unchanged at
zero. No render-spine promotion is justified. The actual iPad 7th-generation
trace plus scrub signpost and open/playback review remains mandatory. Evidence:
`docs/validation_evidence/optimize_instruments_harness_rehearsal_20260713.md`.

### Media path (likely oldest-device bottleneck)

Execution status (`01.01.99 (231)` candidate): local-file
`preferredMaximumResolution` hint was removed as a false proxy mechanism.
`VideoPreviewProxyService` now plans a real 720p proxy for medium tier and 540p
for low tier, exports it at utility priority after the first open, and reuses a
source-signature + target-resolution keyed bounded cache on later opens. Only
editor playback uses the proxy; original metadata, waveform, timeline/project
source and export ownership remain unchanged. Current-device proof is recorded
below; oldest-supported-device performance acceptance remains open.
Connected-iPad focused policy/cache/player/console proof is `14/14 PASS`. A real
3840x2160 HEVC source produced a 960x540 / 2.86MB proxy in `1.70s`; same-source
reopen reused it without another generation while selected URL, NLE source and
3840x2160 metadata stayed original. Debug/Release generic builds and normal-app
launch pass. Evidence:
`docs/validation_evidence/optimize_preview_proxy_20260713.md`.

- Proxy / low-resolution scrubbing media; full-resolution only for export.
- Move decode / thumbnail / waveform off the main thread.
- Avoid on-the-fly AV1→HEVC transcode on old devices (pre-transcode / cache).

### Persistent AV1 transcode — encode once, reuse ("_enc" sibling)

Execution status (`01.01.98 (230)` candidate): implemented a default managed
`Library/Caches/TaptionEncodedMedia` `_enc` cache for file-based AV1 sources.
Reuse requires an exact source size + modification time + duration signature;
stale/missing/empty outputs are removed. The cache is LRU bounded to 3 entries /
4 GiB, is included in Settings usage and Clear Cache, and leaves the original
untouched. Connected-iPad policy proof is `7/7 PASS`. A real 4K AV1 10-second
source encoded to `hvc1` in `13.25s`; the same-source reopen selected the identical
`_enc` with no prompt and no second transcode. Clear Cache preserves only the
currently selected `_enc` while reclaiming all other cache entries; the complete
policy set passes `8/8` on `01.01.98 (230)`. Debug/Release generic builds and
normal-app launch pass. Evidence:
`docs/validation_evidence/optimize_av1_enc_cache_20260713.md`.

- Owner idea (2026-07-11): when the app transcodes AV1 → HEVC, write the encoded
  output **once** as `<name>_enc.<ext>` (HEVC `.mov`/`.mp4`) next to the source
  (original folder) and/or into the source's Photos album, and **reuse it on later
  opens** instead of re-transcoding. This removes the single biggest oldest-device
  cost — repeated AV1 software decode/transcode on chips without a hardware AV1
  decoder.
- On open: if a valid `<name>_enc` exists (matches the source, not stale), load it
  and **skip transcode**. Keep the original file untouched.
- Owner files: `AV1HEVCTranscodingService` / `ContentViewModel+AV1Transcoding`.
  A `_HEVC` sibling-copy path already exists (see storage item KPD-053); repurpose
  it into an **intentional, reusable `_enc` cache with reuse-detection** rather
  than an unmanaged duplicate.
- Must manage (or it re-creates the 13 GB storage problem):
  - **Storage:** trades disk for speed → couple with eviction / a "manage storage"
    surface and include `_enc` files in Clear Cache + usage accounting (ties to
    KPD-053). Do not accumulate unbounded.
  - **Permissions:** writing next to the source needs file-write access; writing to
    Photos needs `PHPhotoLibrary` add authorization. Do not silently clutter the
    user's library — make it a managed cache and/or user-visible/opt-in.
  - **Validity:** invalidate `_enc` when the source changes (size/mtime/duration
    mismatch) so a stale encode is never used.
- Net: first open pays the transcode once; every later open is instant — highest
  value on the oldest devices lacking hardware AV1 decode.

### Codec encode/transcode via TaptionEncoder (AV1; extend to VP8/VP9)

Execution status (`01.02.13 (245)`): VP8/VP9 WebM routes are `implemented` using
the existing SwiftVLC/libVLC decode dependency and Apple HEVC/AAC encode path.
Both connected-iPad fixtures preserve 640x360 geometry, 5.008-second duration
and all `240384/240384` decoded Opus samples, then reuse the managed `_enc` cache
and advance playback. `.webm` document import now enters the same compatibility
prompt/cache/editor-open flow used for AV1. A focused cancellation run observed
task cancellation with zero temporary output leftovers. No new codec binary was
added. Evidence:
`docs/validation_evidence/optimize_vp8_vp9_inspection_20260713.md` and
`docs/validation_evidence/optimize_webm_hevc_execution_20260713.md`.

- Route codec decode/encode through **TaptionEncoder** — the route-based software
  codec structure being folded into Taption (`docs/project_reference/term_mapping.md`):
  `MediaCodecRouteOwner` / `CodecRoutePlanner` / `SW_AV1HEVCCodecAlgorithm` /
  `SW_SoftwareCodecBackendRegistry`.
- **AV1:** use TaptionEncoder's **AV1 codec** — software decode when there is no
  hardware AV1 decoder, then software HEVC encode → H.265 MP4/MOV output. The
  `_enc` persistent-transcode output above is produced by this path.
- **Add VP8 / VP9** as additional source codecs on the **same route model**
  (term_mapping: "이후 codec은 같은 route model에 하나씩 추가"). iOS/AVFoundation has
  no native VP8 encode and limited/absent VP8/VP9 support, so route them through
  TaptionEncoder's software backend exactly like AV1 (SW decode → SW HEVC encode →
  reusable `_enc`).
- Verify before shipping each codec (do not assume): software AV1/VP8/VP9 encode is
  CPU-heavy → pair with the QoS/thermal/adaptive levers and the encode-once `_enc`
  cache so old devices pay it once. Confirm codec-library licensing (e.g. SVT-AV1,
  libvpx) for a paid app via the same provenance gate as the WebRTC APM / TransNetV2
  items in `ACTION_ITEMS.md`.
- Completed execution gate: libVLC-decoded VP8/VP9 video and Opus audio feed an
  Apple HEVC/AAC writer; current-device duration/audio/cancellation/thermal/
  memory and managed `_enc` reuse proof is recorded above. Oldest-supported-iPad
  performance acceptance remains part of the device A/B gate below.

### Device-tier adaptive quality (hold device-max frame rate)

- **Invariant (owner): always run at the device's maximum refresh rate (120Hz
  ProMotion where available). Do NOT downgrade the frame rate to cope with load** —
  the high refresh is what makes it feel snappy. Adapt everything *else* to sustain it.
- Use existing `DeviceResourceManager` / `AdaptiveResourceGovernor` to sustain the
  max frame rate on old devices by lowering **render scale / preview resolution**,
  dropping to coarser **LOD**, reducing **overlay effects / shadows / waveform
  levels**, and using **proxy** media — never by capping the refresh rate.
- `CADisplayLink.preferredFrameRateRange` targets the device **maximum** (e.g.
  `.init(minimum: 80, maximum: 120, preferred: 120)`), not a lower cap. Frame-rate
  reduction is a last resort only under `thermalState == .critical`, after every
  quality lever is exhausted.

### Timeline render surface (only if profiling shows render-bound)

- Move segment VISUALS to one GPU/`Canvas` draw pass. ("Raw-level screen control"
  and "vectorize the segments" are two framings of this same axis; they fix
  rendering, not media decode.)
- Data model: segments in model space keyed by time/frame; fixed track height →
  a 1D frame interval `[startFrame,endFrame]` per segment (no 2-corner rect); a
  single viewport transform `(scrollOffset, zoomScale)` so scroll/zoom is O(1);
  cull to the visible frame range; guard float precision at high zoom (reuse the
  `frame_x` cache / boundary conventions). Reuse `TimelineRenderSurfaceOwner`
  seams — an extension, not a new engine.
- Hard rule: keep text editing native (`UITextView`/SwiftUI) for Korean IME,
  selection, VoiceOver, Dynamic Type, RTL. Hybrid: GPU-drawn track, native edit
  view only on the segment being edited.

### Whole-UI vectorization — NOT recommended (partial only)

- Do **not** convert the entire UI to vector / immediate-mode drawing. SwiftUI /
  UIKit already GPU-composite and redraw only what changed (retained); a full
  immediate-mode vector UI redraws everything every frame (overdraw) and can be
  **slower**. It also loses native text (IME / accessibility / Dynamic Type) and
  cannot vectorize raster video / thumbnails. Apply vector/GPU drawing **only** to
  the dense, per-frame-changing timeline segment / waveform surface; keep the rest
  native. It also does not fix the media-decode bottleneck.

### What "vectorize" actually means here — model data → primitive draw, one pass

- ✅ **Fast (the real meaning):** keep segments as **model data (a 1D frame
  interval, fixed height)** and draw them as **primitives (rounded rects / quads)
  directly in a single pass**. This is "vector-like" GPU/immediate drawing, and it
  is what makes a dense timeline cheap.
- ❌ **Slow / wrong tool:** turning each segment into a **vector image file
  (SVG/PDF asset)**. Segments are dynamic (width/position change on scroll/zoom,
  content changes on edit), so a static vector file must be re-parsed /
  re-rasterized per change; for what is essentially a filled rounded rect this is
  pure overhead. Vector *files* are only for complex, static, reused icons
  (toolbar glyphs / SF Symbols) — not the bottleneck.
- **Raster-tile cache is a separate, valid technique (old sprite trick):** do
  **not** cache the cheap dynamic segment rects/text; **do** cache the expensive,
  reusable **waveform / thumbnail tiles** as **in-memory textures** (invalidate on
  zoom), not as disk vector files.
- **Generation seam:** put segment model / draw-list generation in its own
  function/owner (cacheable, off-main, testable, matches `TimelineRenderSurfaceOwner`)
  — but the speed comes from *retained + culled* data, not from the separation itself.

### CAD-tool techniques worth borrowing (render axis only)

- The timeline is the same problem CAD / vector editors solve (pan/zoom over many
  primitives), so borrow their render architecture — but these fix **rendering,
  not media decode**, and you borrow the *architecture*, not a vector kernel.
- **LOD by zoom:** draw less detail when zoomed out — coarse blocks only; render
  per-segment text and full waveform/thumbnail detail **only when the segment is
  wide enough**. Reuse the existing waveform decimation levels
  (`WaveformLowResolutionCache`, 8 levels). (Highest-value, currently under-used.)
- **Tile cache:** tile the timeline along the time axis; cache rendered
  waveform/thumbnail tiles as **in-memory textures**; re-render only dirty tiles
  (invalidate on zoom/edit).
- **Local-origin rebasing:** at extreme zoom over long timelines, rebase to a
  local origin (CAD floating-origin trick) to avoid float jitter in `frame→x`;
  reuse the `frame_x` cache / boundary conventions.
- **1D culling + instancing:** the timeline is 1D, so cull by binary-searching the
  sorted segment start times (no quadtree/BVH needed) and draw visible segments as
  **instanced quads in one pass**.
- (Retained model + single viewport transform is already covered above; these four
  layer on top of it.)

### Concurrency / heterogeneous-core scheduling

- iOS exposes no manual core pinning. Express intent via GCD / Swift Concurrency
  QoS (`userInteractive` → performance cores, `utility`/`background` → efficiency
  cores); the OS places work. Use actors / `@MainActor` for isolation.
- Keep the main thread for touch input + UI + playhead only; offload decode /
  thumbnail / waveform / heavy compute to background queues; use
  `DispatchQueue.concurrentPerform` for data-parallel batches.
- Route work to specialized engines: Metal (GPU) for render, Core ML / Neural
  Engine for STT, VideoToolbox for decode/encode, Accelerate/vDSP for DSP.
- Export/transcode/STT QoS is already lowered (see Performance body); extend the
  same discipline to decode / thumbnail / waveform.

### Touch & Apple Pencil responsiveness

- Goal: minimize **touch-to-photon p95** for scrub / boundary-drag / select /
  Pencil. Gate on the measured `ui_touch` physical-slice touch-to-photon p95
  (ACTION_ITEMS Priority 1) — before/after, no gesture-correctness regression.
- **A. Capture fidelity + latency hiding:**
  - **Coalesced touches** (`event.coalescedTouches(for:)`) — consume all sub-frame
    samples (digitizer/Pencil up to ~240Hz) for smooth drag/scrub.
  - **Predicted touches** (`event.predictedTouches(for:)`) — draw ahead on velocity
    prediction to hide latency; correct on real arrival (can overshoot on sharp curves).
  - **Pencil estimated properties** (`estimatedProperties` /
    `touchesEstimatedPropertiesUpdated`) — react on the estimate, refine on update.
  - **Pencil hover** (Pencil Pro / M2 iPad, `UIHoverGestureRecognizer`) —
    pre-highlight targets before contact.
  - Branch on `UITouch.type` (`.pencil` vs `.direct`) to tune per input type.
- **B. Render / pipeline:**
  - Decouple capture from render: touch updates the model, **CADisplayLink** renders.
  - **ProMotion 120Hz** lowers input latency.
  - Low-latency Metal (`CAMetalLayer.presentsWithTransaction`) only on a measured
    need — A+B is usually enough for scrub/drag. PencilKit only if actually drawing.
- **C. Don't block the touch loop:**
  - Keep `touchesMoved` / gesture handlers **cheap** — model update only, offload
    heavy work off-main.
  - **Cheap hit-testing:** with the render surface, hit-test against 1D model
    intervals (binary search), not the view tree.
  - Gesture-recognizer tuning: `delaysTouchesBegan=false`, minimize simultaneous
    recognizers, drop needless `cancelsTouchesInView`.
  - Degrade non-essential render quality while a touch/Pencil is down; restore on release.
- Taption priority: (1) coalesced+predicted on scrub/boundary-drag, (2) light
  handlers + model-interval hit-test, (3) CADisplayLink render + 120Hz, (4) gesture
  tuning / Pencil hover / drag-time degrade.

### Additional optimization levers

Media / scrub:

- ★ **Tolerant seek while scrubbing:** `seek(to:toleranceBefore:toleranceAfter:)`
  with a loose tolerance during scrub; exact (`.zero`) only on release. Exact seek
  is slow.
- ★ **Thumbnails downsampled at decode** (not decode-then-scale): see Application
  plan. For still images, `CGImageSourceCreateThumbnailAtIndex` +
  `kCGImageSourceThumbnailMaxPixelSize`.
- **AVPlayer buffering:** `automaticallyWaitsToMinimizeStalling`,
  `preferredForwardBufferDuration`, preroll.
- **Waveform:** progressive / on-demand at the needed resolution only.

Memory (thin axis):

- ★ **`autoreleasepool { }` inside batch decode/thumbnail loops** → kill autorelease
  spikes (old-device OOM guard).
- **`NSCache` with `totalCostLimit`** + purgeable memory; evict under pressure.
- **Memory-mapped reads** (`Data(contentsOf:options:.mappedIfSafe)`) for large media.

SwiftUI / render micro:

Execution audit (`01.02.03 (235)`): a same-binary `01.02.01 (233)` physical
A/B tested a low-zoom empty text-layout fast path against the existing path on
the 180-second / 320-subtitle scenario. It reduced `textLayoutPassCache` misses
from `25` to `1` in both pairs, but whole-process CPU p95 medians were
`100.35%` (off) and `100.60%` (on), with frame drops `0/0`. Because the required
CPU improvement was not measured, the path remains launch-frozen and default
OFF (`AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH=1` is experiment-only). Build 235
bypasses even the eligibility scan while default OFF, restoring the original
production path; connected-iPad focused tests are
`75/75 PASS`, Debug/Release generic builds pass, and normal launch succeeds.
Evidence: `docs/validation_evidence/optimize_empty_text_pass_experiment_20260713.md`.

- ★ **Text-measurement cache:** memoize measured subtitle size by (string, width,
  font); stop re-measuring per frame.
- **Cut overdraw:** `isOpaque = true` on opaque layers; minimize blur/shadow;
  `layer.shouldRasterize` (+ `rasterizationScale`) for static shadows.
- `.equatable()` / EquatableView; stable `ForEach` identity; avoid `AnyView` in hot lists.

Scheduling / pacing:

- ★ **Frame time-slicing:** spread heavy batch work (thumbnails) across frames,
  N-per-frame with yields → no single frame blows the budget.
- **Predictive render:** use `CADisplayLink.targetTimestamp` to render for the next
  vsync, not now.
- **Scroll-velocity prefetch** + **idle-time speculative precompute** of the region
  about to enter the viewport.

Persistence:

- ★ **Derived-data disk cache:** persist `frame→X` maps, waveform, thumbnails keyed
  by (source id, version) → instant project reopen; invalidate on edit.

Binary / launch:

- `-Osize` + dead-code strip; On-Demand Resources; asset-catalog optimization.

### Application plan — verified iOS APIs (grounded in Apple primary sources)

> From the "concrete implementation" research (26 primary sources; its auto-synthesis
> returned a malformed placeholder, so this is written from the verified sources +
> Apple docs, not presented as adversarially-verified findings).

- **Proxy / low-res scrub media:** downscale with `AVAssetReader`/`AVAssetWriter`
  (pixel-buffer `kCVPixelBufferWidthKey`/`HeightKey`) or an `AVVideoComposition.renderSize`,
  or a low-res `AVAssetExportSession` preset. Scrub the proxy; switch to the original
  for playback/export. ⚠️ **Refuted:** `AVPlayerItem.preferredMaximumResolution` does
  **not** downscale local decode for a proxy — it constrains *download* resolution
  over expensive networks; do not use it as the proxy mechanism.
- **Off-main thumbnails / waveform:** `AVAssetImageGenerator.generateCGImagesAsynchronously(forTimes:)`
  (off-main) + `maximumSize` to decode downscaled; loosen `requestedTimeToleranceBefore/After`
  for speed; cancel in-flight on scroll. Waveform via `AVAssetReader` PCM downsample.
- **Old-chip decode reality:** query `VTIsHardwareDecodeSupported(_:)` before assuming
  hardware decode. Hardware **AV1 decode exists only on recent Apple silicon (~A17 Pro /
  M3 and later)**; older chips fall back to **software AV1 decode** (expensive) — which
  is exactly why the `_enc` / proxy / off-main levers matter most on the oldest devices.
- **Adaptive (with the max-FPS invariant):** `ProcessInfo.thermalState` +
  `thermalStateDidChangeNotification` and `isLowPowerModeEnabled` drive **quality**
  scale-back; `CADisplayLink.preferredFrameRateRange` targets device **max**. Low Power
  Mode is the one case iOS itself caps ProMotion to 60Hz — respect it, don't fight it.
- **Concurrency:** QoS (`userInteractive` for UI/touch; `utility`/`background` for
  decode/thumbnail/waveform/export). `DispatchQueue.concurrentPerform` for data-parallel
  batches — beware priority inversion (don't block a high-QoS thread on low-QoS work);
  prefer actors for shared mutable state; run AVFoundation reading/generation off-main.

### Acceptance / gate

- Before/after A/B on the oldest device (and the retained scrub scenario): scrub
  fps up, hitch ms/s down, CPU p95 down, open/playback smooth, **device-max refresh
  held**. No regression to editor text-editing correctness or accessibility
  snapshots. Promote only on a measured improvement.
