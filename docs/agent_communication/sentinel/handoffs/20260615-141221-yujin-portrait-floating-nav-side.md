# DEX_REVIEW_READY

- **역할**: 유진 (editor workflow / interaction clarity)
- **범위**: portrait floating navigation side
- **읽은 파일**:
  - [EditorInterfaceSettings.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorInterfaceSettings.swift)
  - [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
  - [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
  - [FloatingKeyboardNavigationOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/FloatingKeyboardNavigationOverlayView.swift)

---

## 결론 및 Findings
iPad 세로모드에서의 플로팅 키보드 네비게이션 버튼 기본 위치 분기(좌/우) 및 설정 값 연동 처리를 위한 설계 검토 결과입니다. (구현 없음)

1. **defaultCenter 인터페이스 확장**: `KeyboardNavigationOverlayPolicy.swift` 80라인 `defaultCenter`에 `isPortrait` 및 `toolColumnSide` 매개변수를 추가하여, 기존 우측 고정 계산을 기기 세로 방향 여부와 사용자 설정(`trackpadToolColumnSide`) 값에 따라 좌/우 분기 처리하도록 확장해야 합니다.
2. **세로모드 좌/우 정렬 로직**: `isPortrait`가 참일 때, `toolColumnSide == .left`이면 x좌표를 `halfWidth + edgePadding` (왼쪽)으로, `.right`이면 `containerSize.width - halfWidth - edgePadding` (오른쪽)으로 설정합니다. (기본값은 왼쪽으로 정렬)
3. **호출부 및 오버레이 뷰 바인딩 갱신**: `EditorCanvasView+Keyboard.swift` 55라인 부근 및 `FloatingKeyboardNavigationOverlayView.swift` 내부에서 현재 화면 크기 대비 세로 비율 여부와 `editorInterfaceSettings.trackpadToolColumnSide` 상태값을 인수(arguments)로 확장하여 center binding 계산에 매핑해 줍니다.
4. **가장 작은 Test 포인트**: `KeyboardNavigationOverlayPolicyTests.swift`에 세로 가상 해상도를 주입하고 `toolColumnSide`가 `.left`일 때와 `.right`일 때 각각 기본 x좌표가 좌측 끝과 우측 끝으로 알맞게 분기 계산되는지 유닛 테스트 단언문으로 검증합니다.
