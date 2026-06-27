DEX_REVIEW_READY
역할: 한결 (Subtitle Editor Architect)
범위: subtitle edit mode navigation/drag redesign (자막 편집 모드 프리즈 근본 원인 및 리디자인 구조 검토)
읽은 파일:
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
- [FloatingKeyboardNavigationOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/FloatingKeyboardNavigationOverlayView.swift)
- [SegmentTimelineBlockView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift)
- [SegmentTimelineBlockView+Gestures.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SubtitleGlobalCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift)
- [TimelineTrackpadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadView.swift)

결론:
자막 편집모드에서 발생하는 프리즈(Freeze) 및 팅김 현상의 근본 원인은 **연속 터치 시 UIKit의 비동기 UITextView Responder 갱신 사이클이 완료되기 전에 다음 포커스 전환 신호가 유입되어 상태 가드(transferTarget)가 소멸하고 뷰 계층 렌더링 스레드가 오버헤드를 겪는 것**입니다. 이를 해결하기 위해 (1) 연타 시 텍스트 뷰 갱신을 지연시키는 **Index-Map Fast Navigation**, (2) 편집 모드 시 **자막 경계/바디 드래그 비활성화**, (3) 터치패드 감도의 **자막 트랙 표면 스크롤**, (4) 플로팅 버튼 **시각적 눌림 피드백** 리디자인을 안전한 패치 포인트에 적용할 것을 제안합니다.

findings:
1. **자막 편집모드 Freeze & Teardown 근본 원인 (Root Cause)**
   - 플로팅 네비게이션 버튼을 빠르게 연타하면, SwiftUI 뷰 갱신 루프가 이전 자막 텍스트 필드를 소멸시키고 새 필드를 그리는 작업과 UIKit first responder 전이(`become/resignFirstResponder`)가 비동기적으로 동시에 맞물립니다.
   - 이때 이전 필드의 `blur`가 비동기 런루프 상에서 뒤늦게 도달하는데, 이미 다음 탭에 의해 `pendingSubtitleEditorTransferTargetID` 상태가 오버라이트된 상태이므로 transfer 매칭에 실패합니다.
   - 가드가 해제되어 `handleTextFocusChanged` 에서 세션을 닫고 에디터 모드를 `.normal`로 탈출하며 키보드를 해제하고, 이 무거운 스레드 오버헤드가 UI 스레드를 일시적으로 얼어붙게 만듭니다 (Freeze).

2. **요구사항별 리디자인 설계 및 안전한 패치 포인트 (Safe Patch Points)**
   - **요구사항 1: Index-Map Fast Navigation (빠른 인덱스 기반 이동)**
     - *패치 포인트*: [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
     - *설계*: 연속 탭 시 매번 UITextView 포커스를 즉시 전환하지 않고, `isFastNavigating` 상태와 함께 탭된 최종 target ID를 인덱스 맵상에 누적해 둡니다. 입력이 멈춘 시점(예: 250ms debounce 타이머 만료)에 1회만 물리 UITextView 포커스 획득을 비동기로 요청하여 프리즈와 팅김을 예방합니다.
   - **요구사항 2: Segment Surface Pan like Touchpad (터치패드형 세그먼트 드래그/스크롤)**
     - *패치 포인트*: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift) 및 `SegmentTimelineBlockView+Gestures.swift`
     - *설계*: `SubtitleFrameTrackView` 의 `TimelineViewportCanvas` 호출 시 `allowsPan` 및 `allowsPinch`를 활성화(true) 또는 조건부 활성화하고, 세그먼트 배경 영역 드래그 이벤트를 바인딩하여 터치패드의 스크롤 감도(`globalCanvasPanSensitivity`)와 동일하게 `viewportState.contentOffsetX`를 동기화 변경해 줍니다.
   - **요구사항 3: No Boundary/Diamond/Body Move in Edit Mode (편집 모드 시 세그먼트 조작 차단)**
     - *패치 포인트*: `SegmentTimelineBlockView+Gestures.swift` 의 제스처 활성화 바인딩 분기
     - *설계*: 뷰모델의 에디터 모드가 `.editingTimeline` 또는 `.editingSubtitleEditor`일 때, 세그먼트 자체 드래그 및 다이아몬드 핸들 드래그 제스처(`boundaryDragGesture`, `bodyGesture`)를 명시적으로 비활성화(`nil` 또는 `isEnabled = false` 처리)하여 텍스트 수정 중에 시간 경계가 왜곡되는 오작동을 차단합니다.
   - **요구사항 4: Global Canvas Unchanged (글로벌 캔버스 안정성 보존)**
     - *패치 포인트*: [SubtitleGlobalCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift)
     - *설계*: 글로벌 캔버스의 고유 레이아웃과 수명주기는 변경 없이 유지합니다. 단, 편집모드일 때 터치 차단(hitTest) 규칙만 팝업 상태 규칙에 맞춰 오동작 없게 일치시킵니다.
   - **요구사항 5: Visible Button Press Feedback (눌림 피드백 추가)**
     - *패치 포인트*: [FloatingKeyboardNavigationOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/FloatingKeyboardNavigationOverlayView.swift) 내 `DirectionalKeyboardNavigationButton`
     - *설계*: 버튼이 탭되어 `didBeginTouch == true` 인 동안 배경 원의 스케일을 줄이거나(`.scaleEffect(didBeginTouch ? 0.92 : 1.0)`), 불투명도를 조정(`.opacity(didBeginTouch ? 0.75 : 1.0)`)하고, UI 햅틱 피드백(`UIImpactFeedbackGenerator`)을 연동해 시각적/물리적 눌림 반응을 명확히 제공합니다.

defer:
- 디바운스 타이머가 실행되는 동안 키보드 Accessory View를 임시 비활성화하는 등의 UIKit 세부 윈도우 튜닝은 이번 분석 설계에서 제외합니다.

덱스 확인 포인트:
- **Index-Map 성능**: 빠른 이동 도중에는 플레이헤드가 비동기로 따라가지 않고 최종 타겟 지점에만 스냅 정렬되도록 하여 뷰포트 중앙 정렬 오버헤드를 낮추는 보완책을 함께 고려해야 연타 성능이 극대화됩니다.
