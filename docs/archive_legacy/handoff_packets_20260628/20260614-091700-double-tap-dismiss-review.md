# DEX_REVIEW_READY

역할: 한결
범위: ios/Taption/UI/Release/SubtitleEditorRowView.swift, ios/Taption/UI/Release/SubtitleEditorRowComponents.swift, ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift, ios/Taption/UI/Release/EditorCanvasView.swift, ios/Taption/UX/Release/SubtitleEditorTapGesturePolicy.swift, ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift, ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift, ios/Taption/UX/Release/EditorTextInputNavigationController.swift

읽은 파일:
- ios/Taption/UI/Release/SubtitleEditorRowView.swift
- ios/Taption/UI/Release/SubtitleEditorRowComponents.swift
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
- ios/Taption/UI/Release/EditorCanvasView.swift
- ios/Taption/UX/Release/SubtitleEditorTapGesturePolicy.swift
- ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift
- ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift
- ios/Taption/UX/Release/EditorTextInputNavigationController.swift

결론: 자막 에디터에서 더블 탭으로 편집모드 진입 시, 신규 텍스트 뷰(`SubtitleMultilineTextInputView`)가 윈도우에 부착되어 `becomeFirstResponder()`를 비동기 획득(async/asyncAfter 50ms 딜레이)하기 전에, 이전 텍스트 뷰의 resign 및 계층 변화로 인한 stale `keyboardWillHideNotification`이 먼저 처리되어 편집 모드가 즉시 해제(Dismiss)되는 레이스 컨디션이 원인입니다. 신규 편집 진입 시의 트랜잭션 락 기간을 보존하고 쉴드 메커니즘을 강화하는 방향의 최소 안전 패치를 제안합니다.

findings:
1. **Root-Cause Chain (근본 원인 분석)**:
   - 사용자가 자막 행/텍스트를 더블 탭하면 `beginSubtitleEditorTextEditing`이 실행되어 `editorMode`가 `.editingSubtitleEditor`로 변경됩니다.
   - 이에 따라 `forceTextFocus`가 `true`가 되고, `requestTextFocus()`가 비동기(`DispatchQueue.main.async`)로 실행되어 `isTextFocused = true` 상태가 뷰 바인딩에 전달됩니다.
   - `SubtitleMultilineTextInputView`의 `updateUIView`에서는 윈도우 부착 상태(`uiView.window != nil`)를 기다린 후 `becomeFirstResponder()`를 획득하기 위해 `async` 및 `asyncAfter(0.05초)`를 통한 비동기 획득을 진행합니다.
   - 이 포커스 획득 대기 시간(최대 50ms 이상) 동안, 이전 포커스를 쥐고 있던 UITextView의 resign 또는 뷰 계층 전환에 의해 `keyboardWillHideNotification` 또는 `keyboardDidHideNotification`이 먼저 비동기 수신됩니다.
   - `EditorCanvasView`의 `handleKeyboardWillHide`는 `KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide`를 평가하는데, 이 시점에 신규 텍스트 뷰는 아직 `becomeFirstResponder`를 획득하지 못해 `isSubtitleEditorTextFocused`가 `false`입니다.
   - 동시에 `completeSubtitleEditorTransferIfNeeded`가 완료되어 `pendingSubtitleEditorTransferTargetID`가 이미 `nil`로 클리어되었거나 설정 타이밍이 엇갈려 `hasPendingSubtitleEditorTransfer` 쉴드가 존재하지 않습니다.
   - 그 결과 `shouldDismissEditingOnSoftwareKeyboardHide`가 `true`를 반환하여 `dismissActiveSubtitleEditor()`를 실행하고 `editorMode = .normal`로 리셋시켜 편집 모드가 진입 즉시 종료됩니다.

2. **Owner Patch Seams (최소 안전 패치 제안)**:
   - **Seam 1: `EditorTextInputNavigationController` 내 트랜잭션 락 해제 타이밍 지연**
     `completeSubtitleEditorTransferIfNeeded`에서 `pendingSubtitleEditorTransferTargetID`를 `nil`로 즉시 클리어하지 않고, stale keyboard hide notification이 안전하게 소화될 수 있도록 비동기 딜레이(예: 0.15초) 뒤에 해제하도록 지연시킵니다.
   - **Seam 2: `SubtitleMultilineTextInputView` 윈도우 대기 루프 락 연계**
     `uiView.window`가 `nil` 상태로 대기하며 `becomeFirstResponder` 획득을 시도하는 `asyncAfter` 기간 동안, `pendingSubtitleEditorTransferTargetID` 쉴드가 임의로 풀리거나 unregister되지 않도록 락 상태를 명시적으로 연장시킵니다.
   - **Seam 3: `shouldDismissEditingOnSoftwareKeyboardHide` 가드 보완**
     신규 텍스트 뷰의 포커스 전환 과정뿐만 아니라, `isFocused` 바인딩이 들어왔으나 First Responder 획득이 완료되지 않은 미완의 상태에서도 dismiss가 발생하지 않도록 쉴드 판정에 VM 수준의 `forceTextFocus` 혹은 `activeEditingSubtitleEditorID` 매칭 조건을 추가합니다.

3. **False-Confidence Risk (검증 상의 위험 요소)**:
   - **시뮬레이터 하드웨어 키보드 연결 간섭**: Simulator에서 `Connect Hardware Keyboard` 옵션이 켜져 있는 경우 소프트웨어 키보드가 활성화되지 않아 `keyboardWillHideNotification` 및 높이 감지가 실기기와 다르게 흘러갑니다. 이 경우 버그가 재현되지 않아 테스트가 통과된 것으로 오판할 위험이 큽니다.
   - **조치 방안**: 반드시 iPad 실기기(소설가유모씨의 iPad)에서 소프트웨어 키보드를 활성화한 상태로 더블 탭 편집 진입 시나리오를 검증해야 합니다.

4. **필요한 Focused Tests (단위 테스트 추가 설계)**:
   - **`testDoubleTapBeginEditingDoesNotResignImmediate`**:
     더블 탭으로 편집 진입 후 비동기 키보드 resignation 노티가 먼저 인입되었을 때, `pendingSubtitleEditorTransferTargetID` 및 전이 락이 유효하게 작동하여 `.normal` 모드로 강제 dismiss가 발생하지 않는지 검증.
   - **`testKeyboardWillHideIgnoredDuringActiveTransfer`**:
     `KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide`가 `hasPendingSubtitleEditorTransfer`가 `true`인 상태에서 반드시 `false`를 반환하여 편집 붕괴를 가드하는지 검증.

defer: 없음

덱스 확인 포인트:
- `SubtitleMultilineTextInputView`의 포커스 획득 딜레이(`asyncAfter` 50ms) 동안 `pendingSubtitleEditorTransferTargetID`가 해제되는 시점 검토
- `EditorCanvasView`에서 `keyboardWillHideNotification` 수신 시점에 신규 포커스 타겟 쉴드가 유효하게 살아있는지 흐름 추적
