DEX_REVIEW_READY
역할: 서린
범위: logging-only review for unstable edit-mode subtitle behavior
읽은 파일:
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
- ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift
- ios/Taption/UI/Release/TimelineDiamondHandleView.swift
- ios/Taption/UX/Release/EditorTextInputNavigationController.swift
결론:
- 불안정한 에디터 모드 전이, 자막 경계 드래그 수명주기, 키보드 가시성 변경, retention release 타이머 동작 및 드래그 튐(target jumps) 디버깅 신뢰성을 확보하기 위해, 각각의 정확한 Seam에 추가해야 할 5가지 카테고리의 concise logging fields 및 trace events 상세 로깅 설계를 제안함.
findings:
1. **Mode Transition (Edit vs Normal) Logs**:
   - **Seams**: `beginSubtitleTextEditingCommon(...)`, `dismissActiveSubtitleEditor()`
   - **Concise Fields**:
     - `previous_editor_mode` (String) / `new_editor_mode` (String): e.g., `"normal"` / `"editingTimeline"`.
     - `mode_transition_reason` (String): e.g., `"user_double_tap"`, `"explicit_keyboard_hide"`, `"video_widget_touch"`.
     - `selected_segment_id` (String): 활성화 대상 자막 ID.
2. **Subtitle Boundary Drag Lifecycle Logs**:
   - **Seams**: `TimelineDiamondHandleView.swift` 내 dragGesture onChanged/onEnded 및 reset/disappear
   - **Concise Fields**:
     - `drag_phase` (String): `"began"`, `"dragging"`, `"ended"`, `"cancelled"`, `"reset"`.
     - `drag_handle_kind` (String): `"diamond"`, `"arrow"`.
     - `drag_edge` (String): `"start"`, `"end"`.
3. **Keyboard Visibility Logs**:
   - **Seams**: `updateKeyboardHeight(from:)`, `dismissEditingForKeyboardFrameHideIfNeeded()`
   - **Concise Fields**:
     - `keyboard_notification_height` (Double) 및 `applied_keyboard_height` (Double).
     - `keyboard_dismiss_prevented` (Bool): 키보드가 내려갔을 때 dismiss를 가드/차단했는지 여부.
     - `dismiss_prevention_reason` (String): 차단 사유 (e.g., `"boundary_drag_active"`, `"focus_transfer"`).
4. **Stale Boundary Preservation Release Task Logs**:
   - **Seams**: `scheduleKeyboardRetentionReleaseIfNeeded()`, `deactivateKeyboardRetentionImmediately()`
   - **Concise Fields**:
     - `retention_release_scheduled` (Bool) 및 `retention_release_status` (String): `"scheduled"`, `"cancelled"`, `"fired"`.
     - `active_retention_segment_id` (String): retention 대상 세그먼트 ID.
5. **Handle Drag Target Jump Logs**:
   - **Seams**: `TimelineDiamondHandleView.swift` 내 `targetFrame(locationX:)`
   - **Concise Fields**:
     - `drag_start_location_x` (Double), `drag_current_location_x` (Double), `drag_translation_x` (Double).
     - `drag_touch_offset_x` (Double) 및 `drag_offset_reconstructed` (Bool): 드래그 오프셋이 nil로 풀려서 역산 복구되었는지 여부.
     - `resolved_target_frame` (Int): 변환된 타겟 프레임 값.
defer:
- logging-only 및 no-code-changes 제약 규칙에 따라 실제 로깅 추가 패치는 수행하지 않고, 제안 사항만 handoff로 넘김.
덱스 확인 포인트:
- InteractionDiagnosticsLogger의 throughput 성능에 악영향을 주지 않도록, `"dragging"` phase 로깅 시에는 프레임이 변할 때만 스로틀링(throttling)하여 로깅을 방출하는 가드 Seam 설계 필요.
