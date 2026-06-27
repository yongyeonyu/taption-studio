DEX_REVIEW_READY
역할: 서린 (QA / False Confidence / Fixture Truth)
범위: TimelineInputOverlay global canvas keyboard preservation
읽은 파일:
- [SubtitleGlobalCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)

결론:
글로벌 캔버스의 제스처 처리를 UIKit Overlay 경로로 전환할 때, **(1) 터치 시작(`.began`) 시점의 동기식 Navigation 시작 신호 발송, (2) 터치 취소(`.cancelled`) 발생 시의 세션 종료 및 복구(Cancel Recovery)** 라는 두 가지 연동 이음새(Seam)가 충족되어야 기존 SwiftUI의 edit-mode keyboard/focus 보존 정책을 회귀 없이 동일하게 유지할 수 있습니다.

findings:

### 1. Edit-Mode Keyboard/Focus 보존 유지 가능성 검토
*   **SwiftUI 기존 타이밍 분석**:
    *   SwiftUI `DragGesture(minimumDistance: 0)`는 터치가 닿는 즉시 동기적으로 `onChanged`를 거쳐 `beginScrubGestureSessionIfNeeded()` -> `onUserNavigationStarted()` -> `handleTimelineUserNavigationStarted()`를 연쇄 실행합니다.
    *   이 시퀀스가 터치 직후 즉시 선점되어야 `isBoundaryDragKeyboardPreservationActive` 가드가 활성화되어 키보드가 닫히지 않고 편집 모드 포커스가 유지됩니다.
*   **UIKit Overlay 경로 전환 시의 위험**:
    *   만약 `TimelineInputOverlayGlobalCanvasRoutingPolicy.route` 내부에서 터치 이동 변위가 일정 임계값을 넘은 후에만 `startsNavigation = true`를 반환하도록 지연 설계(late binding)되어 있다면, 탭 입력이 일어났으나 스크럽 신호가 전달되지 않아 키보드 보존 가드가 무력화되고 키보드가 껌뻑이며 내려앉는 Churn 현상이 재발합니다.
    *   *해결책*: `preview.phase == .began` 단계에서 무조건 `startsNavigation = true`를 즉시 반환하도록 라우팅 정책을 타이트하게 설계해야 합니다.

### 2. 컴포넌트 간 빠진 콜백 이음새 (Missing Seams) 분석
*   **Scrub Session Leak (세션 고착 데드락) 위험**:
    *   기존 SwiftUI 제스처는 `@GestureState isScrubGestureTouchActive`가 시스템 다이얼로그 팝업 등으로 인해 끊어질 때 `onChange`를 통해 `scheduleScrubGestureCancelRecovery()`를 태워 세션을 안전하게 정리합니다.
    *   UIKit Overlay로 전환하면 이 `@GestureState`를 통한 안전장치가 차단됩니다. 따라서 UIKit `touchesCancelled` 신호가 유실되거나, `TimelineInputOverlayGlobalCanvasRoutingPolicy.route`가 `.cancelled` phase에 대해 `cancelsScrub = true` 신호를 명확하게 리턴하지 않으면, `isScrubGestureActive = true` 상태가 평생 고착되는 데드락이 발생합니다.
    *   *해결책*: `handleTimelineInputOverlayCapturedInput` 내부 분기에 `route.cancelsScrub` 또는 `route.finished`가 성립할 때 무조건 `endScrubGestureSessionIfNeeded()`가 동기식으로 호출되도록 Seam을 완결해야 합니다.

---

### 3. 검증을 위한 덱스 확인 포인트 (DEX Action Gate)

*   **Overlay Touch-Began Navigation Preemption Sync Check**:
    *   UIKit 오버레이에서 글로벌 캔버스 터치 즉시 `onUserNavigationStarted`가 호출되는 시퀀스가 시스템의 키보드 resign 시도보다 빠르게 끝나는지 로그 선후 관계 증명.
*   **Touch Cancellation Cleanup Path Test**:
    *   스크러빙 드래그 중에 시스템 알림창을 띄우거나 인위적으로 제스처를 취소(Cancel)시켰을 때, `isScrubGestureActive`가 지연 없이 `false`로 클리어되어 다음 스크럽이 정상 작동하는지 복구 실증.
