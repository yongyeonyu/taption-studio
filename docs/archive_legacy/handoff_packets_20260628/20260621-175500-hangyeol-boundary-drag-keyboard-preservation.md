DEX_REVIEW_READY
역할: 한결
범위: next patch review: edit-mode subtitle boundary drag keyboard retention + UX/UI trace logging
읽은 파일:
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
- ios/Taption/UX/Release/EditorTextInputNavigationController.swift
- ios/Taption/UI/Release/TimelineDiamondHandleView.swift
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift
결론:
- 자막 경계 드래그 중 SwiftUI 리플로우에 의한 일시적인 blur 및 keyboard hide 노티 발생 시 편집 모드가 유실되거나 키보드가 숨겨지는 것을 차단하기 위해, EditorTextInputNavigationController에 `isBoundaryDragActive` 상태를 정의하고 이를 KeyboardNavigationOverlayPolicy 및 dismiss 가드 조건에 연동하는 설계를 추천함.
- UX/UI trace logging에 드래그 상태, 보존 사유, 억제 성공 여부 및 모드 전이를 증명할 수 있는 6가지 concise 필드를 추가하는 사양을 제안함.
findings:
1. **Durable Boundary-Drag Keyboard Preservation Guard 추천 Seam**:
   - **EditorTextInputNavigationController.swift**:
     - `var isBoundaryDragActive: Bool` 프로퍼티 추가. 자막 경계 드래그의 시작과 끝을 관리함.
     - `func beginBoundaryDragInteraction(for segmentID: UUID)` / `func endBoundaryDragInteraction()` 헬퍼 추가.
   - **TimelineDiamondHandleView.swift**:
     - `dragGesture` 의 `onChanged` 시작 시점에 `textInputNavigationController.beginBoundaryDragInteraction(for: segmentID)` 호출.
     - `onEnded` 및 `resetInteractionState()` 에서 `textInputNavigationController.endBoundaryDragInteraction()` 호출.
   - **EditorCanvasView+Keyboard.swift**:
     - `dismissEditingForKeyboardFrameHideIfNeeded()` 내의 `shouldDismissEditing` 가드 연산 시 `textInputNavigationController.isBoundaryDragActive` 가 `true` 인 경우 무조건 `false` 반환하도록 가드 보강.
     - `handleTextFocusChanged` 내 blur 처리 분기 중 `textInputNavigationController.isBoundaryDragActive` 가 `true` 인 경우 `editorMode`를 `.keyboardRetained` 로 강제 보존하고 조기 리턴(`return`) 처리.
2. **Concise UX/UI Logging Fields 사양 추천**:
   - `input_editor_trace` 및 `input_text_navigation_lifecycle` 이벤트에 다음 필드들을 포함하여 드래그 중인 동작의 안전성을 데이터로 증명:
     - `is_boundary_drag_active` (Bool): 현재 자막 경계 드래그(다이아몬드/화살표)가 물리적으로 수행 중인지 여부.
     - `keyboard_preservation_reason` (String): 키보드를 살려두는 이유 (예: `"boundary_drag_active"`, `"focus_transfer"`, `"retention_active"`).
     - `keyboard_hide_prevented` (Bool): 키보드 height <= 80 노티가 왔으나 dismiss가 가드되어 키보드 닫기가 차단된 상태를 표시.
     - `ui_mode_transition` (String): 에디터 UI 모드 전이 기록 (예: `"editingTimeline -> editingTimeline(retained)"`).
     - `active_handle_kind` (String): 드래그 중인 핸들의 타입 (`"diamond"` 또는 `"arrow"`).
     - `active_handle_edge` (String): 드래그 중인 세그먼트의 엣지 (`"start"` 또는 `"end"`).
defer:
- 해당 가드 코드 및 로그 필드들은 review-only 패킷 계약에 의거하여 이번 턴에서는 구현 코드를 직접 작성하지 않고 설계 제안으로만 handoff 처리함.
덱스 확인 포인트:
- `isBoundaryDragActive` 프로퍼티 도입을 통해 SwiftUI 렌더링 파이프라인의 리플로우 도중 발생하는 `blurred_event` 와 `keyboard_hide` 노티를 완벽히 격리 차단할 수 있는지 검토.
- proposed concise 로그 필드들이 InteractionDiagnosticsLogger의 기존 JSON 스키마 필터링 규칙에 위배되지 않는지 대칭성 검증.
