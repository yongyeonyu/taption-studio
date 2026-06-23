# Taption Performance Optimization And Metal Full Migration Plan

## Purpose

Taption's editor should feel light, immediate, and smooth on iPad. The current performance goal is not a small cleanup pass. The target is a staged but complete migration of the timeline/editor 2D rendering path from SwiftUI-heavy rendering to a Metal-backed renderer, with CPU work minimized and ProMotion-class playback/drag responsiveness validated.

This document is the overnight execution checklist. It is intended to be used as the working goal for performance optimization, simulator validation, and eventual real iPad verification.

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
  Decision: keep the default unchanged for now. Metal lowered frame-drop p95
  versus SwiftUI on the latest 11-inch simulator sample, but it did not win CPU
  p95 there and did not beat SwiftUI frame-drop p95 on the latest 13-inch
  simulator sample.
- [x] If Metal is unstable or does not meet default criteria, keep `.metal`
  feature-flagged and document blockers. Current blocker: simulator frame-drop
  p95 does not satisfy the default-switch criteria, and real iPad verification
  is still pending.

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

5. **Keep Preview And Commit Fully Split**
   - During drag, update only render-preview state and `TimelineRenderPacket`
     primitives.
   - Mutate source subtitle data only on release/commit.
   - Verify merge, overwrite, delete, save/autosave, undo/redo, normal mode, and
     edit mode keep the same behavior.

6. **Default Candidate Trial**
   - Test the combined candidate:
     `AISS_TIMELINE_RENDER_BACKEND=metal`,
     `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`,
     on-demand handles/chrome enabled where safe, and render-only drag preview
     enabled.
   - Run focused unit tests, 11-inch simulator UI smoke, 13-inch simulator UI
     smoke, and real iPad interaction proof.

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
