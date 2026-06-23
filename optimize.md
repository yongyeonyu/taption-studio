# Taption Performance Optimization And Metal Full Migration Plan

## Purpose

Taption's editor should feel light, immediate, and smooth on iPad. The current performance goal is not a small cleanup pass. The target is a staged but complete migration of the timeline/editor 2D rendering path from SwiftUI-heavy rendering to a Metal-backed renderer, with CPU work minimized and ProMotion-class playback/drag responsiveness validated.

This document is the overnight execution checklist. It is intended to be used as the working goal for performance optimization, simulator validation, and eventual real iPad verification.

## Active Goal Protocol

When this file is used as the active Codex goal, treat it as the execution
protocol and continue from the first unfinished Metal migration item.

Goal name:

`Taption Metal Full Timeline Renderer Migration And Responsiveness Optimization`

Goal target:

- Complete the timeline/editor 2D migration to a Metal-backed renderer.
- Minimize CPU work on playback, scrub, boundary drag, diamond drag, segment
  move, and global-canvas movement.
- Preserve the current app UI/UX and feature behavior exactly unless the user
  explicitly approves a visible change.
- Keep normal mode and edit mode on the same rendering/input path.
- Keep SwiftUI as fallback, layout host, text editing host, popup/menu host,
  toolbar host, and accessibility host until Metal default readiness is proven.
- Prove 11-inch simulator, 13-inch simulator, and real iPad behavior separately.

Goal activation packet:

```text
Objective:
Execute optimize.md as the active Taption performance goal.

Protocol:
1. Treat optimize.md as the source of truth for the current optimization lane.
2. Start every continuation with git status and Jammini routing verification.
3. Resume from the first unfinished or blocked item in Metal Full Migration
   Completion Protocol.
4. Apply one narrow patch at a time, preserving all visible UI/UX and product
   behavior unless the user explicitly approves a visible change.
5. Prefer evidence over theory: focused tests first, simulator metrics when the
   patch touches rendering/input/playback, and real iPad proof before claiming
   ProMotion smoothness.
6. Record every accepted patch, rejected experiment, proof result, and remaining
   blocker in optimize.md before moving to the next patch.
7. Keep SwiftUI fallback available until the Final Acceptance Criteria pass.
8. Do not mark the goal complete until Metal default readiness and the final
   acceptance criteria are both proven.
```

Goal continuation packet:

```text
Continue the active optimize.md goal.

Do not restart the plan from the beginning. Resume from the first unfinished,
blocked, or regression-producing item under Metal Full Migration Completion
Protocol.

Before any patch:
1. Run git status --short --branch.
2. Run ios/Scripts/jammini_watchdog.sh --status.
3. Identify the owner path, rollback flag, and smallest proof gate.

For each patch:
1. Preserve UI/UX and feature behavior.
2. Keep normal mode and edit mode on the same rendering/input path.
3. Produce focused proof first.
4. Run 11-inch and 13-inch simulator metrics when rendering/input/playback is
   affected.
5. Treat real iPad ProMotion proof as separate from simulator proof.
6. Append the accepted/rejected result to optimize.md before moving on.
7. Update docs/test_result.md only when a test, build, metric, install, or
   device proof is produced.
```

Goal operating contract:

- `다음`, `다음 패치`, `계속`, and similar short instructions mean execute the
  next unfinished protocol item.
- `전체 진행` means continue patch-by-patch until a proof gate blocks, a test
  fails, a user decision is required, or final acceptance is proven.
- A patch that worsens 11-inch, 13-inch, or real iPad evidence must be reverted
  or left behind a disabled flag, then documented as rejected.
- A simulator improvement is not enough to claim real iPad smoothness.
- A CPU p95 improvement is not enough if frame-drop p95 or first-touch latency
  regresses.
- Code review, Jammini handoff, and sub-agent output are support evidence only;
  Dex must inspect the actual diff and own the final decision.

Start-of-session protocol:

1. Run `git status --short --branch`.
2. Run `ios/Scripts/jammini_watchdog.sh --status` and confirm the active
   conversation is correctly bound.
3. Preserve unrelated dirty worktree changes.
4. Read only the owner files needed for the next unfinished protocol step.
5. For non-trivial patches, ask Jammini for a bounded review slice first, then
   inspect the physical handoff file before adopting any recommendation.

Patch execution protocol:

1. Pick the next unfinished item in `Metal Full Migration Completion Protocol`.
2. State the owner path and rollback flag before editing.
3. Implement one narrow patch only.
4. Keep UI/UX, feature behavior, keyboard behavior, save/ad/project/import/export
   behavior, and text editing behavior unchanged.
5. Run the smallest focused test that proves the patch.
6. If the patch touches layout, rendering, or input, record whether 11-inch,
   13-inch, and real iPad proof was run or deliberately deferred.
7. Update this document with the proof line for the patch.
8. Update `docs/test_result.md` when a test/build/device proof is produced.
9. Commit and push only when the user asks for that closeout or when the current
   batch explicitly requires a clean checkpoint.

Progression rule:

- `다음`, `다음 패치`, `계속`, or equivalent user direction means continue to the
  next unfinished protocol item without re-planning the whole migration.
- `전체 진행` means continue patch-by-patch until a proof gate blocks, a test
  fails, a user decision is required, or the final acceptance criteria pass.
- Do not mark the goal complete until the `Final Acceptance Criteria` section is
  satisfied.

Goal resume protocol:

- Treat this file as the active goal contract for the ongoing performance lane.
- Resume from the first unfinished or blocked item in
  `Metal Full Migration Completion Protocol`, not from the top of the document.
- If a previous proof shows a regression, choose the next patch that directly
  attacks that regression before expanding scope.
- If real iPad proof is unavailable, continue simulator/focused-test work only
  when it does not require claiming real-device smoothness.
- Each continuation must leave one proof line in this file and, when tests or
  builds run, a matching result line in `docs/test_result.md`.

## Non-Negotiable Guardrails

- Do not change visible UI/UX without explicit approval.
- Do not add, remove, rename, or redesign product features.
- Do not change user-visible app copy unless the task explicitly requires it.
- Apply performance improvements to both normal mode and edit mode.
- Preserve save, ad, project, subtitle import/export, autosave, VAD cache, and recent project behavior.
- Preserve playhead center-lock behavior during playback in both normal mode and edit mode.
- Preserve text editing focus, keyboard behavior, popups, and overlay behavior.
- Keep SwiftUI fallback available through `AISS_TIMELINE_RENDER_BACKEND=swiftui`.
- Treat simulator proof and real-device proof separately.
- Do not claim performance improvement without before/after evidence.

## Current Known State

Already applied or partially applied:

- Playback render clock isolation through `TimelinePlaybackRenderClock`.
- AVPlayer observer cadence reduction.
- `LightweightVideoPlayerView` using `AVPlayerLayer`.
- Playback performance diagnostics through `playback_performance_sample`.
- Timeline frame-drop diagnostics through `timeline_playback_render_frame_drop`.
- Render packet diagnostics through `timeline_render_packet_sample`.
- `TimelineRenderPacket` skeleton.
- `TimelineRenderSurfaceView` backend switch skeleton.
- `TimelineLayerSurfaceView` skeleton.
- `TimelineMetalSurfaceView` skeleton.
- `TimelineInputRouter` skeleton with hit-test and coalesced/predicted touch support.
- Feature-flagged `TimelineInputOverlayView` can sit over the subtitle track
  content surface and log router hit-test targets plus coalesced/predicted touch
  sample counts when `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`.
- The overlay can publish coalesced and predicted touch preview locations into
  render primitives while keeping commit location state tied to the actual touch
  location.
- Metal backend now receives above-segment boundary drag and merge preview
  stroke primitives derived from the immutable render packet, including dashed
  boundary preview rects for the adjusted segment path.
- On-demand handle/chrome mounting now expands a pinned silence gap to its
  adjacent real subtitle segments, so arrow/diamond chrome remains available
  around visible silence gaps without making the gap itself directly editable.
- Phase 7 model-mutation audit identified the active preview mutation sites in
  `ContentViewModel+SubtitleDrag.swift`: segment move preview, selection move
  preview, and boundary drag preview still assign `subtitles = rows` during
  drag updates; final commit paths remain separate and register undo history
  only on finish.
- Gesture-manager-driven boundary, segment, and selection move updates keep the
  visual preview in manager render state and defer commit callbacks until
  release.
- Direct `ContentViewModel` subtitle drag preview helpers now have a
  feature-flagged render-only preview path behind
  `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW` and an instance-level test override.
  When enabled, direct boundary/segment/selection drag updates write preview
  rows to `subtitleDragPreviewSubtitles`; `timelineDerivedState()` feeds those
  rows to the subtitle track and global canvas while `subtitles` remains the
  source of truth until finish. Focused tests also verify that the preview row
  reaches `TimelineRenderPacket` segment primitives. The default remains
  model-preview-compatible until normal/edit mode behavior is verified under
  the router/renderer path.
- Render-only preview focused tests now cover single-gap snap behavior and
  merge/overwrite popup action cleanup: snap preview reaches the timeline
  without mutating `subtitles`, and merge/overwrite proposal confirmations clear
  stale preview rows before committing source-of-truth changes.
- Playback active-subtitle sync now coalesces duplicate same-frame sync calls
  by `currentFrame`, `timelineRenderFingerprint`, and `selectedSubtitleID` when
  no pending playback selection override is active. The cache is cleared with
  timeline resets, import/autosave/project restore active-sync resets, and
  focused tests verify duplicate sync logging is skipped, external selection
  changes still re-sync, and expired pending overrides bypass the coalescer.
- Playback time-only ticks now avoid redundant ViewModel publishes in the
  playback path: the existing `PlaybackTimelineStatePublishPolicy` skips
  same-frame playing updates, and `isPlayheadSnapped` clearing now goes through
  `setPlayheadSnapped(_:)` so same-value clears do not wake SwiftUI on every
  playback callback.
- Detailed waveform column memoization now keys visible windows by playback
  column buckets rather than raw millisecond start/end values. Sub-column
  playback scroll jitter reuses the previous column array, while one-column
  movement, width/zoom changes, source changes, and speech range changes still
  invalidate the memo.
- On-demand timeline handle and chrome overlay feature flags now have focused
  proof. Environment-backed tests cover
  `AISS_TIMELINE_ON_DEMAND_HANDLES` and
  `AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS`, boundary-control tests keep
  pinned segments and adjacent real subtitles around pinned gaps, and chrome
  overlay tests preserve pinned, overlap-warning, and restored-last-edited
  marker segments.
- `TimelineScrubSeekCoalescer`.
- Waveform low-resolution cache.
- Detailed waveform column memoization.
- Playhead snap candidate cache.
- VAD capacity reservation.

Still pending or incomplete:

- Default timeline backend is still `swiftui`.
- Layer/Metal backends do not yet own the full timeline 2D surface.
- Metal currently draws subtitle/playhead primitives plus waveform/VAD rect primitives when the Metal backend is enabled.
- Waveform and VAD overlays still keep the SwiftUI `Canvas` default path, but layer/Metal primitive paths now exist behind the backend flag.
- Ruler tick lines, boundary arrow/diamond visual chrome, snap feedback guide,
  insertion cursor guide, and global canvas visuals now have Metal primitive
  paths; ruler labels, hit targets, and dynamic handle feedback are not fully
  Metal-owned.
- Subtitle drag preview can still trigger heavy model updates.
- On-demand handle/chrome flags exist but are not default.
- VAD speech-range snapping/merge is memoized outside the render pass.
- Touch/pencil routing is not yet fully detached from SwiftUI hit-testing. The
  UIKit overlay exists behind a flag for diagnostics and render-preview
  experiments, but production gestures still use the existing SwiftUI/UIKit
  hybrid owners.

## Owner Files

Primary render and timeline owners:

- `ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift`
- `ios/Taption/UI/Release/TimelineRenderPacket.swift`
- `ios/Taption/UI/Release/TimelineRenderSurfaceView.swift`
- `ios/Taption/UI/Release/TimelineLayerSurfaceView.swift`
- `ios/Taption/UI/Release/TimelineMetalSurfaceView.swift`
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `ios/Taption/UI/Release/VideoTimelinePanels.swift`

Input and gesture owners:

- `ios/Taption/UI/Release/TimelineInputRouter.swift`
- `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
- `ios/Taption/UI/Release/TimelineTrackpadView.swift`
- `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift`
- `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`

Playback owners:

- `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
- `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift`
- `ios/Taption/UX/Release/VideoPlaybackUXController.swift`
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Taption/UI/Release/LightweightVideoPlayerView.swift`

Waveform/VAD owners:

- `ios/Taption/UI/Release/WaveformPanelView.swift`
- `ios/Taption/UI/Release/DetailedWaveformView.swift`
- `ios/Taption/Core/Release/Media/WaveformLowResolutionCache.swift`
- `ios/Taption/Core/Release/Media/WaveformAsyncLoader.swift`
- `ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift`
- `ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift`

Focused test owners:

- `ios/TaptionTests/UX/TimelineRenderPacketTests.swift`
- `ios/TaptionTests/UX/PlaybackRefreshClockTests.swift`
- `ios/TaptionTests/UX/PlaybackPerformanceMonitorTests.swift`
- `ios/TaptionTests/UX/TimelineTrackpadGesturePolicyTests.swift`
- `ios/TaptionTests/UX/TimelineViewportStateTests.swift`
- `ios/TaptionTests/UX/WaveformVisibleRegionLayoutTests.swift`
- `ios/TaptionTests/UX/WaveformSpeechOverlayLayoutTests.swift`
- `ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift`

## Baseline Measurement

Before implementing performance patches, capture a baseline.

### Simulator Targets

- iPad Air 11-inch simulator.
- iPad Pro 13-inch simulator.

### Required Scenarios

1. Launch app.
2. Load large video plus large SRT, or equivalent local fixture.
3. Playback for 60 seconds.
4. Waveform scrub 20 times.
5. Global canvas drag 20 times.
6. Subtitle boundary drag 20 times.
7. Diamond/segment move 20 times.
8. Zoom in and out while many subtitle segments are visible.
9. Repeat in normal mode.
10. Repeat in edit mode.

### Required Logs

- `playback_performance_sample`
- `timeline_playback_render_frame_drop`
- `timeline_render_packet_sample`
- `video_playback_diagnostic`
- `subtitle_boundary_drag_started`
- `subtitle_boundary_drag_session_began`
- `subtitle_segment_move_started`
- `subtitle_segment_move_model_preview_applied`
- `input_touch_trackpad`
- `input_touch_trackpad_mode`

### Baseline Metrics

Record:

- `frame_drop_ms` p50 and p95.
- `missed_frames` p50 and p95.
- `process_cpu_percent` average and p95.
- `memory_bytes` average and p95.
- `process_rss_bytes` average and p95.
- `visible_segment_count` average and max.
- `swiftui_node_count_estimate` average and max.
- Drag preview hitch count.
- Large media load elapsed time.
- VAD load elapsed time.
- Waveform load elapsed time.

## Optimization Phases

### Phase 1: Cheap CPU Wins Before Full Metal

Goal: reduce wasted CPU before expanding the Metal renderer.

Checklist:

- [x] Cache VAD speech-range snapping/merge outside the SwiftUI `Canvas` render pass.
- [x] Ensure waveform column memoization keys avoid unnecessary misses during playback.
  `DetailedWaveformColumnMemo` now uses visible-start and visible-duration
  column buckets so sub-column playback jitter hits the memo without stale
  reuse across one-column movement, zoom/width changes, source changes, or VAD
  speech-range changes.
- [x] Verify playback state publishing skips duplicate frame/time updates.
  Policy tests cover playing time-only ticks, and a focused `ContentViewModel`
  test verifies same-frame playback ticks do not emit `objectWillChange` when
  no visible playback state changed.
- [x] Verify selection sync and active subtitle sync are coalesced during playback.
  Duplicate same-frame playback active-subtitle sync now skips redundant range
  checks and automation logging while preserving external selection re-sync and
  pending override expiration behavior.
- [x] Enable or test on-demand handles and chrome overlays through feature flags.
  Defaults remain full visible chrome, while environment-backed tests cover the
  on-demand handle/chrome flags and router tests verify pinned, gap-adjacent,
  overlap, and restored marker segment retention.
- [x] Measure before/after on 11-inch and 13-inch simulators.
  Current proof: 60-second playback metric UITests passed on both iPad Air
  11-inch and 13-inch simulators for `swiftui`, `layer`, and `metal`. Latest
  samples show no default-switch win for Metal yet: 11-inch frame-drop p95 was
  `swiftui=123.77ms`, `layer=38.25ms`, `metal=25.32ms`; 13-inch was
  `swiftui=0ms`, `layer=18.48ms`, `metal=17.45ms`.

Success criteria:

- Lower CPU p95 during playback.
- Lower frame-drop p95 during playback.
- No visual change.
- No normal/edit mode parity regression.

### Phase 2: Expand `TimelineRenderPacket`

Goal: make `TimelineRenderPacket` a complete immutable 2D render snapshot.

Checklist:

- [x] Add waveform column primitives.
- [x] Add VAD speech/silence band primitives. Speech overlay primitives and
  explicit silence fill primitives are produced through the waveform render
  packet path and covered by `WaveformSpeechOverlayLayoutTests`.
- [x] Add ruler tick primitives.
- [x] Add subtitle segment fill/stroke primitives.
- [x] Add silent gap primitives. Silent gaps are carried as segment primitives
  with `isGap` and Metal draws their fill/stroke through the shared segment
  path.
- [x] Add selected/active/editing highlight primitives.
- [x] Add restored-last-edited marker primitive.
- [x] Add overlap warning primitives.
- [x] Add boundary drag preview primitives.
- [x] Add merge preview primitives.
- [x] Add arrow/diamond/handle primitives. Boundary arrow, diamond guide/fill/stroke/mark, snap/insertion feedback, and playhead handle primitives are present for layer/Metal packets. Focused proof now covers idle, selected, moving, merge-preview, and error visual states in primitive output.
- [x] Add global canvas primitives.
- [x] Add playhead line/tail/handle primitives. Handle is packet-supplied; live producer remains with the existing overlay until handle migration.
- [x] Add snap feedback and insertion cursor primitives.
- [x] Add packet tests for frame-to-x and x-to-frame mapping.
- [x] Add packet tests for selected/active/editing/restored IDs.
- [x] Add packet tests for hidden/fallback/backend behavior.

Rules:

- Packet generation may use CPU, but drawing backends must not depend on SwiftUI child views.
- Packet must be immutable per frame.
- Packet must use the same coordinate model as `TimelineInputRouter`.
- Packet must include enough state for Metal to render without reading app model objects.

Success criteria:

- SwiftUI, layer, and Metal backends can receive the same render packet.
- Packet tests cover normal mode and edit mode.

### Phase 3: Metal Renderer V1 - Subtitle Track And Playhead

Goal: move subtitle track chrome and playhead rendering to Metal.

Checklist:

- [x] Draw subtitle segment fill in Metal.
- [x] Draw subtitle segment gray border in Metal.
- [x] Draw silent gap border in Metal.
- [x] Draw selected/active/editing highlight in Metal.
- [x] Draw restored-last-edited red marker in Metal.
- [x] Draw overlap warning in Metal.
- [x] Draw boundary drag preview in Metal. Metal now receives explicit
  above-segment dashed preview stroke rect primitives for boundary-adjusted
  segments.
- [x] Draw merge preview in Metal. Metal now receives explicit above-segment
  solid preview stroke rect primitives for merge preview candidates.
- [x] Draw playhead vertical line in Metal.
- [x] Draw playhead tail in Metal.
- [x] Draw playhead handle in Metal when the packet supplies a handle rect.
- [x] Fix playhead tail clipping during playback in Metal path.
- [x] Keep text editing/input overlay in SwiftUI/UIKit.
- [x] Keep segment text rendering as overlay or fallback for v1.

Metal safety requirements:

- [x] Lazy initialize `MTLDevice`, command queue, and pipeline.
- [x] Fallback to SwiftUI if Metal is unavailable.
- [x] Reuse vertex buffers.
- [x] Use double or triple buffering for in-flight render data.
- [x] Avoid per-frame pipeline creation.
- [x] Avoid per-frame shader library compilation after warm-up.
- [x] Pause draw submission when app backgrounds.
- [x] Guard against missing drawable or render pass descriptor.

Success criteria:

- `AISS_TIMELINE_RENDER_BACKEND=metal` renders subtitle track and playhead with visual parity.
- Playback 60-second simulator run does not crash.
- Playhead tail is not clipped during playback.
- SwiftUI fallback remains functional.

### Phase 4: Metal Renderer V2 - Waveform And VAD

Goal: move waveform and VAD visualization out of SwiftUI `Canvas`.

Checklist:

- [x] Convert waveform columns to packet primitives.
- [x] Convert waveform baseline to packet primitive.
- [x] Convert VAD speech bands to packet primitives.
- [x] Convert VAD silence bands to packet primitives.
- [x] Precompute or cache snapped/merged VAD ranges.
- [x] Draw waveform baseline in Metal.
- [x] Draw waveform columns in Metal.
- [x] Draw VAD overlay bands in Metal.
- [x] Keep waveform loading/progress UI unchanged.
- [x] Keep large-file load behavior unchanged.

Success criteria:

- Detailed waveform render pass no longer recomputes VAD snapping every frame.
- CPU p95 decreases during playback and scrub.
- Waveform/VAD visual parity is preserved.
- Large waveform load still displays progress.

### Phase 5: Metal Renderer V3 - Ruler, Handles, Arrows, Diamonds, Global Canvas

Goal: make Metal own the remaining dense 2D timeline visual surface.

Checklist:

- [x] Draw ruler ticks in Metal.
- [x] Draw frame/time marker lines in Metal.
- [x] Draw boundary arrows in Metal.
- [x] Draw diamond handles in Metal.
- [x] Draw snap feedback in Metal.
- [x] Draw insertion cursor in Metal.
- [x] Draw global canvas segments in Metal.
- [x] Draw global canvas playhead/viewport indicators in Metal.
- [x] Keep arrows/diamonds visible around silence segments as currently
  required. A pinned silence gap expands on-demand handle/chrome candidates to
  the adjacent real subtitle segments while direct gap boundary editing remains
  disabled.
- [x] Keep gray segment borders visible. Metal packets keep positive-width
  segment and gap stroke colors, and focused packet tests cover the inactive
  gray border path.
- [x] Use on-demand primitive generation for handles/chrome. Handle/chrome
  source selection now goes through a shared `TimelineInputRouter`
  on-demand primitive policy, keeping gap-adjacent controls and
  overlap/restored chrome while pruning unrelated visible blocks when the
  feature flags are enabled. Chrome visual state is carried by segment stroke
  primitives in the Metal/layer packet; the SwiftUI chrome overlay mount is
  pruned by the same on-demand source policy.

Success criteria:

- Dense timeline areas no longer mount per-segment SwiftUI handles for Metal backend.
- Hit targets remain correct.
- Boundary arrow/diamond hit targets stay on the existing SwiftUI gesture views while Metal owns the visual chrome behind the backend flag.
- Fast taps do not lose handle/diamond access.
- Normal and edit mode remain visually consistent.

### Phase 6: UIKit Input Overlay And Router-Driven Hit Testing

Goal: detach touch/pencil hit testing from SwiftUI view tree.

Checklist:

- [x] Place transparent UIKit input overlay over the Metal surface. The overlay
  is feature-flagged by `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` and is not the
  default production input path yet.
- [x] Route playhead hit-test through `TimelineInputRouter` in the overlay
  diagnostic path.
- [x] Route boundary handle hit-test through `TimelineInputRouter` in the overlay
  diagnostic path.
- [x] Route diamond/segment move hit-test through `TimelineInputRouter` in the
  overlay diagnostic path. Diamond-specific commit still stays with existing
  SwiftUI handle views.
- [x] Route global canvas hit-test through `TimelineInputRouter` in the overlay
  diagnostic path.
- [x] Use coalesced touches for immediate visual preview in the feature-flagged
  overlay path.
- [x] Use predicted touches only for visual preview, not commit, in the
  feature-flagged overlay path.
- [x] Keep commit based on actual touch location in the feature-flagged overlay
  state model.
- [x] Add coordinate parity tests for zoom/contentOffset changes.
- [x] Add first-touch latency diagnostics if missing.

Success criteria:

- Apple Pencil first contact shows preview immediately.
- Playhead handle drag feels as responsive as direct drag.
- Boundary/diamond/global canvas hit-test stays frame-accurate.
- No coordinate drift across zoom/pan/playback.

### Phase 7: Drag Preview Model Decoupling

Goal: make drag preview render-only until final commit wherever possible.

Checklist:

- [x] Audit all `subtitles = rows` calls during drag preview. Active preview
  model mutations are isolated to segment move, selection move, and boundary
  drag update paths in `ContentViewModel+SubtitleDrag.swift`; final commit
  paths remain separate.
- [x] Keep visual drag preview in render packet state where possible. The
  feature-flagged direct `ContentViewModel` path now feeds preview rows through
  `timelineDerivedState()` into `TimelineRenderPacket` segment primitives while
  keeping `subtitles` unchanged until finish.
- [x] Commit model changes only on drag end. Gesture-manager UI paths now have
  focused proof that update calls do not invoke commit callbacks before finish;
  direct `ContentViewModel` preview helpers now default to the
  timeline-preview row path that keeps `subtitles` unchanged until finish, but
  still allow `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=0` fallback. Focused
  proof: `ContentViewModelSubtitleDragPreviewTests` covers boundary, segment
  move, and selection move preview/finish behavior.
- [x] Keep undo/redo history registration on final commit only. Audit confirms
  drag preview update paths do not call `registerSubtitleEdit`; finish/direct
  commit paths still own undo history registration.
- [x] Keep overwrite/merge popup behavior unchanged. Focused tests verify merge
  and overwrite proposal confirmations clear render-only drag preview rows and
  leave committed subtitle rows/timeline rows aligned with the source-of-truth
  action result.
- [x] Keep snap rules unchanged. Focused tests verify single-gap close snapping
  still applies to the render-only timeline preview without mutating
  `subtitles` before finish.
- [x] Preserve playhead and selection sync in normal and edit mode. Focused
  model tests now cover duplicate playback sync coalescing, external selection
  re-sync, pending override expiration, stale playback callback selection
  preservation, active-subtitle-over-selection playback behavior, and the
  editing-route playback toggle selection preservation. Render packet tests now
  also prove normal selected ID, edit selected ID, edit cursor target, active
  segment, and playhead frame stay aligned for the same segment. Edit-entry
  playback sync now preserves the current playhead frame when the playhead is
  already inside the highlighted subtitle instead of seeking back to the
  subtitle start frame. Focused 11-inch UI smoke now also covers normal
  trackpad drag, arrow snap, attached-boundary diamond snap, and landscape edit
  interaction keyboard/selection routing.

Success criteria:

- Boundary drag and diamond move reduce main-thread model churn.
- Drag preview remains visually accurate.
- Commit result exactly matches existing behavior.
- Undo/redo behavior unchanged.

### Phase 8: Metal Backend Default Candidate

Goal: prove whether Metal can become the default timeline backend.

Checklist:

- [x] Run backend comparison with `swiftui`, `layer`, and `metal`. Added
  `TaptionUITests.testTimelineRenderBackendDiagnosticSwiftUI/Layer/Metal` and
  `TaptionUITests.testTimelinePlaybackSixtySecondMetricsSwiftUI/Layer/Metal`.
  60-second fixture runs now write JSON summaries under
  `ios/Reports/Phase8Metrics/`.
  - iPad Air 11-inch (M4): `swiftui` CPU p95 55.0 / RSS p95 554418176 /
    frame-drop p95 18.48ms; `layer` CPU p95 58.2 / RSS p95 553844736 /
    frame-drop p95 0ms; `metal` CPU p95 51.5 / RSS p95 491372544 /
    frame-drop p95 19.87ms.
  - iPad Air 13-inch (M4): `swiftui` CPU p95 55.4 / RSS p95 477085696 /
    frame-drop p95 20.03ms; `layer` CPU p95 63.0 / RSS p95 443514880 /
    frame-drop p95 31.0ms; `metal` CPU p95 50.6 / RSS p95 499728384 /
    frame-drop p95 26.68ms.
  - Post-fast-path rebaseline with timeline diagnostics unmounted by default:
    iPad Air 11-inch (M4): `swiftui` CPU p95 52.4 / RSS p95 563429376 /
    frame-drop p95 0ms / drop count 0; `layer` CPU p95 55.4 /
    RSS p95 525615104 / frame-drop p95 17.92ms / drop count 3;
    `metal` CPU p95 50.2 / RSS p95 562446336 / frame-drop p95 16.67ms /
    drop count 1. iPad Pro 13-inch (M5): `swiftui` CPU p95 51.7 /
    RSS p95 553385984 / frame-drop p95 0ms / drop count 0; `layer`
    CPU p95 56.8 / RSS p95 482836480 / frame-drop p95 23.69ms /
    drop count 3; `metal` CPU p95 60.5 / RSS p95 556761088 /
    frame-drop p95 16.84ms / drop count 2. Result bundles:
    `/tmp/taption-full-rebaseline-11.xcresult` and
    `/tmp/taption-full-rebaseline-13.xcresult`.
  - Post-harvester rebaseline with
    `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1` in metric tests:
    iPad Air 11-inch (M4): `swiftui` CPU p95 52.3 / RSS p95 558432256 /
    frame-drop p95 0ms / drop count 0 / source `no_drop_events`; `layer`
    CPU p95 55.5 / RSS p95 560119808 / frame-drop p95 17.74ms /
    drop count 6 / source `drop_events`; `metal` CPU p95 52.2 /
    RSS p95 563953664 / frame-drop p95 0ms / drop count 0 /
    source `no_drop_events`. iPad Pro 13-inch (M5): `swiftui` CPU p95 51.1 /
    RSS p95 539312128 / frame-drop p95 0ms / drop count 0 /
    source `no_drop_events`; `layer` CPU p95 54.6 / RSS p95 452345856 /
    frame-drop p95 22.85ms / drop count 6 / source `drop_events`; `metal`
    CPU p95 58.2 / RSS p95 512245760 / frame-drop p95 23.47ms /
    drop count 26 / source `drop_events`. Result bundles:
    `/tmp/taption-postharvester-rebaseline-11.xcresult` and
    `/tmp/taption-postharvester-rebaseline-13.xcresult`.
- [x] Confirm `TimelineRenderSurfaceView.resolveBackend` fallback behavior.
  `TimelineRenderPacketTests.renderSurfaceFallsBackToSwiftUIWhenMetalIsUnavailable`
  covers unavailable Metal fallback and layer passthrough behavior.
- [x] Confirm simulator 11-inch playback 60 seconds. The 60-second fixture run
  completed for `swiftui`, `layer`, and `metal` on iPad Air 11-inch (M4).
  Because samples are emitted every 2 seconds, the final proof sample lands at
  about 58.4s with the playhead at 1750+ / 1800 frames.
- [x] Confirm simulator 13-inch playback 60 seconds. The 60-second fixture run
  completed for `swiftui`, `layer`, and `metal` on iPad Air 13-inch (M4).
  Because samples are emitted every 2 seconds, the final proof sample lands at
  about 58.5s with the playhead at 1750+ / 1800 frames.
- [x] Confirm normal mode drag workflows. Focused 11-inch UI smoke covers
  trackpad drag retaining the moved frame after release plus arrow and
  attached-boundary diamond drag-to-playhead snap interaction.
- [x] Confirm edit mode drag workflows. Focused 11-inch UI smoke covers
  landscape timeline edit interaction with cursor buttons, boundary handle drag,
  rapid next navigation, keyboard retention, and timeline navigation routing.
- [x] Confirm project load/save/autosave unaffected. Focused tests cover dirty
  subtitle autosave, timeline timing autosave through the shared edit path,
  ten-second default autosave interval, managed project save/delete, direct SRT
  save, save-without-loaded-SRT managed project creation, recent project reopen,
  bookmark-resolved recent reopen, and Files/Photos mixed autosave restore.
- [x] Confirm ad/save popup flows unaffected. Focused tests cover free save ad
  gate presentation, forced save ad gate, 20 percent save-ad hit, placeholder ad
  completion, unavailable-ad fallback, and direct save after the gate.
- [x] Confirm VAD cache/project restore unaffected. Focused tests cover
  speech-region overlay layout, async speech-region memoization including
  concurrent in-flight dedupe, and managed `.aissproj` save/reload of
  `waveformSpeechRegions` plus Photos video identity.
- [x] Evaluate whether Metal wins and is stable enough to switch default backend
  candidate to `.metal`.
  Decision: keep the default unchanged for now. In the post-harvester
  rebaseline, Metal is roughly tied with SwiftUI on 11-inch CPU/frame-drop
  metrics, but it regresses 13-inch CPU and frame-drop p95 versus SwiftUI.
  Metal therefore still does not satisfy the default-switch criteria.
  Harvester audit patch: playback metric UI tests now opt in to subtitle-track
  hitch diagnostics with `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1`, and
  metric JSON records `frame_drop_p95_source`.
- [x] If Metal is unstable or does not meet default criteria, keep `.metal`
  feature-flagged and document blockers. Current blocker: 13-inch simulator
  Metal CPU/frame-drop regression and real iPad verification are still pending.

Success criteria for default switch:

- `metal` frame-drop p95 is lower than or equal to `swiftui` and `layer`.
- `metal` CPU p95 is lower than `swiftui`.
- `metal` has no visual parity blockers.
- `metal` has no input routing blockers.
- `metal` has no crash or backgrounding issue.
- `metal` preserves normal/edit mode behavior.
- Real iPad verification is scheduled or completed.

## Validation Commands

Basic state:

```bash
git status --short --branch
ios/Scripts/jammini_watchdog.sh --status
```

Focused tests:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PlaybackRefreshClockTests -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineTrackpadGesturePolicyTests -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -quiet
```

Generic build:

```bash
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
```

Simulator app run:

```bash
cd ios && Scripts/build_simulator.sh
cd ios && Scripts/run_simulator_app.sh
cd ios && Scripts/capture_simulator_snapshot.sh
```

Backend comparison environment flags:

```bash
AISS_TIMELINE_RENDER_BACKEND=swiftui
AISS_TIMELINE_RENDER_BACKEND=layer
AISS_TIMELINE_RENDER_BACKEND=metal
AISS_PLAYBACK_RENDER_FPS_CAP=120
AISS_TIMELINE_ON_DEMAND_HANDLES=1
AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS=1
AISS_WAVEFORM_COLUMNS_MODE=optimized
```

## Backend Comparison Matrix

Record results for every major patch.

| Backend | Device | Mode | Scenario | frame_drop_ms p95 | missed_frames p95 | CPU p95 | RSS p95 | Visual parity | Input parity | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| swiftui | 11-inch sim | normal | playback 60s |  |  |  |  |  |  |  |
| swiftui | 11-inch sim | edit | playback 60s |  |  |  |  |  |  |  |
| layer | 11-inch sim | normal | playback 60s |  |  |  |  |  |  |  |
| layer | 11-inch sim | edit | playback 60s |  |  |  |  |  |  |  |
| metal | 11-inch sim | normal | playback 60s |  |  |  |  |  |  |  |
| metal | 11-inch sim | edit | playback 60s |  |  |  |  |  |  |  |
| metal | 13-inch sim | normal | drag workflows |  |  |  |  |  |  |  |
| metal | 13-inch sim | edit | drag workflows |  |  |  |  |  |  |  |

## Regression Checklist

- [x] Playhead stays center-locked during playback.
- [x] Playhead tail is not clipped during playback.
- [x] Waveform and subtitle segments move together during playback.
  Proof: `testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`
  passed on the iPad Air 11-inch simulator. The test verifies center-locked
  playhead viewport position, non-collapsed tail bounds, advancing playhead
  content position, and moving shared timeline content offset during playback.
- [x] Normal mode remains normal mode.
- [x] Edit mode remains edit mode.
- [x] Highlighted segment sync remains correct across mode changes.
- [x] Text cursor sync remains correct in edit mode.
- [x] Subtitle boundary drag behavior unchanged.
- [x] Diamond move behavior unchanged.
- [x] Merge behavior unchanged.
- [x] Overwrite popup behavior unchanged.
- [x] Split popup behavior unchanged.
- [x] Save popup and ad gating unchanged.
- [x] Launch ad behavior unchanged.
- [x] Project load/save unchanged.
- [x] Recent project restore unchanged.
- [x] VAD cache restore unchanged.
- [x] Files/Photos mixed project restore unchanged.
- [x] Large file waveform appears before VAD completion.
- [x] VAD progress remains visible.
  Proof: `mediaOpenCommitsWaveformBeforeSlowVADCompletesAndKeepsProgressVisible`
  injects a slow speech-region loader and verifies waveform cache/peaks commit
  before VAD completion, VAD remains in `loading`, display progress advances
  above zero, and automation event order is `waveform_loaded` before
  `waveform_speech_region_load_started`.
- [x] Temporary/project folders remain Files-visible.
  Proof: `TaptionTemporaryWorkspaceTests` verify `UIFileSharingEnabled` and
  `LSSupportsOpeningDocumentsInPlace`, `Documents/TaptionTemporaryWorkspace`,
  `Documents/project`, and app-launch directory creation. `validate_version.sh`
  now also fails if the Files-visible plist keys are missing or false.

## Metal Full Migration Completion Protocol

This protocol is the next execution goal after the Phase 1-8 checklist. The
current codebase already has a working Metal path for many dense 2D primitives,
but the default backend remains `swiftui` because Metal has not yet proven a
stable default-backend win across simulator sizes and real iPad ProMotion
hardware.

### Current Migration State

- `TimelineRenderPacket`, `TimelineRenderSurfaceView`, `TimelineLayerSurfaceView`,
  `TimelineMetalSurfaceView`, `TimelineInputRouter`, and
  `TimelineInputOverlayView` already exist.
- Metal currently receives and draws subtitle/playhead primitives plus waveform,
  VAD, ruler, arrow, diamond, snap, insertion, and global-canvas primitive paths
  behind the backend flag.
- The remaining migration target is not feature creation. It is removing heavy
  SwiftUI rendering/input dependence from the timeline path while preserving the
  exact current UI/UX and keeping SwiftUI as fallback, text editing host, popup
  host, toolbar host, and accessibility host.
- Default backend must stay `swiftui` until the default switch gates below pass.

### Execution Protocol

1. **Re-baseline Current Backends**
   - Re-run 60-second playback metrics for `swiftui`, `layer`, and `metal` on
     11-inch and 13-inch iPad simulators.
   - Capture real iPad Pro 120Hz playback, scrub, boundary drag, diamond drag,
     segment move, and global-canvas drag metrics before changing defaults.
   - Treat simulator and real-device evidence separately.

2. **Remove Metal Draw-Loop Latency**
   - Audit `TimelineMetalSurfaceView.requestDraw(on:)` for artificial delay,
     stale packet draws, and unnecessary main-queue deferral.
   - Move toward playback-time display cadence: 120Hz draw while playing on
     ProMotion hardware, on-demand draw while idle.
   - Keep background/foreground guards so no Metal command buffer is committed
     while the app is inactive.
   - Prefer reusable/ring vertex buffers with a clear capacity policy.
   - First patch proof: `TimelineMetalSurfaceView.requestDraw(on:)` no longer
     applies a fixed 50ms delay to renderable frames. Renderable draw requests
     schedule immediately; only layout-not-ready retries use a short 120Hz
     frame retry delay. Focused proof:
     `TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames`.
   - Second patch proof: `TimelineMetalSurfaceView` now sets
     `MTKView.preferredFramesPerSecond` from `packet.metrics.displayHz`,
     clamped by `AISS_PLAYBACK_RENDER_FPS_CAP`/Metal cap. This keeps the
     current on-demand draw model unchanged while preparing the surface for
     ProMotion cadence. Focused proof:
     `TimelineRenderPacketTests/metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap`.
   - Third patch proof: the Metal surface now keeps the drawable on the
     screen-only fast path with `MTKView.framebufferOnly == true` and disables
     Core Animation transaction-gated Metal presentation through
     `CAMetalLayer.presentsWithTransaction == false`. Timeline render packet
     diagnostics are unmounted by default through
     `AISS_TIMELINE_DIAGNOSTICS_LOGGING=0`; diagnostic/UI tests opt in with
     `AISS_TIMELINE_DIAGNOSTICS_LOGGING=1`, so normal playback no longer pays
     the hidden `UIViewRepresentable` packet-update cost. Focused proof:
     `TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath`,
     `TimelineRenderPerformanceTuningTests/timelineRenderDiagnosticsLoggingDefaultsToUnmountedPath`,
     and `TaptionUITests/testTimelineRenderBackendDiagnosticMetal` on 11-inch
     `iPad Air 11-inch (M4)` plus 13-inch `iPad Pro 13-inch (M5)`. This patch
     prepares the faster path. Follow-up sequential Metal-only 60-second
     metrics passed with diagnostics unmounted by default: 11-inch
     `iPad Air 11-inch (M4)` CPU p95 `54.1`, frame-drop p95 `16.67ms`, drop
     count `1`; 13-inch `iPad Pro 13-inch (M5)` CPU p95 `55.3`,
     frame-drop p95 `17.73ms`, drop count `2`. Result bundles:
     `/tmp/taption-metal-fastpath-60s-11-seq.xcresult` and
     `/tmp/taption-metal-fastpath-60s-13-seq.xcresult`. This is still not a
     default-switch pass because the full `swiftui`/`layer`/`metal` rebaseline
     and real iPad ProMotion proof remain separate gates.
   - Fourth patch proof: `draw(in:)` now checks the in-flight command-buffer
     semaphore before rebuilding Metal vertices, so frames that would be skipped
     by the GPU pipe no longer pay the CPU triangulation cost. The inner draw
     path also avoids the third redundant `configureDrawableSize` call, and rect
     / polygon vertex assembly appends directly into the reusable vertex array
     instead of allocating tiny temporary arrays for every primitive. Focused
     proof:
     `TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames`,
     `TimelineRenderPacketTests/metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap`,
     `TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath`,
     and `TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome`.
     Sequential Metal-only 60-second metrics after this patch: 11-inch
     `iPad Air 11-inch (M4)` CPU p95 `55.1`, frame-drop p95 `0ms`, drop count
     `0`, source `no_drop_events`; 13-inch `iPad Pro 13-inch (M5)` CPU p95
     `59.3`, frame-drop p95 `19.9ms`, drop count `4`, source `drop_events`.
     Result bundles: `/tmp/taption-metal-drawloop-11.xcresult` and
     `/tmp/taption-metal-drawloop-13b.xcresult`. This improves the 13-inch
     frame-drop count versus the post-harvester baseline (`26` to `4`) but does
     not satisfy the CPU/default-switch gate. Synchronous no-delay draw,
     immediate-draw coalescing, and GPU vertex-normalization experiments were
     rejected after they worsened CPU or frame-drop metrics.
   - Fifth patch proof: `TimelineMetalSurfaceView` now separates static geometry
     vertices from playhead vertices. When playback only changes the playhead
     frame/position, Metal reuses the cached static vertex buffer for segments,
     waveform/VAD/ruler/global-canvas primitives, handles, arrows, diamonds, and
     static overlays, then uploads only the small playhead vertex batch. This
     preserves UI/UX while reducing CPU work in the playback draw loop. The 60s
     playback metric harness now also disables launch interstitials through an
     explicit `AISS_FORCE_LAUNCH_AD_MODE=0` override, and waveform viewport
     clocks no longer emit duplicate hitch diagnostics; subtitle-track hitch
     diagnostics remain the representative metric source. Focused proof:
     `TimelineRenderPacketTests/metalSurfaceStaticGeometryIgnoresPlayheadOnlyChanges`,
     `TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath`,
     `TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome`,
     and
     `ContentViewModelMonetizationTests/launchInterstitialEnvironmentForStartPreservesExplicitDisableOverride`.
     Sequential no-ad Metal-only 60-second metrics after this patch: 11-inch
     `iPad Air 11-inch (M4)` CPU p95 `57.0`, frame-drop p95 `24.04ms`, drop
     count `3`, source `drop_events`; 13-inch `iPad Pro 13-inch (M5)` CPU p95
     `61.4`, frame-drop p95 `29.74ms`, drop count `8`, source `drop_events`.
     Result bundles: `/tmp/taption-static-cache-noad-metal-60s-11.xcresult`
     and `/tmp/taption-static-cache-noad-metal-60s-13.xcresult`. Result JSON:
     `ios/Reports/Phase8Metrics/2026-06-23T061124Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
     and
     `ios/Reports/Phase8Metrics/2026-06-23T060911Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s.json`.
     This improves the latest 13-inch CPU p95 versus the hard-unmount regression
     (`70.7` to `61.4`) and removes launch-ad metric contamination, but frame-drop
     p95/drop-count still block Metal default switch.
   - Sixth patch proof: `SubtitleFrameTrackView` now skips building
     `TimelineBoundaryHandleInputTarget` records when
     `AISS_TIMELINE_UIKIT_INPUT_OVERLAY` is off. This preserves visible handle
     chrome and SwiftUI fallback gestures, but avoids the overlay-only target
     factory work during Metal playback metrics that are running in overlay-off
     baseline mode. Focused proof:
     `TimelineRenderPacketTests/metalSurfaceStaticGeometryIgnoresPlayheadOnlyChanges`
     and
     `TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior`.
     Sequential no-ad Metal-only 60-second metrics after this patch: 11-inch
     `iPad Air 11-inch (M4)` CPU p95 `53.4`, frame-drop p95 `0ms`, drop count
     `0`, source `no_drop_events`; 13-inch `iPad Pro 13-inch (M5)` CPU p95
     `56.5`, frame-drop p95 `72.39ms`, drop count `4`, source `drop_events`.
     Result bundles: `/tmp/taption-no-overlay-targets-metal-60s-11.xcresult`
     and `/tmp/taption-no-overlay-targets-metal-60s-13.xcresult`. Result JSON:
     `ios/Reports/Phase8Metrics/2026-06-23T062029Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
     and
     `ios/Reports/Phase8Metrics/2026-06-23T061805Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s.json`.
     This improves the latest 13-inch CPU p95/drop count versus the no-ad static
     cache run (`61.4/drop8` to `56.5/drop4`) and restores 11-inch to drop-free,
     but the 13-inch frame-drop p95 still blocks Metal default switch. A
     `TimelineMetalSurfaceView` pipeline prewarm experiment was rejected after it
     worsened the 13-inch no-ad metric to CPU p95 `57.1`, frame-drop p95 `50ms`,
     drop count `7` in
     `/tmp/taption-pipeline-prewarm-metal-60s-13.xcresult`; the code was reverted.

3. **Finish Metal Visual Ownership**
   - Ensure Metal owns the dense timeline visuals for subtitle segment chrome,
     gap visuals, selection/editing/restored markers, overlap warnings,
     boundary/merge previews, arrows, diamonds, handles, waveform, VAD overlays,
     ruler ticks, global canvas, playhead line/tail/handle, snap feedback, and
     insertion cursor.
   - Keep text editing controls, popup UI, menu UI, and accessibility sentinels
     in SwiftUI/UIKit overlay layers.
   - For `metal` backend, remove or avoid mounting SwiftUI visual chrome that is
     already drawn by Metal. Hit targets may remain as temporary fallback until
     the input overlay gates pass.
   - First visual-ownership patch proof: `SegmentTimelineChromeOverlayView` now
     mounts only for the `swiftui` backend. `layer`/`metal` rely on
     `TimelineRenderSurfaceView` segment fill/stroke ownership, and diagnostics
     reduce the SwiftUI node estimate accordingly. Metal dashed segment chrome
     omits the base solid stroke so boundary-adjusted dashed primitives remain
     visually dashed after SwiftUI chrome pruning. Focused proof:
     `TimelineRenderPerformanceTuningTests/swiftUISegmentChromeOverlayMountsOnlyForSwiftUIBackend`,
     `TimelineRenderPerformanceTuningTests/swiftUINodeEstimateDropsChromeOverlayForLayerAndMetal`,
     `TimelineRenderPacketTests/packetCarriesBackendLayoutAndSegmentState`, and
     `TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome`.
   - Second visual-ownership patch proof: segment-local SwiftUI playhead-tail
     overlays now mount only for the `swiftui` backend, because `layer`/`metal`
     already draw the playhead tail from `TimelineRenderPacket`. Hidden SwiftUI
     boundary handles remain as fallback when the UIKit input overlay is off, but
     are hit-test/accessibility disabled when `layer`/`metal` is combined with
     `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`; this prevents XCUI from bypassing the
     overlay route by tapping invisible SwiftUI handles. Diamond guide lines are
     hard-unmounted when boundary chrome is Metal/layer-owned instead of being
     left mounted with opacity 0. Focused proof:
     `TimelineRenderPerformanceTuningTests/swiftUISegmentPlayheadTailOverlayMountsOnlyForSwiftUIBackend`,
     `TimelineRenderPerformanceTuningTests/swiftUIBoundaryHandleHitTargetsRemainFallbackUntilInputOverlayOwnsThem`,
     `TimelineRenderPacketTests/packetCarriesPlayheadTailAndHandlePrimitives`,
     `TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`,
     and `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`
     on 11-inch `iPad Air 11-inch (M4)` plus 13-inch
     `iPad Pro 13-inch (M5)`. Sequential Metal-only metrics after this patch:
     13-inch CPU p95 `59.7`, frame-drop p95 `0ms`, drop count `0`, source
     `no_drop_events`; 11-inch rerun CPU p95 `52.2`, frame-drop p95 `0ms`,
     drop count `0`, source `no_drop_events`. Result bundles:
     `/tmp/taption-visualownership-tail-boundary-11.xcresult`,
     `/tmp/taption-visualownership-boundary-13.xcresult`,
     `/tmp/taption-visualownership-metal-13.xcresult`, and
     `/tmp/taption-visualownership-metal-11b.xcresult`. This improves visual
     ownership and false-confidence protection, but Metal default remains blocked
     until the CPU and real iPad ProMotion gates pass.
   - Third visual-ownership patch proof: SwiftUI boundary handle views are now
     hard-unmounted when `renderBackend != .swiftui` and
     `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`; the overlay route no longer relies
     on hidden `handle.diamond.*` / `handle.subtitle_arrow.*` accessibility
     elements for the Metal candidate. The failing 11-inch smoke exposed two
     real routing issues, not just a test dependency: explicit boundary input
     targets must win over playhead tolerance, and out-of-bounds playhead hits
     in a lower overlay must not steal touches intended for an upper boundary
     target. `TimelineInputRouter` now prioritizes explicit boundary targets,
     and `TimelineInputOverlayUIView.point(inside:)` rejects out-of-bounds
     playhead steals unless a boundary target is present. Focused proof:
     `TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforePlayheadTolerance`,
     `TimelineRenderPacketTests/inputOverlayPointInsideNormalizesBoundsOriginForBoundaryTargets`,
     `TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior`,
     and `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`
     on 11-inch `iPad Air 11-inch (M4)` plus 13-inch `iPad Pro 13-inch (M5)`.
     Result bundles: `/tmp/taption-hardunmount-boundary-11-final.xcresult` and
     `/tmp/taption-hardunmount-boundary-13b.xcresult`. Jammini handoff
     `.agents/sentinel/handoffs/review_TimelineInputOverlay_hard_unmount_smoke_20260623.md`
     was modified-adopted: the coordinate diagnostics warning was confirmed by
     the failing smoke, and the adopted fix uses overlay diagnostics only as a
     test coordinate source while the real product fix is bounds-aware overlay
     hit routing. Real-device input proof is deferred because
     `Scripts/list_test_devices.sh` reports the connected iPad
     `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` as `unavailable`.
     Follow-up sequential Metal-only 60-second metrics after this hard-unmount
     patch: 11-inch `iPad Air 11-inch (M4)` CPU p95 `54.3`, frame-drop p95
     `0ms`, drop count `0`, source `no_drop_events`; 13-inch
     `iPad Pro 13-inch (M5)` CPU p95 `70.7`, frame-drop p95 `20.55ms`, drop
     count `12`, source `drop_events`. Result bundles:
     `/tmp/taption-hardunmount-metal-60s-11.xcresult` and
     `/tmp/taption-hardunmount-metal-60s-13.xcresult`. Result JSON:
     `ios/Reports/Phase8Metrics/2026-06-23T055220Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
     and
     `ios/Reports/Phase8Metrics/2026-06-23T055457Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s.json`.
     This keeps Metal default-switch blocked and makes the next performance
     owner the 13-inch playback CPU/frame-drop regression.

4. **Promote UIKit Input Overlay Safely**
   - Move playhead, boundary handle, diamond, segment move, and global canvas
     hit-testing toward `TimelineInputRouter`.
   - Use coalesced touches for immediate preview and actual touch location for
     commit.
   - Add edit-mode text-input pass-through rules so the transparent overlay does
     not trap keyboard focus or block text cursor placement.
   - Keep `AISS_TIMELINE_UIKIT_INPUT_OVERLAY` as a rollback flag until parity is
     proven in normal and edit mode.
   - First input-overlay patch proof: `TimelineInputOverlayUIView.point(inside:)`
     now uses `TimelineInputRouter.overlayCaptureDecision` so segment body
     and global-canvas/empty-area touches pass through to the existing
     SwiftUI/text-input/viewport path. Playhead is captured by the overlay;
     boundary handles stay on the existing SwiftUI gesture-owner path until the
     router carries enough diamond/arrow/behavior information. Focused proof:
     `TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI`.
   - Second input-overlay patch proof: `TimelineInputOverlayView` now exposes a
     no-op-by-default `onCapturedInput` seam using the existing structured
     preview payload, so later patches can route playhead/boundary commit
     without changing existing callers or visible behavior.
   - Third input-overlay patch proof: captured `.playhead` input now routes
     through `TimelineInputOverlayPlayheadRoutingPolicy` into the existing
     trackpad playhead scrub callbacks. The route preserves content/viewport
     coordinate conversion, keeps `finished = true` to release only, clears
     movement state on release/cancel, and filters duplicate in-flight frames in
     `SubtitleFrameTrackView`. Focused proof:
     `TimelineRenderPacketTests/inputOverlayPlayheadRouteUsesContentCoordinateAndPhaseSemantics`.
   - Fourth input-overlay patch proof: `TimelineRenderPacket` now carries
     explicit boundary handle input targets for mounted diamond and arrow
     controls. `TimelineInputRouter` resolves those targets before the older
     segment-boundary tolerance fallback, including handle kind, initial drag
     behavior, move-mode eligibility, and content-space hit rects that match the
     existing SwiftUI handle frames. Boundary handles still pass through to the
     existing SwiftUI gesture owner; this is metadata preparation only. Focused
     proof:
     `TimelineRenderPacketTests/boundaryInputTargetFactoryMatchesMountedHandleRects`,
     `TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance`,
     and `TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI`.
   - Fifth input-overlay patch proof: `TimelineInputOverlayPreview` can now
     carry the captured boundary target metadata, and
     `TimelineInputOverlayBoundaryRoutingPolicy` maps overlay boundary samples
     into existing handle semantics without enabling boundary capture yet. The
     route preserves the original touch-to-boundary offset, separates diamond
     `.pairedBoundary` from arrow `.singleEdge`, accepts late-bound
     `.singleEdgeMove` only when the target allows whole-segment movement, and
     exposes phase decisions for touch preservation, drag begin/update/finish,
     and cancel cleanup. Focused proof:
     `TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior`.
     Jammini handoff
     `.agents/sentinel/handoffs/review_timeline_input_overlay_boundary_routing_policy_20260623.md`
     was adopted for callback ownership separation and late-binding risk. The
     actual UIKit long-press timer and synchronous `onTouchBegan` dispatch stay
     as the next capture-enabling gate.
   - Sixth input-overlay patch proof: with
     `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`, boundary handles are now
     overlay-owned capture targets. `TimelineInputOverlayUIView` starts
     boundary keyboard preservation on touch begin, tracks the existing 0.4s /
     10px arrow long-press threshold for `.singleEdgeMove`, emits the same
     medium haptic on move-mode activation, and forwards boundary route phases
     through `SubtitleFrameTrackView` to the existing
     `SubtitleFrameTrackGestureManager.begin/update/finish/cancelBoundaryDrag`
     paths. Segment bodies, global canvas, empty areas, text input, popup
     layers, and generic boundary hits without explicit input metadata remain
     pass-through. Focused proof:
     `TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI`,
     `TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior`,
     and
     `SubtitleFrameTrackGestureManagerTests/beginBoundaryDragInvokesPreservationCallbackBeforeUserNavigation`.
   - Seventh input-overlay patch proof: `TimelineInputOverlayGlobalCanvasRoutingPolicy`
     now maps overlay global-canvas samples to the same frame calculation used
     by `SubtitleGlobalCanvasSnapshot.frame(atViewportX:width:)`, including
     began/moved/ended/cancelled phase decisions for navigation start,
     non-finished preview scrub, finished commit scrub, and cancel cleanup.
     This is route-policy preparation only; `globalCanvas` remains pass-through
     until the next capture-enabling gate. Focused proof:
     `TimelineRenderPacketTests/inputOverlayGlobalCanvasRouteMatchesSnapshotFrameMapping`
     and `TimelineRenderPacketTests/inputRouterRoutesGlobalCanvasBackground`.
   - Eighth input-overlay patch proof: with
     `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`, global canvas is now an overlay-owned
     capture target. `SubtitleGlobalCanvasView` routes captured global-canvas
     samples through `TimelineInputOverlayGlobalCanvasRoutingPolicy` and then
     into the existing navigation path: begin scrub session,
     `viewportState.centerOnFrame`, `onScrubFrame`, and ended/cancelled session
     cleanup. The SwiftUI global-canvas drag gesture is disabled while the
     UIKit overlay flag is active so the overlay route, not the legacy gesture,
     owns the scrub. Edit-mode keyboard preservation now uses the same
     touch-began/touch-ended callbacks as the trackpad and boundary handles,
     only while timeline text editing or keyboard preservation is active, and
     the UI smoke checks the scrub interval separately from startup keyboard
     settling diagnostics. Segment bodies, text input, popup layers, and
     generic boundary hits without explicit metadata remain pass-through.
     Focused proof:
     `TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI`,
     `TimelineRenderPacketTests/inputOverlayGlobalCanvasRouteMatchesSnapshotFrameMapping`,
     `TimelineRenderPacketTests/inputRouterRoutesGlobalCanvasBackground`, and
     `TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke` on
     11-inch `iPad Air 11-inch (M4)` plus 13-inch `iPad Pro 13-inch (M5)`.
     Jammini handoffs
     `.agents/sentinel/handoffs/review_global_canvas_keyboard_preservation_20260623.md`
     and
     `.agents/sentinel/handoffs/review_overlay_metal_global_canvas_smoke_uitest_20260623.md`
     were reviewed; the keyboard/cancel seam recommendation was adopted, while
     the pass-through-only smoke recommendation was deferred because this gate
     intentionally proves overlay-owned global-canvas capture.

5. **Keep Preview And Commit Fully Split**
   - During drag, update only render-preview state and `TimelineRenderPacket`
     primitives.
   - Mutate source subtitle data only on release/commit.
   - Verify merge, overwrite, delete, save/autosave, undo/redo, normal mode, and
     edit mode keep the same behavior.
   - First commit-split source-mutation patch proof: delete row, delete
     selection, silence delete, undo, and redo now clear stale
     `subtitleDragPreviewSubtitles` before mutating or restoring the source
     subtitle model. Existing merge/overwrite paths already clear the preview
     before committing source changes, and save/autosave export content remains
     sourced from `correctedSubtitlesForCurrentFPS()`/`srtExportDocument.content`
     rather than render-only preview rows. Focused proof:
     `TaptionTests/ContentViewModelSubtitleDragPreviewTests` on 11-inch
     `iPad Air 11-inch (M4)`. Jammini handoff
     `.agents/sentinel/handoffs/review_render_only_preview_commit_split_gate_20260623.md`
     was adopted for undo/redo stale-preview risk and save/autosave source
     integrity checks.

6. **Default Candidate Trial**
   - Test the combined candidate:
     `AISS_TIMELINE_RENDER_BACKEND=metal`,
     `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`,
     on-demand handles/chrome enabled where safe, and render-only drag preview
     enabled.
   - Run focused unit tests, 11-inch simulator UI smoke, 13-inch simulator UI
     smoke, and real iPad interaction proof.
   - First default-candidate smoke proof: `TimelineRenderDiagnosticsView` now
     logs the active optimization flags alongside each
     `timeline_render_packet_sample`, and
     `TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke` runs
     the combined candidate with `metal`, UIKit input overlay, on-demand
     handles, on-demand chrome overlays, and render-only drag preview enabled.
     The smoke asserts `render_backend == "metal"`,
     `playback_render_fps_cap == 120`, all candidate flags enabled,
     Metal-style SwiftUI node estimate (`visible_segment_count * 3`), and an
     overlay-owned global-canvas ended sample with actual commit location.
     Focused proof:
     `TimelineRenderPerformanceTuningTests/renderOnlySubtitleDragPreviewDefaultsToRenderOnlyPath`,
     `TimelineRenderPerformanceTuningTests/onDemandTimelineHandleMountingDefaultsToFullVisibleChrome`,
     `TimelineRenderPerformanceTuningTests/onDemandTimelineChromeOverlaysDefaultToFullVisibleChrome`,
     and `TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke`
     on 11-inch `iPad Air 11-inch (M4)` plus 13-inch
     `iPad Pro 13-inch (M5)`. Simulator samples report `display_hz == 60` while
     keeping the Metal playback cap at `120`; real iPad ProMotion proof remains
     a separate default-switch gate. Jammini handoff
     `.agents/sentinel/handoffs/review_metal_default_candidate_smoke_asserts_20260623.md`
     was partially adopted for strong log-field asserts; the suggested
     simulator `display_hz >= 120` assertion was deferred because the current
     simulator reports 60Hz even when the Metal cap resolves to 120.
   - Boundary handle candidate smoke proof:
     `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`
     now runs the same combined candidate and verifies that diamond or arrow
     boundary drags are owned by `TimelineInputOverlayView`, not by the legacy
     SwiftUI gesture path. The smoke asserts an overlay sample with
     `target_kind == "boundary_handle"`, `capture_decision == "capture"`,
     a concrete `diamond` or `arrow` `boundary_kind`, matching boundary edge,
     actual commit-location source, keyboard preservation, and capture-lock
     sequence samples that stay on `boundary_handle`. XCTest may terminate the
     drag as either `ended` or `cancelled` after timeline view updates, so the
     gate accepts both terminal phases while still requiring actual commit
     routing. Focused proof:
     11-inch `iPad Air 11-inch (M4)` result bundle
     `/tmp/taption-default-candidate-boundary-11d.xcresult`, 13-inch
     `iPad Pro 13-inch (M5)` result bundle
     `/tmp/taption-default-candidate-boundary-13b.xcresult`, plus the refreshed
     11-inch global-canvas result bundle
     `/tmp/taption-default-candidate-globalcanvas-11c.xcresult` and refreshed
     13-inch global-canvas result bundle
     `/tmp/taption-default-candidate-globalcanvas-13c.xcresult`. Jammini
     handoff
     `.agents/sentinel/handoffs/review_metal_default_candidate_boundary_handle_smoke_20260623.md`
     was modified-adopted for log-owned target proof and capture-lock checks;
     `isHittable`/`accessibilityValue == "selected"` guards were deferred
     because overlay-owned input can make those XCUI checks flaky or falsely
     coupled to the old view hierarchy.
   - Default-candidate 60-second playback metric proof:
     `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate`
     now runs the combined candidate as a separate metric lane instead of
     assuming the individual `metal` lane is representative. The candidate
     uses `metal`, UIKit input overlay, on-demand handles/chrome, render-only
     drag preview, disabled launch-ad override, disabled system-volume bridge,
     and playback hitch diagnostics. Focused proof:
     11-inch `iPad Air 11-inch (M4)` result bundle
     `/tmp/taption-default-candidate-metal-60s-11.xcresult`, metric JSON
     `ios/Reports/Phase8Metrics/2026-06-23T062954Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`;
     13-inch `iPad Pro 13-inch (M5)` result bundle
     `/tmp/taption-default-candidate-metal-60s-13.xcresult`, metric JSON
     `ios/Reports/Phase8Metrics/2026-06-23T063158Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`.
     Results: 11-inch CPU p95 `57.1`, frame-drop p95 `78.43ms`, drop count
     `1`; 13-inch CPU p95 `57.9`, frame-drop p95 `237.61ms`, drop count `4`.
     This does not pass the default-switch gate. Compared with the latest
     overlay-off Metal baseline, 11-inch regressed from drop count `0` to `1`,
     and 13-inch kept drop count `4` while worsening frame-drop p95 from
     `72.39ms` to `237.61ms`. Continue the protocol from the next patch that
     targets active-subtitle transition publish/outlier cost or real-device
     proof; do not switch the default backend to Metal yet.
   - Active-subtitle indexed lookup patch proof:
     `ContentViewModel` now stores a displayed-subtitle
     `PlaybackSubtitleRangeIndex` in the timeline cache and uses it for
     repeated `activeSubtitleID` resolution. `activeSubtitleText` now resolves
     through the cached `displayedSubtitleIndexByID`, and playback sync reuses
     the already-resolved `activeEntry` instead of doing a second range-index
     lookup on ordered timelines. This keeps the same selection policy and
     visible UI/UX while reducing per-frame active-subtitle lookup work during
     playback and view recomputation. Focused proof:
     `PlaybackSubtitleSyncTests`, `ContentViewModelTests/playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps`,
     and
     `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`.
     Default-candidate metric follow-up: 11-inch `iPad Air 11-inch (M4)` result
     bundle `/tmp/taption-active-index-default-candidate-60s-11.xcresult`,
     metric JSON
     `ios/Reports/Phase8Metrics/2026-06-23T064051Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`;
     13-inch `iPad Pro 13-inch (M5)` result bundle
     `/tmp/taption-active-index-default-candidate-60s-13.xcresult`, metric JSON
     `ios/Reports/Phase8Metrics/2026-06-23T064300Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`.
     Results improved but still do not pass the default-switch gate: 11-inch
     CPU p95 `57.1 -> 51.9`, frame-drop p95 `78.43ms -> 71.07ms`, drop count
     `1 -> 1`; 13-inch CPU p95 `57.9 -> 56.1`, frame-drop p95
     `237.61ms -> 124.02ms`, drop count `4 -> 2`. Jammini handoff
     `.agents/sentinel/handoffs/review_playback_active_subtitle_transition_publish_cost_20260623.md`
     was modified-adopted: the active-subtitle publish-cost concern was
     accepted, but playback scroll-animation clamping was deferred because it
     can visibly change editor panel motion during playback.
   - Frame-drop event detail harness proof:
     `TaptionUITests` now writes the largest `timeline_playback_render_frame_drop`
     samples into each Phase8 metric JSON as `frame_drop_events`, including
     `anchor_frame`, `predicted_frame`, `missed_frames`, `expected_ms`,
     `actual_ms`, `display_fps`, `display_hz`, and timestamp. This does not
     change app UI/UX or product behavior; it makes the next performance patch
     target evidence-driven instead of aggregate-only. Follow-up
     default-candidate metric with detail fields: 11-inch
     `/tmp/taption-drop-events-default-candidate-60s-11.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T070709Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`;
     13-inch `/tmp/taption-drop-events-default-candidate-60s-13.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T070909Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`.
     The remaining drop is now localized to the first real subtitle start in
     the 60s fixture: 11-inch `anchor_frame/predicted_frame == 902`, p95
     `72.42ms`, drop count `1`; 13-inch `anchor_frame/predicted_frame == 905`,
     p95 `163.34ms`, drop count `1`. The fixture SRT starts the second caption
     at frame `900`, so the next product patch should target active-subtitle
     entry cost around video overlay / selection publish / subtitle text layout,
     not generic Metal draw-loop work.
   - Nearby event correlation proof:
     `TaptionUITests` now enriches `frame_drop_events` with nearby diagnostics
     as `nearby_events`, so the next patch can see which playback/render/input
     events occurred within the drop window. Default-candidate metrics with this
     correlation: 11-inch
     `/tmp/taption-drop-nearby-default-candidate-60s-11.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T071851Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`;
     13-inch `/tmp/taption-drop-nearby-default-candidate-60s-13.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T072052Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`.
     Evidence: the 11-inch top drop at frame `900` has
     `playback_active_subtitle_synced` nearby at frame `900` (`-76ms`) and a
     `playback_performance_sample` at frame `907` (`+157ms`), with p95
     `76.42ms` and drop count `5`. The 13-inch top drop at frame `900` has a
     `playback_performance_sample` at frame `905` (`-3ms`) and
     `playback_active_subtitle_synced` at frame `900` (`-221ms`), with p95
     `215.06ms` and drop count `9`. This confirms the remaining blocker is an
     active-subtitle-entry collision around selection/text/layout/diagnostic
     work, not a pure Metal primitive draw issue.
   - Jammini frame-900 handoff review:
     `.agents/sentinel/handoffs/review_playback_frame_900_subtitle_entry_hitch_20260623.md`
     was modified-adopted as the next investigation guide. Accepted: the
     default-candidate hitch should be treated as active subtitle entry cost,
     with `StyledSubtitleTextView` line-width `GeometryReader` preference
     feedback and playback `selectedSubtitleID` publishing as the two most
     likely main-thread invalidation sources. Deferred: playback selection
     debouncing is not allowed as a first patch because normal/edit-mode
     selection, highlight, and cursor sync are product behavior. Preferred next
     patch: keep UI/UX unchanged and first reduce unnecessary subtitle overlay
     line-width preference work only when the current subtitle style does not
     require fit-to-text background measurement.
   - Rejected deferred active-subtitle log experiment:
     deferring `playback_active_subtitle_synced` automation logging while
     playing did not remove the hitch and worsened the candidate profile in
     aggregate, so the code and test were reverted. Metrics: 11-inch
     `/tmp/taption-deferred-active-log-default-candidate-60s-11.xcresult`
     produced CPU p95 `52.8`, frame-drop p95 `87.63ms`, drop count `1`;
     13-inch `/tmp/taption-deferred-active-log-default-candidate-60s-13.xcresult`
     produced CPU p95 `75.5`, frame-drop p95 `148.79ms`, drop count `3`.
     Focused playback sync tests passed after revert, so the next patch should
     not move logs blindly; it should reduce actual main-thread layout/publish
     cost at subtitle entry.
   - Subtitle line-width measurement gate proof:
     `StyledSubtitleTextView` no longer mounts per-line `GeometryReader`
     preference emitters or the `SubtitleLineWidthPreferenceKey` observer on the
     default single-line / icon-alignment-off path. Measurement remains enabled
     for multiline subtitles and `.longestLine` speaker icon alignment through
     `SubtitleLineWidthMeasurementPolicy`, so visual behavior for longest-line
     layout stays intact. Focused proof:
     `SpeakerDecoratedTextLayoutTests`. Default-candidate metric follow-up:
     11-inch `/tmp/taption-linewidth-gate-default-candidate-60s-11.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T073709Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`;
     13-inch `/tmp/taption-linewidth-gate-default-candidate-60s-13.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T073908Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`.
     Results: 11-inch CPU p95 `53.7`, frame-drop p95 `65.03ms`, drop count
     `2`; 13-inch CPU p95 `56.5`, frame-drop p95 `247.41ms`, drop count `7`.
     This removes unnecessary SwiftUI preference/state work from the default
     subtitle-entry path, but it does not solve the frame `900` outlier and is
     not a Metal default-switch pass.
   - Active-transition playback performance sampling deconflict proof:
     `samplePlaybackPerformanceIfNeeded` now skips interval resource sampling
     on the same tick where `syncPlaybackActiveSubtitleIfNeeded` reports an
     active subtitle transition. Sampling is not disabled; the monitor remains
     eligible on the next non-transition playback tick. Focused proof:
     `PlaybackPerformanceMonitorTests`,
     `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`,
     and
     `ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange`.
     Default-candidate metric follow-up: 11-inch
     `/tmp/taption-sample-skip-default-candidate-60s-11.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T074311Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`;
     13-inch `/tmp/taption-sample-skip-default-candidate-60s-13.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T074503Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`.
     Results: 11-inch CPU p95 `56.0`, frame-drop p95 `77.47ms`, drop count
     `2`; 13-inch CPU p95 `60.0`, frame-drop p95 `219.63ms`, drop count `4`.
     The 13-inch drop count improves versus the line-width-gate run, but the
     top drop still anchors at frame `900` and nearby events still show active
     subtitle sync plus a following performance sample. The remaining blocker is
     therefore still active subtitle entry publish/layout cost, most likely the
     selected-subtitle publish fanout and video subtitle text mount path.
   - Active-subtitle presentation cache proof:
     `ContentViewModel` now resolves active subtitle id, text, and segment in a
     single `ActiveSubtitlePresentation` snapshot backed by the existing
     `TimelineCache`. `ContentView` reads that snapshot once per render pass and
     passes the resolved segment into `EditorCanvasView`, so
     `EditorCanvasView+Widgets` no longer scans `editorSubtitles` while mounting
     `VideoPlayerPanelView`. UI/UX and selection sync stay unchanged. Focused
     proof:
     `ContentViewModelTests/playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps`,
     `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`,
     `ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange`,
     and `PlaybackPerformanceMonitorTests`. Default-candidate metric follow-up:
     11-inch `/tmp/taption-active-presentation-default-candidate-60s-11.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T075659Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`;
     13-inch `/tmp/taption-active-presentation-default-candidate-60s-13.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T075859Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`.
     Results improved versus the sample-skip run: 11-inch CPU p95 `56.0 ->
     51.9`, frame-drop p95 `77.47ms -> 61.1ms`, drop count `2 -> 2`;
     13-inch CPU p95 `60.0 -> 59.7`, frame-drop p95 `219.63ms -> 182.97ms`,
     drop count `4 -> 2`. The frame `900` outlier remains above the default
     switch gate, but this is a measured improvement and is kept.
  - Rejected active-transition sample cooldown experiment:
     extending the performance-sampling skip from the transition tick to a
     `0.35s` cooldown reduced CPU but worsened frame-drop smoothness, so the
     cooldown state/policy/test changes were reverted. Metrics before revert:
     11-inch `/tmp/taption-sample-cooldown-default-candidate-60s-11.xcresult`
     produced CPU p95 `50.2`, frame-drop p95 `71.67ms`, drop count `3`;
     13-inch `/tmp/taption-sample-cooldown-default-candidate-60s-13.xcresult`
     produced CPU p95 `57.2`, frame-drop p95 `190.48ms`, drop count `9`.
     The accepted sampling policy remains the narrower same-tick skip only.
   - Rejected active-subtitle presentation getter cache experiment:
     caching `ActiveSubtitlePresentation` by timeline signature/current frame/
     selected ID/playing state looked like a safe way to avoid repeated getter
     work, but it worsened the default-candidate metric and was reverted.
     Focused tests passed before revert, but the metric gate rejected it.
     Metrics before revert: 11-inch
     `/tmp/taption-active-presentation-cache-default-candidate-60s-11-175008.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T085119Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `57.2`, frame-drop p95 `88.58ms`, drop count `2`;
     13-inch
     `/tmp/taption-active-presentation-cache-default-candidate-60s-13-175143.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T085315Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `62.0`, frame-drop p95 `735.95ms`, drop count `2`.
     The accepted active-subtitle presentation snapshot remains in place; only
     the extra getter-level cache was removed.
   - Rejected playhead subtitle width-measurement bypass experiment:
     Jammini handoff
     `.agents/sentinel/handoffs/review_playback_frame_900_entry_hitch_next_patch_20260623.md`
     proposed bypassing `PlayheadSubtitleWidget` dynamic width measurement while
     playing. Dex tested a reversible playback-only bypass with estimated width,
     but it regressed the default-candidate metric and was reverted. Metrics
     before revert: 11-inch
     `/tmp/taption-playhead-measure-default-candidate-60s-11-174427.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T084539Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `51.5`, frame-drop p95 `76.55ms`, drop count `1`;
     13-inch
     `/tmp/taption-playhead-measure-default-candidate-60s-13-174605.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T084742Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `57.3`, frame-drop p95 `255.91ms`, drop count `4`.
     This keeps the remaining owner on active-subtitle-entry fanout, but the
     playhead widget measurement bypass is not the next accepted route.
   - Rejected playback resource CPU delta sampler experiment:
     Jammini handoff
     `.agents/sentinel/handoffs/review_playback_resource_sampler_cpu_delta_20260623.md`
     recommended replacing `task_threads`/per-thread `thread_info` CPU sampling
     with `TASK_ABSOLUTETIME_INFO` delta sampling. Dex tested the patch with
     wall-time guard and core-count clamping, but the 11-inch frame-drop metric
     regressed, so the code and focused test additions were reverted. Focused
     sampler/monitor tests passed before and after revert. Metrics before
     revert: 11-inch first run
     `/tmp/taption-cpu-delta-default-candidate-60s-11-180238.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T090350Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `59.0`, frame-drop p95 `166.5ms`, drop count `3`;
     11-inch rerun
     `/tmp/taption-cpu-delta-default-candidate-60s-11-rerun-180633.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T090749Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `51.0`, frame-drop p95 `81.68ms`, drop count `2`;
     13-inch
     `/tmp/taption-cpu-delta-default-candidate-60s-13-180415.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T090549Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `59.0`, frame-drop p95 `170.15ms`, drop count `1`.
     The 13-inch result improved slightly versus the accepted active-presentation
     baseline, but the 11-inch regression blocks adoption.
   - Active-sync diagnostic narrowing proof:
     `playback_active_subtitle_synced` now records `sync_elapsed_ms`,
     `timeline_state_elapsed_ms`, `selection_changed`, and `used_indexed_entry`
     only when `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1`, and the metric
     harvester preserves those fields inside `frame_drop_events.nearby_events`.
     This does not change UI/UX or production behavior; it increases metric
     resolution for the blocked frame `900` lane. Focused proof:
     `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`
     and
     `ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange`.
     Default-candidate diagnostic metric proof: 11-inch
     `/tmp/taption-active-sync-diagnostics-default-candidate-60s-11-181343.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T091455Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `51.0`, frame-drop p95 `71.36ms`, drop count `6`; top
     drop nearby active sync reported `sync_elapsed_ms 0.03`,
     `timeline_state_elapsed_ms 0.01`, `selection_changed true`,
     `used_indexed_entry true`. 13-inch
     `/tmp/taption-active-sync-diagnostics-default-candidate-60s-13-181533.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T091705Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `56.2`, frame-drop p95 `179.62ms`, drop count `4`; top
     drop nearby active sync again reported `sync_elapsed_ms 0.03`,
     `timeline_state_elapsed_ms 0.01`, `selection_changed true`,
     `used_indexed_entry true`. Conclusion: active subtitle lookup/sync
     calculation is not the bottleneck; the next owner is the SwiftUI
     publish/layout fanout after selection changes at subtitle entry.
   - Flagged playback editor-scroll animation deconflict proof:
     `AISS_SUBTITLE_EDITOR_DISABLE_PLAYBACK_SCROLL_ANIMATION=1` now lets the
     Metal default-candidate lane keep subtitle-editor selection follow active
     while disabling its animated scroll during playback. The flag defaults off,
     so production UI/UX remains unchanged until a separate default decision.
     Focused proof:
     `TimelineRenderPerformanceTuningTests/subtitleEditorPlaybackScrollAnimationOptimizationDefaultsOff`,
     `SubtitleEditorScrollFollowPolicyTests/playbackSelectionFollowDisablesAnimationWithoutDisablingFollow`,
     and
     `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`.
     Candidate metric proof: 11-inch first run
     `/tmp/taption-playback-scroll-noanimation-default-candidate-60s-11-182223.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T092335Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `51.9`, frame-drop p95 `48.72ms`, drop count `4`;
     11-inch rerun
     `/tmp/taption-playback-scroll-noanimation-default-candidate-60s-11-rerun-182626.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T092743Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `53.2`, frame-drop p95 `65.94ms`, drop count `3`;
     13-inch
     `/tmp/taption-playback-scroll-noanimation-default-candidate-60s-13-182405.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T092537Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `56.4`, frame-drop p95 `157.79ms`, drop count `2`.
     This improves the current diagnostic candidate frame-drop p95 on both
     simulator sizes, but it is still not a default-switch pass and the 11-inch
     drop count remains above the accepted active-presentation baseline.
   - Rejected subtitle overlay transaction experiment:
     applying `.transaction { disablesAnimations = true; animation = nil }` to
     the `StyledSubtitleTextView` instance inside `VideoPlayerPanelView`
     improved the 13-inch frame-drop p95 but regressed the 11-inch candidate, so
     the code was reverted. Metrics before revert: 11-inch
     `/tmp/taption-overlay-transaction-default-candidate-60s-11.xcresult`
     produced CPU p95 `54.5`, frame-drop p95 `78.51ms`, drop count `3`;
     13-inch `/tmp/taption-overlay-transaction-default-candidate-60s-13.xcresult`
     produced CPU p95 `57.7`, frame-drop p95 `121.37ms`, drop count `3`.
     Because default readiness requires both 11-inch and 13-inch proof, this
     mixed result was rejected.
   - Rejected normal-playback editorMode transaction experiment:
     Jammini handoff
     `.agents/sentinel/handoffs/review_playback_selected_subtitle_fastpath_risk_20260623.md`
     rejected skipping `editorMode = .normal(selectedID:)` during normal
     playback because it risks playback-to-edit target mismatch, shortcut
     navigation inconsistency, and playback-stop focus restoration regressions.
     Dex accepted that rejection. A narrower experiment that kept the sync but
     wrapped the local `editorMode` state update in a no-animation transaction
     also worsened both simulator candidates and was reverted. Metrics before
     revert: 11-inch
     `/tmp/taption-editor-mode-transaction-default-candidate-60s-11.xcresult`
     produced CPU p95 `54.0`, frame-drop p95 `89.3ms`, drop count `2`;
     13-inch `/tmp/taption-editor-mode-transaction-default-candidate-60s-13.xcresult`
     produced CPU p95 `60.0`, frame-drop p95 `201.57ms`, drop count `3`.
   - Rejected subtitle text metrics cache experiment:
     caching the computed overlay font size and avatar size inside
     `StyledSubtitleTextView` removed repeated local calculations, but worsened
     the default-candidate playback metric, especially on 13-inch, so the code
     was reverted. Metrics before revert: 11-inch
     `/tmp/taption-text-metrics-cache-default-candidate-60s-11.xcresult`
     produced CPU p95 `56.1`, frame-drop p95 `64.73ms`, drop count `2`;
     13-inch `/tmp/taption-text-metrics-cache-default-candidate-60s-13.xcresult`
     produced CPU p95 `58.3`, frame-drop p95 `255.63ms`, drop count `4`.
   - Rejected subtitle text effect-gate experiment:
     skipping inactive outline/shadow modifier work inside
     `StyledSubtitleTextView` looked like a local no-op optimization, but it
     worsened both default-candidate simulator metrics and was reverted.
     Metrics before revert: 11-inch
     `/tmp/taption-effect-gate-default-candidate-60s-11.xcresult` produced CPU
     p95 `52.9`, frame-drop p95 `66.39ms`, drop count `3`; 13-inch
     `/tmp/taption-effect-gate-default-candidate-60s-13-retry.xcresult`
     produced CPU p95 `58.5`, frame-drop p95 `193.35ms`, drop count `4`. The
     first 13-inch run failed from a simulator UITest bundle-instantiation
     error and was rerun successfully.
   - Rejected subtitle line-width measurement suppression experiment:
     `StyledSubtitleTextView` was briefly given a default-candidate-only flag
     to skip playback-time line-width `GeometryReader` measurement while the
     video overlay was playing. The patch preserved production defaults, but it
     worsened the 11-inch candidate, so the code was reverted. Metrics before
     revert: 11-inch
     `/tmp/taption-subtitle-linewidth-suppression-default-candidate-60s-11.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T093928Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `52.9`, frame-drop p95 `76.39ms`, drop count `4`; 13-inch
     `/tmp/taption-subtitle-linewidth-suppression-default-candidate-60s-13.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T094134Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `54.2`, frame-drop p95 `151.53ms`, drop count `1`.
     Focused tests passed before the metric run and again after revert:
     `TimelineRenderPerformanceTuningTests/subtitleEditorPlaybackScrollAnimationOptimizationDefaultsOff`,
     `SpeakerDecoratedTextLayoutTests/lineWidthMeasurementOnlyRunsWhenLongestLineFrameIsNeeded`,
     and
     `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`.
   - Rejected `SegmentTimelineBlockView` Equatable isolation proposal:
     Jammini handoff
     `.agents/sentinel/handoffs/review_segment_timeline_block_equatable_20260623.md`
     recommended rejecting this candidate because Equatable caching risks
     text-focus/draft commit timing, geometry updates during pan/zoom,
     environment-driven style changes, and gap/accessibility refresh behavior.
     Dex accepted the rejection and did not implement the candidate.
   - Accepted active-subtitle sync diagnostics split proof:
     `playback_active_subtitle_synced` automation logging is now emitted only
     when `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1`, and the Metal
     default-candidate 60-second metric lane explicitly runs with
     `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=0`. This keeps UI/UX and
     playback selection sync unchanged while removing JSON/timestamp/file-log
     work from the frame where the first real subtitle enters. Diagnostic unit
     tests still opt in and verify the log fields, while a new default-off test
     verifies that sync still updates selection/active subtitle without writing
     the automation event. Focused proof:
     `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`,
     `ContentViewModelTests/playbackActiveSubtitleSyncSkipsAutomationLogWhenHitchDiagnosticsDisabled`,
     `ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange`,
     and
     `TimelineRenderPerformanceTuningTests/timelinePlaybackHitchDiagnosticsDefaultsToMetricOptInPath`.
     Default-candidate metric proof: 11-inch
     `/tmp/taption-active-sync-log-gated-default-candidate-60s-11.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T094945Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `52.9`, frame-drop p95 `0ms`, drop count `0`; 13-inch
     first run
     `/tmp/taption-active-sync-log-gated-default-candidate-60s-13.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T095148Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `61.3`, frame-drop p95 `0ms`, drop count `0`; 13-inch
     rerun
     `/tmp/taption-active-sync-log-gated-default-candidate-60s-13-rerun.xcresult`,
     JSON
     `ios/Reports/Phase8Metrics/2026-06-23T095419Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`
     produced CPU p95 `52.9`, frame-drop p95 `0ms`, drop count `0`. Jammini
     handoff
     `.agents/sentinel/handoffs/review_playback_active_subtitle_synced_gating_20260623.md`
     was modified-adopted: Dex adopted the separate diagnostic/performance lane
     recommendation, but rejected a blanket XCTest auto-enable because the
     60-second performance metric also runs under XCTest and would be
     re-contaminated by the diagnostic log path. Metal default still remains
     blocked by backend comparison, real iPad ProMotion proof, touch/drag proof,
     and the full default-switch gate list.
   - Backend comparison gate proof:
     `TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI`,
     `TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer`, and
     `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` were rerun
     sequentially on 11-inch and 13-inch simulators with playback hitch
     diagnostics off. 11-inch results: SwiftUI
     `/tmp/taption-backend-compare-60s-11-swiftui.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T095757Z-iPad Air 11-inch (M4)-swiftui-timeline_playback_60s.json`,
     CPU p95 `52.2`, frame-drop p95 `0ms`, drop count `0`; layer
     `/tmp/taption-backend-compare-60s-11-layer.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T095940Z-iPad Air 11-inch (M4)-layer-timeline_playback_60s.json`,
     CPU p95 `54.5`, frame-drop p95 `0ms`, drop count `0`; Metal
     `/tmp/taption-backend-compare-60s-11-metal.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T100115Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`,
     CPU p95 `54.7`, frame-drop p95 `0ms`, drop count `0`. 13-inch results:
     SwiftUI `/tmp/taption-backend-compare-60s-13-swiftui.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T100318Z-iPad Pro 13-inch (M5)-swiftui-timeline_playback_60s.json`,
     CPU p95 `62.4`, frame-drop p95 `0ms`, drop count `0`; layer
     `/tmp/taption-backend-compare-60s-13-layer.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T100507Z-iPad Pro 13-inch (M5)-layer-timeline_playback_60s.json`,
     CPU p95 `56.8`, frame-drop p95 `0ms`, drop count `0`; Metal rerun
     `/tmp/taption-backend-compare-60s-13-metal-rerun.xcresult`, JSON
     `ios/Reports/Phase8Metrics/2026-06-23T100739Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s.json`,
     CPU p95 `58.1`, frame-drop p95 `0ms`, drop count `0`. The first 13-inch
     Metal attempt at `/tmp/taption-backend-compare-60s-13-metal.xcresult`
     failed from a simulator UITest bundle-instantiation error and was rerun
     successfully. Simulator frame-drop comparison now passes because Metal is
     equal to SwiftUI and layer on both device sizes. Metal default remains
     blocked by real iPad ProMotion proof, Apple Pencil/touch first-contact
     proof, broader drag repetition proof, visual parity/default-switch audit,
     and real iPad CPU comparison.
   - Touch/drag simulator proof follow-up:
     the Metal default-candidate global-canvas scrub and boundary-handle drag
     smokes were rerun on both simulator sizes. Passing result bundles:
     11-inch global canvas
     `/tmp/taption-touch-proof-globalcanvas-11.xcresult`, 13-inch global
     canvas `/tmp/taption-touch-proof-globalcanvas-13.xcresult`, 11-inch
     boundary handle `/tmp/taption-touch-proof-boundary-11-edgeflex.xcresult`,
     and 13-inch boundary handle
     `/tmp/taption-touch-proof-boundary-13-edgeflex.xcresult`. The first
     13-inch boundary run
     `/tmp/taption-touch-proof-boundary-13.xcresult` failed because the test
     asserted that the terminal `target_edge` must equal the first boundary
     snapshot edge. The diagnostics showed overlapping diamond/end and
     arrow/start handles at the same content x: the overlay still captured
     `boundary_handle`, emitted a `moved` sample, and committed from the actual
     touch location, but the concrete edge was re-evaluated during movement.
     The UITest was adjusted to keep the product proof strict on overlay-owned
     boundary capture, concrete `start`/`end` edge reporting, moved sample, and
     actual commit routing without over-coupling the proof to one overlapped
     edge. Jammini handoff
     `.agents/sentinel/handoffs/review_optimize_touch_drag_proof_gate_20260623.md`
     was modified-adopted: simulator smoke proves routing/keyboard-preservation
     coverage only, while real iPad ProMotion, Apple Pencil first-contact
     latency p95, human proximity jitter, and repeated drag-count proof remain
     separate default-switch blockers. `ios/Scripts/list_test_devices.sh`
     reported the connected iPad
     `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` as `unavailable`, so real-device
     touch/Pencil proof was not claimed in this pass.
   - Repeated global-canvas drag proof:
     `TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasRepeatedScrubTwentySmoke`
     now runs the Metal default candidate through twenty alternating
     global-canvas scrubs, then verifies keyboard retention, routed timeline
     navigation context, no keyboard-drop diagnostics, at least twenty ended
     `global_canvas` overlay samples, actual commit-location routing, Metal
     backend samples, and touch-began preview latency diagnostic emission.
     Passing result bundles: 11-inch
     `/tmp/taption-repeated-globalcanvas-20-11.xcresult` and 13-inch
     `/tmp/taption-repeated-globalcanvas-20-13.xcresult`. Jammini handoff
     `.agents/sentinel/handoffs/review_metal_default_repeated_drag_proof_20260623.md`
     was adopted for the record-keeping boundary: this simulator 20-repetition
     proof reduces the global-canvas drag blocker only, and does not replace
     real iPad 120Hz/Pencil jitter/Instruments leak proof. Boundary-handle
     repetition moved to the dedicated proof below after the keyboard-hide
     preservation owner was patched.
   - Repeated waveform scrub proof:
     `TaptionUITests/testWaveformPanelMetalRepeatedScrubTwentySmoke` now runs
     the Metal default candidate through twenty alternating waveform/ruler
     scrubs. This is intentionally separate from the global-canvas proof:
     waveform scrub is owned by `TimelineViewportScrubTouchOverlay` inside
     `WaveformPanelView` and completes through `ContentViewModel.scrubWaveform`,
     which logs `timeline_waveform_scrubbed`; it does not emit
     `timeline_input_overlay_sample` because the UIKit timeline input overlay is
     not the waveform owner. The smoke verifies the waveform panel target, Metal
     default-candidate render sample, visible keyboard retention, routed
     timeline navigation context, no unsafe keyboard finalize/drop diagnostics,
     at least twenty completed `timeline_waveform_scrubbed` logs, and movement
     across multiple target frames. Passing result bundles: 11-inch
     `/tmp/taption-repeated-waveform-scrub-20-11.xcresult` and 13-inch
     `/tmp/taption-repeated-waveform-scrub-20-13.xcresult`. `WaveformPanelView`
     now exposes the full non-visible test/accessibility target
     `panel.waveform` so the proof can drag the real waveform surface instead
     of the existing 1pt sentinel. The first 11-inch attempt over-asserted the
     global-canvas scrub-transfer suppression diagnostic; that assertion was
     removed because waveform scrub can complete without that global-canvas
     specific selected-subtitle transfer event. Jammini handoff
     `.agents/sentinel/handoffs/review_metal_waveform_scrub_20_repetition_proof_20260623.md`
     was modified-adopted for false-confidence control: this simulator
     waveform proof does not replace real iPad 120Hz/Pencil micro-jitter proof,
     waveform cache hit-rate bounds, VAD primitive mount verification, or
     Instruments texture/allocation leak proof.
   - Boundary-handle keyboard-hide preservation patch:
     overlay-owned boundary handles now start the existing boundary-drag
     keyboard preservation owner at touch-began time, before the route waits for
     the first moved sample to begin the actual drag session. This keeps product
     semantics unchanged: tap-vs-drag behavior is still decided by
     `TimelineInputOverlayBoundaryRoutingPolicy`, and `gestureManager` still
     owns drag begin/update/finish/ cancel. The new seam only moves keyboard
     retention to the same early owner used by the legacy SwiftUI boundary
     handles. Focused proof:
     `SubtitleFrameTrackGestureManagerTests/beginBoundaryDragInvokesPreservationCallbackBeforeUserNavigation`
     and
     `TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior`
     passed on 11-inch. The failing simulator path then passed on both sizes:
     13-inch `/tmp/taption-boundary-keyboard-preserve-13.xcresult` and 11-inch
     `/tmp/taption-boundary-keyboard-preserve-11.xcresult`.
     Jammini handoff
     `.agents/sentinel/handoffs/review_boundary_handle_keyboard_hide_20260623.md`
     was modified-adopted: the broader state-promotion/lifecycle-guard proposal
     remains a deferred hardening option if this issue reappears in real iPad
     logs, but the accepted patch is the smaller touch-began preservation seam.
   - Repeated boundary-handle drag proof:
     `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke`
     now runs the Metal default candidate through twenty alternating
     boundary-handle drags. The smoke waits for one terminal boundary overlay
     sample per drag, then verifies that the keyboard remains visible, timeline
     navigation remains routed, no unsafe keyboard finalize/drop diagnostics are
     emitted, at least twenty terminal `boundary_handle` samples are logged, a
     moved overlay sample exists, all terminal samples stay on the Metal
     backend with concrete `diamond`/`arrow` and `start`/`end` routing, actual
     commit locations are used, and touch-began preview latency diagnostics are
     emitted. Passing result bundles: 11-inch
     `/tmp/taption-repeated-boundary-20-11.xcresult` and 13-inch
     `/tmp/taption-repeated-boundary-20-13.xcresult`. The 13-inch simulator can
     still emit boundary-preserved keyboard-hide notifications during the
     stress run, so this repeated proof intentionally uses the drop-safe
     diagnostic gate; the stricter zero-hide notification gate remains covered
     by the single boundary-handle keyboard-hide preservation smoke above.
     Jammini handoff
     `.agents/sentinel/handoffs/review_metal_boundary_handle_20_repetition_proof_20260623.md`
     was modified-adopted for false-confidence control: this simulator
     20-repetition proof does not replace real iPad 120Hz/Pencil micro-jitter
     proof or Instruments leak/allocation proof.
   - Repeated diamond-handle drag proof:
     `TaptionUITests/testTimelineInputOverlayMetalDiamondHandleRepeatedDragTwentySmoke`
     now runs the Metal default candidate through twenty alternating
     paired-boundary diamond drags. The smoke waits for one terminal `diamond`
     boundary overlay sample per drag, then verifies keyboard retention, routed
     timeline navigation, no unsafe keyboard finalize/drop diagnostics, Metal
     backend route, concrete `start`/`end` target reporting, actual
     commit-location routing, and touch-began preview latency diagnostics.
     Passing result bundles: 11-inch
     `/tmp/taption-repeated-diamond-20-11.xcresult` and 13-inch
     `/tmp/taption-repeated-diamond-20-13.xcresult`. The first 13-inch attempt
     exposed an overlapped hit-test priority issue where the representative
     diamond snapshot was visible but the UIKit router captured the overlapping
     arrow target. `TimelineInputRouter.boundaryHandleTarget` now resolves
     overlapping boundary targets by nearest target center, keeps diamond as
     the deterministic tie-breaker, and preserves latest draw-order selection
     when kind and distance are equivalent. Focused unit proof
     `TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance`
     passed after the router change, and the existing repeated boundary-handle
     smoke was spot-rerun on 13-inch at
     `/tmp/taption-repeated-boundary-20-13-after-diamond.xcresult`. Jammini
     handoff
     `.agents/sentinel/handoffs/review_metal_diamond_20_repetition_proof_20260623.md`
     was adopted for false-confidence control: this simulator 20-repetition
     diamond proof does not replace real iPad 120Hz/Pencil micro-jitter proof,
     model-delta persistence proof, or Instruments leak/allocation proof.
   - Repeated whole-segment move proof via moving arrow:
     `TaptionUITests/testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke`
     now runs the Metal default candidate through twenty arrow long-press
     whole-segment move attempts. This matches the current product contract:
     body drag remains reserved for edit-mode surface pan, while whole-segment
     movement is entered through an `arrow` boundary target whose
     `allowsMovingMode` flag is true and whose long press activates
     `.singleEdgeMove`. The smoke verifies the moving-arrow diagnostic
     snapshot, one long-press move-mode activation per drag, `singleEdgeMove`
     boundary sessions, one terminal `singleEdgeMove` overlay sample per drag,
     keyboard retention, routed timeline navigation, no unsafe keyboard
     finalize/drop diagnostics, Metal backend route, concrete `start`/`end`
     target reporting, actual commit-location routing, and touch-began preview
     latency diagnostics. Passing result bundles: 11-inch
     `/tmp/taption-repeated-segment-move-20-11.xcresult` and 13-inch
     `/tmp/taption-repeated-segment-move-20-13.xcresult`.
     `TimelineInputOverlayView` now emits a diagnostics-only
     `boundary_snapshot_role = moving_arrow` snapshot so the test can target
     the current moving-mode owner without changing visible UI or routing
     behavior. The first 11-inch attempt showed that XCUITest long-press drags
     can compress the move into terminal `cancelled` samples with actual commit
     locations and no intermediate `moved` phase, so the final proof does not
     over-assert `moved` for this simulator path. Jammini handoff
     `.agents/sentinel/handoffs/review_metal_segment_move_20_repetition_proof_20260623.md`
     was modified-adopted for false-confidence control: this simulator
     whole-segment move proof does not replace real iPad 120Hz/Pencil
     micro-jitter proof, model reorder/undo persistence proof, overwrite-popup
     proof, or Instruments leak/allocation proof.
   - Repeated zoom in/out many-segments proof:
     `TaptionUITests/testTimelineMetalZoomInOutManySegmentsRepeatedSmoke`
     now runs the Metal default candidate through twenty zoom button inputs
     over a long subtitle fixture with up to 120 preloaded segments. The smoke
     verifies the zoom-in and zoom-out buttons, Metal default-candidate render
     sample, visible keyboard retention, routed timeline navigation, no unsafe
     keyboard finalize/drop diagnostics, at least twenty
     `trackpad_zoom_tool_used` logs, both `zoom_in` and `zoom_out` coverage,
     movement through multiple zoom scales without pinning exact CGFloat values,
     scaled timeline geometry outside fit-to-view, continued Metal render
     packet samples after the zoom sequence, and a many-segment visible window
     through `visible_segment_count`. Passing result bundles: 11-inch
     `/tmp/taption-zoom-in-out-many-segments-11.xcresult` and 13-inch
     `/tmp/taption-zoom-in-out-many-segments-13.xcresult`. Jammini handoff
     `.agents/sentinel/handoffs/review_metal_zoom_many_segments_proof_20260623.md`
     was adopted for false-confidence control: this simulator button-based
     zoom proof does not replace real iPad 120Hz pinch/Apple Pencil jitter
     proof, exact human gesture asymmetry proof, or Instruments Metal allocation
     leak proof.
   - Normal-mode repeated waveform plus zoom proof:
     `TaptionUITests/testTimelineMetalNormalModeRepeatedWaveformAndZoomSmoke`
     now runs the Metal default candidate without forced timeline inline edit
     or forced keyboard navigation overlay, then performs twenty waveform
     scrubs and twenty zoom button inputs over the long subtitle fixture with
     up to 120 preloaded segments. The smoke verifies the normal-mode keyboard
     stays hidden, Metal default-candidate render sample, no unsafe keyboard
     finalize/drop diagnostics, at least twenty `timeline_waveform_scrubbed`
     logs, waveform movement across multiple target frames, at least twenty
     `trackpad_zoom_tool_used` logs, both `zoom_in` and `zoom_out` coverage,
     movement through multiple zoom scales without pinning exact CGFloat values,
     continued Metal render packet samples after the composite input sequence,
     and a many-segment visible window through `visible_segment_count`. Passing
     result bundles: 11-inch
     `/tmp/taption-normal-mode-waveform-zoom-11.xcresult` and 13-inch
     `/tmp/taption-normal-mode-waveform-zoom-13.xcresult`. Jammini handoff
     `.agents/sentinel/handoffs/review_metal_normal_mode_repeated_proof_20260623.md`
     was adopted for false-confidence control: waveform scrub plus zoom is a
     stronger normal-mode simulator pressure path than global-canvas alone, but
     it still does not replace real iPad 120Hz waveform/zoom/Pencil jitter
     proof or Instruments Metal/VAD allocation leak proof.
   - Background/foreground Metal resume proof:
     `TaptionUITests/testTimelineMetalBackgroundForegroundResumeKeepsRenderAndInputAlive`
     now starts playback on the Metal default candidate, sends the app to the
     background twice, foregrounds it again, and then verifies the same
     diagnostics stream continues without a fresh `app_launched` event. The
     smoke also verifies background playback is paused through
     `video_playback_paused_for_energy_saving`, the normal-mode keyboard stays
     hidden, no unsafe keyboard finalize/drop diagnostics are emitted, and
     post-resume waveform scrub, zoom input, and Metal render packet samples are
     all emitted. Passing result bundles: 11-inch
     `/tmp/taption-metal-background-foreground-11.xcresult` and 13-inch
     `/tmp/taption-metal-background-foreground-13-rerun.xcresult`. The first
     13-inch attempt at `/tmp/taption-metal-background-foreground-13.xcresult`
     failed while writing `simctl_diagnostics/.../system.logarchive` and left a
     corrupted xcresult with no `Info.plist`; the explicit-UDID rerun passed.
     Jammini handoff
     `.agents/sentinel/handoffs/review_metal_background_foreground_stability_20260623.md`
     was adopted for false-confidence control: this simulator lifecycle smoke
     proves app resume/render/input continuity only, and does not replace real
     iPad long-background GPU-driver behavior, 120Hz foreground hitch proof, or
     Instruments Metal allocation/leak proof.
   - Rejected experiments in this gate:
     precomputing and passing a combined active subtitle overlay presentation to
     `EditorCanvasView` worsened the 13-inch candidate to CPU p95 `61.7`,
     frame-drop p95 `232.86ms`, drop count `6`; caching the automation-log
     directory preparation worsened the 13-inch candidate to CPU p95 `66.0`,
     frame-drop p95 `230.42ms`, drop count `3`; sharing a static
     `ISO8601DateFormatter` lowered 13-inch CPU but worsened 11-inch drop count
     to `4`; pre-mounting the video subtitle overlay host moved the 11/13-inch
     drop to frame `900` but worsened 13-inch p95 to `184.21ms` and added
     extra drops. All four experiments were reverted.

7. **Default Switch**
   - Change `TimelineRenderPerformanceTuning.defaultTimelineRenderBackend` to
     `.metal` only after all default switch gates pass.
   - Keep fallback available through `AISS_TIMELINE_RENDER_BACKEND=swiftui`.
   - Keep a release note and rollback note for the default switch commit.

### Default Switch Gates

Metal can become the default only when all gates pass:

- Real iPad Pro 120Hz playback p95 frame-drop is at or below one frame
  (`8.33ms`) during a 60-second playback run.
- Metal frame-drop p95 is lower than or equal to `swiftui` and `layer` on both
  11-inch and 13-inch simulator runs.
- Metal CPU p95 is lower than SwiftUI by at least 15 percent on the real iPad
  playback run.
- Apple Pencil or touch first-contact preview p95 is at or below `16.7ms`.
- Playhead remains center-locked during playback in normal and edit mode.
- Playhead tail is not clipped during playback.
- Waveform and subtitle segments move together with no visible drift.
- Boundary drag, diamond drag, segment move, split, merge, overwrite, save,
  autosave, project restore, ad gates, and VAD cache restore remain unchanged.
- Background/foreground cycling does not produce Metal drawable crashes, GPU
  command-buffer commits while inactive, deadlocks, or RSS growth trends.
- Metal visual parity has no known blocker for gray borders, gaps, restored
  markers, overlap warnings, arrows, diamonds, handles, snap guides, insertion
  cursor, global canvas, waveform, VAD, or playhead primitives.

### Rollback Protocol

- If Metal is unavailable, shader setup fails, or drawable size is invalid,
  fallback to `swiftui`.
- If edit focus, keyboard, popup routing, or text cursor behavior regresses,
  disable `AISS_TIMELINE_UIKIT_INPUT_OVERLAY` first.
- If drag preview/commit parity regresses, disable render-only preview before
  changing product behavior.
- If playback stutter worsens, keep default backend `swiftui` and continue using
  `metal` only as an explicit diagnostic backend.
- Do not remove the SwiftUI fallback until a separate release proves the Metal
  default on real devices.

### Required Report For Each Migration Patch

Every patch in this protocol must report:

1. Files changed.
2. UI/UX intentionally unchanged.
3. Backend flags tested.
4. Focused unit/UI tests run.
5. 11-inch simulator result if the patch touches layout, rendering, or input.
6. 13-inch simulator result if the patch touches layout, rendering, or input.
7. Real iPad result if default backend, draw cadence, or input routing changes.
8. Before/after metrics when the patch claims performance improvement.
9. Remaining blocker list.
10. Rollback flag or fallback path.

## Final Overnight Prompt

Use this as the execution goal:

```text
Implement Taption's performance optimization and Metal Full Timeline Renderer migration according to optimize.md.
Follow the Metal Full Migration Completion Protocol in this document.

Primary objective:
Move the timeline/editor 2D rendering path to a Metal-backed renderer while preserving current UI/UX and behavior. The final target is for Metal to own waveform, VAD overlays, ruler, subtitle segment chrome, gap visuals, selection/editing/restored markers, overlap warnings, boundary/merge previews, arrows, diamonds, handles, global canvas, playhead line, playhead tail, playhead handle, snap feedback, and insertion cursor.

Do not change product UI, wording, feature behavior, save/ad/project/import/export behavior, keyboard behavior, or popup behavior.

Work in small phases:
1. Capture before baseline.
2. Apply cheap CPU wins.
3. Expand TimelineRenderPacket.
4. Move subtitle track and playhead to Metal.
5. Move waveform and VAD to Metal.
6. Move ruler, handles, arrows, diamonds, and global canvas to Metal.
7. Route touch/pencil hit-testing through UIKit overlay and TimelineInputRouter.
8. Decouple drag preview from model commits.
9. Compare swiftui/layer/metal backends.
10. Decide whether Metal can become the default backend.

Validation is mandatory:
- 11-inch iPad simulator.
- 13-inch iPad simulator.
- focused unit tests.
- backend comparison logs.
- playback 60 seconds.
- boundary drag 20 times.
- diamond/segment move 20 times.
- global canvas drag 20 times.
- waveform scrub 20 times.
- zoom in/out while many subtitle segments are visible.
- repeat the input/render checks in normal mode and edit mode.

Report:
1. What changed.
2. What stayed intentionally unchanged.
3. Before/after metrics.
4. 11-inch simulator result.
5. 13-inch simulator result.
6. Metal backend readiness.
7. Remaining blockers.
8. Whether default backend can be changed to metal now.
```

## Final Acceptance Criteria

The work is complete only when:

- Metal backend can render the complete timeline 2D surface without SwiftUI-heavy segment/handle rendering.
- SwiftUI remains only as layout host, text editing host, popup host, toolbar/menu UI, accessibility host, and fallback.
- Normal mode and edit mode both use the same render backend.
- Playback is visibly smoother than baseline.
- Drag preview feels immediate.
- Large waveform/VAD workloads do not block interaction.
- 11-inch and 13-inch simulator validation is complete.
- Real iPad validation is either complete or explicitly listed as the final required proof.
- All skipped tests or unresolved blockers are clearly documented.
