DEX_REVIEW_READY
역할: 유진
범위: keyboard lock and special direction widget layout
읽은 파일:
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [FloatingKeyboardNavigationOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/FloatingKeyboardNavigationOverlayView.swift)
- [TrackpadSpecialTouchAreaView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift)
- [EditorWidgetLayout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorWidgetLayout.swift)

결론:
가로/세로 모드 모두에서 floating buttons를 fixed widget으로 통합하고, 키보드 락(LOCK) 메뉴를 추가하여 키보드 지속성을 강제하며, 가로 모드의 에디터/룰러/웨이브폼 높이를 축소하기 위해 필요한 likely owners와 risks 분석 리포트입니다.

findings:
1. **Both Orientations Fixed Widget 통합 Seam**:
   - `KeyboardNavigationOverlayPolicy.usesFixedTouchWidgetNavigation` 내의 `containerSize.height > containerSize.width` 제약을 제거해야 합니다.
   - **Risks**: 가로 모드에서는 터치패드 세로 높이가 좁아 `fixedTouchWidgetSide` 크기가 최소화(`fixedWidgetMinimumSide`인 78pt 부근)될 때, 버튼들 간 터치 타깃이 겹치거나 오버플로우가 생길 수 있습니다.
2. **Keyboard LOCK Menu Item & Persistence Seam**:
   - `ContentViewModel` 및 `EditorInterfaceSettings`에 `isKeyboardLockActive: Bool` 상태 변수를 도입해야 합니다.
   - `EditorTextInputNavigationController` 내 `deactivateKeyboardRetentionImmediately()` 등에서 `isKeyboardLockActive`가 `true`이면 `resignFirstResponder()`를 차단하도록 쉴드 연동을 추가합니다.
   - **Risks**: LOCK 상태가 비정상적으로 유지될 때 타임라인 터치로 인한 편집 이탈이나 키보드 내리기가 완전히 불가능해질 수 있으므로, 명시적인 override(예: 화면 닫기, 재생 시작 등) 조건 처리가 누락되지 않아야 합니다.
3. **Landscape Editor/Ruler/Waveform Height 축소 Seam**:
   - `EditorWidgetLayout.swift` 내 `makePadLandscapeLayout`에서 `waveformHeight = size.height * 0.12` 비율을 낮추고, 룰러 높이 상수(`rulerHeight = 46` 및 관련 비선형 오프셋 수식)를 축소해야 합니다.
   - **Risks**: ruler height를 줄일 때 시간/프레임 텍스트 레이블이 잘리는 클리핑(clipping)이 발생할 수 있으며, 플레이헤드 및 slice handle(빨콩) 등의 Y축 얼라인먼트 수식이 탈조되어 비주얼 포인터 정렬 오차가 발생할 위험이 높습니다.

focused test suggestions:
- **KeyboardNavigationOverlayPolicyTests**: 가로/세로 모드에서 모두 fixed widget 사용이 올바르게 켜지는지 정책 검증.
- **EditorTextInputNavigationControllerTests**: LOCK 활성화 시 blur/dismiss 신호를 받아도 키보드 retention 상태가 파괴되지 않고 유지되는지 단위 테스트.
- **EditorWidgetLayoutTests**: 가로 모드 specs 빌드 시 줄어든 waveformHeight가 정상 반영되고 minimum segment height 한계선과 충돌하지 않는지 검증.

defer:
- 가로 모드 fixed widget의 최소 높이 충돌 시 뷰포트를 위로 리프팅하여 safe-area를 무시하는 layout auto-shift 처리는 차후 레이아웃 피드백 수집 후 구현으로 이관(defer).

덱스 확인 포인트:
- LOCK 토글 UI를 `TrackpadSpecialTouchAreaView` 하단 row에 배치하는 구조 및 룰러 높이 축소 시 발생할 수 있는 플레이헤드 Y좌표 오차를 방지하기 위해 center 계산 공식을 룰러 높이 종속형으로 단일화하는 설계 방향에 대해 검토해 주십시오.
