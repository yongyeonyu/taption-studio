DEX_REVIEW_READY
역할: 한결
범위: normal-vs-edit mode segment interaction isolation plan
읽은 파일:
- [EditorMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorMode.swift)
- [EditorCanvasView+TimelineContextFactory.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift)
- [EditorCanvasView+SubtitleSegmentEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [EditorCanvasActions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasActions.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
결론: 일반 모드 제스처(길이 조절/이동/선택) 도중 갑자기 편집 모드로 강제 복귀하는 현상의 주원인은 `keepsKeyboardLockedDuringTextEditing` 플래그 및 focus retention 정책이 드래그/선택 제스처와 교차될 때 강제로 비활성화되지 않아 발생합니다. 일반 모드 조작(boundary drag, segment move) 시작 시점에 모든 키보드/포커스 보존 락을 명시적으로 해제해야 합니다.

findings:
### 1) 모드 전환 Owner Seam
- **상태 전이 통제**: `EditorCanvasView+SubtitleSegmentEditMode.swift` 내의 `prepareForTimelineSubtitleSelection()` 및 `beginSubtitleTextEditingCommon(...)` 메서드.
- **제스처 상호작용**: `SubtitleFrameTrackGestureManager+Drag.swift` 의 `finishBoundaryDrag` 및 `SubtitleFrameTrackView.swift` 에 래핑된 DragGesture 제어부.
- **포커스 매니저**: `EditorTextInputNavigationController.swift` 가 소유한 `hasPendingExplicitKeyboardHide` 및 `keepsKeyboardLockedDuringTextEditing` 프로퍼티 상태.

### 2) Normal Mode에서 절대 호출되면 안 되는 Edit-Entry Callback
- **호출 금지 대상**:
  - `beginTimelineSubtitleTextEditing(_:syncPlayback:recenterSelection:)`
  - `requestImmediateSubtitleEditTextFocus(to:)` 및 `scheduleDeferredSubtitleEditTextFocus(to:)`
- **오작동 메커니즘**:
  - 일반 모드 제스처가 수행되는 도중에 `isTextFocused` 가 true 상태로 lingering하거나, 스크러빙 제스처가 늦게 릴리즈되는 과정에서 `beginTimelineSubtitleTextEditing` 콜백이 비동기적으로(또는 탭 처리 시점에) 강제 전파되면서 예기치 않은 모드 전이가 유발됩니다.

### 3) Keyboard/Focus Preservation이 Normal Gesture에 섞이는 위험
- **원인 분석**:
  - `keepsKeyboardLockedDuringTextEditing` 은 편집 중 자막 전환 시 키보드 깜빡임을 방지하는 유용한 기능이지만, 드래그 제스처(boundary drag, segment move)나 재생(playback) 중에도 활성화되어 있으면, 드래그가 끝난 시점 또는 탭 시점에 이전 포커스 세션이 복구되며 강제 텍스트 포커스를 유발하게 됩니다.
- **해결 방안**:
  - **제스처 시작 시 디스미스 강제**: boundary drag 시작(`beginSubtitleBoundaryDrag`) 또는 segment move 시작 시점에 `keepsKeyboardLockedDuringTextEditing` 조건을 우회하고 `editorMode = .normal(selectedID: ...)` 로 강제 전이 및 `textInputNavigationController.endKeyboardNavigationInteraction()` 을 명시적으로 호출해야 합니다.

### 4) Focused Test 목록
- `SubtitleFrameTrackGestureManagerTests` (드래그 조작 완료 시 포커스 전이 여부 검증)
- `EditorTextInputNavigationControllerTests` (Fast Navigation 및 Keyboard Retention 해제 라이프사이클 검증)
- `KeyboardNavigationOverlayPolicyTests` (포커스 우회 가이드라인 검증)

defer: (none)
덱스 확인 포인트:
- `EditorCanvasView+SubtitleSegmentEditMode.swift`의 `prepareForTimelineSubtitleSelection` 함수 내에서 `keepsKeyboardLockedDuringTextEditing` 이 켜져 있더라도 드래그나 세그먼트 이동 제스처 시작 시점에는 강제로 `.normal` 모드로 변경하는 예외 처리를 추가해야 합니다.
