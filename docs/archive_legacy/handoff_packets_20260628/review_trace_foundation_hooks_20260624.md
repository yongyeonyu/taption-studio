DEX_REVIEW_READY
역할: 서린
범위: Timeline 주요 클래스 내 P0 trace foundation hook 안전성 검토 및 테스트 누락 위험 진단
읽은 파일: [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift), [TimelineRenderPacket.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift), [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift), [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
결론: ADOPT

findings:
- **1. TimelineMetalSurfaceView (MTKView 렌더러)**:
  - **안전한 trace hook 삽입 위치**:
    - `Coordinator.draw(in:)` 시작 부분의 packet/device guard 바로 아래.
    - `updateStaticVertexBufferIfNeeded` 내부에서 `signature != staticGeometrySignature` 가 만족되어 static geometry를 리빌드하는 조건식 분기 진입부.
  - **테스트 누락 위험**:
    - Metal의 `draw(in:)`은 재생 시 최대 120Hz 속도로 매 프레임 동작하므로, hook 내부에서 동기 파일 I/O나 무거운 String format parsing을 수행할 경우 메인 렌더링 루프를 block하여 120Hz 타임라인 프레임 드랍(hitch)을 유발하게 됨. 로깅은 반드시 lock-free ring buffer나 async queue로 offload해야 함.

- **2. TimelineRenderPacket (렌더 패킷 및 프리미티브 캐시)**:
  - **안전한 trace hook 삽입 위치**:
    - `TimelineRenderPacket.make` 정적 팩토리 메서드 내부, primitives가 확정된 직후.
    - `TimelineRenderPacketSegmentPrimitiveCache.primitives(...)` 함수 내에서 `cachedKey == key` 가 일치하지 않아 캐시 미스(`cacheMissCount += 1`)가 발생해 `makePrimitives`를 실제로 태우는 지점.
  - **테스트 누락 위험**:
    - SwiftUI body 재평가 시 패킷이 매우 잦은 주기로 재생성되므로, 로깅 rate-limiting이 부재할 경우 log queue overflow 및 테스트 단언(waitForTimelinePlaybackMetricSummary) 타임아웃 오동작 실패 위험이 있음.

- **3. TimelineViewportCanvas (타임라인 재생 캔버스)**:
  - **안전한 trace hook 삽입 위치**:
    - `TimelineViewportCanvas.swift` 내의 `CADisplayLink` tick 핸들러(`displayLinkDidTick`) 및 playback frame drop 판정을 담당하는 `recordDisplayLinkHitchIfNeeded` 메서드 도입부.
  - **테스트 누락 위험**:
    - 재생 상태가 변하거나 (`context.isPlaying`) aspect ratio가 변경되어 displayLink가 일시정지(`isPaused = true`)되는 임계 상태에서 로깅 유실 시, 재생 메트릭 수집기가 펜딩되어 테스트가 멈출 우려가 있음.

- **4. EditorCanvasView (에디터 통합 조율)**:
  - **안전한 trace hook 삽입 위치**:
    - `handleKeyboardWillHide()` 및 `finalizeKeyboardDismissIfNeeded()`의 early return 가드 바로 다음.
    - `.onReceive`를 통해 `keyboardWillHideNotification` 및 `keyboardDidHideNotification`을 전달받아 상태 결정을 위임받기 직전.
  - **테스트 누락 위험**:
    - 키보드가 닫히거나 에디터가 언마운트되는 `.onDisappear` 시점에 펜딩된 trace task 및 listener가 명시적으로 취소(nil 처리)되지 않으면 댕글링 참조 및 메모리 누수 테스트 크래시 위험이 큼.

- **5. EditorTextInputNavigationController (키보드 및 포커스 라이프사이클)**:
  - **안전한 trace hook 삽입 위치**:
    - `register(textView:mode:segmentID:)` 및 `unregister(textView:segmentID:)` 의 상태 변경 직후.
    - `beginExplicitKeyboardHideRequest` 및 `consumeExplicitKeyboardHideIfReady` 의 transition phase 분기가 확정되는 transition block 내부.
  - **테스트 누락 위험**:
    - 비동기 grace period 타이머(`pendingKeyboardRetentionReleaseTask`)가 작동하거나 해제되는 순간, thread-safe하지 않은 상태로 trace hook이 공유 상태를 변경/접근하면 Data Race(TSAN) 경고가 유발될 수 있음.

defer:
- 없음 (검토 테스크이므로 구현 지연이나 연기 불필요)

덱스 확인 포인트:
- 위 제안한 5대 핵심 hook 위치와 스레드 안전성(async offloading, rate-limiting) 가이드라인을 P0 trace foundation 설계 문서 및 구현 지침에 선반영하여 빌드/테스트 타겟 정합성을 유지할 것을 제안합니다.
