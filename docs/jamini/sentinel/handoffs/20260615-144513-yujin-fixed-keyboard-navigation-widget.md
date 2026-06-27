# DEX_REVIEW_READY

- **역할**: 유진 (editor workflow / interaction clarity)
- **범위**: floating keyboard navigation to fixed touch widget
- **읽은 파일**:
  - [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
  - [FloatingKeyboardNavigationOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/FloatingKeyboardNavigationOverlayView.swift)
  - [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)

---

## 결론 및 Findings
세로 편집 모드에서 플로팅 방향 버튼을 터치패드 내 고정 위젯으로 전환하기 위한 연동 Seams 및 위험/검증 포인트 리포트입니다. (구현 없음)

1. **연동 Seam 1 (UIWindow 차단)**: `EditorCanvasView+Keyboard.swift` 92라인의 `KeyboardNavigationWindowBridge` 사용을 세로 통합 편집 모드 시 차단하여, 윈도우 스택 생성 지연 및 포커스 분실을 유발하는 `UIWindow` 우회 경로를 원천 제거합니다.
2. **연동 Seam 2 (터치패드 인라인 임베딩)**: `FloatingKeyboardNavigationOverlayView` 뷰를 `TimelineTrackpadView`가 위치한 터치패드 영역에 직접 고정형 위젯(allowsPositionDrag = false)으로 삽입하고, 클릭 시 뷰모델 액션(`moveKeyboardNavigation...`)을 직접 매핑합니다.
3. **제스처 경합 및 포커스 차단 (위험 1)**: 터치패드 고정 영역 내부의 탭 제스처가 터치패드 고유의 스크롤/줌 제스처와 경합하여 오작동할 수 있으며, 버튼 클릭 시 자막 UITextView의 포커스를 빼앗겨 키보드가 내려가지 않도록 락(Retention) 상태 유지가 필요합니다.
4. **위젯 크기 초과 및 오버플로우 (위험 2)**: 플로팅 오버레이 뷰의 규격(200x200)이 터치패드의 기본 높이(120px~)를 초과하므로 세로모드 전용의 콤팩트 크기 정의(Metric 튜닝) 또는 터치패드 가용 높이의 다이내믹 클램프 보정이 필수적입니다.
5. **가장 작은 Test 포인트**: `KeyboardNavigationOverlayPolicyTests`에 터치패드 고정 위젯용 콤팩트 크기를 인풋으로 주입하는 테스트를 추가하고, 터치패드 높이 경계 내에 위젯 프레임이 안전하게 귀속(bounds clamp)되는지 단언(Assert) 검증합니다.
