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

- remaining live action item count: `11`
- current active order: `1 / 11`
- current active item: `nle-render-engine-restructure-retained-surfaces`
- Detailed completed proof context for the live queue moved to
  `docs/planning_queue/complete_action_item.md`; current executable evidence
  remains under `docs/validation_evidence/` and `ios/Reports/`.
- Current blockers by item:
  0. NLE render engine restructure: owner-approved full teardown; live audit
     now accounts this item as safely blocked. Slice-0 local prerequisites now
     landed: screenshot diff harness/parity scripts, AutomationLogger hot-path
     retained-handle hardening, vDSP waveform extraction, retained-engine
     analyzer profile, fullscreen scrub seek coalescing, and the actual
     simulator screenshot parity capture, `timeline_drag_preview_updated`
     payload/sink guard, launch-resolved flag freeze, and C1xx cache-lane
     freeze. Slice-0 local gates are now closed; go/no-go is the slice-1
     retained-surface/device proof (120Hz playhead at zoom>1 with flag-on CPU
     <= flag-off).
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
     proof and VAD accuracy acceptance are still open; Medium must be fixed
     before release, using an alternate acceptable Medium model if the current
     model route remains unavailable.
  6. App Store closeout: tracked TestFlight VALID probe summaries are accepted
     when ignored local logs are absent, but account-side App Store Text,
     metadata, privacy, screenshots, review notes, and paid pricing are still
     unverified.
  7. NLE compatibility: local Taption package/FCPXML compatibility gates pass;
     LumaFusion/VLLO project formats stay blocked, and connected-device
     multiclip touch proof remains open.
  8. iPhone support: Release `TARGETED_DEVICE_FAMILY` is now audited against
     the evidence JSON; low-end phone connected-device performance proof is
     still required before changing release target family.
  9. High-tier STT1/STT2/VAD: split-source audit false-fails are fixed and the
     public/default STT2 path remains blocked by owner enablement.
  10. RNNoise: required blocked reasons are now structurally enforced; model
     license/App Review approval plus connected/low-end performance proof remain
     required before user-visible UI.
- order:
  1. `nle-render-engine-restructure-retained-surfaces`
  2. `touch-latency-procreate-class-input-pipeline`
  3. `ipad-keyboard-spurious-popup-stuck-dismissal`
  4. `manual-vad-menu-and-explicit-speech-region-detection`
  5. `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`
  6. `recognition-model-lifecycle-hardening`
  7. `app-store-closeout`
  8. `nle-project-compatibility-and-multiclip-editing`
  9. `ipad-portrait-refinement-and-iphone-support`
  10. `high-tier-stt1-stt2-vad-ensemble`
  11. `rnnoise-audio-noise-reduction`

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
  5. `2026-07-06 KST` C162 completed the simulator/build-proven editor
     interaction slice where selected NLE clip boundaries magnet-snap to nearby
     subtitle edges and exact cut/NLE clip boundaries during trim/lengthen.
     This complements the existing split path where nearby subtitle edges snap
     to a new clip boundary. It is not connected-iPad drag/touch feel closure
     proof.
  6. `2026-07-06 KST` C164 added simulator/build-proven per-interaction playback
     frame-budget instrumentation to existing `swiftui_playback_publish_budget`
     logs: playback time-observer p95/max proxy, dropped-frame access-log window
     value, publish count, SwiftUI publish-pass layout proxy, and actual
     `AVPlayerItem` rebuild count. This is measurement scaffolding only; it is
     not physical touch closure or measured CADisplayLink/vsync proof.
  7. `2026-07-06 KST` C165 added runtime UITest coverage for those budget fields
     and confirmed the simulator log with analyzer `failures=[]`. Latest runtime
     sample:
     `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/77C5EE82-948C-43DF-B7D5-917102F5144D/latest.jsonl`;
     `frame_sample_count max=113`, `frame_time_p95_ms max=24.51`,
     `frame_time_max_ms max=59.11`, `playback_position_publish_count max=21`,
     `dropped_video_frames max=0`, `avplayer_item_rebuild_count max=2`. This is
     simulator runtime proof only, not iPad touch/feel closure.
  8. `2026-07-06 KST` C166 fixed the player source-FPS handoff so 30fps
     metadata/NLE composition playback no longer reinstalls the periodic time
     observer at display cadence after `VideoPlaybackUXController.clear()`.
     Latest simulator runtime log:
     `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/F278B4BC-FF56-4D12-8C9D-B91970533104/latest.jsonl`;
     analyzer `failures=[]`, `observer_fps=30`, `display_fps=60`,
     `frame_sample_count max=58` vs C165 `113`,
     `active_subtitle_projection_reuse_count max=58` vs C165 `113`,
     `c109_playback_position_publish_coalesced_count max=36` vs C165 `71`,
     `playback_position_publish_skip_count max=1` vs C165 `21`, and
     `dropped_video_frames max=0`. This is simulator runtime/build proof only,
     not iPad touch/feel closure.
  9. `2026-07-06 KST` C167 hardened the same budget proof by adding
     `source_fps` to `swiftui_playback_publish_budget` and making
     `interaction_frame_budget`, focused Swift coverage, and UITest runtime
     conditions require the source/observer/display FPS trio. Latest simulator
     runtime log:
     `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/A7317883-8A14-4C6E-A8FF-CE49DFE0B0C1/latest.jsonl`;
     analyzer `failures=[]`, `source_fps=30`, `observer_fps=30`,
     `display_fps=60`, `frame_sample_count max=59`,
     `playback_position_publish_count max=21`, `layout_count max=0`,
     `avplayer_item_rebuild_count max=2`, and `dropped_video_frames=0`.
     This is observability/test hardening only, not a new iPad touch/feel
     closure.
  10. `2026-07-06 KST` C168 fixed the album project restore path for split
      NLE clips that all point to the same Photos asset. Real iPad app-container
      log
      `ios/Reports/Automation/20260706-202921-ipad-album-project-restore-check-latest.jsonl`
      showed `BMW iX3` opening as `project_loaded` while
      `nle_multisource_composition_rebuild_skipped` reported
      `missing_runtime_asset` for 8 clips, direct project Photos restore was
      deferred to NLE, and
      `nle_photo_library_runtime_reattachment_completed` ended `partial` with
      `reattached_clip_count=0` / `failed_clip_count=8`. The source fix now
      allows the direct Photos project restore when all video clips share the
      same album identifier and attaches that AVAsset to every matching NLE
      clip runtime entry before rebuilding the multisource player. Focused
      simulator tests and generic iOS build passed; this is source/simulator/
      build proof until the freshly installed iPad app is manually reopened on
      the album-backed project.
  11. `2026-07-06 KST` C169 added in-flight NLE multisource composition rebuild
      coalescing. While a same-signature composition is already building, later
      playback/import/runtime-attachment schedule requests now reuse the active
      generation, merge playback/focus/speech-preservation intent, and log
      `nle_multisource_composition_rebuild_request_coalesced` instead of
      cancelling and rebuilding the same composition from scratch. Focused
      simulator tests and generic iOS build passed; this is source/simulator/
      build proof only, not physical UITouch closure.
  12. `2026-07-06 KST` C170 added CADisplayLink target-timestamp frame timing
      instrumentation to the existing timeline playback render-clock budget.
      `timeline_playback_tick_coalescing_budget` now includes `vsync_*` fields
      for sample count, p95/max interval, expected interval, jitter, and
      inferred dropped-frame count, while keeping existing
      `swiftui_playback_publish_budget` proxy frame-time fields separate.
      Focused simulator test, generic iOS build, and connected-iPad
      install/launch/log-copy proof passed; copied app-container logs did not
      yet contain a fresh `vsync_*` playback sample, so this is measurement
      instrumentation/install proof only, not physical touch closure or an
      accepted iPad threshold.
  13. `20260706-073711-ipad-physical-two-finger-slice-manual-build115-smoke`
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
     Completed source/simulator/build/runtime slices through C169 are archived in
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
  3. `2026-07-05 KST` implementation slice: non-text popup presentation now
     routes through the existing normal-timeline transient cleanup before
     publishing Premium, video frame jump, video info, STT Recognition, VAD,
     Settings, Caption, video-player Canvas settings, and top-right clip-delete
     confirmation popup state. The cleanup reuses
     `releaseTransientEditingStateForNormalTimelineNavigationIfNeeded`, which
     preserves intentional active/focused text editing while cancelling stale
     pending focus acquisition and keyboard retention for non-editing popup
     transitions.
  4. Focused proof passed for popup route source coverage, VAD popup
     scrim-dismiss/no-Cancel-button source coverage, video-player popup cleanup
     source coverage, existing keyboard transient cleanup behavior, Video Info
     edit-mode preservation, and generic iOS build. Connected-iPad keyboard XCUITest gate
     `ios/Reports/BetaDeviceTest/20260705T104255Z-keyboard-stuck-postpatch/`
     reached build-for-testing and collected app-container logs, but the UI test
     runner failed before proof execution with
     `Timed out while enabling automation mode`; collected logs still reported
     `stuck_candidate=false`, `keyboard_visible_record_count=0`, and
     `keyboard_retention_active_record_count=0`.
  5. `2026-07-05 KST` latest connected-iPad app-container log collection after
     reinstall/launch produced
     `ios/Reports/Automation/20260705-212830-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`
     and paired input log. `extract_keyboard_focus_incident.py` wrote
     `ios/Reports/Automation/20260705-212830-keyboard-focus-incident.json` with
     `stuck_candidate=false`, `keyboard_visible_record_count=0`,
     `keyboard_height_max=0.0`, `text_focus_event_count=0`, and
     `keyboard_retention_active_record_count=0`; this is current-session
     non-repro evidence, not closure for the owner-reported stuck-keyboard
     workflow.
  6. `2026-07-05 23:13 KST` connected-iPad app-container log collection
     produced
     `ios/Reports/Automation/20260705-231307-goal-continuation-keyboard-vad-check-latest.jsonl`
     and paired input log. `extract_keyboard_focus_incident.py` wrote
     `ios/Reports/Automation/20260705-231307-goal-continuation-keyboard-vad-check-keyboard-focus.json`
     with `stuck_candidate=false`, `final_keyboard_visible=false`,
     `keyboard_visible_record_count=11`, `keyboard_height_max=320.0`,
     `text_focus_event_count=44`, and
     `keyboard_retention_active_record_count=64`; this shows the copied current
     session ended with the keyboard dismissed, but it is still not the affected
     owner-session stuck workflow.
  7. `2026-07-06 KST` source fix/review slice pushed as `dfc006497` on
     `origin/main`: explicit subtitle text editing now clears stale
     navigation-focus suppression before editor mode publication; both timeline
     context paths route `focusedEditingSubtitleID` through
     `KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(...)`; subtitle
     row focus acquisition is gated by active text editing rather than a one-shot
     force-focus flag. Focused tests passed for the keyboard policy/source guard,
     editor text-input navigation, import runtime restore, and timeline scrub
     coalescing paths; generic iOS build passed. Connected iPad install/launch
     also succeeded with `ios/Reports/Logs/device-build.log`,
     `ios/Reports/Logs/device-install.log`, and
     `ios/Reports/Logs/device-launch.log`. This is source/build/install proof,
     not affected-workflow keyboard-stuck closure proof.
  8. `2026-07-06 KST` latest device-inside log collection copied the connected
     iPad app-container logs to
     `ios/Reports/Automation/20260706-055134-goal-continuation-current-device-log-*`.
     `extract_keyboard_focus_incident.py` wrote
     `ios/Reports/Automation/20260706-055134-goal-continuation-current-device-log-keyboard-focus.json`
     with `final_keyboard_visible=false`, `final_keyboard_height=0.0`, and
     `stuck_candidate=false`. Focused keyboard XCUITest rerun
     `ios/Reports/BetaDeviceTest/20260706T0554-keyboard-stuck-focused-current/`
     reached build-for-testing, but the UI runner failed before executing the
     workflow with `Timed out while enabling automation mode`; collected logs
     therefore remain non-repro/current-log evidence, not affected-workflow
     closure proof.
  9. `2026-07-06 KST` dirty-source keyboard/tab-timing cleanup slice: timeline
     keyboard-navigation Enter now treats an already active timeline text edit
     as editing and dismisses/commits instead of reacquiring focus; Tab Timing
     merge proposal presentation now runs non-text popup cleanup first; and the
     nearest-segment Tab Timing fallback is capped to a short local distance so
     a far-away subtitle edge is not mutated. Focused tests passed in
     `ios/Reports/Logs/dirty-keyboard-trackpad-focused-tests.log`; generic iOS
     build passed. Device logs copied at
     `ios/Reports/Automation/20260706-084121-ipad-keyboard-trackpad-precommit-existing-app-*`
     are useful existing-app state only, not affected-workflow closure for this
     dirty source.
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
  1. Automatic waveform speech-region detection is stopped for media open,
     settings/default loads, and NLE multisource waveform reloads; waveform
     loading remains automatic and speech ranges stay empty until explicit VAD.
  2. A manual speech-region detection entry point exists for the current media,
     and Auto Caption preflight now runs explicit waveform VAD first when no
     current speech ranges exist.
  3. Bottom-menu `VAD` now appears immediately after `Auto Caption` and opens a
     confirmation popup with VAD on/off, preset level, and preset/user-settings
     mode controls; `Apply & Start` applies the draft settings, clears stale
     ranges through the manual entry point, starts explicit detection, and uses
     the existing VAD progress overlay.
  4. Auto Caption now starts waveform VAD preflight when no current speech ranges
     exist, then Whisper's VAD window plan prefers those loaded waveform ranges
     over a separate shared-audio-cache VAD pass so the visible waveform/timeline
     VAD ranges and Recognition windows stay aligned.
  5. The VAD confirmation popup can open the existing advanced VAD settings
     screen without duplicating advanced settings state.
  6. Runtime VAD speech ranges now follow local NLE timeline edits without
     rerunning VAD: clip delete, previous-gap snap, split, trim/adjust, move,
     overwrite/delete proposals, and same-source join all reuse, delete, shift,
     or source-remap the existing speech ranges and preserve undo snapshots for
     the routes that already participate in NLE edit history.
  7. Focused local coverage now locks manual VAD as runtime-only: speech-region
     completion preserves existing subtitle rows, corrected export rows,
     current SRT export content, and burned-video export source, and an empty
     subtitle state still produces no displayed subtitles, corrected export
     rows, or SRT content after manual VAD completes.
  8. `2026-07-05 23:13 KST` connected-iPad app-container log collection
     captured fresh multiclip waveform/VAD events: the initial
     `file_picker_batch` multisource waveform reload had `vad_enabled=false`
     and `speech_range_count=0`, while the same copied session later recorded
     `waveform_speech_region_load_started`,
     `whisper_menu_vad_preflight_requested`,
     `waveform_speech_region_loaded`, and `whisper_menu_vad_completed` once.
     This is useful runtime-log evidence that VAD was not auto-run on initial
     file load and can run as preflight later, but it is not a connected-iPad
     visual proof of the VAD popup or physical multiclip overlay sync.
  9. `2026-07-06 03:05 KST` connected-iPad app-container logs closed the
     waveform progress-publish root cause for the owner-reported "waveform does
     not load in one pass" symptom. The prepatch session
     `203F3CCA-99E2-4267-A039-A0CC5A5CC5AD` in
     `ios/Reports/Automation/20260706-025612-ipad-waveform-fresh-latest.jsonl`
     emitted `waveform_partial_loaded` `1787` times for
     `내 프로젝트 (9).mp4` before final `waveform_loaded` at `394507ms`.
     `AudioWaveformExtractor` and `AudioWaveformSpeechExtractor` now share a
     bounded progress-publish policy, so large preallocated waveform/cache
     snapshots are no longer rebuilt and posted every `0.12s`. Postpatch iPad
     fixture sessions `69D534FA-05C7-4B8B-979D-9CAF74D8B854` and
     `8C0D07CC-234C-4AD1-A4BA-764CBBD14E81` loaded
     `taption-heydealer-first180s.mp4` with only `3-4` partial publishes and
     final `waveform_loaded` at `2485ms` / `4223ms`; evidence is in
     `ios/Reports/BetaDeviceTest/waveform-progress-postpatch-20260706T0304Z/`
     and
     `ios/Reports/Automation/20260706-030534-ipad-waveform-postpatch-alive-latest.jsonl`.
     Follow-up `2026-07-06 12:xx KST` log review found the remaining visual
     delay mechanism: copied iPad app-container logs
     `ios/Reports/Automation/20260705-180551-ipad-waveform-canvas-content-invalidation-latest.jsonl`
     had valid full-size partial peaks (`34429`) within `58-84ms`, while
     visible cache replacement still waited until final `waveform_loaded`
     around `3.6-4.0s`. `ContentViewModel.applyWaveformLoadProgress` now
     builds/applies a bounded visible `WaveformLowResolutionCache` from valid
     partial peaks while keeping `waveformLoadState` in `.loading`; partial rows
     report `render_applied=true` and final `waveform_loaded` still closes the
     load. Current iCloud `TaptionLogs` had no fresh log beyond `.DS_Store`, and
     direct device collect failed because the iPad was unavailable
     (`CoreDeviceError 1011`), so this closeout is source/simulator/build plus
     previously copied iPad app-container log evidence, not fresh device install
     behavior proof.
  10. Earlier follow-up performance risk: standalone speech-region/VAD loading
      had a separate progress/priority path from the fixed visible waveform
      extractor. The next implementation slice must keep any optimization below
      the loader/extractor layer; do not remove the manual VAD preflight behavior
      until connected-iPad VAD popup/overlay proof exists.
  11. `2026-07-06 KST` standalone VAD progress/priority optimization slice:
      `AudioSpeechRegionExtractor` now shares the bounded
      `WaveformProgressPublishPolicy` for speech-region progress, so standalone
      VAD no longer publishes progress on every decoded sample buffer.
      `WaveformSpeechRegionAsyncLoader` and its shared memoized extraction task
      now declare `.utility` priority, keeping background VAD from competing as
      aggressively with active launch/playback/touch work. Focused Core tests,
      VAD/ViewModel regression tests, `git diff --check`, and generic iOS build
      passed. This is source/test/build proof only; connected-iPad VAD popup,
      media-open no-auto-VAD visual behavior, and multiclip overlay sync proof
      remain open.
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
  4. `2026-07-06 KST` local foundation slice: explicit manual VAD now cancels
     the media-load background scan and starts the existing provisional
     `VideoCutBoundaryBackgroundDetector` in parallel with waveform speech-region
     loading. Detected frames are merged into
     `TimelineCutBoundaryCandidateStore` with the current timeline frame count,
     preserving saved/exact candidates and avoiding the empty-store
     total-frame-zero clamp. Automation logs use
     `manual_vad_provisional_detection` to avoid claiming precise detection.
     Focused boundary/detector/ViewModel tests, `git diff --check`, and generic
     iOS build passed. This does not close ruler-created/user-edited exact
     boundary persistence, ruler handles, precise desktop-style detection,
     Whisper edge alignment, or connected-iPad visual proof.
  5. `2026-07-06 KST` persistence foundation slice: current
     `TimelineCutBoundaryCandidateStore` candidates now serialize into local
     `.aissproj` `analysis.cut_boundaries` /
     `analysis.cut_boundary_provisional_boundaries`, write into autosave env,
     restore from recent-project autosave, and dirty autosave when manual VAD
     changes only cut boundaries. Focused project/autosave/boundary tests and
     generic iOS build passed. Connected-iPad focused test execution was
     blocked before test-body execution by device storage
     `No space left on device`, not by product assertions. Ruler-created or
     user-dragged exact boundary persistence still needs the ruler UI slice.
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

## P1. Release-Adjacent Backlog

### `app-store-closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, review
  notes, open-source notices, and build-number bump.
- Any future build-number bump requires `cd ios && Scripts/validate_version.sh`.
- Remaining actions:
  1. Create or verify the App Store Connect app version text for `01.00.56`,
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
