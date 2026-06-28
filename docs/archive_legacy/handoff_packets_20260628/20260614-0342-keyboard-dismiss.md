DEX_REVIEW_READY
역할: 한결 (Architecture & State Quality Audit)
범위: subtitle editor floating up/down dismiss
일시: 2026-06-14 03:42

읽은 파일:
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [FloatingKeyboardNavigationOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/FloatingKeyboardNavigationOverlayView.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [KeyboardNavigationOverlayPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/KeyboardNavigationOverlayPolicyTests.swift)

결론:
* **원인**: 플로팅 위/아래 화살표를 빠르게 탭하여 자막 줄 간 포커스를 바꿀 때, 이전 자막 줄 텍스트 뷰의 포커스 해제(`resignFirstResponder`)로 인해 UIKit 내부 큐에 예약되었던 `keyboardWillHideNotification`이 **새로운 자막 줄이 포커스를 온전히 획득(`becomeFirstResponder`)한 직후에 뒤늦게 유입되는 레이스 컨디션(Race Condition)**이 발생합니다.
* **오작동 지점**: 이때 `handleKeyboardWillHide()`가 격발되며, 이미 새로운 줄로 포커스 이동이 끝났으므로 `pendingSubtitleEditorTransferTargetID`와 `keyboardNavigationInteractionSourceID`가 모두 `nil` 상태입니다. 이 때문에 `shouldDismissEditingOnSoftwareKeyboardHide`가 `true`를 반환하게 되고, 결국 `dismissActiveSubtitleEditor()`가 최종 호출되어 편집 모드가 강제 해제되며 키보드가 닫히게 됩니다.

findings:
#### 🛠 가장 작고 안전한 해결 방법 (Smallest Safe Fix - Draft)

실제로 활성 자막 텍스트 뷰 중 하나가 정상 포커스 상태(`isSubtitleEditorTextFocused` 또는 `isTimelineSubtitleTextFocused`가 `true`)에 있다면, 지연되어 날아온 `keyboardWillHide` 알림을 무시하고 편집 모드가 해제되지 않도록 정책 함수를 보강합니다.

**1. [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift#L328-L342) 수정안:**
```diff
     static func shouldDismissEditingOnSoftwareKeyboardHide(
         keyboardHeight: CGFloat,
         isFloatingNavigationInteractionActive: Bool,
         hasPendingSubtitleEditorTransfer: Bool,
+        isSubtitleEditorTextFocused: Bool,
+        isTimelineSubtitleTextFocused: Bool,
         editingSubtitleEditorID: UUID?,
         editingTimelineSubtitleID: UUID?
     ) -> Bool {
+        // If one of the text views has already acquired focus, do not dismiss editing.
+        // This filters out delayed keyboardWillHide notifications from the resigned row.
+        if isSubtitleEditorTextFocused || isTimelineSubtitleTextFocused {
+            return false
+        }
         keyboardHeight > 80
             && (editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil)
             // Floating arrow/control taps are the only allowed software-hide
             // suppression path. Do not broaden this back to stale retention,
             // or the iPad keyboard hide key will refocus the editor.
             && !isFloatingNavigationInteractionActive
             && !hasPendingSubtitleEditorTransfer
     }
```

**2. [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift#L723-L729) 수정안:**
```diff
         if KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
             keyboardHeight: previousKeyboardHeight,
             isFloatingNavigationInteractionActive: textInputNavigationController.keyboardNavigationInteractionSourceID != nil,
             hasPendingSubtitleEditorTransfer: textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil,
+            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
+            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
             editingSubtitleEditorID: editingSubtitleEditorID,
             editingTimelineSubtitleID: editingTimelineSubtitleID
         ) {
```

**3. [KeyboardNavigationOverlayPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/KeyboardNavigationOverlayPolicyTests.swift#L303-L358) 수정안:**
* 테스트 내부의 모든 `shouldDismissEditingOnSoftwareKeyboardHide` 호출 인자에 `isSubtitleEditorTextFocused: false, isTimelineSubtitleTextFocused: false`를 전달하도록 시그니처 래핑을 일치시켜 줍니다.

defer:
* 없음 (구현 패치는 덱스에 양도)

덱스 확인 포인트:
* 지연 노티피케이션 필터링을 위해 `isSubtitleEditorTextFocused`와 `isTimelineSubtitleTextFocused`를 왓치독 판단 지표로 채택하는 위 수정안의 안전성 검토.
* 컴파일 빌드 및 `KeyboardNavigationOverlayPolicyTests` 유닛 테스트 정상 통과 여부 확인.
