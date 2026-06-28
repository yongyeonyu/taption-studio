DEX_REVIEW_READY
역할: 유진
범위: landscape timeline edit input + fixed keyboard widget
읽은 파일:
- [TimelineTrackpadGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift)
- [TimelineTrackpadTouchSurface.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [FloatingKeyboardNavigationOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/FloatingKeyboardNavigationOverlayView.swift)
- [EditorCanvasView+SubtitleSegmentEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)

결론:
가로/세로 timeline 텍스트 편집 중에도 타임라인 제스처와 자막 경계 핸들을 상시 허용하고, floating 키보드 네비게이션을 터치패드 내 fixed touch-widget 형태로 일원화하며, widget 중앙 버튼을 "Enter" 동작(편집 커밋/Resign)으로 라우팅하기 위한 Seam 설계 및 검토입니다.

findings:
1. **가로/세로 텍스트 편집 중 제스처/핸들 상시 허용 Seam**:
   - **Boundary Handles**: `SubtitleFrameTrackView.swift` 내의 `context.editingSubtitleID == nil` 제약을 해제하여, 가로/세로 텍스트 편집 중에도 다이아몬드/화살표 경계 조정 핸들을 상시 렌더링하고 제스처를 활성화해야 합니다.
   - **Trackpad Gestures**: `TimelineTrackpadTouchSurface.swift`에서 `onTouchShouldDismissEditing`은 이미 `false`로 suppression 되어 있으나, `allowsHitTesting`이나 viewport update 콜백 중 `dismissPortraitEditingForTouchpadInput()`이 편집을 강제 해제하지 않도록 안전하게 유지되고 있는지 재검토가 필요합니다.
2. **Fixed Touch-Widget 통합 및 Center Enter 구현 Seam**:
   - **usesFixedTouchWidgetNavigation**: `KeyboardNavigationOverlayPolicy.swift`에서 가로 모드 통합을 위해 `usesFixedTouchWidgetNavigation` 내 `containerSize.height > containerSize.width` 조건문을 제거하여 가로/세로 편집 모두 fixed widget을 사용하도록 강제합니다.
   - **Fixed Widget Center button**: `KeyboardNavigationFixedWidgetView` 중앙의 Circle 영역을 `Button`으로 감싸고 `Image(systemName: "keyboard.return")` 아이콘과 함께 `onCommitEnter` 콜백을 바인딩하여, 클릭 시 활성 텍스트 필드의 `resignFirstResponder()` 및 편집 완료 처리를 트리거합니다.

놓칠 수 있는 조건 및 예외:
- **가로 모드 높이 제약에 따른 찌그러짐**: 가로 모드에서는 터치패드 높이가 좁아 `KeyboardNavigationFixedWidgetView`의 sideLength가 최소 제한인 `fixedWidgetMinimumSide (78pt)`로 클램프될 때, 버튼 크기와 터치 히트 박스가 겹치거나 텍스트 영역을 침범하지 않는지 검증해야 합니다.
- **제스처 충돌(Accidental Dismiss)**: 타임라인 줌/팬 제스처 중 텍스트 필드의 Focus가 원치 않게 blur되어 키보드가 내려가거나 세션이 종료되는 side-effect를 방지하기 위해 `handleTextFocusChanged` 방어막을 꼼꼼히 연동해야 합니다.

defer:
- Center Enter 클릭 시 단순 Resign 외에 "자동 줄바꿈(Auto Wrapping) 또는 다음 세그먼트 생성"과 같은 복합 커밋 파이프라인 연동은 별도 UX 상세 사양 정의 후 구현하도록 이관(defer).

덱스 확인 포인트:
- 가로 모드에서도 floating overlay window를 완전히 내리고 터치패드 내 fixed widget으로 100% 통합하는 레이아웃 배치 구조의 적절성을 확인해 주십시오.
