DEX_REVIEW_READY
역할: 유진 (Editor Workflow / Interaction Clarity)
범위: Boundary handle input metadata parity
읽은 파일:
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)
- [TimelineInputRouter.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputRouter.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)

결론:
`TimelineInputRouter`의 `hitTest`에 boundary handle의 상세 타입(diamond, arrow) 및 behavior 메타데이터를 추가할 때, 기존 SwiftUI의 오프셋 편향 지오메트리(`offsetX`), 콤팩트 키보드 상태(`preservesKeyboardOnTouch`), 그리고 동적인 롱프레스 제스처 상태(`localIsMovingMode`)와의 **기하학적/동적 불일치(Parity Drift) 위험**이 큽니다.
이 회귀를 방어하기 위해 터치 시작 시점에는 정적 지오메트리 매칭만 캡처하고, 세부적인 behavior(Trim vs Move) 결정 및 프레임 매핑은 드래그 세션 도중 상태 전이에 따라 지연 바인딩(late binding)되도록 구조화해야 합니다.

findings:

### 1. Touch Geometry 불일치 위험 (Geometry Drift)
*   **SwiftUI의 복잡한 오프셋 지오메트리**:
    *   `SubtitleBoundaryArrowHandleView`는 `edge`에 따라 `offsetX` 및 `arrowOffsetX`로 터치 영역을 편향 처리하며, 키보드 유무에 따라 너비가 12px(compact)에서 54px(expanded)까지 극단적으로 가변합니다.
    *   반면 `DiamondHandleView`는 34px 사각형 영역을 정중앙에 고정해서 사용합니다.
    *   *위험*: `TimelineInputRouter` 내에서 단순 고정 톨러런스(`boundaryTolerance = 28px`)로 화살표/다이아몬드 구분 없이 힛테스트할 경우, 실제 화면의 물리적 뷰 경계와 오버레이 힛테스트 핫스팟 간에 **10~20px의 오차(Drift)**가 발생하여 조작감이 저하되거나 힛 타겟이 어긋납니다.
*   **보이지 않는 크롬(Visual Chrome) 터치 캡처 위험**:
    *   자막의 줌 수준(zoom scale)이나 세그먼트 너비에 따라 특정 핸들(예: 다이아몬드 핸들)은 렌더링되지 않거나(`showsVisualChrome = false`) 생략됩니다.
    *   *위험*: 라우터가 실제 렌더링된 크롬의 가시성 상태를 동기화하지 않고 패킷 기반으로 힛테스트를 돌리면, 화면에 보이지 않는 유령 다이아몬드 핸들이 터치를 가로채는 UI 회귀가 발생합니다.

### 2. Behavior Semantics (동작 의미 구조)의 결함
*   **정적 힛테스트와 동적 제스처의 시차**:
    *   화살표 핸들은 드래그 시작 시점에는 일반 자막 경계 변경(`singleEdge`)이지만, 0.4초간 손가락을 유지하면 햅틱과 함께 자막 전체 이동(`singleEdgeMove`) 모드로 동적 전이합니다.
    *   *위험*: 힛테스트가 수행되는 최초 `touchesBegan` 시점에는 사용자의 제스처 의도(Trim vs Move)를 알 수 없기 때문에, 라우터가 정적으로 behavior를 고정해버리면 롱프레스에 의한 단일 경계 이동 모드 진입이 불가능해집니다.

---

### 3. 검증용 테스트 포인트 (Test Cases)

*   **Compact/Expanded Geometry Parity Test**:
    *   `preservesKeyboardOnTouch = true` 상태의 콤팩트 모드(너비 12px)와 일반 모드(너비 54px, 오프셋 편향) 각각에서 `TimelineInputRouter.hitTest` 결과가 SwiftUI의 핫스팟 바운더리 내부에 완전히 포함되는지 검증하는 기하학적 패키지 테스트 추가.
*   **Chrome Visibility Filter Test**:
    *   `showsVisualChrome = false`일 때 다이아몬드 타겟이 힛테스트 결과로 유효하게 검출되지 않고 `.segment`나 `.none`으로 안전하게 축소(fallback)되는지 검증.
*   **Long-Press Behavior Delay Binding Test**:
    *   터치 캡처 시작 시점(`.began`)에는 behavior 메타데이터를 결정하지 않고 보류했다가, 드래그 상태가 0.4초 경과하여 `isMovingMode`로 전이될 때 메타데이터 업데이트 신호가 정상적으로 라우팅되는지 흐름 실증.
