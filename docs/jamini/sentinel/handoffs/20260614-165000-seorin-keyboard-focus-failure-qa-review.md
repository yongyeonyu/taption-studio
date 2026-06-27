DEX_REVIEW_READY
역할: 서린 (QA)
범위: Subtitle Editor Edit-Mode Keyboard/Focus Dismissal Failure Analysis

# Handoff Report — Subtitle Editor Edit-Mode Keyboard/Focus Failure

## 1. Observation
- 자막 에디터 편집 모드에 진입한 직후, 소프트웨어 키보드가 팝업되었다가 즉시 내려가며 `.normal` 상태로 편집이 강제 해제(Dismiss)되는 현상이 식별되었습니다.
- 또한, 자막 세그먼트 간의 빠른 포커스 이동이나 화살표 키 네비게이션 시에도 편집 모드가 불시에 resigned되는 현상이 발생하여, 덱스(Codex)의 키보드 보존(Keyboard Retention) 및 포커스 획득 쉴드(Focus Acquisition Shield) 매커니즘의 오작동 지점을 분석했습니다.

## 2. Logic Chain & Root-Cause Candidates

자막 에디터 편집 모드 진입 직후 키보드가 즉시 내려가며 normal 상태로 취소되는 3가지 유력한 루트코스(Root-Cause) 후보는 다음과 같습니다.

### 후보 1: 비동기 unregister 및 blur 이벤트 레이스 (Asynchronous Unregister Race)
- 텍스트 입력창이 새로운 포커스를 얻어 `register` 되기 전, 혹은 포커스를 교환하는 찰나의 순간에 이전 세그먼트 뷰가 unmount되며 `dismantleUIView` 혹은 `textViewDidEndEditing`이 트리거됩니다.
- 이 과정에서 `textInputNavigationController.unregister`가 호출되는데, 이때 비동기 딜레이로 인해 포커스 양도(Transfer) 플래그들이 이미 클리어되었거나 매칭되지 않는 상황이면 `clear()`가 트리거됩니다.
- `clear()`는 `deactivateKeyboardRetentionImmediately()`를 동작시켜 `KeyboardRetentionUITextField`를 resign 시키고, 결국 키보드가 즉시 닫히면서 `dismissActiveSubtitleEditor()`를 때리는 편집 강제 종료 흐름이 유발됩니다.

### 후보 2: uiView.window가 nil일 때의 BecomeFirstResponder 지연 공백 (Window Attachment Delay Gap)
- `SubtitleMultilineTextInputView.swift` 106~118라인을 보면, 뷰가 마운트될 때 `uiView.window`가 `nil`이면 `becomeFirstResponder()`가 즉시 실행되지 못하고, `DispatchQueue.main.asyncAfter(deadline: .now() + 0.05)`로 50ms 뒤에 실행이 지연됩니다.
- 이 **50ms의 공백(Gap)** 동안 `activeTextView`는 비어 있는 상태(`nil`)로 방치되며, 키보드 또한 팝업 전 상태이므로 `KeyboardNavigationOverlayPolicy`에서 active 상태로 감지하지 못하고 WillHide 알림과 함께 `shouldDismissEditingOnSoftwareKeyboardHide` 조건이 만족되어 버려 편집 모드가 사전 종료됩니다.

### 후보 3: Hardware / Software 키보드 감지 및 Height Churn
- 물리 키보드가 연결되어 있거나 블루투스 키보드 전환 상황에서 `keyboardHeight`가 80px 이하로 일시 감지되거나, `isKeyboardRetentionActive`가 풀리는 시점이 겹쳐 `onChange(of: textInputNavigationController.isKeyboardRetentionActive)` 클로저에서 `finalizeKeyboardDismissIfNeeded()`가 오발되어 편집 모드가 성급히 종료됩니다.

---

## 3. False-Positive Keyboard Hide Guard Vulnerability (가드 취약점)

`KeyboardNavigationOverlayPolicy`의 `shouldDismiss...` 및 `shouldFinalize...` 메소드는 키보드가 닫힐 때 다음과 같이 편집 유지 여부를 방어(Guard)합니다.

* **취약점 A (비동기 State 동기화 갭)**:
  - `isSubtitleEditorTextFocused` 상태는 SwiftUI 바인딩에 의존하므로, UIKit `UITextView` 포커스 상태가 해제되는 시점과 SwiftUI State가 반영되는 시점 사이에 시간차가 존재합니다.
  - 텍스트뷰 포커스가 풀리기 전에 키보드 Hide 알림이 감지되어 `isSubtitleEditorTextFocused`가 이미 `false`로 변해 있다면, `shouldDismissEditingOnSoftwareKeyboardHide` 내의 `isSubtitleEditorTextFocused` 방어막이 뚫리게 됩니다.
* **취약점 B (완료 플래그의 조기 클리어)**:
  - 새 텍스트뷰가 완전히 포커스를 받기 직전인 `textViewDidBeginEditing` 시점에서 `completeSubtitleEditorTransferIfNeeded`가 실행되어 `pendingSubtitleEditorTransferTargetID = nil`로 클리어됩니다.
  - 이 플래그가 클리어된 직후, 이전 텍스트뷰의 지연된 blur/unregister가 도달하면 `hasPendingSubtitleEditorTransfer`가 `false`가 되어, 키보드가 닫힐 때 `shouldDismiss...`가 `true`를 반환해 버리는 설계적 구멍(Leaky Abstraction)이 발생합니다.

---

## 4. Focused Verification Plan (꼭 돌려야 할 테스트)

1. **`EditorTextInputNavigationControllerTests`**:
   - `testFocusTransferShieldPreventsFocusLossDuringTransfer`: 자막 전환 시 임시 포커스 유실이 쉴드에 의해 안전하게 무시되는지 검증.
   - `testKeyboardRetentionPreservesFirstResponder`: 텍스트뷰 등록 해제 시 리텐션 필드가 First Responder를 안정적으로 인계받는지 검증.
   - `testUnregisterStaleTextViewDoesNotClearActiveState`: 새 뷰 등록 완료 후 도달한 이전 뷰의 stale unregister가 clear를 트리거하지 않는지 검증.
2. **`SubtitleTimelineRowsTests` 및 `ContentViewModelTests`**:
   - `beginSubtitleTextEditingCommon` 통합 헬퍼 호출을 통한 편집 진입 라이프사이클 무결성 검증.
   - 화살표 키 네비게이션 시 `pressesBegan`을 통한 키보드 활성 유지 검증.
3. **Automated Testing Execution Command**:
   ```bash
   xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -quiet
   ```
