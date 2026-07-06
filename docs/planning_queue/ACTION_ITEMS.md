# ACTION_ITEMS.md

## Operating Rules

- This file is the single source of truth for every remaining Taption action
  item. Do not keep a separate live NLE queue, Whisper queue, roadmap queue, or
  handoff-only queue outside this file.
- Completed work and proof summaries move to
  `docs/planning_queue/complete_action_item.md`.
- Rejected experiments and false proof methods move to
  `docs/planning_queue/waste_action_item.md`.
- `docs/nle_engine/*`, `docs/speech_stt/*`, release notes, validation evidence,
  and Jammini handoffs are reference/proof ledgers only. If a future task still
  needs action, copy the action here and keep the other document non-live.
- UI / UX changes are allowed only when the owner explicitly requested them.
- UI / UX baselines may change when the owner explicitly requests a new
  direction; preserve unrelated behavior outside that requested scope.
- Broad simulator/full regression runs are owner-requested only. Default
  validation is focused test/build/log proof for the touched owner path.
- Connected iPad proof is preferred when the owner reports an iPad-only runtime,
  touch, playback, or STT symptom.

## Current Context

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- latest local checkpoint: `01.00.63 (120)`
- latest TestFlight result: build `120`, `VALID` / `INTERNAL_ONLY`, delivery UUID
  `11eede48-f022-43b7-83f5-6949bc34aa99`
- current release candidate: `01.00.63 (120)` archived/exported/uploaded;
  TestFlight build `120` is the latest delivery proof.
- latest connected-iPad install/launch proof: app `01.00.59 (116)` installed
  and launched on iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; app-container
  logs copied to
  `ios/Reports/Automation/20260706-075947-ipad-build116-install-launch-*`.
- latest connected-iPad NLE playback proof is
  `ios/Reports/NLEValidationMatrix/current-head-final-nle-playback-proof-20260702T152900Z-build108/`
  plus strict real-device proof gate
  `current-head-final-nle-real-device-proof-20260702T152900Z-build108-cpu66`.
  Latest connected-iPad visual proof is
  `ios/Reports/BetaDeviceTest/current-head-nle-visual-proof-20260702T153100Z-build108/`.
  Latest connected-iPad AV1 route/cancel proof is
  `ios/Reports/NLEValidationMatrix/current-head-av1-route-proof-20260702T153300Z-build108/`.
- latest release tag: `v01.00.19`
- current product direction: paid-upfront first public release, no ads in the
  public paid product, on-device Recognition included as a paid value pillar.
- current implementation priority: playback/NLE speed, visible UI breakage
  guards, Recognition quality/lifecycle proof, paid-release cleanup.
- 현재 AV1 release path는 direct original-AV1 editor playback이 아니라 AV1
  detection -> HEVC compatibility transcode -> native AVPlayer editing이다.

## Live Action Item Order

- remaining live action item count: `12`
- current active order: `1 / 12`
- current active item: `nle-render-engine-restructure-retained-surfaces`
- Detailed completed proof context for the live queue moved to
  `docs/planning_queue/complete_action_item.md`; current executable evidence
  remains under `docs/validation_evidence/` and `ios/Reports/`.
- Current blockers by item (0-based blocker index; maps to the order list
  below by `index + 1`):
  0. NLE render engine restructure: owner-approved full teardown; live audit
     now accounts this item as safely blocked. Slice-0 local prerequisites now
     landed: screenshot diff harness/parity scripts, AutomationLogger hot-path
     retained-handle hardening, vDSP waveform extraction, retained-engine
     analyzer profile, fullscreen scrub seek coalescing, and the actual
     simulator screenshot parity capture, `timeline_drag_preview_updated`
     payload/sink guard, launch-resolved flag freeze, and C1xx cache-lane
     freeze. Slice-0 local gates are now closed except for the device-conditional
     diagnostics drain follow-up if slice-1 proof still shows diagnostic I/O
     pressure; go/no-go is the slice-1 retained-surface/device proof (120Hz
     playhead at zoom>1 with flag-on CPU <= flag-off).
  1. Touch latency: physical two-finger slice UITouch proof is still required;
     internal replay remains separate. Physical UITouch evidence is now
     scheduled to be captured during the render-engine gesture slice.
  2. iPad keyboard stuck dismissal: a focus-reacquisition source fix is pushed,
     but affected-workflow real-device logs and closure proof are still required.
  3. Manual VAD menu: VAD now stays idle on load, the bottom-menu `VAD` popup
     can start explicit detection, Auto Caption runs VAD preflight when needed,
     and the popup can deep-link to the existing advanced VAD settings.
  4. Manual VAD-linked cut boundaries: existing media-load cut candidate
     background scan stays provisional, and manual VAD now also triggers a
     provisional cut-candidate scan/merge foundation. Current runtime
     candidates persist through local project save and autosave env, while
     precise cut-boundary detection, ruler edit handles, magnetic snapping, and
     Whisper edge forcing remain open.
  5. Recognition model lifecycle: Medium manifest-accepted install/relaunch
     proof and VAD accuracy acceptance are still open; choosing an alternate
     acceptable Medium model is an owner/product decision if the current model
     route remains unavailable.
  6. Photos album project reopen: C168 closed the source/simulator/build side
     of shared Photos-backed split-clip restore, but the owner now reports that
     reopening an album-backed project file no longer loads the video. Fresh
     connected-iPad manual reopen behavior proof and recovery routing are live.
  7. App Store closeout: tracked TestFlight VALID probe summaries are accepted
     when ignored local logs are absent, but account-side App Store Text,
     metadata, privacy, screenshots, review notes, and paid pricing are
     owner/account decisions and remain unverified.
  8. NLE compatibility: local Taption package/FCPXML compatibility gates pass;
     LumaFusion/VLLO project formats stay blocked, and connected-device
     multiclip touch proof remains open.
  9. iPhone support: Release `TARGETED_DEVICE_FAMILY` is now audited against
     the evidence JSON; low-end phone connected-device performance proof and an
     owner release-scope decision are required before changing release target
     family.
  10. High-tier STT1/STT2/VAD: split-source audit false-fails are fixed and the
     public/default STT2 path remains blocked by owner enablement.
  11. RNNoise: required blocked reasons are now structurally enforced; model
     license/App Review approval plus connected/low-end performance proof remain
     required before user-visible UI.
- order:
  1. `nle-render-engine-restructure-retained-surfaces`
  2. `touch-latency-procreate-class-input-pipeline`
  3. `ipad-keyboard-spurious-popup-stuck-dismissal`
  4. `manual-vad-menu-and-explicit-speech-region-detection`
  5. `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`
  6. `recognition-model-lifecycle-hardening`
  7. `photos-album-project-reopen-video-restore-regression`
  8. `app-store-closeout`
  9. `nle-project-compatibility-and-multiclip-editing`
  10. `ipad-portrait-refinement-and-iphone-support`
  11. `high-tier-stt1-stt2-vad-ensemble`
  12. `rnnoise-audio-noise-reduction`

## 대표님 확인 필요 / Owner Decision Queue

- These are not delegated implementation tasks. Keep them blocked until the
  owner/account/legal decision is explicit, then route the resulting
  implementation/proof back into the live item above.
- `owner-decision-retained-engine-release-policy`: decide when the retained
  engine/spine/surface flag may move from default-off local proof to internal
  TestFlight default-on or public default-on. Required proof before approval:
  flag-on connected-iPad 120Hz/119Hz+ display-fps sample, frame drops `0`,
  flag-on CPU <= flag-off, screenshot parity, and rollback still available.
- `owner-decision-retained-engine-metal-threshold`: decide the measured miss
  threshold that authorizes a Metal phase after the CALayer retained-surface
  end-state. Metal must not start while it would keep two long-lived rendering
  paths alive without device evidence.
- `owner-decision-dense-subtitle-aggregation`: approve or reject the visible
  tradeoff where non-active dense subtitle spans render as aggregate strips in
  fullscreen timelines. Required boundary: aggregate is paint-only, individual
  segment hit-testing/accessibility remain intact, and active/selected/edited/
  handle-target spans promote to detail without model mutation.
- `owner-account-app-store-closeout`: create/verify App Store Connect app
  version text, metadata, privacy answers, screenshots, review notes, and paid
  pricing tier from the actual account UI.
- `owner-decision-high-tier-stt2-public-exposure`: decide whether STT2 /
  high-tier STT+VAD ensemble can be exposed publicly or by default. Until then,
  single-model Recognition remains the default path.
- `owner-decision-medium-model-route`: if the current Medium route remains
  unavailable, choose an acceptable replacement Medium model only with
  Taption-controlled manifest/checksum/byte-count and connected-iPad
  post-relaunch persistence proof.
- `owner-decision-iphone-release-target`: keep Release iPad-only until the
  owner approves iPhone target expansion and low-end phone connected-device
  performance proof exists.
- `owner-decision-rnnoise-license-app-review`: accept the RNNoise model
  artifact license/App Review/privacy wording route, or choose a replacement
  artifact before any user-visible integration.
- `owner-decision-lumafusion-vllo-native-project-formats`: keep LumaFusion
  `.lfpackage` and VLLO native formats blocked unless documented schema,
  vendor permission, or accepted user-owned export samples are provided.

## P0. Complete NLE / Playback Speed

### `nle-render-engine-restructure-retained-surfaces`

- Owner request (`2026-07-06 KST`): the app still stutters after the C-series
  checkpoints and the slice 1-6 leaf-isolation work. The owner explicitly
  approved a full render-architecture teardown ("구조를 갈아 엎어서라도") with
  the target: Final Cut Pro / LumaFusion-class responsiveness — fast on
  low-end iPads, locked 120Hz on ProMotion devices. The owner also explicitly
  requested (a) an enforceable wrapper/helper-minimization directive against
  AI-coding layer accretion, and (b) concrete hardware-utilization work. For
  THIS item only, the owner grant covers the normally protected timeline
  files (`TimelineViewportCanvas.swift`, `TimelineViewportState.swift`,
  `SubtitleFrameTrackView.swift`, trackpad surfaces, segment visuals); pixel
  parity is still mandatory (no visible UI/UX change without a separate
  owner request).
- Symptom: whole-screen jank during playback, pan/pinch, and global-canvas
  drag on hardware where heavier NLE apps are smooth.
- Root-cause audit (verified at current HEAD, `2026-07-06` multi-agent audit;
  anchor on symbols, not line numbers — the files churn):
  1. Zero retained/GPU surfaces. Every timeline surface (waveform, ruler,
     clip boxes, mini-map, segment chrome, static-text tiles) is an
     immediate-mode SwiftUI `Canvas` CPU-rasterized on the main thread with
     `rendersAsynchronously: false`; the only CALayer in the app is the
     `AVPlayerLayer`. Scrolling is `.offset(x:)` re-layout — a NEW body
     evaluation and tree diff per visual change, not a layer transform. This
     is the structural reason 120Hz is unreachable: the per-frame unit of
     work is "rebuild, diff, re-rasterize a view tree" where an NLE's is
     "update a transform".
  2. Three unsynchronized CADisplayLinks (two `TimelinePlaybackRenderClock`
     instances — waveform panel + subtitle track — plus
     `TimelineDragPreviewClock` during drags), each publishing `@Published`
     per device-pixel of motion, each re-evaluating its entire
     `GeometryReader`/content pipeline (the subtitle track closure is a
     ~1,500-line layout/cache/text pass), twice per frame, unsynchronized.
     `TimelinePlaybackRenderClockPublishPolicy` caps high zoom at 24Hz — a
     workaround for CPU-bound drawing, not a fix.
  3. Fan-out: `playTimePublisher` has 7 live subscribers; a fresh
     `Task { @MainActor }` is allocated per observer tick
     (`ContentViewModel+MediaOpen`); gesture ticks publish through
     `TimelineInteractionStateStore` whose reader fences wrap essentially
     the whole editor in `AnyView`-erased closures; `ContentViewModel` is an
     81-`@Published` monolith.
  4. The C1xx accretion pyramid: ~19 cache/policy/owner types and ~287
     unique c1XX identifiers sit on the hot path; many burn CPU building
     signature structs/dictionaries per body evaluation just to CHECK their
     cache. The subtitle track alone owns 9 `@StateObject` caches plus the
     C110/C111 shadow bus, dense-primitive reducer, c137 hit-test overlay,
     and a 4-layer `TimelineFrameXCoordinateCache` stack that materializes a
     `(0...totalFrames)` coordinate array.
  5. Main-thread diagnostics tax: `AutomationLogger` synchronously allocates
     an `ISO8601DateFormatter` per call and does open/seek/write/close file
     I/O per event on the calling thread across ~5 diagnostic streams with
     40-70-field dictionaries; per-tick diagnostic structs/strings are built
     even when nothing is logged.
  6. Hardware idle: zero Metal, zero Accelerate/vDSP anywhere (waveform
     extraction is a scalar Int16 walk; `DeviceResourceManager` degrades low
     tier to 48pts/stride-4 purely to mask that cost); no `drawingGroup`;
     async-canvas flags default off; `CAFrameRateRange(minimum: 30, ...)`
     invites ProMotion demotion.
- Target end-state (the three-domain engine; backend-agnostic seam):
  1. `TimelineSnapshot`: immutable, versioned document/geometry model built
     OFF-MAIN only on edits (documentVersion bump from existing mutation
     funcs — no undo/command-queue rework). Replaces the per-eval signature
     economy: caches become unnecessary when geometry is rebuilt only on
     documentVersion change. Memory O(segments), never O(frames).
  2. `TimelineRenderClock`: ONE CADisplayLink
     (`preferredFrameRateRange(minimum: 80, maximum: 120, preferred: 120)`
     on ProMotion; tier-capped strictly by `DeviceResourceManager` profile so
     120Hz proof devices are never capped) samples AVPlayer time READ-ONLY
     via `CMTimebase` on the item timebase plus latest gesture state, and
     emits a POD `FrameInput` (time, offset, scale, dragOverlay) — no
     Combine, no SwiftUI invalidation on the hot path. The source-FPS
     AVPlayer periodic observer stays EXACTLY as-is for model bookkeeping
     (NLE_GOAL_PROTOCOL non-negotiable).
  3. Retained CALayer surfaces hosted in UIKit behind the EXISTING
     `TimelineViewportCanvas` ~30-param init facade (both call sites —
     waveform panel, subtitle track — stay untouched): scroll = container
     layer bounds/transform mutation inside a `CATransaction` with implicit
     animations disabled (CoreAnimation server-side); playhead = 1px
     transform-moved layer; waveform = background-rendered CGImage tile
     layers keyed in SOURCE space (existing invariant), NSCache byte-cost
     limit + memory-warning flush; ruler = tile strips + pre-baked
     digit/timestamp bitmap table; subtitle track = pooled CALayers reusing
     the EXISTING TextKit raster path verbatim for pixel parity (no SDF/glyph
     atlas — open-vocabulary CJK); selection/highlight = single layer
     mutation (obsoletes the C110/C111 bus).
  4. Metal is a phase-3 backend upgrade behind the same (Snapshot,
     FrameInput) seam — one `CAMetalLayer` per panel, `CAMetalDisplayLink`,
     instanced segment quads in persistent `MTLBuffer`s, waveform zoom-bucket
     texture pyramid, TextKit-sourced tile atlas — pursued ONLY if the
     CALayer end-state misses the ratcheted CPU budget on-device. The
     measured bottleneck today is CPU, not GPU; whole-strip Metal is the
     longest two-parallel-paths bridge and never gates any deletion.
- Slice plan (each behind a launch-resolved flag, device-gated, legacy path +
  its caches + their unit tests + their analyzer gate requirements deleted
  together in the slice AFTER two consecutive device passes — never
  wholesale, never while the rollback flag still points at a cache-dependent
  SwiftUI path):
  0. Pre-engine prerequisites (remaining live work only; completed slice-0
     support pieces moved to `complete_action_item.md`):
     - If device proof still shows diagnostic I/O pressure, finish the broader
       `InteractionDiagnosticsLogger` ring-buffer / utility-QoS drain follow-up
       without changing automation log schema.
  1. Spine proving slice (go/no-go for the whole program):
     `TimelineSnapshot` builder + single `TimelineRenderClock` + FrameInput
     mailbox driving ONLY a new playhead CALayer behind a flag; legacy
     clocks untouched. Device proof: 120Hz playhead motion at zoom>1
     (currently capped 24Hz by C112/C148 policy) with flag-on CPU <=
     flag-off on the connected-iPad text-visible probe. Delete the playhead
     detachment watchdog in the following slice (playhead X and viewport
     offset derive from the same snapshot in the same CATransaction —
     desync becomes impossible by construction).
  2. Waveform CGImage tile layers (source-space keys; delete
     `WaveformColumnRenderCache` FNV fingerprint + `.id()` Canvas teardown
     path after proof).
  3. Ruler tile strips + digit/timestamp pre-render table (delete
     `TimelineRulerRenderDataCache` dual live/retained paths + two static
     LRUs after proof).
  4. Mini-map layers (baseline is post-C163 batched paths; this slice also
     owns deleting the fresh C149 `SubtitleGlobalCanvasSnapshotGeometryCacheOwner`).
  5. Subtitle track pooled CALayer scene LAST (it owns the measured 77.4%
     text-visible headline but is highest parity risk). Sub-slices: static
     chrome -> highlight-as-single-mutation -> drag/handles. Prerequisites
     in the same PR chain: behavioral geometry tests on the scene builder;
     owner-approved rewrite of source-literal tests (e.g.
     `NLEClipStripTimelineLayoutTests` pins cache source text); engine
     analyzer profile replacing the c103/c104/c115/c116/c119/c122-c125/
     c132/c137 gate requirements. Then delete: the 9 `@StateObject` caches,
     C110/C111 shadow bus, dense-primitive reducer, c137 overlay, the
     4-layer FrameXCoordinateCache stack (both instantiation sites incl.
     trackpad), and the 4 near-duplicate DiamondHandleView copies.
     - Fullscreen dense-subtitle aggregation (`2026-07-06` owner intake):
       when fullscreen timeline navigation/scrub is slow and subtitle
       segments are too dense to inspect individually, do NOT draw every
       segment as a full detail object. Add a paint-only aggregate strip pass
       that coalesces adjacent visible subtitle spans into merged rect/layer
       runs while preserving active/hover/edit-target segments as detail
       layers. Desktop source-app parity anchor:
       `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/timeline/paint_passes.py`
       `build_aggregate_vector_subtitle_paint_plan(...)` plus
       `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/timeline/timeline_paint.py`
       `_draw_vector_subtitle_strips(...)`; roughcut paint also has
       `coalesce_roughcut_paint_markers(...)`. Acceptance: the dense mode is
       visual-only, never mutates subtitle model rows, never hides the active
       or hovered segment, and has a focused planner test plus fullscreen
       device proof comparing aggregate-on vs aggregate-off navigation cost.
       Owner distribution hint: Dex owner = retained subtitle-track scene
       implementation/proof; 보조1 = desktop parity audit; 보조2 = scene
       builder/test plan; 보조3 = fullscreen device-proof checklist; 크PD =
       file-scoped review of aggregate threshold and model-mutation boundary;
       device proof = connected iPad fullscreen scrub/navigation; release
       proof = none until the retained subtitle-track slice passes twice.
       Root-cause/fix path to record in the implementation brief: treat the
       observed drag/touch delay as touch-to-photon delay until proven
       otherwise, with the leading hypothesis that fullscreen dense timelines
       force too much post-touch work: every gesture tick can fan out through
       SwiftUI/Canvas re-evaluation, multiple render clocks, per-visible
       subtitle detail drawing, cache-signature checks, and non-snapshot
       hit-testing. The fix is NOT a gesture-only patch: (a) measure
       touch-down/move -> first visual-change with os_signpost/CADisplayLink
       timestamps; (b) choose dense mode from visible pixel density
       (`pps`, zoom, visible segment count, min segment width) and route
       non-active segments to aggregate rect/layer runs; (c) keep active,
       hovered, selected, edited, and handle-target segments on the detail
       path; (d) drive fullscreen drag through the single
       `TimelineRenderClock` / `FrameInput` mailbox and retained layer
       transforms; (e) move hit-testing to sorted `TimelineSnapshot` arrays
       with binary search; (f) prove aggregate-on lowers fullscreen
       scrub/navigation CPU and touch-to-photon p95 without changing visual
       parity outside intentionally aggregated dense spans.
       CPD review additions (`20260706T135054Z-cpd`, accepted with
       modifications): before starting aggregation, promote the
       touch-down/move -> first visual-change os_signpost/CADisplayLink
       measurement to a go/no-go gate so dense detail drawing is proven to be
       a material contributor rather than assuming it. Dense-mode switching
       must use hysteresis/debounce so `pps`/zoom/visible-count thresholds do
       not thrash between aggregate/detail during scrub. Aggregate spans must
       remain paint-only: tap/drag/hit-test still resolves to the correct
       individual segment from `TimelineSnapshot`, selected/edited segments
       promote to detail without a visible pop, and VoiceOver/accessibility
       elements for individual segments are preserved. Device proof must fix
       the same clip, gesture path, cache state, and device tier for
       aggregate-on/off comparison before claiming the UI policy improved
       fullscreen drag/touch response.
  6. Input pipeline: GestureIntent sampled at vsync into FrameInput;
     coalesced/predicted touches (extend the proven
     `TimelineTrackpadTouchSurface` pattern); recognizers on the host view;
     read-only binary-search hit-testing against sorted snapshot arrays
     (may land earlier); port `TimelineSubtitleSegmentTouchSelectionPolicy`
     / `SubtitleFrameTrackGestureManager` policy structs VERBATIM (their
     pure tests are the only automated coverage of proofed gesture areas);
     drag preview rides FrameInput -> delete `TimelineDragPreviewClock`.
     Capture touch-timestamp -> os_signpost touch-to-photon intervals here:
     this produces the physical two-finger UITouch evidence blocking live
     item `touch-latency-procreate-class-input-pipeline` (simulator drags
     are inadmissible per waste ledger).
  7. Fan-out teardown, one publisher per PR, in fan-out order, each deletion
     preceded by measured publish-count-zero device evidence
     (`swiftui_playback_publish_budget` counters): playTimePublisher's 7
     subscribers -> 0; interaction-store fences narrowed; AnyView removal
     from the widget host; `PlaybackSessionModel` (~10 props) split out of
     the 81-`@Published` monolith. Removal with zero counts — not
     coalescing that measures skipped_count=0 (anti-C102/C103 lesson).
  8. Closeout: ratchet `TEXT_VISIBLE_CPU_P95_MAX` 80 -> 40 only after two
     consecutive passing device runs on the new subtitle-track path
     (separate owner-approved scripts-only PR); decide Metal phase-3 by
     measured budget; delete remaining bridge flags.
- Wrapper/helper minimization directive (owner-mandated, binding for all
  engine work and all future hot-path changes):
  1. A new type (cache/policy/owner/wrapper/helper) may be added on the
     render hot path ONLY with a deletion-manifest entry naming the existing
     layers it replaces; manifest approval by Dex, no mechanical ratio.
  2. Zero per-frame heap allocation on the render hot path (no per-tick
     Task/dictionary/string/array construction), enforced by an
     XCTMemoryMetric zero-growth test per surface.
  3. Diagnostics are compiled off the hot path: os_signpost + POD ring
     buffer; verbose paths DEBUG-only; no diagnostic struct/string built
     unless its sink is enabled.
  4. No `AnyView` on hot paths; no new `@Published`/`@StateObject` cache on
     timeline surfaces (grep CI gate).
  5. Legacy path deleted in the slice immediately following its device
     proof — parallel old/new paths may not coexist past one slice.
  6. Existing source-literal tests are grandfathered per-area: each is
     removed only in the same PR that lands its behavioral replacement,
     with owner approval.
- Hardware utilization checklist (fold into the slices above):
  - CoreAnimation server-side scroll (bounds/transform mutation, batched
    CATransaction, implicit animations disabled) instead of `.offset`
    re-layout.
  - ProMotion pacing: `preferredFrameRateRange(min 80, max 120, preferred
    120)`; remove min-30 ranges that invite demotion; idle-pause the link
    (keep emitting display-fps evidence during probe windows so
    `--min-display-fps 119` still passes).
  - `CMTimebase` read-only sampling for inter-frame playhead interpolation.
  - Accelerate/vDSP for waveform peaks; consider vImage for tile scaling.
  - Background TextKit rasterization into NSCache (byte-cost limits +
    memory-warning flush); pre-baked digit/timestamp bitmaps for ruler.
  - Coalesced + predicted touches on all timeline gestures; vsync-aligned
    input application.
  - os_signpost intervals + MetricKit for touch-to-photon and frame-time
    evidence; true-vsync frame_time from CADisplayLink timestamps.
  - `DeviceResourceManager` tier -> quality profile (tile resolution,
    waveform density, fps cap) — caps keyed strictly off tier; low-end
    gets fewer pixels, never a different architecture.
  - AVPlayerLayer stays the video path; MediaCodecRouteOwner seam untouched.
- Dex owner: entire item (implementation, device proof, deletions).
- Dex 확인: slice-1 go/no-go device proof before any teardown; each surface
  deletion after two consecutive device passes; gate-profile fork approval.
- Jammini owner: none (support-slice reviews only, on request).
- Jammini 승인 필요: none.
- 병렬 목표: slice-0 items are parallelizable (logger, vDSP, harness,
  profiles); surfaces migrate strictly in the listed order afterward.
- Owner files (initial): `ios/Taption/UX/Release/TimelineInteractionState.swift`,
  `ios/Taption/UI/Release/TimelineViewportCanvas.swift`,
  `ios/Taption/UX/Release/TimelineViewportState.swift`,
  `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`,
  `ios/Taption/UI/Release/WaveformPanelView.swift`,
  `ios/Taption/UI/Release/DetailedWaveformView.swift`,
  `ios/Taption/UI/Release/TimelineRulerView.swift`,
  `ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift`,
  `ios/Taption/Core/Common/Diagnostics/AutomationLogger.swift`,
  `ios/Taption/Core/Release/Media/AudioWaveformExtractor.swift`,
  new `ios/Taption/UX/Release/TimelineSnapshot.swift`,
  new `ios/Taption/UX/Release/TimelineRenderClock.swift`,
  new `ios/Taption/UI/Release/TimelineTrackHostView.swift`,
  `ios/Scripts/*` analyzer gate profiles.

### `touch-latency-procreate-class-input-pipeline`

- Symptom: touch response feels slow during editing.
- Current evidence:
  1. `20260705T062754Z-touch-two-finger-replay-postpush` connected-iPad
     XCUITest internal replay passed with analyzer `failures: []`; replay counts
     were mode `2`, visual `2`, request `1`, drag summary `1`, model commit
     `1`, and replay source `6`. This remains a replay anchor only, not
     physical proof.
  2. `20260705-153310-touch-physical-two-finger-postpush-check` physical gate
     copied fresh app-container logs and intentionally failed the physical
     requirement: mode/visual/request/drag-summary/model-commit physical counts
     all remained `0`, while replay counts stayed present. Keep this item open
     until a real manual production observation or XCTest body emits non-replay
     UITouch evidence.
  3. `2026-07-05 KST` continuation check on `main` commit `48fc2d98e` installed
     and launched the current build on connected iPad
     `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, collected fresh app-container
     automation/input logs under
     `ios/Reports/Automation/20260705-210752-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E*`,
     and reran the live gate audit with current host and device-lock status.
     Device lock was OK (`passcodeRequired=false`, `unlockedSinceBoot=true`);
     the item remains blocked only by host Automation Mode
     `host_automation_mode_on_demand_timeout` and the still-missing physical
     same-direction two-finger UITouch slice proof.
  4. `2026-07-06 KST` latest speed/keyboard/waveform context: completed
      C-series NLE response, waveform/cache, launch-path, subtitle-generation,
      global-canvas, and touch-harness hardening slices through C163 have moved
      to `docs/planning_queue/complete_action_item.md`. The live touch item
      remains open only because current-session physical same-direction
      two-finger UITouch slice proof is still missing.
  5. Completed C162/C164-C170 source, simulator, build, install, album restore,
     coalescing, and frame-timing instrumentation history has moved to
     `docs/planning_queue/complete_action_item.md`. It remains context only;
     the live blocker is still the current-session physical UITouch proof.
  6. `20260706-073711-ipad-physical-two-finger-slice-manual-build115-smoke`
      installed and launched app `01.00.58` build `115`, staged the
      `touch_keyboard_fixture`, and copied current app-container logs. Fixture
      readiness passed for session `A1BF752A-35B4-4467-8804-C466B2D5E6CE`; the
      trackpad surface was enabled
      (`touch_trackpad_surface_two_finger_slice_enabled_count=3`), but
      `touch_trackpad_sample_count=0`,
      `input_touch_trackpad_drag_summary_record_count=0`, and
      `touch_trackpad_physical_slice_missing_hint=surface_enabled_no_uitouch`
      kept the physical gate open. This supersedes the build `114` smoke as the
      latest readiness/enabled-surface proof, but it is not physical UITouch
      closure proof.
- Remaining actions:
  1. Keep any future physical same-direction two-finger drag as a separate
     proof row if XCTest or manual production observation can emit real UITouch
     evidence with `touch_event_source=ui_touch`; do not merge it with the
     internal replay row.
  2. Rerun connected-iPad comprehensive proof with
     `--require-xcui-trackpad-two-finger-slice-proof` only after the physical body
     can emit current-session slice mode, visual, request, drag-summary, and
     model-commit evidence.
  3. For the manual route, use the runbook command with
     `INSTALL_AND_LAUNCH_FIRST=1`, `PREPARE_TOUCH_FIXTURE_FIRST=1`, and
     `FIXTURE_READY_TIMEOUT_SECONDS=30`, `MANUAL_PROOF_WAIT_SECONDS=90`, and
     `POST_MANUAL_GESTURE_SETTLE_SECONDS=2`, then perform the real
     same-direction two-finger slice only after the editor, timeline ruler, and
     Timeline Trackpad are visible.
  4. Keep touch widget, playhead, subtitle boundary handles, red slice handle,
     and global canvas movement as separate report rows so future regressions do
     not hide under one broad touch pass.
  5. Batch connected-iPad proof with the NLE UI proof pass when the waveform/clip
     unification, subtitle-slice conflict, and clip-delete routes are ready; keep
     detailed logs for precise debugging instead of treating install success as
     behavior proof.
  6. Evaluate remaining non-NLE-engine acceleration ideas that can produce a
     large speed jump before or alongside a full `100% NLE` architecture pass.
     Completed source/simulator/build/runtime slices through C170 are archived in
     `complete_action_item.md`; they are no longer live blockers. Use the fresh
     `interaction_frame_budget` / `swiftui_playback_publish_budget` fields
     before choosing retained CALayer/Metal-backed timeline surfaces, edit-time
     proxy frame snapshots for scrubbing, true layoutSubviews counting, or
     another primitive reduction. C117 sent/source, C114 hit-test-only
     primitive, C116/C119 text cache, C124 pruning, and C132 layout cache gates
     are no longer active blockers.
  7. For the waveform/VAD cache slice, keep the closure gate separate from
     physical UITouch closure: install the dirty source on device and capture a
     reload session whose app-container logs contain `cache_hit=true` with
     `cache_source` equal to `disk`, `memory`, `combined_disk`, or
     `combined_memory`. Treat installed-build `116` logs without these fields
     as device-inside state evidence only.
  8. Preserve the source-space / timeline-space invariant for NLE cache work:
     source-media waveform/VAD disk caches may feed timeline rendering and
     Recognition preflight, but timeline edits such as clip trim/move/delete
     must not write edited ranges back into source-space disk cache entries.
  9. After freeing iPad staging space, install current HEAD and run the same
     media twice or relaunch/reopen to prove current-source runtime reuse with
     `waveform_speech_region_loaded cache_hit=true cache_source=disk` and, for
     the combined reader, `nle_multisource_waveform_vad_combined_load_completed`
     with `cache_source=combined_disk` / `speech_region_cache_source=combined_disk`.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`

### `ipad-keyboard-spurious-popup-stuck-dismissal`

- Owner request: a real iPad session showed the software keyboard suddenly
  popping up and then refusing to disappear; add a fix item based on current
  device logs.
- Current evidence:
  1. Standard iCloud lookup under `~/Library/Mobile Documents/**/TaptionLogs`
     found the TaptionLogs folder but no `TaptionLogs-*.txt` payload in this
     session, so the implementation pass must first collect the latest
     app-container/iCloud log from the affected iPad.
  2. Latest local device automation logs contain keyboard/text-focus diagnostic
     fields, but they are not enough to prove the specific stuck-keyboard
     incident without the owner-session log.
  3. Completed popup cleanup, focus reacquisition fixes, keyboard extractor
     improvements, focused tests, generic builds, and non-repro/current-session
     log collections have moved to `docs/planning_queue/complete_action_item.md`.
     They are source/build/log context only; they do not replace the missing
     affected owner-session stuck-keyboard workflow proof.
- Remaining actions:
  1. Capture the affected iPad's latest Taption log and narrow the event chain
     around `keyboard_visible`, `keyboard_height`,
     `keyboard_retention_active`, pending explicit keyboard hide, first
     responder registration, and `text_focus` phases.
  2. Re-run the owner-reported workflow on device and confirm whether any path
     still opens the keyboard without an explicit subtitle text edit request,
     including playback selection sync, timeline navigation, keyboard-retention
     responder, preserved focus acquisition, and subtitle editor transfer.
  3. If the behavior persists, fix the remaining dismissal path so outside tap,
     explicit keyboard hide, leaving edit mode, clip/timeline selection, popup
     presentation, and playback/navigation cancel pending focus acquisition,
     release keyboard retention, and resign any stale first responder.
  4. Keep intentional keyboard-preserving flows intact: owner-enabled text edit,
     LOCK/continuous subtitle editing, subtitle editor transfer, boundary drag
     preservation, and hardware-keyboard navigation must not regress.
  5. Capture connected-iPad proof that the keyboard does not reappear or remain
     stuck after the reported workflow, then move the item only if that proof is
     current-session and matches the affected owner path.
- Owner files:
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
  - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift`
  - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`

## P0. Recognition / Whisper / STT

### `manual-vad-menu-and-explicit-speech-region-detection`

- Owner request: remove automatic VAD when files are loaded, then add a `VAD`
  menu immediately to the right of `Auto Caption` so speech-region detection
  starts only after the user opens a detailed VAD settings popup and confirms.
- Current progress:
  1. Manual VAD source work is implemented locally: media open no longer starts
     speech-region detection automatically, the bottom-menu `VAD` popup starts
     explicit detection after confirmation, Auto Caption can run VAD preflight
     when needed, and runtime VAD speech ranges follow local NLE edits.
  2. Completed waveform/VAD progress-publish, visible partial-cache application,
     runtime-only export guards, and standalone VAD priority/publish
     optimization history has moved to
     `docs/planning_queue/complete_action_item.md`.
  3. Remaining blockers are connected-iPad visual proof only: prove no-auto-VAD
     on media open, prove the popup starts detection only after confirmation,
     and prove overlays stay synchronized after physical multiclip edits.
- Remaining actions:
  1. Capture connected-iPad visual proof that media open does not automatically
     run VAD and the bottom VAD popup starts detection only after confirmation.
  2. Capture connected-iPad visual proof that VAD overlays stay synchronized
     after physical multiclip trim/move/delete routes.
- Owner files:
  - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`

### `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`

- Owner request: when the user runs `VAD`, also run desktop-style cut-boundary
  detection to find joined visual cuts precisely. Keep the existing background
  cut candidate scan as a provisional helper, persist confirmed/editable cut
  boundaries in the project, show them on the ruler with triangle handles, make
  them magnetic snap targets, and force nearby Whisper STT subtitle starts/ends
  to those cut frames.
- Current evidence:
  1. Taption already has `VideoCutBoundaryBackgroundDetector`,
     `TimelineCutBoundaryCandidateStore`, project metadata read support for
     `cut_boundaries` / `cut_boundary_provisional_boundaries`, and subtitle
     snapping candidates for `cut_exact` and `cut_detected`.
  2. Current local project/autosave save paths do not yet persist user-edited or
     newly detected cut boundaries as editable project state.
  3. Desktop reference semantics define a cut boundary as the transition from the
     previous frame into the boundary frame; the iPad implementation must keep
     exact fps/frame semantics to avoid one-frame drift.
  4. Completed manual-VAD provisional cut scan and cut-boundary persistence
     foundation history has moved to
     `docs/planning_queue/complete_action_item.md`. The live work starts at
     precise desktop-style detection, editable ruler UI, magnetic snapping,
     Whisper edge forcing, and connected-iPad visual proof.
- Remaining actions:
  1. Keep media-load and current manual-VAD scan results as provisional preview;
     replace/extend the manual `VAD` path with precise desktop-style
     cut-boundary detection, update progress/logs, and continue merging without
     overwriting saved exact/user boundaries.
  2. Adapt the desktop cut-boundary algorithm for iPad with bounded source-fps
     scout/refine, low-resolution visual features, local `n-2...n+2` exact-frame
     verification, and camera-motion false-positive veto; treat audio/VAD only
     as supporting evidence, not authority over visual cuts.
  3. Extend the persistence foundation to ruler-created and user-dragged exact
     cut boundaries once the ruler UI exists; current runtime exact/detected
     candidates already persist through local project save, autosave, and recent
     autosave restore.
  4. Draw cut boundaries on the timeline ruler first: triangle handles above the
     ruler, drag-to-adjust, long-press empty ruler -> `Add Boundary`, and
     long-press existing handle -> delete.
  5. Feed cut boundaries into magnetic snapping for subtitle boundary edits,
     ruler/playhead navigation where applicable, and NLE clip/segment boundary
     operations; keep `cut_exact` stronger than playhead/subtitle/VAD and
     `cut_detected` above VAD.
  6. During Whisper/STT subtitle publishing or post-processing, if a generated
     subtitle start/end is within the existing subtitle snap threshold of a cut
     boundary, force that edge to the cut frame without rerunning recognition
     and without changing user-protected segments.
- Owner files:
  - `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
  - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`
  - `ios/Taption/Core/Common/Project/SubtitleAutosaveBackupStore.swift`
  - `ios/Taption/UI/Release/TimelineRulerView.swift`
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`

### `recognition-model-lifecycle-hardening`

- Remaining actions:
  1. Run connected-iPad post-relaunch persistence proof for Medium after a clean,
     manifest-accepted install. Small and Large now have connected-iPad
     no-redownload proof, but the full Small/Medium/Large gate remains open until
     Medium is present. Medium must be fixed before release; if the current
     Medium model route keeps failing, connect an alternate acceptable Medium
     model instead, but keep the gate blocked until Taption-controlled
     manifest/checksum/download/relaunch proof exists for that exact model.
  2. Add accepted remote-download behavior before public release. Local partial-folder,
     checksum-mismatch repair, storage-pressure cleanup, and download-failure
     rollback are in place, but connected-iPad post-relaunch proof for
     Medium after a clean manifest-accepted download remains open.
  3. Implement accurate progressive Whisper publishing so reliable segments
     appear during Recognition without waiting for the full job to finish.
  4. Complete model metadata display follow-up for full detail surfaces. Version
     plus installed size now appears from cached install-info; checksum/source,
     install date, and local path category remain proof/detail fields until a
     dedicated expanded model-info surface is added. Keep update buttons visible
     only when a verified newer manifest version exists.
  5. Run the Medium regression audit against older working behavior, then attach
     connected-iPad proof for install, recognition, delete, and relaunch
     persistence before enabling public Medium download.
  6. Run the VAD-assisted Whisper accuracy benchmark on the same connected-iPad
     media with accepted reference transcript/timed rows, completed
     `disabled` / bounded `raw` / `overlap_merge` proof logs, WER/CER,
     timestamp drift, missed-speech, and coverage scoring. Keep the default path
     on the most accurate non-regressing result, not merely the fastest result.
  7. Capture a fresh connected-iPad accuracy-first live publishing proof. Stable
     rows may publish progressively, but unstable recognizing rows must stay out
     of the editable subtitle timeline until they are reliable.
- Medium unavailable improvement plan:
  1. Fix Medium availability before release. Keep Medium unavailable only until a
     Taption-controlled manifest entry is paired with actual connected-iPad
     post-relaunch no-redownload proof for the chosen Medium model
     (`medium_multilingual` or an accepted replacement Medium route).
     Medium remains runtime-download unavailable. Keep Medium unavailable until a Taption-controlled manifest entry exists.
     That manifest entry must have checksum, byte-count, connected-iPad
     manifest-accepted download proof, and post-relaunch persistence proof for
     the exact chosen Medium route.
  2. Do not enable Medium by only flipping `isRuntimeDownloadSupported`; the
     runtime gate must require manifest/checksum/download proof and reject
     stale or partial local cache folders.
  3. Keep the implemented menu rejection copy/log field split covered:
     diagnostics now distinguish `runtime_download_supported=false`,
     `model_gate_reason`, `manifest_gate_reason`,
     `manifest_gate_original_reason`, `medium_manifest_missing`,
     `medium_manifest_entry_invalid`, and `medium_download_proof_missing`.
  4. Add focused tests and connected-iPad proof for Medium download rejection,
     manifest-accepted enablement, partial-download cleanup, storage-pressure
     rollback, and post-delete `extra_remaining_file_count=0`.
- Current connected-iPad proof refresh:
  1. `20260705T2320-medium-gate-current-head` ran the current opened iPad video
     with `SKIP_BUILD=1` and `run_stt_medium_manifest_gate_beta_plan.sh`; the
     analyzer passed the expected rejection gate with `failures=[]`,
     `medium_manifest_download_rejection_record_count=1`,
     `runtime_download_supported=false`, `manifest_gate_reason=medium_manifest_missing`,
     `model_gate_reason=medium_manifest_missing`, and `download_task_present=false`.
  2. `20260705T2320-medium-gate-current-head-relaunch` then ran
     `run_stt_model_lifecycle_relaunch_beta_plan.sh` with `SKIP_BUILD=1`;
     it restored `small_multilingual` and `large_multilingual` after hydrate,
     recorded `stt_model_lifecycle_post_relaunch_download_event_count=0`, and
     failed only because `medium_multilingual` remained missing. This confirms
     the current connected iPad is not stuck on a partial Medium install; Medium
     still needs manifest-accepted install proof before runtime download can be
     enabled.
- Mechanical release gate:
  - `STT_RELEASE_QUALITY_MATRIX.json` must keep
    `model_lifecycle_manifest_checksum_storage` failing until
    connected-iPad post-relaunch Small/Medium/Large persistence proof is
    attached.
  - `release_wording_local_ml_resource` now has Help/App Review wording evidence
    attached and should remain passing unless that copy regresses.
  - `audit_medium_model_enablement_gate.py --require-blocked` must pass until
    Medium has both connected-iPad manifest-accepted download proof and
    post-relaunch Small/Medium/Large no-redownload proof. After those proofs are
    attached, the same audit should be moved to `--require-accepted` before
    public release.
  - `audit_whisper_model_storage_surface.py --require-pass` must keep passing so
    model storage stays in user-visible app-owned Documents storage rather than
    silently drifting back to private Application Support-only storage.

## P0. Real-Device Automatic Validation

### `photos-album-project-reopen-video-restore-regression`

- Owner report (`2026-07-06 KST`): when a project was created from a video in
  Photos/album, reopening the project file does not load the video anymore.
  Earlier code handled this flow. If Photos permission is required on app
  launch or project open, the app should request it and then restore the media
  instead of leaving the project open with no video.
- Relationship to completed work: `C168 album project split Photos runtime
  restore` in `docs/planning_queue/complete_action_item.md` closed the
  source/simulator/build side for shared Photos-backed split clips, but it
  explicitly left fresh connected-iPad install/download and manual reopen of
  the album-backed project as the behavior proof surface. This item reopens
  that proof surface as live because the owner reports the behavior still
  fails.
- Evidence anchors to inspect before implementation:
  `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`
  (`loadAISSProject`, `restorePhotoLibraryVideoForProjectLoad`,
  `project_photo_video_restore_requested`, `project_photo_video_loaded`,
  `project_photo_video_restored`),
  `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  (`reattachNLEPhotoLibraryRuntimeAssets`,
  `routePhotoLibraryReattachFailureIfNeeded`,
  `nle_photo_library_runtime_reattachment_completed`),
  `ios/Taption/Core/Release/Media/PhotoLibraryVideoPlaybackPipeline.swift`
  (`ensureReadAccess`, limited/authorized/denied handling), and
  `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift` /
  `AISSProjectFieldMapping.swift` (`ph://` media descriptor and
  `photoLibraryIdentifier` mapping).
- Root hypotheses to separate with logs before patching:
  1. Project-open Photos permission/limited-library access is not completed
     before restore or NLE runtime reattachment runs.
  2. `not_authorized`, `asset_not_found`, or `av_asset_unavailable` is routed
     only to a status message or NLE-only recovery path, so the project appears
     open but video stays missing.
  3. Saved `photoLibraryIdentifier` / `ph://` source identity does not survive
     project mapping into `selectedPhotoLibraryVideoIdentifier`, direct project
     restore, and per-clip NLE runtime asset attachment.
  4. Direct restore handles one shared Photos identifier, but a split/multiclip
     reopen path still falls through to `missing_runtime_asset` before the
     restored `AVAsset` is attached to every relevant clip.
- Required behavior:
  1. Cold launch -> open an album-backed `.aissproj` should either restore the
     Photos video or present the correct recovery UI. No silent
     open-without-video state is acceptable.
  2. If Photos status is `.notDetermined`, project open must request Photos
     read access before declaring restore failure. If `.limited` and the saved
     asset is missing, present the limited-library picker/recovery path. If
     `.denied`/`.restricted`, present the existing Settings recovery prompt.
  3. Success logs must form a complete chain:
     `project_loaded` -> `project_photo_video_restore_requested` ->
     `project_photo_video_loaded`/`project_photo_video_restored` ->
     `nle_photo_library_runtime_asset_attached` or
     `nle_photo_library_runtime_reattachment_completed` ->
     `nle_multisource_composition_rebuild_completed` with player ready.
  4. Failure logs must preserve exact reason fields (`not_authorized`,
     `asset_not_found`, `av_asset_unavailable`, `photokit_error`,
     `missing_runtime_asset`) and route to user-visible recovery instead of
     being swallowed.
- Validation gate:
  1. Focused source tests for project-open Photos permission outcomes:
     authorized, not-determined grant, denied/restricted, limited missing
     asset, and shared split-clip identifier restore.
  2. Connected-iPad proof using a real album-backed project file after fresh
     install/launch: capture app-container/iCloud logs for the success chain
     above and confirm video player readiness, waveform scheduling, NLE runtime
     asset attachment, and playback start.
  3. Regression proof must distinguish project file open, recent-project open,
     autosave recovery, and direct Photos picker open. The direct picker path
     passing does not close this item by itself.
- Dex owner: diagnose, patch, focused tests, and connected-iPad proof.
- Dex 확인: do not close on simulator/source/build alone; close only after
  current-session real-device project reopen logs show restored video playback.
- 보조1: inspect project mapping / saved `ph://` identifier continuity.
- 보조2: review permission and limited-library recovery test matrix.
- 보조3: prepare connected-iPad manual reopen checklist and log expectations.
- 크PD: read-only review of the final failure-routing boundary after Dex has
  fresh logs; earlier CPD attempts for this intake question ended without a
  usable handoff (`aborted_streaming` / `tool_use`).
- device proof: required.
- release proof: none until the behavior proof is closed; this is not an App
  Store/TestFlight upload task.

## P1. Release-Adjacent Backlog

### `app-store-closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, review
  notes, open-source notices, and build-number bump.
- Any future build-number bump requires `cd ios && Scripts/validate_version.sh`.
- Remaining actions:
  1. Create or verify the App Store Connect app version text for `01.00.63`,
     then verify metadata, privacy answers, screenshots, review notes, and paid
     pricing tier from the actual account UI before release. Local source copy
     and TestFlight delivery are audited, but account-side fields are still not
     proven.
  2. Re-run version validation after any future build-number bump.

## P2. Post-Release Roadmap

### `nle-project-compatibility-and-multiclip-editing`

- Direction: keep Taption's NLE path moving toward a video-editing program, not
  only a single-video subtitle editor. Completed simulator/local multiclip edit,
  waveform/VAD, save/reopen, perceived-delay, and analyzer proof history has
  moved to `docs/planning_queue/complete_action_item.md`.
- Local Taption package round-trip fixture/reporting and FCPXML compatibility
  reporting now pass at
  `docs/validation_evidence/nle_project_compatibility_report_20260704.json`.
- 2026-07-05 KST source slice: the local NLE compatibility report now includes
  a `production_fcpxml_exporter_contract` section that watches the app's Swift
  `FinalCutProjectExport.makeXML` source and XCTest coverage for FCPXML 1.10,
  relative media references, caption anchoring, source timecode, UHD format, and
  exclude-video gap routing. This keeps the local report tied to the production
  exporter contract without claiming real Final Cut Pro import or connected-iPad
  multiclip touch proof.
- 2026-07-06 KST source slice: the local NLE compatibility report now includes
  `undocumented_project_format_gates` for LumaFusion `.lfpackage` and VLLO
  native project formats. Both remain explicitly
  `blocked_undocumented_project_format`; Taption may use rendered video, SRT
  sidecar, or FCPXML sidecar workflows, but native project compatibility stays
  blocked until documented schema, vendor permission, or accepted user-owned
  export samples exist.
- Remaining actions:
  1. Keep LumaFusion `.lfpackage` and VLLO project compatibility blocked until
     official schema documentation, vendor permission, or accepted user-owned
     sample evidence exists; do not synthesize private project bundles.
  2. Capture one batched connected-device touch proof for visible multiclip
     controls, unified waveform/clip movement, subtitle slice after clip
     gestures, and the video-player top-right `X` / clip-delete route before
     treating simulator UI proof as physical interaction closure. Preserve
     precise per-route logs for debugging.

### `ipad-portrait-refinement-and-iphone-support`

- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit
- low-memory iPhone Recognition/AVPlayer peak guard
- touch-target and 2D gesture arbitration proof
- Remaining actions:
  1. Capture low-end phone connected-device performance proof before changing
     the Release target device family.

### `high-tier-stt1-stt2-vad-ensemble`

- Product direction: add STT2 regional-specialized models and implement the
  higher-tier STT/VAD/RNNoise ensemble path. This is not discarded as
  post-release optional polish, but public/default exposure remains gated by
  license, quality, and connected-device proof.
- Keep single-model Recognition as default until the ensemble proof passes.
- High-tier ensemble stays hidden/internal until connected-device
  memory/thermal/performance proof passes.
- 2026-07-05 KST source slice: added
  `docs/speech_stt/STT2_REGIONAL_MODEL_CATALOG.json` and a focused audit for
  Korean/German regional STT2 slots. The catalog is fail-closed now:
  downloads, release candidates, and public/default exposure remain `0` until
  license/commercial-use, checksum, byte size, model version, runtime,
  privacy/App Review wording, connected-device performance, quality-vs-default,
  and app-language-selection proof are all accepted. The high-tier exposure
  gate now requires this catalog to stay fail-closed while the owner enablement
  decision is absent.
- Remaining actions:
  1. Keep default Recognition on the single-model path until an explicit owner
     enablement decision says to expose the high-tier ensemble.
  2. If the owner approves public/default high-tier exposure, rerun the
     connected-device mitigation proof on the target build/media before
     enabling it for users.
  3. Build a separate STT2 model list/download surface. STT2 must add
     regional/language-specialized models where they beat the multilingual
     default for the user's app language, and candidates must be
     commercial-use-safe only.
  4. Add app-language-aware STT2 selection planning: Korean UI should prefer a
     proven Korean-specialized model when its license, quality, and runtime
     proof beat the multilingual default; German should do the same for a
     German-specialized model; unsupported locales should fall back to the
     verified multilingual model.
  5. Keep STT2 model catalog entries fail-closed until license/commercial-use,
     model artifact checksum, byte size, version, runtime compatibility,
     privacy/App Review wording, and connected-device performance proof are all
     accepted.

### `rnnoise-audio-noise-reduction`

- license check
- bridge/wrapper design
- AVAssetReader/Writer proof
- required ensemble integration
- release/premium surface decision
- Remaining actions:
  1. Replace the test-target prototype with a reviewed hidden/internal
     source/model wrapper only after the source/model acceptance audit reports
     `accepted`.
  2. Replace the prototype processor with reviewed RNNoise source/model
     processing and prove it preserves the existing shared-cache manifest
     contract with duration/sample drift bounds.
  3. Integrate RNNoise into the higher-tier ensemble path after the wrapper and
     processing proof are accepted; keep the user-visible route gated until
     license/App Review/performance proof passes.
  4. Add low-end iPad/iPhone CPU, memory, thermal, battery, Recognition latency,
     and playback/edit responsiveness proof before any user-visible UI.
  5. Add accepted model license proof before shipping. Model name/version/
     checksum/byte count, hidden/internal version-display/delete lifecycle proof,
     and App Review/privacy wording draft are pinned. The model tarball license
     review is now explicit and found no separate model license file, so legal /
     App Review must accept that surface or a replacement model artifact before
     release.
