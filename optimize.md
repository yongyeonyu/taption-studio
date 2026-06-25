# Taption Performance-Only Optimization Goal

이 문서는 남은 timeline 최적화의 측정 기준과 실행 matrix만 담는다.
UI/UX 수정, 과거 proof, 완료된 패치 설명은 여기에 남기지 않는다.

## Objective

Metal 기본 backend와 01.00.15-style 2D subtitle renderer fallback 및 SwiftUI
handle/input 계약에서 Taption iPad timeline의 CPU, frame-drop, packet rebuild,
allocation 비용을 낮춘다.

## 2026-06-25 Build 73 Accepted Patch

이번 TestFlight 배치에는 실기 사진/로그 기반 UI 회귀 복구와 저위험 성능 패치를
같이 포함한다.

- Accepted:
  - subtitle segment Canvas fill/stroke pixel alignment
  - subtitle-track playhead tail 1 physical pixel opaque rendering
  - `singleEdgeMove` VAD speech-range snap 후보 차단
  - visible-layout cache result에 `SegmentTimelineRenderBlock` rect 배열 포함
- Expected impact:
  - segment interior/border/tail blur 감소
  - subtitle move 중 VAD boundary snap 튐 제거
  - playhead-only playback tick에서 visible render-block array rebuild 감소
- Proof required after owner install:
  - iCloud log must show build `73`, `movement_vad_snap_disabled=true` for
    `singleEdgeMove` events with `snap_speech_range_count=0`.
  - Playback samples should be compared against build 71/72 CPU p95 and
    command-buffer counters.
  - Owner screenshot should verify segment fill/border/tail are crisp.
- Deferred aggressive candidates:
  - Metal dynamic playhead vertex ring buffer
  - direct CADisplayLink draw coalescing in `TimelineMetalSurfaceView`
  - no raw-pointer vertex writer until a bounded buffer-size proof exists

## 2026-06-25 Post-Build 73 Next Gate

- Fresh 11-inch simulator metric:
  `ios/Reports/Phase8Metrics/2026-06-25T115842Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  - `cpu_p95=68.7`, `rss_p95=450461696`, `frame_drop_count=0`,
    `subtitle_surface_command_buffer_commit_count_max=1728`,
    `subtitle_surface_static_geometry_rebuild_count_max=4`.
  - Comparator against the build 72 accepted 11-inch baseline
    `2026-06-25T101602Z...` failed only on CPU p95 (`64.6 -> 68.7`).
- Fresh 13-inch simulator metric:
  `ios/Reports/Phase8Metrics/2026-06-25T120044Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
  - `cpu_p95=72.1`, `rss_p95=478560256`, `frame_drop_count=0`,
    `subtitle_surface_command_buffer_commit_count_max=1754`,
    `subtitle_surface_static_geometry_rebuild_count_max=4`.
  - Comparator against the shutdown-all 13-inch baseline
    `2026-06-25T075002Z...` failed on CPU/RSS and small Metal counter deltas.
- Decision:
  - Do not stack a new runtime P2/P4 candidate on top of build 73 before fresh
    real-iPad metric/iCloud proof arrives.
  - Keep `TimelineMetalSurfaceView` CADisplayLink/scheduleDraw changes and
    dynamic playhead vertex ring buffer deferred.
  - The next code candidate, once the gate is open, is the smallest safe
    allocation-only patch: vertex array `reserveCapacity` sizing before any raw
    pointer or render-layer split experiment.

최종 상태:

- 같은 workload에서 CPU p95가 Metal fallback default baseline보다 낮다.
- frame drop count와 p95가 baseline보다 나빠지지 않는다.
- static geometry rebuild와 packet generation 빈도가 줄어든다.
- Metal drawable/command buffer churn이 줄어든다.
- memory pressure와 transient allocation이 줄어든다.
- UIKit input overlay + Metal boundary chrome 후보 경로는 기본값으로 승격하지 않는다.

## Non-Negotiables

- 기본 backend: `metal`
- SwiftUI rollback backend: `AISS_TIMELINE_RENDER_BACKEND=swiftui`
- 현재 기본 release path:
  - `TimelineRenderPerformanceTuning.defaultUsesUIKitTimelineInputOverlay == false`
  - `TimelineRenderPerformanceTuning.defaultUsesMetalBoundaryHandleChrome == false`
  - `TimelineRenderPerformanceTuning.usesSubtitleTrack2DRenderer(for: .metal) == true`
  - `TimelineRenderPerformanceTuning.usesMetalSubtitleSegmentPrimitives(for: .metal) == false`
- UIKit overlay + Metal chrome candidate comparison path:
  - `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`
  - `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1`
  - 이유: 성능 수치가 애매하거나 visible timeline 회귀가 재발할 때,
    기본 Metal fallback path와 full Metal chrome/input candidate path를 분리 비교한다.
- 기본 off:
  - `AISS_TIMELINE_ON_DEMAND_HANDLES=0`
  - `AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS=0`
  - `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=0`
- public UI text 변경 금지.
- layout/chrome/gesture/keyboard behavior 변경 금지.
- TestFlight upload, commit, push는 별도 사용자 요청 전까지 금지.

## No-Regression Gates

다음 항목은 수정 대상이 아니라 성능 패치 후 회귀 여부만 확인하는 gate다.

- playhead tail, subtitle chrome, waveform, ruler visibility
- boundary drag, diamond drag, whole-segment move semantics
- keyboard hide completion
- save/ad/project/import/export/VAD/autosave behavior
- SwiftUI rollback launch

이 gate 중 하나라도 깨지면 성능 패치를 되돌리거나 별도 UI/UX bug로 분리한다.

## False-Confidence Gates

성능 수치가 좋아 보여도 아래 조건 중 하나가 약하면 P1/P2/P4 완료 증거로
사용하지 않는다.

- Default diagnostic proof와 metric override proof를 구분한다. 기본 경로 증거는
  backend `metal`, input overlay disabled, Metal boundary chrome disabled,
  subtitle 2D renderer enabled, Metal subtitle primitives disabled, SwiftUI
  handle/input node estimate를 직접 보고해야 하며,
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` 또는
  `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1` 실행은 candidate/comparison
  proof로만 분류한다.
- Simulator drag smoke는 physical multi-touch cancel proof를 대체하지 못한다.
  실기기가 unavailable이면 P0/P1 수치는 simulator fallback으로만 기록하고,
  connected iPad gate는 open으로 남긴다.
- UIKit overlay와 SwiftUI chrome이 겹치는 owner를 건드리면 단순 재생 metric만
  보지 말고 boundary drag, diamond drag, whole-segment move smoke를 같이 확인한다.
- 반복 재생/드래그 테스트가 warm cache만 측정하지 않도록 first render,
  background/foreground, orientation/viewport change trace에서 cold-start hitch가
  새로 생기지 않았는지 확인한다.
- render-only drag preview 또는 deferred model sync owner를 건드리면 FPS 수치와
  별도로 cancel, autosave, undo history, commit ordering trace를 확인한다.

## Metrics To Capture

Playback:

- `render_backend`
- `display_hz`
- `playback_sample_count`
- `frame_drop_p95_ms`
- `frame_drop_count`
- `cpu_p50_percent`
- `cpu_p95_percent`
- `process_rss_p95`

Render:

- packet count per second
- static geometry rebuild count
- visible segment count
- SwiftUI overlay node estimate
- Metal drawable skip count
- command buffer commits per second
- Metal buffer realloc count
- `timeline_metal_frame_trace` count
- `timeline_metal_drawable_skip` count
- `timeline_metal_pipeline_rebuilt` count
- average `cpu_encode_ms`
- `drawable_skipped / draw_requested` ratio
- `primitive_cache_hit / primitive_cache_miss` ratio

Interaction workload:

- touch began to preview metric
- drag changed delta metric
- input event count per second
- `input_subtitle_boundary_handle reset count`
- `timeline_interaction_state_trace` count
- reset count per drag sequence
- preview begin to first render packet delta

Memory:

- transient allocation count if available
- process RSS p95
- memory pressure stage distribution

Keyboard root-cause:

- `keyboard_hide_request_trace` count
- one unique `keyboard_hide_request_id` per explicit hide
- `will_hide -> did_hide` duration
- focus reacquisition count after explicit hide
- text view unregister count during hide
- `policy_preserve` count after explicit hide
- orphan keyboard frame count after explicit hide

## Trace Event Contract

Required additive events:

- `timeline_metal_frame_trace`
- `timeline_metal_drawable_skip`
- `timeline_metal_pipeline_rebuilt`
- `timeline_packet_invalidation_trace`
- `timeline_render_cadence_trace`
- `timeline_ui_state_trace`
- `timeline_interaction_state_trace`
- `keyboard_hide_request_trace`
- `keyboard_focus_lifecycle_trace`
- `keyboard_text_view_lifecycle_trace`
- existing `input_trackpad_control_layout`
- existing `input_subtitle_boundary_handle`

Required shared ids:

- `automation_session_id` for app/input log correlation
- `playback_session_id` for playback samples and Metal frame traces
- `drag_sequence_id` for boundary/diamond/segment drag traces
- `keyboard_hide_request_id` for keyboard hide lifecycle traces

Required schema rule:

- New fields are optional/additive only.
- Existing event names used by UI tests remain available.
- High-frequency traces must support sampling or coalescing.
- Coalescing must record `coalesced_count` and `coalescing_reason`.
- Existing UI tracking events must be correlated, not replaced.

## Work Queue

### Closed Gate. 2026-06-24 23:02 iPad Overlay Cancel And Chrome Blur

This historical blocker is no longer a standing P1/P2 stop condition. Treat it
as a no-regression gate whenever a performance patch touches visible timeline,
input overlay, boundary handle, or segment chrome owners.

Evidence:

- Real-device logs:
  `ios/Reports/Automation/20260624-230616-ipad-real-2302-ui-cause-check-latest.jsonl`
  and
  `ios/Reports/Automation/20260624-230616-ipad-real-2302-ui-cause-check-input.jsonl`.
- Installed app session: `354AD1BB-6774-4538-815F-A1CFE50F1E56`,
  backend `metal`, build `65`.
- The installed app does not include the new trace foundation yet; required
  events such as `timeline_metal_frame_trace`, `timeline_ui_state_trace`, and
  `keyboard_hide_request_trace` are absent.
- Existing evidence still shows interaction churn:
  `timeline_input_overlay_sample=101`, boundary overlay
  `began=12`, `moved=10`, `cancelled=12`, and app-side boundary drag started
  10 times with 10 `subtitle_boundary_drag_session_cancelled` results.
- Playback metric for the same session reports CPU p95 `101.1%`, CPU p50
  `51.4%`, backend counts `metal: 115`, and frame-drop count `0`.

Current gate:

1. Do not use build `65` logs as proof of current behavior.
2. Fresh baseline must report the current defaults: backend `metal`, input
   overlay disabled, Metal boundary chrome disabled, subtitle 2D renderer
   enabled, Metal subtitle primitives disabled, and SwiftUI handle/input
   fallback present.
3. If boundary drag cancellation, diamond/segment move breaks, or chrome blur
   appears again, stop the performance patch and split a UI/interaction bug.
4. Only run the `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` /
   `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1` comparison as a
   candidate/negative comparison path.

### Completed P0. Trace Foundation, Fresh Baseline, And Evidence Split

Purpose: add the minimum trace/log layer and establish current performance
numbers before behavior-preserving patches.

Status: refreshed on 2026-06-25 for build `01.00.17 (70)` with simulator
fallback because the connected iPad was unavailable. Metrics and caveats live
only in `docs/test_result.md`. The next open target is P1/P4
packet/cache/allocation work.

Required sequence:

1. Confirm the trace events listed in Trace Event Contract are present.
2. Confirm launch/default fields report backend `metal`, input overlay disabled,
   Metal boundary chrome disabled, subtitle 2D renderer enabled, Metal subtitle
   primitives disabled, and SwiftUI handle/input fallback present.
3. Check latest iCloud log path.
4. If connected iPad is unlocked, install/launch and collect fresh app/input logs.
5. If iPad is locked/offline, run 11-inch and 13-inch simulator metric tests.
6. Collect UIKit-input/Metal-chrome candidate comparison only when the default
   fallback path is slower, ambiguous, or visibly regressed.
7. Record only metrics and caveats in `docs/test_result.md`.

Do not change behavior in P0. Trace/log emission must be the only app-code
change.

Can apply together:

- parser/report updates for the newly present trace events
- fresh Metal baseline collection
- SwiftUI rollback comparison only when the Metal baseline is slower or unclear

The additive foundation events are already present. Do not re-add them before
baseline work. Keep keyboard hide analysis separate from gesture/cadence tuning.

### Closed Gate. 2026-06-25 iCloud Focus And Move-Guide Regression

This was split from performance work. It is not a P1/P2 optimization candidate,
but it is a no-regression gate for future timeline/drag performance patches.

Evidence:

- Latest iCloud log:
  `~/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260625-142304.txt`.
- Edit-mode playback cleared subtitle-editor follow state while an editing target
  was still active: `subtitle_editor_scroll_follow_source=none`,
  `timeline_navigation_focus_frame=-1`, and focus-transfer cancellations followed.
- Rightward `singleEdgeMove` used inconsistent frame spaces:
  `beginBoundaryDrag` route/context logged `videoState.totalFrames=5374`, while
  update/preview logged subtitle timeline `total_frames=35947`.

Current gate:

1. Playback start must preserve the active edit target's focus frame instead of
   clearing it while timeline/editor text editing is active.
2. Edit-mode playback may preserve the text input owner, but the subtitle widget
   visible target must follow the current playback selection at the bottom.
3. Boundary whole-move preview/guide rendering must use the moved preview
   boundary and a drag context created with the same track `totalFrames` used by
   update/finish.
4. Any future patch touching `SubtitleFrameTrackView`,
   `SubtitleFrameTrackGestureManager+Drag`, or subtitle editor scroll-follow
   policy must rerun the focused gesture/focus policy tests before metric claims.

Verification:

- `TaptionTests/SubtitleFrameTrackGestureManagerTests`
- `TaptionTests/SubtitleTrackSnapGuideFramePolicyTests`
- `TaptionTests/SubtitleEditorScrollFollowPolicyTests`
  passed together in `/tmp/taption-logfix-focused-unit-current-11.xcresult`
  on the 2026-06-25 current dirty tree.
- 11-inch default-path UI smoke:
  `TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome`
  and `TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`
  passed in `/tmp/taption-logfix-default-ui-current-11.xcresult`.
- Latest rerun also passed `git diff --check`,
  `python3 ios/Scripts/test_compare_phase8_metrics.py`, and a generic iOS build.
- UIKit input overlay + Metal boundary chrome candidate repeated boundary/segment
  move smoke failed with `0/20` terminal overlay samples; keep that path as a
  negative/candidate comparison, not the default proof path.
- `git diff --check`
- generic iOS build

### P1. Packet Invalidation And Cache Lifetime

Purpose: reduce repeated packet/static geometry work without visible changes.

Allowed work:

- cache key/fingerprint tightening
- packet primitive reuse
- static geometry rebuild skip
- visible-range unchanged fast path
- playhead-only update fast path

Can apply together:

- P4 allocation reuse for the same packet/cache owner
- `timeline_packet_invalidation_trace`

Progress:

- 2026-06-25: applied a narrow P1/P4 micro-optimization that reuses sorted UUID
  set signatures inside `TimelineRenderPacketSegmentPrimitiveCache`. This does
  not close visible-range fast-path work.
- 2026-06-25: applied `TimelineRenderPacket.staticGeometryFingerprint` and
  O(1) `TimelineMetalSurfaceView.StaticGeometrySignature` comparison. Build 68
  proof and metrics are recorded in `docs/test_result.md`.
Rejected candidate:

- 2026-06-25: `TimelineRenderPacketSegmentPrimitiveCache` UUID signature
  comparator raw-byte candidate was tried, focused unit passed, then reverted
  and recorded in `docs/test_result.md` because build 70 11-inch playback CPU
  p95 regressed from `58.7` to `62.8`. Do not retry comparator-only allocation
  work without Instruments allocation proof.
- 2026-06-25: `TimelineRenderPacketSegmentPrimitiveCache` block signature
  hit shortcut was tried, measured, reverted, and recorded in
  `docs/test_result.md` because build 70 11-inch/13-inch playback CPU p95
  regressed from `58.7/58.7` to `62.9/67.1`. Do not retry visible/hit-target
  derived-array caching without a stricter invalidation proof and physical
  interaction smoke.

Required proof:

- `TimelineRenderPacketTests`
- `SubtitleFrameTrackBlockCacheTests`
- 2026-06-25 current dirty-tree source proof:
  `/tmp/taption-p1p4-core-current-rerun-11.xcresult` (passed, includes
  `TimelineRenderPerformanceTuningTests`)
- 11-inch playback metric
- 13-inch playback metric
- no-regression smoke only if touched owner feeds visible timeline output

### P2. Metal Drawable And Cadence Cost

Purpose: reduce draw/commit work when packet state has not changed.

Allowed work:

- skip drawable acquisition for identical render signatures
- reuse Metal buffers and capacity
- reduce command-buffer commits for unchanged frames
- coalesce internal draw requests without changing visible timeline timing

Can apply together:

- `timeline_metal_frame_trace`
- `timeline_metal_drawable_skip`
- `timeline_metal_pipeline_rebuilt`
- `timeline_render_cadence_trace`
- render-buffer allocation metrics

Required proof:

- focused `TimelineRenderPacketTests` or new render-buffer unit coverage
- 11-inch playback metric
- 13-inch playback metric
- real-device metric if iPad is unlocked

Rejected candidate:

- 2026-06-25: rendered-output signature based drawable/command-buffer skip was
  tried, measured, reverted, and recorded in `docs/test_result.md` because the
  13-inch no-regression gate failed.
- 2026-06-25: displayScale lookup caching in `TimelineMetalSurfaceView` was
  tried, measured, reverted, and recorded in `docs/test_result.md` because
  CPU p95 did not give a clean no-regression/win signal.
- 2026-06-25: `scheduleDraw` generation-token/immediate draw coalescing was
  tried, measured, reverted, and recorded in `docs/test_result.md` because
  same-session 11-inch/13-inch CPU p95 regressed from `58.7/58.9` to
  `62.0/64.9`.
- 2026-06-25: committed static-only surface drawable skip was tried, measured,
  reverted, and recorded in `docs/test_result.md` because 11-inch
  diagnostics-enabled CPU/RSS regressed (`65.5` -> `69.3`,
  `514244608` -> `517013504`) while drawable skip count stayed `0`.
- 2026-06-25: playhead shader/uniform dynamic-vertex replacement is deferred
  before implementation. Jammini review
  `.agents/sentinel/handoffs/review_timeline_metal_playhead_dynamic_vertex_20260625.md`
  found that the candidate must first prove shader-side pixel alignment parity,
  `usesSwiftUISegmentPlayheadTailOverlay` ownership switching, and Instruments
  Metal API call overhead. Do not replace the current small dynamic playhead
  `memcpy` path without those proofs.

### P3. Diagnostics And Logging Cost

Purpose: keep evidence useful while reducing repeated steady-state logging cost.

Allowed work:

- sampling debug-only events
- coalescing identical reset/preview/performance events
- lazy payload construction
- aggregate metric emission

Can apply together:

- parser/report update
- high-frequency trace sampling controls

Required proof:

- automation log still contains required app/input/performance events
- focused diagnostics tests if schema owner changes
- playback metric no-regression

Rejected candidate:

- 2026-06-25: `TimelineRenderDiagnosticsView` geometry-only throttle was tried,
  measured, reverted, and recorded in `docs/test_result.md` because playback
  metric no-regression evidence was not strong enough.
- 2026-06-25: `AutomationLogger` batch append for diagnostics view events was
  tried, measured, reverted, and recorded in `docs/test_result.md` because
  same-session 11-inch/13-inch CPU p95 regressed from `58.7/58.9` to
  `61.2/67.6`.
- 2026-06-25: `AutomationLogger.timestampString(from:)` per-thread
  ISO8601 formatter cache was tried, measured, reverted, and recorded in
  `docs/test_result.md` because build 70 11-inch playback CPU p95 regressed
  from `58.7` to `65.7`. Do not retry this without Instruments evidence that
  formatter allocation is actually a measured bottleneck.
- 2026-06-25: `TimelineRenderDiagnosticsView` single-pass segment/target count
  helper was tried, measured, reverted, and recorded in `docs/test_result.md`
  because 11-inch diagnostics-enabled CPU p95 regressed from `65.5` to `68.1`
  and diagnostic/Metal counters also increased. Do not retry this without
  Instruments evidence that diagnostic count filtering is a measured bottleneck.

### P4. Allocation And Memory Churn

Purpose: reduce allocation pressure during playback and drag workloads.

Allowed work:

- reusable arrays/buffers
- preallocated primitive storage
- cache eviction tuning
- temporary object removal

Can apply together:

- P1 packet/cache owner work
- P2 Metal buffer capacity reuse when the owner is `TimelineMetalSurfaceView`

Required proof:

- focused unit tests for changed cache owner
- memory/RSS metric comparison
- playback metric no-regression

## App Behavior Trace Matrix

Launch:

- Required events: `app_launched`, `timeline_ui_state_trace`
- Required fields: backend, input overlay flag, boundary chrome flag, trace flags,
  persisted override state

Media/project load:

- Required events: `timeline_render_packet_sample`,
  `timeline_packet_invalidation_trace`
- Required fields: visible segment count, render fingerprint, timeline duration,
  project/session id

Playback:

- Required events: `playback_performance_sample`,
  `timeline_metal_frame_trace`, `timeline_render_cadence_trace`
- Required fields: playback session id, current frame, display hz, fps cap,
  packet changed, draw requested, draw committed, drawable skipped

Boundary/diamond/segment drag:

- Required events: `input_subtitle_boundary_handle`,
  `timeline_interaction_state_trace`, `timeline_packet_invalidation_trace`
- Required fields: drag sequence id, segment id, edge, phase, reset count,
  preview active, packet invalidation reason

Keyboard hide:

- Required events: `input_editor_trace`, `input_text_navigation_lifecycle`,
  `keyboard_hide_request_trace`, `keyboard_focus_lifecycle_trace`,
  `keyboard_text_view_lifecycle_trace`
- Required fields: keyboard hide request id, source, phase, active/focused
  text input ids, pending explicit hide, first responder state, decision reason

Background/foreground:

- Required events: `timeline_ui_state_trace`, `timeline_render_cadence_trace`
- Required fields: old/new automation session, backend, render signature,
  resumed playback state
- Extra gate: command buffer commit or diagnostics flush must not block the main
  thread during background/foreground transition.

Zoom and multi-touch:

- Required events: `input_trackpad_control_layout`,
  `timeline_interaction_state_trace`, `timeline_ui_state_trace`
- Required fields: zoom scale, viewport offset, interaction lock state,
  coalesced count, routed target type

## Simulation Validation Matrix

Playback metrics:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal' \
  -quiet

cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal' \
  -quiet
```

No-regression smoke, only when a changed owner feeds visible timeline output:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome' \
  '-only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible()' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke' \
  -quiet
```

Trace contract smoke:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke' \
  '-only-testing:TaptionUITests/TaptionUITests/testTimelineEditModeLandscapeKeyboardHideDismissesEditMode' \
  -quiet
```

## Real Device Validation Matrix

Find latest iCloud log:

```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
```

Install:

```bash
cd ios && Scripts/list_test_devices.sh
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

Collect Metal default log:

```bash
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-metal-performance-only Scripts/collect_device_automation_log.sh
```

Collect SwiftUI rollback comparison only when needed:

```bash
cd ios && AISS_TIMELINE_RENDER_BACKEND=swiftui \
  DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E \
  DEVICE_LABEL=ipad-swiftui-performance-rollback \
  Scripts/collect_device_automation_log.sh
```

## Halt And Rollback Rules

Stop performance work and split a separate UI/UX issue when:

- a patch needs layout/chrome/gesture/keyboard behavior changes to pass
- no-regression smoke shows visible timeline behavior changed
- save/ad/project/import/export/VAD/autosave behavior regresses
- SwiftUI rollback no longer launches
- trace/log additions require changing visible app behavior
- keyboard lifecycle trace is bundled with gesture/cadence tuning
- background/foreground trace shows command buffer or diagnostics flush blocking
  the main thread

Rollback performance patch when:

- CPU p95 or frame-drop p95 regresses without a measured tradeoff
- memory pressure worsens
- drawable skip/packet rebuild metrics do not improve and code complexity grows
- trace overhead makes baseline metrics worse before any optimization patch

Phase8 simulator candidates must be compared with
`ios/Scripts/compare_phase8_metrics.py` before adoption. The helper is a gate,
not proof of user-visible improvement; passing it only means the candidate did
not regress the selected baseline metrics it checks.

Current Phase8 JSON writer now includes P2/P4 render counters:
`timeline_render_packet_sample_count`,
`timeline_packet_invalidation_trace_count`,
`timeline_render_cadence_trace_count`, `timeline_metal_frame_trace_count`,
`timeline_metal_drawable_skip_trace_count`,
`metal_command_buffer_commit_count_max`,
`metal_static_geometry_rebuild_count_max`, `metal_buffer_realloc_count_max`,
`subtitle_surface_timeline_metal_frame_trace_count`,
`subtitle_surface_command_buffer_commit_count_max`,
`subtitle_surface_static_geometry_rebuild_count_max`, and
`subtitle_surface_buffer_realloc_count_max`.
The comparator treats these as optional for older files and active for refreshed
baselines that contain the keys. Drawable-skip counters are checked as
greater-or-equal; command commit, packet/cadence trace, static rebuild, and
buffer realloc counters are checked as less-or-equal with small key-specific
metric-window jitter tolerance. The tolerance is `+1` for sample/cadence trace
counts, `+10` for global Metal frame/commit/static max counters, `+1` for
subtitle-surface static rebuild max, and `0` for buffer realloc counters.
Tolerated counter increases emit `WARN tolerated_regression` and JSON
`warnings`; treat them as warning-included passes, not clean counter
no-regression proof.
Prefer the `subtitle_surface_*` fields when judging subtitle-track renderer
work; the global Metal counters can also include ruler/empty surfaces.

Current diagnostics-enabled simulator baselines:

- 11-inch: `2026-06-25T061141Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  with `cpu_p95=65.5`, `frame_drop_count=0`,
  `metal_command_buffer_commit_count_max=1751`,
  `metal_static_geometry_rebuild_count_max=1751`,
  `metal_buffer_realloc_count_max=1`.
- 13-inch: `2026-06-25T061359Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
  with `cpu_p95=59.3`, `frame_drop_count=0`,
  `metal_command_buffer_commit_count_max=1756`,
  `metal_static_geometry_rebuild_count_max=1756`,
  `metal_buffer_realloc_count_max=1`.

Subtitle-surface split field proof:

- 11-inch: `2026-06-25T063114Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  emits the new subtitle-surface keys with
  `subtitle_surface_timeline_metal_frame_trace_count=62`,
  `subtitle_surface_command_buffer_commit_count_max=1731`,
  `subtitle_surface_static_geometry_rebuild_count_max=4`, and
  `subtitle_surface_buffer_realloc_count_max=1`.
- Do not accept this run as a no-regression performance baseline because its
  `cpu_p95=75.3` is noisy/regressed. Use it only as proof that the field split
  works.
- The current P2/P4 hypothesis is that command-buffer/draw cadence remains the
  open cost center; visible subtitle-surface static geometry rebuild is not the
  first target unless the `subtitle_surface_*` counters regress in future
  candidate runs.
- 2026-06-25 dirty-tree check: 11-inch passed against the diagnostics-enabled
  baseline after jitter tolerance, and the old rejected P3 diagnostics-count
  candidate still failed. 13-inch failed twice on CPU/RSS or Metal counter max,
  so do not stack a new runtime P2/P4 candidate until that simulator gate is
  separated from noise or fresh real-iPad metric proof is available.
- 2026-06-25 isolation check: detached clean-`HEAD` runtime also failed the
  13-inch CPU/RSS gate in the same session, and clean runtime with only the
  current metric harness patch showed lower Metal counters but worse CPU p95.
  Treat the current 13-inch failure as unproven simulator/session noise rather
  than a dirty runtime regression. New runtime candidates still stay on hold
  until real-iPad metric proof or a fresh cooled simulator baseline is available.
- 2026-06-25 later rerun: current dirty-tree 11-inch and 13-inch metric tests
  both completed, but both failed only `cpu_p95` against diagnostics-enabled
  baselines. RSS improved, frame drops stayed `0`, and packet/Metal counters
  stayed within tolerance. This keeps the same hold decision: do not evaluate a
  new runtime optimization candidate until the simulator CPU gate is stable or
  real-iPad metric proof is available.
- 2026-06-25 shutdown-all rerun: 11-inch and 13-inch both repeated CPU-only
  failures while RSS/frame-drop/counter gates stayed healthy or improved. Do not
  keep looping same-session simulator reruns; next valid performance gate is
  fresh real-iPad proof or a fresh-session simulator baseline.
- 2026-06-25 Jammini next-candidate audit
  `.agents/sentinel/handoffs/review_timeline_metal_next_p2_p4_candidates_20260625.md`
  suggested static vertex append pointer writes and viewport-independent layer
  cache separation. Dex decision: defer both. Pointer writes need Instruments
  proof that static vertex construction is still a meaningful cost center;
  layer separation is a wider render-ownership change and must wait until the
  current 13-inch metric gate is stable again.
- 2026-06-25 visible-layout cache follow-up: after a cooled 11-inch pre-cache
  rerun still failed (`cpu_p95=69.7`), `SubtitleFrameTrackVisibleLayoutCache`
  was added with a key that excludes playhead-only position fields and includes
  viewport/content geometry, preview ranges, pinned IDs, and attached diamond
  handles. Focused cache policy tests passed, generic iOS build passed, and
  final 11-inch Metal playback metric
  `2026-06-25T101602Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  passed the diagnostics baseline comparator (`cpu_p95 65.5 -> 64.6`,
  RSS `514244608 -> 501350400`, Metal commit/static max `1751 -> 1743`,
  frame drops `0`).

## Closeout Rule

When an item is complete:

- remove it from this file and `implementation_plan.md`
- record concrete metrics in `docs/test_result.md`
- leave only the next open performance target here
