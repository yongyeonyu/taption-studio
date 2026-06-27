DEX_REVIEW_READY
역할: 한결
범위: edit-mode boundary drag keyboard preservation ordering patch review
읽은 파일:
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)

결론:
- 자막 경계 드래그 시 키보드가 깜빡이는(flashing) 현상의 원인은 **실행 및 콜백 호출 순서(Ordering)의 오조작**과 **일반 네비게이션 해제 로직의 무조건적 실행** 때문임을 규명함.
- `boundary preservation`이 `user navigation / normal selection teardown`보다 먼저 시작되도록 콜백 및 메서드 내부 호출 순서를 조정하고, 일반 네비게이션 해제 메서드에 경계 드래그 진행 여부 가드를 추가하는 구체적인 솔기 패치 계획 및 검증 방안을 수립함.

findings:
1. **순서상의 결함 (Ordering Defect)**:
   - `SubtitleFrameTrackGestureManager.beginBoundaryDrag`에서 일반 네비게이션 시작 콜백(`callbacks?.onUserNavigationStarted()`)이 경계 드래그 시작 콜백(`callbacks?.onBeginSubtitleBoundaryDrag(...)`)보다 먼저 실행됨.
   - 이로 인해 `releaseTransientStateForNormalTimelineNavigation`이 먼저 실행되어 키보드 유지(Keyboard Retention)가 강제로 해제(teardown)된 이후에 경계 보존(Preservation) 로직이 뒤늦게 활성화되어 깜빡임이 발생함.
2. **메서드 내부의 순서 결함**:
   - `EditorCanvasView.beginSubtitleBoundaryDragFromTimeline`에서도 `releaseTransientEditingStateForNormalTimelineNavigationIfNeeded`가 `beginBoundaryDragKeyboardPreservation` 호출보다 먼저 배치되어 있음.
3. **가드 조건 누락**:
   - `releaseTransientStateForNormalTimelineNavigation`은 호출 시 `isBoundaryDragKeyboardPreservationActive` 상태인지 확인하지 않고, unconditional하게 `clearBoundaryDragKeyboardPreservation()` 및 `deactivateKeyboardRetentionImmediately()`를 실행하여 상태를 강제 파괴함.

제안하는 최소 패치 솔기 (Proposed Smallest Patch Seams):
1. **`EditorTextInputNavigationController.swift` (`releaseTransientStateForNormalTimelineNavigation`)**:
   - 함수 진입부에 `isBoundaryDragKeyboardPreservationActive` 가드를 추가하여, 경계 드래그 보존이 활성화되어 있을 경우 상태 해제를 억제(suppress)하고 즉시 `false`를 반환하도록 변경.
   ```swift
   @discardableResult
   func releaseTransientStateForNormalTimelineNavigation(reason: String) -> Bool {
       if isBoundaryDragKeyboardPreservationActive {
           logLifecycle(
               phase: "release_transient_state_suppressed_for_boundary_drag",
               fields: ["reason": .string(reason)],
               flush: true
           )
           return false
       }
       // ... 기존 teardown 로직
   }
   ```
2. **`EditorCanvasView+Actions.swift` (`beginSubtitleBoundaryDragFromTimeline`)**:
   - 순서를 변경하여 `beginBoundaryDragKeyboardPreservation`을 먼저 실행한 뒤 `releaseTransientEditingStateForNormalTimelineNavigationIfNeeded`를 호출.
   ```swift
   textInputNavigationController.beginBoundaryDragKeyboardPreservation(...)
   releaseTransientEditingStateForNormalTimelineNavigationIfNeeded(...)
   ```
3. **`SubtitleFrameTrackGestureManager+Drag.swift` (`beginBoundaryDrag`)**:
   - 순서를 변경하여 경계 드래그 콜백을 먼저 실행하고 일반 네비게이션 콜백을 뒤에 실행.
   ```swift
   callbacks?.onBeginSubtitleBoundaryDrag(...)
   callbacks?.onUserNavigationStarted()
   ```

concise risks:
- **드래그 종료 시의 고아(Stale) 상태 누수**: 드래그가 정상 종료되거나 중간에 Cancel/Fail 되었을 때 `isBoundaryDragKeyboardPreservationActive`가 클리어되지 않으면, 이후 키보드가 일반 네비게이션을 통해서도 절대 닫히지 않는 영구 보존 버그가 생길 수 있음. 드래그 종료/리셋 로직에서 클리어 상태를 확실히 환원해야 함.

tests:
- **단위 테스트 추가 (`EditorTextInputNavigationControllerTests.swift`)**:
  - `releaseTransientStateForNormalTimelineNavigationIsSuppressedDuringBoundaryDrag` 테스트 구현.
  - 시나리오:
    1. `beginBoundaryDragKeyboardPreservation`을 호출해 보존 가드를 켬.
    2. `releaseTransientStateForNormalTimelineNavigation` 호출 시 `false` 반환 및 기존 키보드 유지 상태 보존 확인.
    3. 드래그 종료 후 호출 시 `true` 반환 및 정상 해제 확인.
