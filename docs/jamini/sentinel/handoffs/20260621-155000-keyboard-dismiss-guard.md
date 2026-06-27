DEX_REVIEW_READY
역할: 잼민이
범위: 키보드 플래싱 및 가상 키보드 숨김 시 일반 모드 미전환 버그 패치 및 자막 쪼그라듬 오류 해결
읽은 파일:
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)

결론:
1. Memberwise Initializer의 프로퍼티 선언 순서 불일치로 발생했던 SwiftUI 컴파일 타임아웃 오류 해결
2. 자막 조절 드래그 시작 시점 앵커(dragStartFrame)의 순서 정렬로 드래그 시 자막 최소 쪼그라듬 현상 해결
3. 명시적 키보드 숨김(iPad 가상 키보드 닫기) 시점의 `hasPendingExplicitKeyboardHide` 가드를 `updateKeyboardHeight` 에 도입하여, 키보드가 닫혔음에도 simulated height로 강제 유지 및 편집 모드가 유지되던 오동작 해결. 이제 키보드 닫기 시 무조건 편집 세션이 정상 닫히고 일반 모드(`.normal`)로 복구됨.

findings:
- `keepsKeyboardLockedDuringTextEditing`가 항상 `true`를 반환하도록 설계되어 있어, 키보드가 80 이하로 내려가면 무조건 simulated height로 강제 덮어쓰고 조기 리턴하던 루프가 존재했음.
- 이로 인해 명시적 키보드 숨김(`hasPendingExplicitKeyboardHide = true`)인 상황에서도 키보드가 복원되려 하거나 편집 세션이 dismiss되지 않았던 것임.
- 이에 `!textInputNavigationController.hasPendingExplicitKeyboardHide` 가드를 updateKeyboardHeight 내의 preserveKeyboard... 호출 조건식 두 곳에 보강함.

덱스 확인 포인트:
- iPad 실기기에서 가상 키보드의 우측 하단 닫기 버튼 탭 시, 정상적으로 자막 편집창이 종료되고 타임라인 편집 모드가 일반모드로 빠지는지 수동 검증.
