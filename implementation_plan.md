# Taption Performance-Only Implementation Plan

이 문서는 `optimize.md`와 함께 남은 timeline 성능 작업을 **UI/UX 변경 없이
성능만 개선**하도록 실행 순서를 고정한다. 완료된 과거 작업 로그는 여기에
남기지 않고 `docs/test_result.md`에만 기록한다.

## Goal

Metal timeline 기본 backend를 유지하면서 01.00.15-style 2D subtitle renderer
fallback 및 SwiftUI handle/input 계약으로 iPad timeline의 재생, 드래그, 렌더
갱신 비용을 줄인다.

범위:

- 기본 backend는 `metal`.
- SwiftUI rollback 비교는 `AISS_TIMELINE_RENDER_BACKEND=swiftui`로만 명시한다.
- UIKit input overlay와 Metal boundary chrome은 현재 코드 기본값 기준으로
  disabled다. UIKit overlay + Metal boundary chrome 후보 비교가 필요할 때만
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` 또는
  `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1`을 명시한다.
- on-demand chrome, on-demand handles, render-only drag preview는 별도 측정 전까지
  기본 off다.
- 앱에 보이는 UI/UX는 바꾸지 않는다.
- commit, push, archive, TestFlight upload는 사용자가 다시 명시 요청할
  때만 한다.

## 2026-06-25 Build 73 Active Execution

사용자가 iCloud 로그와 실기기 사진을 기반으로 build 73 TestFlight까지
요청했으므로, 이번 배치는 위 performance-only guardrail의 예외로
01.00.15-style subtitle chrome 복구와 성능 저감 패치를 함께 처리한다.

적용 범위:

- `SubtitleSegmentTrackCanvasLayer`:
  - segment fill/stroke rect를 display scale에 맞춰 pixel-align한다.
  - fractional Canvas edge 때문에 내부 채움과 경계가 흐려지는 증상을 줄인다.
- `SegmentTimelineBlockView`:
  - subtitle-track playhead tail을 1 physical pixel opaque line으로 렌더한다.
  - 반투명 1pt tail이 2x/3x 화면에서 넓은 흐림처럼 보이는 경로를 제거한다.
- `SubtitleFrameTrackGestureManager+Drag`:
  - `singleEdgeMove`에서는 VAD speech range snap 후보를 비운다.
  - playhead scrub 및 일반 subtitle boundary resize의 VAD snap은 유지한다.
  - iCloud 로그 확인용 `movement_vad_snap_disabled` 및
    `snap_speech_range_count` 필드를 추가한다.
- `SubtitleFrameTrackVisibleLayoutCache`:
  - playhead-only tick에서 visible layout뿐 아니라
    `SegmentTimelineRenderBlock` rect 배열도 재사용한다.

이번 배치에서 보류한 공격적 후보:

- `TimelineRenderPacket` raw pointer vertex write 최적화는 crash risk가 있어
  build 73에서는 보류한다.
- 다음 후보는 Metal dynamic playhead vertex를 ring buffer로 재사용하고,
  `TimelineMetalSurfaceView` draw scheduling을 CADisplayLink tick과 더 강하게
  coalesce하는 방향이다. 실기 build 73 로그에서 CPU p95와
  `timeline_metal_frame_trace`/command buffer count를 보고 진행한다.

Post-build 73 gate result:

- 11-inch/13-inch fresh simulator playback tests passed as tests, but comparator
  gates failed on CPU p95 and small 13-inch counter deltas.
- Therefore no new runtime Metal scheduling/ring-buffer candidate is active.
- Next implementation is blocked on fresh real-iPad metric/iCloud proof or a
  stable fresh-session simulator gate. If opened, start with allocation-only
  `reserveCapacity` sizing, not raw pointer writes or draw-loop rewiring.

## Hard Guardrails

성능 목표에서 금지되는 변경:

- public UI text 변경
- layout, padding, frame, chrome style, color, opacity, line width 변경
- touch hit area, gesture threshold, drag semantics 변경
- keyboard hide/focus/navigation behavior 변경
- save, ad, project, import, export, VAD, autosave behavior 변경

검증 중 UI/UX 문제가 발견되면 이 목표에서 고치지 않는다. `docs/test_result.md`
에 별도 UI/UX follow-up으로 기록하고, 성능 패치는 중단하거나 되돌린다.

## Closed UI/Interaction Gate: 2026-06-24 23:02 iPad

이 섹션은 위 performance-only guardrail의 실행 대상이 아니라, 과거
UI/interaction blocker를 성능 작업의 no-regression gate로 분리하기 위한
기록이다. 현재 코드 기본값은 `metal` + 2D subtitle renderer fallback +
SwiftUI handle/input 상태이므로, UIKit input overlay + Metal boundary chrome
후보 경로는 기본값으로 승격하지 않는다. visible timeline owner를 건드릴 때마다
아래 artifact의 실패 패턴이 재발하지 않는지 검증한다.

사용자 스크린샷 `IMG_0023.PNG`과 새 실기 로그
`ios/Reports/Automation/20260624-230616-ipad-real-2302-ui-cause-check-latest.jsonl`
및 `ios/Reports/Automation/20260624-230616-ipad-real-2302-ui-cause-check-input.jsonl`
기준으로 별도 UI/interaction 결함을 분리한다.

확인된 사실:

- 이 artifact 당시 iPad 앱은 pre-release `01.00.15 (65)` /
  `timeline_render_backend=metal`로 실행 중이었다. 현재 릴리즈 기준은
  `01.00.17 (71)`이다.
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

No-regression 확인 항목:

1. fresh baseline에서 아래 event가 계속 수집되는지 확인한다.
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
2. boundary drag, diamond drag, segment move에서 cancel/packet churn이 재발하면
   성능 패치 범위에서 고치지 않고 별도 UI/interaction 회귀로 분리한다.
3. chrome blur나 handle visibility 문제가 재발하면 Metal subtitle primitive
   중복, 2D subtitle renderer pixel alignment, SwiftUI handle overlay 중복 여부만
   진단하고, 성능 최적화 claim은 보류한다.
4. 2026-06-25 iCloud behavior-log fix 후 default-path 11-inch UI smoke
   `testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome` 및
   `testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`는 통과했다.
   UIKit input overlay + Metal boundary chrome candidate repeated boundary/segment
   move smoke는 `0/20` terminal overlay samples로 실패했으므로 기본 proof가
   아니라 negative/candidate 비교로만 유지한다.

## Start Protocol

항상 먼저 실행한다.

```bash
git status --short --branch
ios/Scripts/jammini_watchdog.sh --status
```

그 다음 현재 성능 기본값을 확인한다.

```bash
rg -n "defaultTimelineRenderBackend|defaultUsesUIKitTimelineInputOverlay|defaultUsesMetalBoundaryHandleChrome|AISS_TIMELINE_RENDER_BACKEND|AISS_TIMELINE_UIKIT_INPUT_OVERLAY|AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME" ios/Taption ios/TaptionTests ios/TaptionUITests
```

Dirty worktree가 있으면 되돌리지 말고, 현재 변경이 performance-only 목표와
관련 있는지 먼저 분류한다.

## Operating Assumptions

- `TimelineRenderPerformanceTuning.defaultTimelineRenderBackend == .metal`
- `AISS_TIMELINE_RENDER_BACKEND=swiftui`는 rollback 비교 실행에서만 명시한다.
- `TimelineRenderPerformanceTuning.defaultUsesUIKitTimelineInputOverlay == false`
- `TimelineRenderPerformanceTuning.defaultUsesMetalBoundaryHandleChrome == false`
- `TimelineRenderPerformanceTuning.usesSubtitleTrack2DRenderer(for: .metal) == true`
- `TimelineRenderPerformanceTuning.usesMetalSubtitleSegmentPrimitives(for: .metal) == false`
- `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`과
  `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1`은 UIKit overlay + Metal chrome
  후보 비교 실행에서만 명시한다.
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
    `uses_metal_boundary_chrome`, `subtitle_track_2d_renderer_enabled`,
    `metal_subtitle_segment_primitives_enabled`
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

### Completed P0. Trace Foundation And Fresh Performance Baseline

목표: UI/UX 수정 없이 관측성을 추가하고 현재 병목을 숫자로 고정한다.

상태: 2026-06-25 build `01.00.17 (70)` simulator fallback baseline refresh
완료. 연결 iPad는 unavailable이라 real-device gate는 열려 있으며, 수치와
caveat는 `docs/test_result.md`에만 기록한다. 다음 실행 target은 P1/P4
packet/cache/allocation이다.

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

진행:

- 2026-06-25: `TimelineRenderPacketSegmentPrimitiveCache`가 stable non-empty UUID
  set의 sorted signature를 재사용하도록 P1/P4 micro-optimization 적용.
  CPU/frame-drop simulator fallback proof는 `docs/test_result.md`에 기록했고,
- 2026-06-25: `TimelineRenderPacket.staticGeometryFingerprint`와
  `TimelineMetalSurfaceView.StaticGeometrySignature` O(1) 비교 적용.
  build 68 proof와 측정값은 `docs/test_result.md`에 기록했다.
- 2026-06-25: `TimelineRenderPacketSegmentPrimitiveCache` UUID set signature
  raw-byte comparator 후보는 focused unit은 통과했지만 build 70 11-inch
  playback metric에서 CPU p95가 `58.7` -> `62.8`로 악화되어 폐기하고
  원복했다. Instruments allocation proof 없이 comparator-only 최적화는
  재시도하지 않는다.
- 2026-06-25: `TimelineRenderPacketSegmentPrimitiveCache` block signature
  hit shortcut 후보는 focused unit은 통과했지만 build 70 11-inch/13-inch
  playback metric에서 CPU p95가 `58.7/58.7` -> `62.9/67.1`로 악화되어
  폐기하고 원복했다.
  visible-range unchanged fast path는 계속 open이지만, SwiftUI hit-target
  layout cache는 Jammini review 기준으로 보류한다.
- 2026-06-25: Phase8 playback metric baseline/candidate 비교 helper
  `ios/Scripts/compare_phase8_metrics.py`를 추가했다. helper 자체 테스트는
  통과했고, build 70 P0 11-inch baseline 대비 raw-byte UUID comparator
  후보를 `cpu_p95`/`rss_p95` 회귀로 실패 처리했다. 이후 P1/P2/P3 후보는
  사람이 수동으로 숫자를 읽는 대신 이 gate를 먼저 통과해야 한다.
- 2026-06-25: Phase8 playback summary JSON에 P2/P4 counter
  (`timeline_render_packet_sample_count`,
  `timeline_packet_invalidation_trace_count`,
  `timeline_render_cadence_trace_count`, `timeline_metal_frame_trace_count`,
  `timeline_metal_drawable_skip_trace_count`,
  `metal_command_buffer_commit_count_max`,
  `metal_static_geometry_rebuild_count_max`, `metal_buffer_realloc_count_max`,
  `subtitle_surface_timeline_metal_frame_trace_count`,
  `subtitle_surface_command_buffer_commit_count_max`,
  `subtitle_surface_static_geometry_rebuild_count_max`,
  `subtitle_surface_buffer_realloc_count_max`)를 추가했다.
  11-inch/13-inch diagnostics-enabled metric refresh로 새 baseline JSON을
  만들었고, optional counter gate self-compare도 통과했다. 후속 11-inch
  field-proof run에서 global `static_geometry_rebuild_count_max`는 약 1,745지만
  subtitle-surface rebuild max는 `4`로 낮았다. 따라서 P2/P4의 다음 직접
  target은 subtitle-track static rebuild가 아니라 command-buffer/draw cadence
  churn이다.
- 2026-06-25: `compare_phase8_metrics.py`에 optional diagnostic counter
  jitter tolerance를 추가했다. 새 11-inch dirty-tree metric
  `2026-06-25T070904Z...`는 diagnostics-enabled baseline 대비 pass했고,
  이전 rejected P3 diagnostics-count 후보는 여전히 fail했다. 13-inch dirty
  tree rerun 2회는 CPU/RSS 또는 Metal counter max gate를 통과하지 못했으므로
  새 P2/P4 runtime 후보 추가는 보류한다. 다음 단계는 13-inch simulator
  noise/current-tree regression 분리 또는 real iPad metric proof다.
- 2026-06-25: comparator tolerance가 false confidence를 만들지 않도록
  margin 안에서 허용된 counter 증가는 `WARN tolerated_regression`과 JSON
  `warnings`로 출력하게 보강했다. Tolerance pass는 clean no-regression
  증거가 아니라 사람이 확인해야 하는 경고 포함 pass로 취급한다.
- 2026-06-25: detached clean-`HEAD` runtime과 clean runtime + current
  `TaptionUITests.swift` metric harness를 각각 13-inch에서 측정했다.
  clean runtime도 CPU p95 gate를 통과하지 못했고, current harness run은
  Metal counters가 baseline보다 낮아도 CPU p95가 크게 흔들렸다. 따라서
  13-inch 실패는 dirty runtime UI/focus/guide fix 단독 회귀로 판정하지
  않는다. 다음 성능 후보 전에는 fresh real-iPad metric을 우선하고, simulator
  fallback이면 cooled clean-runtime/current-harness baseline부터 다시 잡는다.
- 2026-06-25: 사용자 업로드 iCloud 로그
  `TaptionLogs-20260625-142304.txt`에서 편집모드 자막 위젯 focus 유실과
  오른쪽 `singleEdgeMove` 경계 guide jump를 확인하고 별도 UI 회귀 수정으로
  분리했다. `beginBoundaryDrag`가 `videoState.totalFrames=5374`로 context를
  만들고 update/preview는 subtitle timeline `total_frames=35947`을 쓰던
  좌표계 mismatch를 수정했다. 이는 P1/P2 성능 후보가 아니며, 이후 성능
  패치가 `SubtitleFrameTrackView` / `SubtitleFrameTrackGestureManager`를
  건드릴 때 반드시 보존해야 하는 no-regression gate다.
- 2026-06-25: 같은 dirty tree에서 11-inch/13-inch Phase8 metric을 다시
  실행했지만 두 comparator 모두 CPU p95만 실패했다. RSS는 낮아졌고
  frame drop은 `0`, packet/Metal counter deltas는 tolerance 안에 머물렀다.
  따라서 현 상태에서 새 P1/P2/P4 runtime 후보를 쌓지 않는다. 다음 실행은
  real-iPad metric proof 또는 cooled simulator baseline 안정화가 먼저다.
- 2026-06-25: simulator shutdown-all 뒤 재시도해도 11-inch/13-inch 모두
  CPU p95만 실패했고, Metal frame/commit/static counters는 baseline보다
  낮거나 tolerance 안이었다. 같은 세션에서 추가 rerun을 반복하지 않는다.
  새 runtime 후보 평가는 fresh real-iPad metric 또는 fresh-session simulator
  baseline을 만든 뒤 재개한다.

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
- 13-inch metric gate가 불안정한 상태에서 새 drawable/command-buffer 후보를
  겹쳐 적용하지 않는다.

진행:

- 2026-06-25: rendered-output signature 기반 drawable/command-buffer skip
  후보는 13-inch playback metric no-regression gate를 통과하지 못해 폐기하고
  원복했다. 수치와 result bundle은 `docs/test_result.md`에만 남겼다.
- 2026-06-25: `updateUIView` displayScale lookup caching 후보는 focused
  test/generic build는 통과했지만 11-inch/13-inch playback metric에서 clean
  no-regression/win 신호가 없어 폐기하고 원복했다. 수치와 Jammini QA
  review는 `docs/test_result.md`에만 남겼다.
- 2026-06-25: `scheduleDraw` generation-token/immediate draw 후보는
  focused unit은 통과했지만 같은-session 11-inch/13-inch playback metric에서
  CPU p95가 `58.7/58.9` -> `62.0/64.9`로 악화되어 폐기하고 원복했다.
  수치와 Jammini QA review는 `docs/test_result.md`에만 남겼다.
- 2026-06-25: 이미 commit된 static-only surface에서 static signature가
  unchanged인 경우 drawable acquisition/command-buffer commit을 생략하는
  후보는 focused unit/build는 통과했지만 11-inch diagnostics-enabled metric에서
  `cpu_p95`가 `65.5` -> `69.3`, `rss_p95`가 `514244608` -> `517013504`로
  악화되어 폐기하고 원복했다. drawable skip count도 `0`이라 이 형태의
  skip은 재시도하지 않는다.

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

진행:

- 2026-06-25: `TimelineRenderDiagnosticsView` geometry-only throttle 후보는
  playback metric no-regression gate가 약해 폐기하고 원복했다. 수치와
  result bundle은 `docs/test_result.md`에만 남겼다.
- 2026-06-25: `AutomationLogger` batch append 후보는 generic build,
  focused unit/default diagnostics, diagnostics-on UI smoke는 통과했지만
  같은-session playback metric에서 CPU p95가 `58.7/58.9` -> `61.2/67.6`로
  악화되어 폐기하고 원복했다. 수치와 Jammini QA review는
  `docs/test_result.md`에만 남겼다.
- 2026-06-25: `AutomationLogger.timestampString(from:)` per-thread
  formatter cache 후보는 focused unit은 통과했지만 build 70 11-inch playback
  metric에서 CPU p95가 `58.7` -> `65.7`로 악화되어 폐기하고 원복했다.
  timestamp formatter cache는 Instruments 기반 formatter allocation proof가
  없는 한 다시 시도하지 않는다.
- 2026-06-25: `TimelineRenderDiagnosticsView` segment/target count 계산을
  single-pass helper로 바꾸는 후보는 focused unit/build는 통과했지만 11-inch
  diagnostics-enabled metric에서 `cpu_p95`가 `65.5` -> `68.1`로 악화되고
  diagnostics/Metal counters도 증가해 폐기하고 원복했다. segment count filter
  최적화는 Instruments 병목 증거 없이 재시도하지 않는다.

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

Build 71 iPad CPU p95 개선 실행 메모(2026-06-25):
- **근거 로그**: `TaptionLogs-20260625-182726.txt`에서 timeline backend는 `metal`이고,
  재생 중 `process_cpu_percent`는 min/avg/p95/max `13.2/76.0/94.4/98.1`,
  RSS는 `239.8~283.6MB`, frame-drop evidence는 없었다.
- **현재 판단**: Metal 미사용이 아니라 재생 tick 동안 SwiftUI timeline 계산이 계속 돌고,
  편집모드 진입/전환 시 focus/keyboard/editor/layout event burst가 겹치는 구조를
  우선 줄인다.
- **실행 순서**:
  1. `SubtitleFrameTrackView`의 segment body `.id`를 edit/normal mode에 따라
     바꾸지 않고 segment 기준 stable identity로 고정한다.
  2. `SegmentTimelineBlockView`의 중복 async text-focus acquisition을
     coalescing하여 같은 run-loop 안에서 동일 segment focus 요청이 여러 번 쌓이지
     않게 한다.
  3. `SubtitleFrameTrackVisibleLayoutCache`를 추가해 playhead-only tick에서
     `visibleBlocks/visibleBlockLayouts` 파생 배열 계산을 재사용한다. cache key는
     `playheadContentX/playheadScreenX`를 제외하고 viewport/content geometry,
     render fingerprint, preview frame ranges, pinned IDs, attached diamond
     handles를 포함한다.
- **적용 결과**: 11-inch Metal playback 60s metric
  `2026-06-25T101602Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  기준 diagnostics baseline 대비 comparator `status=pass`, CPU p95
  `65.5 -> 64.6`, frame drops `0`, RSS `514244608 -> 501350400`,
  Metal commit/static max `1751 -> 1743`.
- **보류**: 전면 Metal 이전, drawable skip 재시도, immediate `scheduleDraw`,
  logger batch/cache, playhead shader uniform 전환은 기존 회귀/검증 부담 때문에
  Instruments 또는 fresh metric proof 전에는 재시도하지 않는다.

Jammini review 반영 메모(2026-06-24):
- **현재 보존 baseline**: Dex 최신 변경은 `pixelAlignedRect` / `pixelAlignedPoint` 기반 Metal chrome pixel-grid 정렬, explicit keyboard hide 중 focus-preserve 루프 차단, `timeline_metal_frame_trace` 계열 trace foundation, 기본 timeline backend `metal` 승격을 포함한다.
- **다음 튜닝 후보**: 아래 4~6번은 최신 diff 기준으로 식별된 순수 성능/안정성 후보이며, UI/UX 노출 동작을 바꾸지 않는 범위에서 측정값과 focused test를 먼저 확보한다.
- **동시 적용 가능성**: 4번 static geometry fingerprint와 6번 displayScale caching은 같은 render packet/update loop 측정 세션에서 함께 처리 가능하다. 5번 playhead shader-uniform 전환은 Metal shader/vertex contract가 바뀌므로 별도 검증 게이트로 닫는다.
- **형상 보존**: 기존 dirty tree와 release-handle fallback 상태를 되돌리지 않는다. 실제 동작 증거는 `docs/test_result.md` 또는 `ios/Reports/Automation/` 로그 경로에 남긴다.

### 1. `TimelineMetalSurfaceView` main queue dispath churn 최적화 (P2 연계)
- **현상**: 드래그 인터랙션 시 `updateUIView`가 초당 60~120회 빈번히 호출되며, 매번 `scheduleDraw`에서 `pendingDrawWorkItem.cancel()` 후 `DispatchQueue.main.async`를 통해 draw를 예약하여 dispatch allocation churn이 발생함.
- **개선**: 드래그 중이거나 CADisplayLink가 active 상태인 동안에는 dispath queue 예약을 우회하고, displayLink tick callback 내에서 `draw()`를 직접 트리거하도록 coalescing 가드를 구축하여 CPU p95% 및 thread overhead를 절감한다.
- **2026-06-25 판정**: `generation-token + immediate draw` 방식은
  coalescing 약화와 same-session metric regression 때문에 폐기했다. 이
  항목을 다시 시도하려면 동기 `draw()`가 아니라 기존 async run-loop
  coalescing을 보존한 측정/trace-only 접근부터 다시 설계한다.

### 3. explicit hide transition 도중 신규 focus 선점 가드 (Keyboard 연계)
- **현상**: explicit hide request가 진행 중(`hasPendingExplicitKeyboardHide == true`)인 과도기 동안, 사용자가 다른 segment를 탭하여 새 editing focus를 요청할 때 transition state contention이 발생할 수 있음.
- **개선**: explicit hide 중 새로운 focus 탭 이벤트 유입 시 기존 pending hide request를 명시적으로 취소(cancel)하고, 신규 focus acquisition으로 즉시 강제 전환하는 transition routing policy를 명시한다.

### 5. 플레이헤드 dynamic vertex 버퍼 `memcpy` 및 reallocation churn 최소화 (P2/P4 연계)
- **현상**: `reusablePlayheadVertices`가 매 `draw` 틱마다 CPU에서 재생성(rebuild)되고 dynamic `makeVertexBuffer`를 통해 GPU Memory에 `memcpy` 방식으로 복사되어 allocation 및 CPU-GPU sync 오버헤드가 발생함.
- **개선**: playhead는 단순히 layout 상의 고정된 형태의 1~3개 직사각형이므로, 매 프레임 vertex array를 rebuild하여 메모리 복사하는 대신, vertex shader에 uniform parameter 형태로 `playheadViewportX` 및 playhead state(isVisible 등)를 넘겨 vertex shader 내부에서 geometry transform을 처리하여 dynamic copy 및 버퍼 재할당 churn을 방지한다.
- **2026-06-25 판정**: handoff
  `.agents/sentinel/handoffs/review_timeline_metal_playhead_dynamic_vertex_20260625.md`
  기준으로 즉시 구현은 보류한다. 이 후보는 shader 안에서 CPU
  `pixelAlignedRect`와 동등한 pixel-grid 정렬을 재구현해야 하고,
  `usesSwiftUISegmentPlayheadTailOverlay`에 따른 tail 소유권 전환 및
  추가 uniform binding 비용이 기존 소량 `memcpy`보다 커질 수 있다.
  재시도 조건은 Instruments Metal API call profiling, playhead sharpness
  pixel parity, tail-overlay ownership switch proof를 먼저 확보하는 것이다.

## Completion Rule

완료된 항목은 이 파일에서 삭제한다. 측정값, 테스트 결과, real-device caveat는
`docs/test_result.md` 또는 report/log/result bundle 경로에 남긴다. 이 파일에는
다음 실행자가 바로 수행해야 할 open performance work만 남긴다.
