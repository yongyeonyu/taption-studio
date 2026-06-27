DEX_REVIEW_READY
역할: 서린
범위: EditorTextInputNavigationController.swift, EditorCanvasView+Keyboard.swift, latest iPad keyboard-hide failure logs
읽은 파일: ios/Taption/UI/Release/EditorCanvasView.swift, ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift, ios/Taption/UX/Release/EditorTextInputNavigationController.swift, ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift
결론:
- iPad 가상 소프트웨어 키보드 우하단의 '키보드 숨김(Dismiss Keyboard)' 버튼 터치 시 발생하는 오류(miss)의 리스크는 **Routing Failure (에디터 상태 고착)**와 **Focus-Retention Teardown Failure (포커스 예약 데이터 잔존에 따른 오작동)** 두 가지 유형으로 분류됩니다.

findings:
1. **Routing Failure (라우팅 상태 고착 리스크)**
   - **동작**: 키보드 숨김 버튼 터치 시 시스템은 `keyboardWillHideNotification`을 보내며 `EditorCanvasView.swift` 내부의 `handleKeyboardWillHide()`가 실행됩니다.
   - **문제**: 만약 키보드 강제 잠금 상태(`keepsKeyboardLockedDuringTextEditing == true`)이거나 네비게이션 화살표 탭 등 플로팅 조작이 겹쳐 `shouldDismissEditingOnSoftwareKeyboardHide`가 `false`를 리턴하는 경우, 키보드는 물리적으로 사라지지만 에디터 라우팅 모드는 `.normal`로 강등(dismiss)되지 못하고 여전히 `.editingTimeline`에 고착됩니다.
   - **결과**: 사용자는 편집 UI에 갇힌 채 다음 번 클릭 시 텍스트 뷰가 정상적으로 복구되지 않거나 포커스를 재획득할 수 없는 먹통 상태를 유발합니다.

2. **Focus-Retention Teardown Risk (포커스 예약 데이터 잔존 리스크)**
   - **동작**: 명시적으로 키보드가 숨겨진 상황이므로, `finalizeKeyboardDismissIfNeeded()`의 `keyboardDidHideNotification` 핸들러가 수행되어 `textInputNavigationController.clear()`를 거쳐 포커스 예약 상태들이 완전히 teardown(정리)되어야 합니다.
   - **문제**: 그러나 `explicitKeyboardHideDismissedEditingBeforeDidHide`가 `false`로 평가되거나 `hasEditingSession`이 남은 경우, `textInputNavigationController.clear()`가 호출되지 않고 바이패스됩니다.
   - **결과**: `queuedVerticalNavigationTargetID` 및 `focusAcquisitionShieldSegmentID` 같은 데이터가 해제되지 않고 Retention(유지)되어, 사용자가 추후 임의의 타임라인 세그먼트나 영역을 탭했을 때 의도치 않게 키보드가 다시 팝업(Refocus)되거나 텍스트 전송(Transfer)이 오동작하는 side-effect를 낳게 됩니다.

수정 제안 (최소 patch 방향):
- iPad 가상 키보드 숨김 버튼 터치와 같이 명시적인 시스템 키보드 숨김 알림이 발생하고, 실제 텍스트 뷰 포커스가 풀린 상태(`!isSubtitleEditorTextFocused && !isTimelineSubtitleTextFocused`)라면, `isKeyboardPersistenceLocked` 설정 여부와 상관없이 라우팅 상태를 `.normal`로 즉시 강제 릴리즈하고 `textInputNavigationController.clear()`를 전면 호출하여 펜딩 상태를 완전히 파괴(Teardown)해야 합니다.
