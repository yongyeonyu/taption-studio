# Taption Performance-Only Implementation Plan

이 문서는 `optimize.md`와 함께 남은 Metal/timeline 작업을 **UI/UX 변경 없이
성능만 개선**하도록 실행 순서를 고정한다. 완료된 과거 작업 로그는 여기에
남기지 않고 `docs/test_result.md`에만 기록한다.

## Goal

Metal 기본 backend를 유지하면서 iPad timeline의 재생, 드래그, 렌더 갱신
비용을 줄인다.

범위:

- 기본 backend는 `metal`.
- SwiftUI rollback은 `AISS_TIMELINE_RENDER_BACKEND=swiftui`로 유지한다.
- UIKit input overlay와 Metal boundary chrome은 현재 UI blocker 때문에 기본 off다.
  Metal backend는 유지하되, boundary length/diamond/segment move owner는
  `01.00.16` release path와 같은 SwiftUI handle fallback을 기본으로 쓴다.
- on-demand chrome, render-only drag preview는 별도 측정 전까지 기본 off다.
- 앱에 보이는 UI/UX는 바꾸지 않는다.
- commit, push, archive, TestFlight upload는 사용자가 다시 명시 요청할
  때만 한다.

## Hard Guardrails

성능 목표에서 금지되는 변경:

- public UI text 변경
- layout, padding, frame, chrome style, color, opacity, line width 변경
- touch hit area, gesture threshold, drag semantics 변경
- keyboard hide/focus/navigation behavior 변경
- save, ad, project, import, export, VAD, autosave behavior 변경

검증 중 UI/UX 문제가 발견되면 이 목표에서 고치지 않는다. `docs/test_result.md`
에 별도 UI/UX follow-up으로 기록하고, 성능 패치는 중단하거나 되돌린다.

## Active UI/Interaction Defect Plan: 2026-06-24 23:02 iPad

이 섹션은 위 performance-only guardrail의 일반 실행 대상이 아니라, 현재
사용자 재현 artifact로 확인된 UI/interaction blocker를 먼저 닫기 위한 선행
예외 계획이다. 이 blocker가 닫히기 전에는 P1 이후 성능 최적화로 넘어가지
않는다.

사용자 스크린샷 `IMG_0023.PNG`과 새 실기 로그
`ios/Reports/Automation/20260624-230616-ipad-real-2302-ui-cause-check-latest.jsonl`
및 `ios/Reports/Automation/20260624-230616-ipad-real-2302-ui-cause-check-input.jsonl`
기준으로 별도 UI/interaction 결함을 분리한다.

확인된 사실:

- 이 artifact 당시 iPad 앱은 pre-release `01.00.15 (65)` /
  `timeline_render_backend=metal`로 실행 중이었다. 현재 릴리즈 기준은
  `01.00.16 (66)`이다.
- 세션 `354AD1BB-6774-4538-815F-A1CFE50F1E56`은
  `2026-06-24T14:01:54Z` 시작, 로그 파일은 23:03 KST에 수정되어
  23:02 스크린샷과 시간상 맞다.
- 23:24 KST 기준 현재 trace-enabled 로컬 빌드를 iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`에 설치/실행했다.
  freshness check는 세션 `4B148521-C98C-4AFE-8535-ED34AC64B0DB`,
  `app_launched=2026-06-24T14:23:58Z`, age 25s로 통과했다.
  설치 확인 로그:
  `ios/Reports/Automation/20260624-232419-ipad-real-trace-install-check-latest.jsonl`.
- 새 설치본에서 `timeline_ui_integrity_trace` 4건이 실기 로그에 찍히는 것을
  확인했다. launch 직후 로그라 boundary drag 재현 이벤트는 아직 없다.
- 기존 로그만으로도 `timeline_input_overlay_sample=101`이고,
  boundary handle capture는 `began=12`, `moved=10`, `cancelled=12`다.
- app-side boundary drag는 10회 모두
  `subtitle_boundary_drag_started -> preview_updated -> session_cancelled -> preview_cleared`
  로 끝났고 finish/commit 증거가 없다.
- playback은 `metal`인데 CPU p95가 `101.1%`이고 frame-drop count는 0이다.
  현재 병목은 GPU frame drop보다 boundary/input overlay와 preview churn 쪽으로 본다.

수정 계획:

1. 다음 실행 시작점은 현재 iPad에 설치된 trace-enabled 빌드로 같은 23:02
   boundary/segment move 시나리오를 재현하는 것이다. 새 로그에서 아래 event를
   우선 확인한다.
   - `timeline_metal_frame_trace`
   - `timeline_metal_drawable_skip`
   - `timeline_ui_state_trace`
   - `timeline_interaction_state_trace`
   - `timeline_packet_invalidation_trace`
   - `timeline_ui_integrity_trace`
   - `timeline_input_overlay_touch_cancelled`
   - `timeline_input_overlay_packet_changed_during_touch`
   - `timeline_input_overlay_boundary_move_trace`
   - `timeline_input_overlay_boundary_cancel_promoted_to_end`
   - `timeline_input_overlay_boundary_move_mode_cancelled`
2. `TimelineInputOverlayView`에서 boundary touch cancel 원인을 계측한다.
   - `touchesCancelled`, `didMoveToWindow`, `dismantleUIView`,
     `packet didSet`, active target 변경 시점에 `cancel_reason`,
     `active_boundary_key`, `old/new packet signature`, `bounds`, `coordinate_space`
     를 남긴다.
   - 현재 구현은 `touch_sequence_id`, `active_captured_target_key`,
     `active_boundary_target_key`, `active_touch_packet_signature`,
     `current_packet_signature`, `move_mode_blocked_reason`을 함께 남긴다.
3. active boundary drag 중에는 hit target snapshot을 freeze한다.
   - `activeCapturedBoundaryTarget`이 존재하면 packet 업데이트 후에도 같은
     `segmentID/edge/kind/originX`를 유지한다.
   - preview guide 렌더링 때문에 overlay view identity나 bounds가 바뀌지 않게
     `inputOverlayPreview`와 `TimelineInputOverlayView`의 routing packet 의존을 분리한다.
   - 현재 구현은 UIKit cancel이 들어와도 이미 `.moved`까지 진행된 boundary
     touch는 synthetic `.ended`로 승격해 preview clear 전에 finish/commit 경로로
     보낸다. 승격 여부는 `timeline_input_overlay_boundary_cancel_promoted_to_end`로
     확인한다.
4. preview clear를 같은 transaction에서 닫는다.
   - cancel/ended 시 `onPreviewChanged(nil)` 뒤 render packet에 stale
     `inputCoalescedPreviewGuide`, dashed/move preview stroke가 남지 않는지
     `timeline_ui_state_trace`의 `dashed_segment_count`,
     `boundary_adjusted_segment_count`, `underfilled_segment_count`로 확인한다.
   - 추가로 `timeline_ui_integrity_trace`의 `abnormal_reasons`에서
     `boundary_adjusted_without_active_touch`, `dashed_boundary_adjusted_mismatch`,
     `playhead_tail_zero_height`, `boundary_targets_missing`을 확인한다.
5. visual chrome blur는 boundary cancel fix 후 다시 판정한다.
   - cancel churn이 사라졌는데도 흐릿하면 Metal primitive pixel alignment와
     SwiftUI fallback chrome overlay 중복을 별도 시각 결함으로 분리한다.
6. 검증 순서:
   - 완료: `git diff --check`
   - 완료: generic iOS build
   - 완료: 11-inch focused `TimelineRenderPacketTests`
   - 완료: connected iPad install/launch
   - 완료: connected iPad launch 로그에서 `timeline_ui_integrity_trace` 수집
   - 남음: 같은 boundary drag, diamond drag, segment move, keyboard hide 시나리오를
     iPad에서 재현하고 새 trace event로 cancel/packet/move 원인을 확정한다.
   - 남음: 필요 시 11-inch/13-inch UI smoke로 같은 동작을 보조 확인한다.
   - 성공 기준: boundary drag `cancelled` 비율이 사라지거나 명확한 user-cancel로만
     남고, finish/commit 이벤트가 기록되며, CPU p95가 기존 `101.1%`보다 낮아진다.

## Start Protocol

항상 먼저 실행한다.

```bash
git status --short --branch
ios/Scripts/jammini_watchdog.sh --status
```

그 다음 현재 성능 기본값을 확인한다.

```bash
rg -n "defaultTimelineRenderBackend|defaultUsesUIKitTimelineInputOverlay|defaultUsesMetalBoundaryHandleChrome|AISS_TIMELINE_RENDER_BACKEND" ios/Taption ios/TaptionTests ios/TaptionUITests
```

Dirty worktree가 있으면 되돌리지 말고, 현재 변경이 performance-only 목표와
관련 있는지 먼저 분류한다.

## Operating Assumptions

- `TimelineRenderPerformanceTuning.defaultTimelineRenderBackend == .metal`
- `AISS_TIMELINE_RENDER_BACKEND=swiftui` rollback이 계속 가능해야 한다.
- `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=0`
- `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=0`
- `AISS_TIMELINE_ON_DEMAND_HANDLES=0`
- `AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS=0`
- `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=0`

## Trace And Log Plan

목표: 성능 최적화, UI tracking, keyboard hide 근본 원인 분석에 필요한
trace/log를 먼저 추가한다. 이 단계는 관측성 작업이며 앱 동작을 바꾸면 안 된다.

공통 규칙:

- trace/log는 internal/debug 경로 또는 기존 automation log 경로에만 추가한다.
- 사용자에게 보이는 UI, 문구, 타이밍, 제스처 판정은 변경하지 않는다.
- event schema를 제거하지 않고, 새 field는 optional/additive로 추가한다.
- 반복 이벤트는 `sequence_id`, `session_id`, `reason`, `phase`를 포함해
  같은 사용자 동작 안에서 연결 가능하게 만든다.
- high-frequency event는 sampling/coalescing 가능해야 하며, 해당 설정값도
  로그에 남긴다.

### Metal Optimization Trace

우선 owner:

- `ios/Taption/UI/Release/TimelineMetalSurfaceView.swift`
- `ios/Taption/UI/Release/TimelineRenderPacket.swift`
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
- `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift`
- `ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift`

추가할 event 후보:

- `timeline_metal_frame_trace`
  - fields: `render_signature`, `packet_id`, `drawable_skipped`,
    `command_buffer_committed`, `static_vertex_count`, `dynamic_vertex_count`,
    `buffer_realloc_count`, `cpu_encode_ms`, `gpu_present_scheduled`,
    `display_hz`, `fps_cap`, `reason`
- `timeline_metal_drawable_skip`
  - fields: `render_signature`, `skip_reason`, `unchanged_packet`,
    `unchanged_static_geometry`, `pending_playhead_update`,
    `drawable_request_count`, `drawable_skip_count`
- `timeline_metal_pipeline_rebuilt`
  - fields: `rebuild_reason`, `old_static_signature`, `new_static_signature`,
    `old_buffer_capacity`, `new_buffer_capacity`, `vertex_count`,
    `pipeline_state_reused`
- `timeline_packet_invalidation_trace`
  - fields: `old_fingerprint`, `new_fingerprint`, `invalidation_reason`,
    `visible_range_hash`, `segment_count`, `static_geometry_rebuilt`,
    `primitive_cache_hit`, `primitive_cache_miss`
- `timeline_render_cadence_trace`
  - fields: `source_tick`, `coalesced`, `playhead_only_update`,
    `viewport_changed`, `packet_changed`, `draw_requested`, `draw_committed`

### UI Tracking Trace

목표: UI를 수정하지 않고 성능 패치 전후의 visible state와 interaction state가
동일한지 추적한다.

우선 owner:

- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `ios/Taption/UI/Release/EditorCanvasView.swift`
- `ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift`

추가할 event 후보:

- `timeline_ui_state_trace`
  - fields: `screen_mode`, `editor_mode_kind`, `selected_segment_id`,
    `editing_session_target_id`, `active_subtitle_id`, `viewport_offset_x`,
    `zoom_scale`, `playhead_frame`, `visible_segment_count`,
    `swiftui_overlay_node_estimate`, `uses_uikit_input_overlay`,
    `uses_metal_boundary_chrome`
- `timeline_interaction_state_trace`
  - fields: `interaction_kind`, `phase`, `segment_id`, `edge`,
    `drag_sequence_id`, `touch_sequence_id`, `preview_active`,
    `input_event_count`, `reset_count_since_begin`
- existing `input_trackpad_control_layout`
  - preserve and correlate with `timeline_ui_state_trace` when viewport, zoom,
    or control column geometry changes.
- existing `input_subtitle_boundary_handle`
  - preserve and correlate with `timeline_interaction_state_trace` for
    `begin`, `update`, `release`, and `reset` phases.

### Keyboard Hide Root-Cause Trace

목표: keyboard hide가 한 번에 닫히지 않거나 다시 올라오는 원인을 `willHide`,
`didHide`, focus reacquisition, text view lifecycle까지 한 request id로 묶는다.

우선 owner:

- `ios/Taption/UI/Release/EditorCanvasView.swift`
- `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
- `ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift`
- `ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift`

추가할 event 후보:

- `keyboard_hide_request_trace`
  - fields: `keyboard_hide_request_id`, `source`, `phase`,
    `active_text_input_segment_id`, `focused_text_input_segment_id`,
    `editing_session_target_id`, `selected_subtitle_id`,
    `has_pending_explicit_keyboard_hide`, `keyboard_visible`,
    `keyboard_height`, `active_text_view_is_first_responder`,
    `retention_text_field_is_first_responder`
- `keyboard_focus_lifecycle_trace`
  - fields: `keyboard_hide_request_id`, `phase`, `focus_action`,
    `focus_acquisition_pending`, `blocking_focus_acquisition_for_keyboard_hide`,
    `settled_focus_segment_for_keyboard_hide`, `pending_transfer_id`,
    `queued_vertical_target_id`, `decision_reason`
- `keyboard_text_view_lifecycle_trace`
  - fields: `keyboard_hide_request_id`, `phase`, `text_view_segment_id`,
    `is_first_responder`, `window_attached`, `registration_kind`,
    `unregister_context`, `is_stale_registration`

## App Operation Plan

다음 앱 동작 흐름에서 trace/log가 끊기지 않아야 한다.

1. Launch
   - `app_launched`에서 backend, input overlay, boundary chrome, diagnostics
     flag, persisted override 상태를 기록한다.
2. Media/project load
   - 영상/자막 로드 후 첫 `timeline_render_packet_sample`과
     `timeline_ui_state_trace`가 같은 session id를 가져야 한다.
3. Playback start/interval/stop
   - `playback_performance_sample`, `timeline_metal_frame_trace`,
     `timeline_render_cadence_trace`를 같은 playback session으로 묶는다.
4. Boundary/diamond/segment drag
   - `timeline_interaction_state_trace`와 기존
     `input_subtitle_boundary_handle`가 같은 drag sequence를 공유한다.
5. Keyboard hide
   - `keyboard_hide_request_trace`, `keyboard_focus_lifecycle_trace`,
     `keyboard_text_view_lifecycle_trace`, 기존 `input_editor_trace`가 같은
     `keyboard_hide_request_id`를 공유한다.
6. Background/foreground
   - resume 후 render/backend/session id가 이어지는지 또는 새로 시작되는지
     명시적으로 기록한다.
   - Metal command buffer가 background 전환 중 main thread를 막지 않는지
     `timeline_metal_frame_trace`와 `timeline_metal_drawable_skip`으로 확인한다.
7. Diagnostics export
   - app automation log와 interaction log가 같은 session id와 trace window를
     포함하는지 확인한다.

## Simultaneous Application Groups

같은 배치에서 적용 가능한 항목:

- Group A1: Metal trace + passive UI tracking trace
  - 이유: additive logging/schema 작업이며 동작 변경이 없다.
  - 같이 수정 가능한 파일: `InteractionDiagnosticsLogger.swift`,
    `TimelineRenderPerformanceTuning.swift`, 각 owner의 log emission 지점.
- Group A2: keyboard hide root-cause trace
  - 이유: additive logging은 가능하지만 focus lifecycle owner와 SwiftUI view
    rebuild 순서를 추적하므로 별도 focused gate로 닫는다.
  - 같이 적용 가능: P0 trace foundation, parser/report update.
  - 같이 적용 금지: gesture/cadence tuning, keyboard behavior 변경.
- Group B: P0 baseline collection + trace parser/report update
  - 이유: 코드 동작 변경 없이 측정/보고 경로만 정리한다.
- Group C: P1 packet cache optimization + P4 allocation reuse
  - 이유: 같은 packet/cache owner를 만지며 UI 결과를 바꾸지 않는 내부 비용
    절감이다.
- Group D: P2 drawable cadence + Metal frame trace
  - 이유: cadence 최적화는 trace가 있어야 검증 가능하다.
- Group E: P3 diagnostics cost + repeated event coalescing
  - 이유: 로그량 감소와 schema 보존 검증을 같은 테스트로 닫을 수 있다.

동시에 적용하면 안 되는 항목:

- trace/log 추가와 UI/UX 수정
- keyboard hide root-cause trace와 keyboard behavior 변경
- keyboard hide root-cause trace와 gesture/cadence tuning
- Metal cadence 변경과 playback time mapping 변경
- diagnostics coalescing과 event schema 삭제

## Execution Order

### P0. Trace Foundation And Fresh Performance Baseline

목표: UI/UX 수정 없이 관측성을 추가하고 현재 병목을 숫자로 고정한다.

작업:

1. Group A trace foundation이 현재 코드에 남아 있는지 확인한다.
2. iPad가 잠금 해제되어 있으면 real-device log를 먼저 수집한다.
3. iPad가 locked/offline이면 11-inch와 13-inch simulator playback metric을
   사용한다.
4. 같은 workload에서 Metal 기본값과 SwiftUI rollback을 비교한다.
5. 결과는 `docs/test_result.md`에 짧게 기록한다.

현재 Group A foundation은 additive logging으로 적용됨:
`timeline_metal_frame_trace`, `timeline_metal_drawable_skip`,
`timeline_metal_pipeline_rebuilt`, `timeline_packet_invalidation_trace`,
`timeline_render_cadence_trace`, `timeline_ui_state_trace`,
`timeline_interaction_state_trace`, `keyboard_hide_request_trace`,
`keyboard_focus_lifecycle_trace`, `keyboard_text_view_lifecycle_trace`.
다음 실행은 새 real-device 또는 simulator baseline 수집부터 시작한다.

필수 지표:

- `cpu_p95_percent`
- `frame_drop_count`
- `frame_drop_p95_ms`
- `playback_sample_count`
- `packet count per second`
- `static geometry rebuild count`
- `SwiftUI overlay node estimate`
- `Metal drawable skip count`
- `process_rss_p95`
- `input_subtitle_boundary_handle reset count`

### P1. Packet Invalidation And Cache Lifetime

목표: 화면 모양과 입력 동작을 바꾸지 않고 `TimelineRenderPacket` 생성과
static geometry rebuild를 줄인다.

우선 owner:

- `ios/Taption/UI/Release/TimelineRenderPacket.swift`
- `ios/Taption/UI/Release/SegmentTimelineBlock.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift`
- `ios/Taption/UX/Release/TimelineViewportState.swift`

허용:

- fingerprint/equality 정밀화
- immutable packet/cache 재사용
- visible range가 같을 때 static geometry rebuild 생략
- playhead-only tick에서 segment primitive 재사용

금지:

- segment 위치, 경계, chrome 모양, drag result 변경
- keyboard/focus/navigation 정책 변경

### P2. Metal Drawable And Cadence Cost

목표: 동일한 packet을 다시 그리는 비용과 CPU-GPU command churn을 줄인다.

우선 owner:

- `ios/Taption/UI/Release/TimelineMetalSurfaceView.swift`
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
- `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
- `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift`

허용:

- packet/static signature가 변하지 않은 frame의 drawable 획득/commit 생략
- Metal buffer capacity 재사용
- command buffer 수와 allocation churn 감소
- 내부 cadence coalescing

금지:

- visible playhead position, playback time mapping, scroll-follow behavior 변경
- 120Hz 지원 기기에서 사용자에게 보이는 refresh 정책 변경

### P3. Diagnostics And Logging Cost

목표: 실기 로그 증거는 유지하되 steady-state 성능을 잡아먹는 반복 로그 비용을
줄인다.

우선 owner:

- `ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift`
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`

허용:

- debug-only sampling
- repeated identical event coalescing
- expensive payload 계산 지연
- performance metric aggregation

금지:

- 사용자용 log export UI 변경
- 기존 automation test가 의존하는 핵심 event schema 삭제

### P4. Allocation And Memory Churn

목표: 렌더/드래그 중 short-lived allocation을 줄이고 memory pressure를 낮춘다.

우선 owner:

- `TimelineRenderPacketSegmentPrimitiveCache`
- `SegmentTimelineBlockCollection`
- `TimelineMetalSurfaceView.RenderBuffers`
- waveform/timeline visible-range derived cache

허용:

- array capacity reuse
- small value cache
- per-frame temporary object 제거
- cache eviction 기준 조정

금지:

- waveform shape, segment range, subtitle timing 결과 변경

## Validation Gate

코드 변경 후 기본:

```bash
git diff --check
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
```

Focused unit 후보:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  '-only-testing:TaptionTests/TimelineRenderPacketTests' \
  '-only-testing:TaptionTests/SubtitleFrameTrackBlockCacheTests' \
  '-only-testing:TaptionTests/PlaybackRefreshClockTests' \
  '-only-testing:TaptionTests/TimelineRenderPerformanceTuningTests' \
  -quiet
```

성능 검증은 `optimize.md`의 matrix를 따른다. UI smoke는 성능 패치의 기능
증명이 아니라 **no-regression gate**로만 사용한다.

## Optimization & Refinement Candidates (추가 개선 권장사항)

다음 작업자는 현재 구현된 Metal 및 Keyboard hide trace 구조에서 아래 추가 성능 튜닝 및 안정성 확보 작업을 순차적으로 검토한다:

Jammini review 반영 메모(2026-06-24):
- **현재 보존 baseline**: Dex 최신 변경은 `pixelAlignedRect` / `pixelAlignedPoint` 기반 Metal chrome pixel-grid 정렬, explicit keyboard hide 중 focus-preserve 루프 차단, `timeline_metal_frame_trace` 계열 trace foundation, 기본 timeline backend `metal` 승격을 포함한다.
- **다음 튜닝 후보**: 아래 4~6번은 최신 diff 기준으로 식별된 순수 성능/안정성 후보이며, UI/UX 노출 동작을 바꾸지 않는 범위에서 측정값과 focused test를 먼저 확보한다.
- **동시 적용 가능성**: 4번 static geometry fingerprint와 6번 displayScale caching은 같은 render packet/update loop 측정 세션에서 함께 처리 가능하다. 5번 playhead shader-uniform 전환은 Metal shader/vertex contract가 바뀌므로 별도 검증 게이트로 닫는다.
- **형상 보존**: 기존 dirty tree와 release-handle fallback 상태를 되돌리지 않는다. 실제 동작 증거는 `docs/test_result.md` 또는 `ios/Reports/Automation/` 로그 경로에 남긴다.

### 1. `TimelineMetalSurfaceView` main queue dispath churn 최적화 (P2 연계)
- **현상**: 드래그 인터랙션 시 `updateUIView`가 초당 60~120회 빈번히 호출되며, 매번 `scheduleDraw`에서 `pendingDrawWorkItem.cancel()` 후 `DispatchQueue.main.async`를 통해 draw를 예약하여 dispatch allocation churn이 발생함.
- **개선**: 드래그 중이거나 CADisplayLink가 active 상태인 동안에는 dispath queue 예약을 우회하고, displayLink tick callback 내에서 `draw()`를 직접 트리거하도록 coalescing 가드를 구축하여 CPU p95% 및 thread overhead를 절감한다.

### 2. `TimelineRenderPacket` static geometry signature 비교 O(1) 최적화 (P1/P4 연계)
- **현상**: `StaticGeometrySignature`가 `[TimelineRenderSegmentPrimitive]` 배열 전체를 매 frame마다 deep Equatable O(N) 비교를 수행하여 CPU baseline을 소모함.
- **개선**: segment count, visible segment IDs의 1차원 hash, contentOffsetBucket 등의 O(1) 정적 비교 키 조합으로 signature 비교 구조를 단순화하여 cache validation 비용을 최소화한다.

### 3. explicit hide transition 도중 신규 focus 선점 가드 (Keyboard 연계)
- **현상**: explicit hide request가 진행 중(`hasPendingExplicitKeyboardHide == true`)인 과도기 동안, 사용자가 다른 segment를 탭하여 새 editing focus를 요청할 때 transition state contention이 발생할 수 있음.
- **개선**: explicit hide 중 새로운 focus 탭 이벤트 유입 시 기존 pending hide request를 명시적으로 취소(cancel)하고, 신규 focus acquisition으로 즉시 강제 전환하는 transition routing policy를 명시한다.

### 4. `StaticGeometrySignature` deep Equatable 비교의 완전한 O(1) fingerprint화 (P1/P4 연계)
- **현상**: `StaticGeometrySignature`가 size, pixelScale, rectPrimitives, polygonPrimitives, segments 등 모든 정적 Primitive와 Segment 배열의 전체 항목을 매 프레임 Equatable 비교하여 O(N)의 CPU baseline을 점유함.
- **개선**: `TimelineRenderPacket` 생성 시점 또는 Segment 변경 시점에 고유의 정적 지오메트리 64-bit fingerprint 해시값(`staticGeometryFingerprint` 등)을 생성하고, Signature 비교 연산 시 해당 단일 해시값 하나만 O(1)로 단순 비교하도록 구현을 구체화한다.

### 5. 플레이헤드 dynamic vertex 버퍼 `memcpy` 및 reallocation churn 최소화 (P2/P4 연계)
- **현상**: `reusablePlayheadVertices`가 매 `draw` 틱마다 CPU에서 재생성(rebuild)되고 dynamic `makeVertexBuffer`를 통해 GPU Memory에 `memcpy` 방식으로 복사되어 allocation 및 CPU-GPU sync 오버헤드가 발생함.
- **개선**: playhead는 단순히 layout 상의 고정된 형태의 1~3개 직사각형이므로, 매 프레임 vertex array를 rebuild하여 메모리 복사하는 대신, vertex shader에 uniform parameter 형태로 `playheadViewportX` 및 playhead state(isVisible 등)를 넘겨 vertex shader 내부에서 geometry transform을 처리하여 dynamic copy 및 버퍼 재할당 churn을 방지한다.

### 6. `updateUIView` 내 UIKit displayScale lookup (main-thread block) 비용 절감 (P2 연계)
- **현상**: `updateUIView`가 초당 수십~수백 번 동작할 때마다 `configureDrawableSize` 내부에서 `view.window?.screen.scale` 및 `UIScreen.main.scale`을 호출하여 UIKit main-thread lookup 비용이 반복 수반됨.
- **개선**: `UIScreen.main.scale` lookup을 update 틱마다 실행하지 않고 scale 값을 layout 시점에 1회 local caching 하거나, `traitCollection.displayScale`을 direct referencing 하도록 수정하여 main thread block overhead를 최소화한다.

## Completion Rule

완료된 항목은 이 파일에서 삭제한다. 측정값, 테스트 결과, real-device caveat는
`docs/test_result.md` 또는 report/log/result bundle 경로에 남긴다. 이 파일에는
다음 실행자가 바로 수행해야 할 open performance work만 남긴다.
