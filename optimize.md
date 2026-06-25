# Taption Performance-Only Optimization Goal

이 문서는 남은 timeline 최적화의 측정 기준과 실행 matrix만 담는다.
UI/UX 수정, 과거 proof, 완료된 패치 설명은 여기에 남기지 않는다.

## Objective

Metal 기본 backend와 01.00.15-style SwiftUI fallback handle/chrome/input
계약에서 Taption iPad timeline의 CPU, frame-drop, packet rebuild, allocation
비용을 낮춘다.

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
  SwiftUI fallback node estimate를 직접 보고해야 하며,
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
   overlay disabled, Metal boundary chrome disabled, and SwiftUI fallback
   handle/chrome present.
3. If boundary drag cancellation, diamond/segment move breaks, or chrome blur
   appears again, stop the performance patch and split a UI/interaction bug.
4. Only run the `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` /
   `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1` comparison as a
   candidate/negative comparison path.

### Completed P0. Trace Foundation, Fresh Baseline, And Evidence Split

Purpose: add the minimum trace/log layer and establish current performance
numbers before behavior-preserving patches.

Status: completed on 2026-06-25 with simulator fallback because the connected
iPad was unavailable. Metrics and caveats live only in `docs/test_result.md`.
The next open target is P1/P4 packet/cache/allocation work.

Required sequence:

1. Confirm the trace events listed in Trace Event Contract are present.
2. Confirm launch/default fields report backend `metal`, input overlay disabled,
   Metal boundary chrome disabled, and SwiftUI fallback handle/chrome present.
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

Required proof:

- `TimelineRenderPacketTests`
- `SubtitleFrameTrackBlockCacheTests`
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

## Closeout Rule

When an item is complete:

- remove it from this file and `implementation_plan.md`
- record concrete metrics in `docs/test_result.md`
- leave only the next open performance target here
