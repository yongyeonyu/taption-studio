DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: SubtitleGlobalCanvasView scrub cancel recovery
읽은 파일:
- [SubtitleGlobalCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift)

결론:
- `SubtitleGlobalCanvasView`의 `isScrubGestureActive` 세션 복구 매커니즘은 SwiftUI `DragGesture`에서 빈번하게 발생하는 제스처 취소(Cancellation) 누락 문제를 `@GestureState`의 자동 리셋 능력과 `.onChange` 감시, 그리고 `.onDisappear` 생명주기 클린업을 결합하여 완벽히 방어하고 있습니다.
- 이는 틱 단위의 불필요한 State Churn을 막아 성능을 극대화하면서도, 제스처가 시스템에 의해 비정상적으로 끊겼을 때 재생 상태가 멈춤 상태로 stuck되는 위험을 차단하는 모범적인 아키텍처 설계입니다.

findings:
1. **@GestureState 기반 취소 방어의 우수성**
   - DragGesture의 `.onEnded`는 시스템 인트럽트(알림 팝업, 제어 센터 스와이프 등) 발생 시 호출이 누락됩니다.
   - 반면 제스처 상태 라이프사이클에 동속되는 `@GestureState` 변수는 제스처가 끊기는 즉시 SwiftUI 런타임에 의해 즉각 `false`로 강제 리셋되므로, 이를 감시하는 `.onChange` 경계 조건에서 세션을 안전하게 정리(Cleanup)할 수 있습니다.
2. **비동기 복구 레이스 컨디션 리스크 (Session Termination Race)**
   - `scheduleScrubGestureCancelRecovery()` 내부에서 `DispatchQueue.main.async`를 사용하여 비동기로 세션을 리셋(`endScrubGestureSessionIfNeeded`)합니다.
   - 유저가 타임라인을 극도로 빠른 속도로 탭-드래그를 반복(Rapid Double Tap-Drag)할 경우, 이전 제스처 취소에 의한 비동기 큐 리셋 작업이 새로 시작된 제스처 세션 도중에 뒤늦게 도달하여 진행 중인 활성 드래그 세션을 중간에 닫아버리는 레이스 컨디션의 리스크가 존재합니다.
3. **onDisappear 생명주기 통합의 적절성**
   - 뷰가 화면에서 사라지는 `.onDisappear` 시점에 강제로 세션을 종료함으로써, 화면 전환이나 팝업 디스미스 시 뷰모델에 고착된 제스처 활성 상태 누수를 방지했습니다.

defer:
- 구현을 진행하지 않고 리포트만 안전하게 보관.

덱스 확인 포인트:
- 매우 빠른 속도로 타임라인 캔버스를 탭하고 연달아 드래그하는 연속 터치(Flick & Drag)를 수동 테스트하여, 비동기 디스패치 딜레이로 인해 스크러빙 제스처가 중간에 씹히거나 동작이 끊기는 현상이 발견되지 않는지 점검이 권장됩니다.
- 드래그 도중 다이얼로그나 제어센터를 내려 강제 취소시킨 후에도, 비디오 상태 및 뷰포트 상태 변수가 정상 롤백되는지 실기기 검증이 필수적입니다.
