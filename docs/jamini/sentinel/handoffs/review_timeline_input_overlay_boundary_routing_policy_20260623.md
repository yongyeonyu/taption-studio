DEX_REVIEW_READY
역할: 한결 (Architecture / State Ownership / Rollback Risk)
범위: TimelineInputOverlay boundary route policy
읽은 파일:
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)
- [TimelineInputRouter.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputRouter.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)

결론:
UIKit `TimelineInputOverlayView`가 자막 경계 핸들의 다이아몬드(`.pairedBoundary`) 및 화살표(`.singleEdge` / `.singleEdgeMove`) 제스처 입력을 캡처하여 SwiftUI 콜백 파이프라인으로 라우팅할 때, **(1) 스크러빙/드래그의 소유권 결합 오동작, (2) 롱프레스 기반 이동 모드 전환의 먹통(Late Binding 결함), (3) 키보드 보존 타이밍 누락에 의한 Churn(키보드 껌뻑임)** 등 3가지 핵심 아키텍처/QA 위험이 식별되었습니다.
이러한 위험을 해제하기 위해, Overlay 뷰단에서 0.4초 롱프레스 상태 머신을 자체 구동하고, 터치 수신 즉시 동기식으로 키보드 보존 콜백을 선 트리거하는 라우팅 정책이 적용되어야 합니다.

findings:

### 1. `.pairedBoundary` vs `.singleEdge`/`.singleEdgeMove` 콜백 소유권(Ownership) 격리 위험
*   **원인**: 다이아몬드 핸들(`.pairedBoundary`)은 좌우 인접 자막 경계를 세트로 묶어 스냅(snapping)하며 변경하는 고유 콜백 세트(`onBeginDrag()`, `onDragChanged()`, `onDragEnded()`)를 가집니다. 반면, 화살표 핸들은 단일 경계 조작(`singleEdge`) 또는 전체 이동(`.singleEdgeMove`) 상태를 매개변수로 싣는 별도의 콜백 세트(`onBeginDrag(behavior)`, `onDragChanged(frame, behavior)`)를 사용합니다.
*   **위험**: UIKit Overlay가 캡처한 터치 이벤트를 단일 채널로 가공하여 발송할 때 두 핸들의 타겟 상태를 구별하지 않고 혼용 발송하면, 자막 경계 연산이 엉뚱한 자막 인덱스를 대상으로 오작동하여 자막 데이터가 뭉개지는 치명적인 정합성 파괴가 발생합니다.
*   **해결책**: `TimelineInputRouter`가 반환한 `TimelineInputHitTarget` 분기 결과에 따라, 다이아몬드 타겟(`pairedBoundary`) 콜백 라우트와 화살표 타겟(`singleEdge`/`singleEdgeMove`) 콜백 라우트를 명확히 수동 캐스팅(격리)하여 밖으로 분기 전달해야 합니다.

### 2. 롱프레스 지연 바인딩(Long-Press Late Binding) 먹통 위험
*   **원인**: 기존 SwiftUI 화살표 제스처는 드래그 0.4초간 이동 거리가 10px 미만일 때 전체 자막 이동 모드(`.singleEdgeMove`)로 진입시키는 `DispatchWorkItem` 타이머를 SwiftUI 뷰 내부에서 관리합니다. UIKit Overlay가 터치를 가로채면 SwiftUI 뷰의 `DragGesture`로 이벤트가 흐르지 않으므로 SwiftUI 단의 롱프레스 타이머가 작동하지 않게 됩니다.
*   **위험**: 사용자가 자막 전체를 드래그해서 위치를 이동하려고 화살표 핸들을 길게 눌러도 아무 반응이 일어나지 않는 이동 기능 불능(UX regression) 상태가 됩니다.
*   **해결책**: 롱프레스 시간 및 이동 거리(travel < 10) 판정 상태 머신을 UIKit `TimelineInputOverlayUIView` 내부로 이전(Late Binding)해야 합니다. 오버레이가 `touchesBegan` 시점에 0.4초 타이머를 띄워 햅틱을 치고, 전이된 `.singleEdgeMove` behavior 신호를 `onDragChanged` 및 `onDragEnded` 콜백에 동적으로 얹어서 SwiftUI로 발송하도록 이관해야 합니다.

### 3. Keyboard Preservation (키보드 유지) 시차 및 껌뻑임(Churn) 위험
*   **원인**: 자막 편집 모드 중 키보드가 열려 있을 때 타임라인 터치 시 키보드가 내려갔다 올라가는 Churn 현상을 방지하기 위해, SwiftUI 제스처 시작 즉시 `onTouchBegan()` 콜백이 호출되어 키보드 고정 구조가 선점되어야 합니다.
*   **위험**: UIKit Overlay의 `touchesBegan` 수신과 SwiftUI로의 비동기 콜백 디스패치 간에 미세한 시차가 발생하거나, 힛테스트 연산 지연에 의해 `onTouchBegan()` 발송 순서가 밀릴 경우, iOS 윈도우 매니저가 키보드 Dismiss 처리를 먼저 실행하여 키보드가 껌뻑이며 내려가는 Churn 회귀가 발생합니다.
*   **해결책**: UIKit Overlay의 `touchesBegan` 콜백 처리 최상단에서 힛테스트 타겟이 `boundaryHandle` 또는 `segment`로 식별되면, 즉시 메인 런루프의 다른 비동기 흐름을 차단하고 **동기식(sync)**으로 `onTouchBegan()`을 선행 발송하여 키보드 포커스 유지를 보장해야 합니다.

---

### 4. 검증을 위한 덱스 확인 포인트 (DEX Action Gate)

*   **Keyboard Focus Preservation Order Verification**:
    *   오버레이 제스처 시작 시 `onTouchBegan()` 호출이 키보드 dismiss 이벤트보다 항상 시퀀스 상으로 선행(pre-empt)하는지 로그로 추적 검증.
*   **Long-Press Timing and Haptic Parity Check**:
    *   오버레이 내부에서 감지된 0.4초 타이머가 만료되었을 때, 실제 디바이스 진동(햅틱)이 울리는 시점과 `singleEdgeMove` 콜백 전송이 완벽히 동기화되는지 실증.
*   **Snapping Magnet Interaction Test**:
    *   `.pairedBoundary` 다이아몬드 드래그 시 좌우 자막의 경계 자석 스냅선(Guideline)이 이전 SwiftUI 레이어와 동일한 프레임 위치에서 튀지 않고 그려지는지 parity 검사.
