DEX_REVIEW_READY
역할: 서린 (QA / Log Evidence Auditor)
범위: iCloud Taption log TaptionLogs-20260625-142304 only (field & sequence level)
읽은 파일:
- `file:///Users/u_mo_c/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260625-142304.txt`

결론:
오른쪽 자막 이동 시의 스냅 가이드라인 튐 현상과 편집 모드 자막 위젯 포커스 유실의 원인을 로그 이벤트 순서(Sequence)와 특정 필드(Field) 레벨에서 추적하여 명확히 규명했습니다.

---

### 1. 오른쪽 자막 이동 시 경계 Guide 선이 튀는 원인 (이벤트 순서 및 필드)

#### [이벤트 흐름]
- **드래그 세션 개시** (Line 231):
  - `"event": "subtitle_boundary_drag_session_began"`, `"behavior": "singleEdgeMove"`, `"edge": "end"` (오른쪽 경계 이동), `"anchor_frame": 141`, `"segment_id": "132DB777-BF1B-4CBC-8763-3C9D7319123D"`, `"segment_start_frame": 0`.
- **드래그 도중 프리뷰 갱신 루프** (Line 232 ~ 247):
  - `"event": "subtitle_boundary_drag_preview_updated"`.
  - `"adjusted_target_frame"` 필드는 `145` -> `158` -> `168` -> `175` -> `180` -> `186` -> `190` -> `196` -> `201` -> `205` -> `210` -> `215` -> `220` -> `226` -> `226` 으로 실시간 변동함.
  - 그러나 `"segment_move_cursor_frame"` 필드는 드래그 시작 시점의 display snap 기준값인 **`226`으로 완전히 고정**되어 갱신되지 못하고 락되어 있음.
- **가이드라인의 급격한 점프** (Line 248):
  - `"active_boundary_drag_frame": 334`, `"adjusted_target_frame": 226`.
  - 이 시점에서 `"segment_move_cursor_frame"` 필드가 갑자기 **`334`로 튀어 오름**.

#### [원인 필드 및 의심 Owner]
- **원인 필드**: `"segment_move_cursor_frame"` (실시간 렌더 가이드 프레임)이 `"adjusted_target_frame"`의 실시간 업데이트 값을 따라가지 못하고 고정되어 있다가 특정 틱에만 튐.
- **의심 Owner**:
  - `Taption/UX/Release/SubtitleFrameTrackGestureManager+Drag.swift`
    - 드래그 루프 내부에서 `applySegmentMoveInsertionCursorFrame`를 호출하여 상태를 쓰더라도, `singleEdgeMove` 일 때의 렌더 틱 스케줄러(`dragPreviewClock.scheduleBoundaryFrameRanges`)를 차단하는 guard 조건이 조기 리턴을 유발함.

---

### 2. 편집모드 자막위젯 포커스가 화면에 안 보이는 원인 (이벤트 순서 및 필드)

#### [이벤트 흐름]
- **타임라인 pan 드래그 발생** (Line 969):
  - `"action": "timeline_user_navigation"`, `"event": "input_editor_trace"`, `"phase": "began"`, `"cancels_pending_text_editing_transfer": true`.
  - `"timeline_viewport_offset_x": 0`, `"timeline_zoom_scale": 86.756`.
- **포커스 복원 해제 및 취소** (Line 970 ~ 973):
  - `"event": "input_text_navigation_lifecycle"`, `"phase": "keyboard_navigation_interaction_ended"`, `"preserve_retention": false`.
  - `"visible_text_input_available": false`, `"active_text_view_window_attached": false`, `"keyboard_retention_text_field_window_attached": true` (키보드는 살아 있으나 실제 입력 텍스트 뷰는 윈도우에서 떨어짐).
  - `"phase": "focus_transfer_cancelled"`.
- **선택 자막 변경 및 뷰포트 이탈** (Line 974):
  - `"action": "selected_subtitle_change"`, `"event": "input_editor_trace"`, `"phase": "observed"`.
  - `"new_selected_subtitle_id": "7BC8ABBE-170D-4E59-B69D-4FF99C15C798"`.
  - `"timeline_viewport_offset_x"` 필드가 **`0`에서 `-160.133619` 로 급변**함.

#### [원인 필드 및 의심 Owner]
- **원인 필드**:
  1. `"cancels_pending_text_editing_transfer": true` 및 `"preserve_retention": false` 분기로 인해 포커스 복원 정책이 즉시 무효화되고 `focus_transfer_cancelled` 발생.
  2. `"timeline_viewport_offset_x"`의 급격한 변화로 자막 위젯 렌더 좌표가 화면의 뷰포트 가시 범위를 훌쩍 벗어남.
  3. `keyboard_retention_text_field_window_attached: true` 와 `active_text_view_window_attached: false` 의 불일치 상태가 지속되어 키보드는 노출되어 있지만 유저는 입력창을 화면에서 아예 볼 수 없게 됨.
- **의심 Owner**:
  - `Taption/UI/Release/ContentViewModel.swift` (timelineViewportOffset 갱신 및 followActiveSubtitle 좌표 결합 정책)
  - `Taption/UX/Release/SubtitleEditorScrollFollowPolicy.swift` (포커스 자막 셀 스크롤 동기화 정책)
