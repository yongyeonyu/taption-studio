DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: TimelineTrackpadTouchSurface view-removal cleanup
읽은 파일:
- [TimelineTrackpadTouchSurface.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift)

결론:
- `TimelineTrackpadTouchSurface` (UIView)가 UI Window 계층에서 분리될 때 `touchesCancelled`가 OS 수준에서 누락되는 경우가 있어, 내부 터치 딕셔너리(`activeTouches`), 터치 포인트 CALayer(`touchPointLayers`), 키보드 보존 플래그(`isKeyboardPreservingTouchActive`) 등의 찌꺼기가 해제되지 않고 메모리에 잔존할 위험이 큽니다.
- 이를 해결하기 위해 `willMove(toWindow: nil)` 시점에 외부 바인딩 커밋(이벤트 전파) 없이 오직 내부 상태와 레이어만 동기적으로 소거하는 "commit 없는 cancel cleanup"을 설계에 추가하는 것은 매우 타당하며 적극 권장됩니다.

findings:
1. **touchesCancelled OS 누락과 상태 박제 위험**
   - iOS 뷰 계층이 팝업 클로즈, 내비게이션 백, 디스미스 등으로 해체될 때 터치 릴리즈 단계가 비정상적으로 끊기면 `activeTouches`에 찌꺼기가 남아, 뷰 재진입 시 멀티터치 판정 오동작을 일으키거나 키보드 포커스 억제기가 잠기는 오작동을 유발합니다.
2. **Commit 없는 순수 Cancel의 아키텍처적 타당성**
   - 윈도우 소거 시점에 외부 바인딩 커밋(`onPanEnded`, `onPlayheadDragEnded`)을 무리하게 전파하려 하면 이미 메모리 해제 단계에 들어간 상위 뷰모델과의 레이스 컨디션 및 SwiftUI 런타임 오류가 발생하므로, 내부 데이터 및 레이어만 조용히 날리는 Silent Cleanup이 안전합니다.
3. **CAShapeLayer 찌꺼기 소거 리스크**
   - `willMove(toWindow: nil)` 시점에 `touchPointLayers` 내의 모든 `CAShapeLayer` 인스턴스들에 대해 `layer.removeFromSuperlayer()`를 확실하게 루프 돌려 제거하지 않고 딕셔너리만 클리어하면 화면 계층에 터치 동그라미가 고정되어 남을 위험이 있습니다.
4. **타이머 취소 정합성**
   - 롱프레스 등을 감시하기 위해 기동 중인 `singleFingerPlayheadHoldWorkItem`에 대한 `cancel()` 처리가 윈도우 소거 시점에도 함께 안전하게 동반되어야 메인 스레드 지연 렉을 예방할 수 있습니다.

defer:
- 구현을 진행하지 않고 리포트만 안전하게 보관.

덱스 확인 포인트:
- `willMove(toWindow: nil)` 시 호출되는 클린업 함수에서 `touchPointLayers.values.forEach { $0.removeFromSuperlayer() }` 및 `activeTouches.removeAll()`이 `CATransaction.setDisableActions(true)` 내에서 안전하게 동기 호출되도록 코드 배치 정합성을 검토해야 합니다.
- 트랙패드를 드래그하여 플레이헤드가 움직이는 도중에 홈 버튼을 눌러 앱을 나가거나 다른 화면으로 이탈했다가 재진입했을 때, 잔여 터치 동그라미가 캔버스에 박제되어 있지 않고 완전히 청소되는지 UI 회귀 테스트가 필요합니다.
