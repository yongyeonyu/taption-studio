DEX_REVIEW_READY
역할: 유진
범위: edit-mode << >> row navigation should keep keyboard alive & portrait lock removal (EditorCanvasView+Keyboard.swift, TrackpadSpecialTouchAreaView.swift, VideoTimelinePanels.swift)
읽은 파일:
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [TrackpadSpecialTouchAreaView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)

결론:
자막 편집 모드에서 특수 터치 버튼 `<<`/`>>` 탭 시 플레이헤드 이동과 텍스트 필드 포커스 전이가 키보드 강제 Resign(dismiss) 없이 자연스럽게 유지되도록 하는 Retain 설계 및 세로 LOCK UI의 완전 제거에 따른 코드 클린업 대상, 그리고 이에 동반될 수 있는 회귀 취약 지점(Regression Seams)과 테스트 검증 모델(Test Angles)을 정적 리뷰 완료했습니다.

findings:

### 1. 자막 편집 중 `<<` / `>>` 탭 시 키보드 유지 (Keep Keyboard Alive)
- **현상 및 문제점**:
  - `TrackpadSpecialTouchAreaView.swift` 에서 `isEditingText = true` 일 때 `<<`/`>>` 버튼 탭 시 `onScriptPrevious()` / `onScriptNext()` 콜백이 기동되나, `VideoTimelinePanels.swift` 364~372줄을 보면 이 콜백들이 `callbacks.onSelectPreviousVoiceScriptSegment()` 에 바인딩되어 있어 일반 자막 편집 중에는 오작동하거나 텍스트 포커스 흐름을 끊어 키보드를 내려앉게 만듭니다.
- **해결을 위한 최소 패치 지점**:
  - `VideoTimelinePanels.swift` 의 `onScriptPrevious` / `onScriptNext` 바인딩 클로저 내에서, `context.editingSubtitleID != nil` (일반 자막 편집 중)인 경우 `callbacks.onKeyboardNavigationMovePrevious()` / `onKeyboardNavigationMoveNext()`를 호출하여 `moveToPreviousSegment()` / `moveToNextSegment()` 체인과 연결합니다.
  - `EditorCanvasView+Keyboard.swift` 의 `moveToPreviousSegment()` 및 `moveToNextSegment()` 호출 직전에 `textInputNavigationController.prepareTextEditingTransferIfNeeded(to: targetID)`를 명시적으로 선언하여, 비동기 blur 노티피케이션이 도착하더라도 `isKeyboardRetentionActive` 락 가드와 `pendingSubtitleEditorTransferTargetID` 쉴드가 즉시 작동해 키보드 Life가 붕괴되지 않도록 유기적으로 잠급니다.

### 2. 세로 LOCK 제거 잔재 클린업 (Portrait Lock Removal)
- **현황**:
  - 세로 LOCK 기능이 전면 삭제됨에 따라 `keepsKeyboardLockedDuringTextEditing`는 항상 `false`를 반환하도록 고정되었습니다.
- **최소 패치 지점**:
  - `EditorCanvasView+Keyboard.swift` 369~380줄의 `keepsKeyboardLockedDuringTextEditing` 및 `preserveKeyboardForLockedEditingIfNeeded()` 메서드를 완전히 제거합니다.
  - 314~318줄의 `keepsKeyboardLockedDuringTextEditing` 관련 분기문도 함께 정리하여, 락 버튼 상태값에 의존하지 않고 순수하게 포커스 전이 시그널 계약(isKeyboardRetentionActive)으로만 키보드를 유지하도록 코드를 경량화합니다.

### 3. 회귀 취약성 지점 (Likely Regression Seams)
1. **비동기 Blur 신호의 이중 전이 타이밍**:
   - `beginSubtitleTextEditingCommon` 과정에서 신규 세그먼트 ID로 `editorMode`를 변경할 때, 이전 세그먼트 UITextField의 `resignFirstResponder`가 비동기적으로 던지는 Blur 신호(`handleTextFocusChanged`)가 `prepareTextEditingTransferIfNeeded` 완료보다 앞서거나 늦게 도착할 때 생기는 런루프 틱 차이로 인해 키보드가 일시적으로 깜빡이며 내려갔다 오는 바운싱 회귀 가능성이 있습니다.
2. **SwiftUI Button의 First Responder 탈취**:
   - `TrackpadSpecialTouchAreaView` 내의 버튼 탭 제스처 시점에 iOS 시스템이 포커스를 버튼(SwiftUI 내부 View)으로 일시 전이하려 시도할 수 있으므로, 탭 응답 직전에 텍스트 필드 First Responder 쉴드가 안전하게 감싸고 있어야 합니다.

### 4. 검증 관점 (Test Angles)
- **Navigation Flow Focus State Assertion**:
  - `moveToPreviousSegment` 시나리오를 모사하여, target segmentID로 포커스 전이가 진행 중일 때 비동기 blur가 전달되어도 `editorMode`가 `.normal`로 내려가지 않고 `.transferring` 상태를 온전히 보존하는지 단언 검증하는 단위 테스트 설계.
- **Lock 속성 제거 컴파일 무결성 검증**:
  - `EditorInterfaceSettings.swift` 및 테스트 파일 전체에서 `portraitKeyboardLocked` 프로퍼티와 헬퍼 메서드를 완전 제거한 뒤 build warning 및 error가 없는지 체크하는 clean build verification.

defer:
- `moveToPreviousSegment` 전이 완료 후 target text field로의 포커스 복원 시 발생하는 iOS 특유의 keyboard layout animation flicking 현상 튜닝은 post-release 백로그로 유보(Defer)합니다.

덱스 확인 포인트:
1. `VideoTimelinePanels.swift` 에 `onKeyboardNavigationMovePrevious` 및 `onKeyboardNavigationMoveNext` 콜백 통로가 누락 없이 연결되는지 점검.
2. `prepareTextEditingTransferIfNeeded` 기동 후 `handleTextFocusChanged`가 유입되는 비동기 전이 마진 기간 동안 `cancelPendingSubtitleEditorTransfer`가 함부로 실행되어 전이를 깨뜨리지 않는지 타이밍 검증.
