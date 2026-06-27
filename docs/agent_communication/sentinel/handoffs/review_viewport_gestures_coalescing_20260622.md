DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: TimelineViewportGestureModifier navigation callbacks
읽은 파일:
- [TimelineViewportGestureModifier.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportGestureModifier.swift)

결론:
- `TimelineViewportGestureModifier`의 pan 및 pinch 제스처에서 `onUserNavigationStarted()`가 반복 호출되는 오버헤드는 현재 `@State` 플래그(`isPinching`, `hasActivePan`)를 통해 1회만 트리거되도록 1차 방어가 되어 있습니다.
- 단, SwiftUI의 제스처 진행 중 `@State` 변경은 뷰 재평가를 강제하며 제스처 자체를 불안정하게 만들 수 있고, 제스처가 비정상적으로 취소될 시 상태가 초기화되지 않고 고착(Stuck)되는 리스크가 존재하므로, `@GestureState`를 통한 자동 Reset 메커니즘으로 이관하는 것이 안전성 측면에서 권장됩니다.

findings:
1. **@State 상태 고착(Stuck) 리스크 및 롤백 한계**
   - 현재 구현된 `@State private var hasActivePan = false` 등은 `.onEnded`가 유실되거나 제스처가 비정상적으로 취소(Interruption)될 때 초기화되지 않고 `true` 상태에 고착될 위험이 매우 큽니다.
   - 플래그 고착 시, 다음 드래그부터는 `beginPan` 및 `onUserNavigationStarted()`가 영구적으로 호출되지 않아 타임라인 스크롤 및 재생 일시정지가 아예 작동하지 않는 P0 레이아웃 먹통 현상이 발생합니다.
2. **SwiftUI @GestureState 도입의 필요성 및 리스크**
   - `@GestureState`를 도입하면 제스처 취소/종료 시 시스템에 의해 플래그가 자동으로 `false`로 리셋되므로 상태 갇힘 리스크가 완벽히 해결됩니다.
   - 단, `@GestureState`는 `updating(_:body:)`을 통해 제스처 트래킹 스레드 내에서만 안전하게 갱신되며, 이 시점에 외부 `@Binding` (`zoomState`, `viewportState`)의 상태를 비동기로 변경하려 하면 SwiftUI 런타임 충돌 경고(`Modifying state during view update`)를 유발할 위험이 있어 주의해야 합니다.
3. **제스처 인스턴스 재생성 및 드래그 렉 (Render Lag)**
   - 제스처 도중 `@State`가 변경되면 뷰 갱신으로 인해 제스처 인스턴스 자체가 매번 해체 및 재구성될 수 있으며, 이로 인해 제스처 트래킹 레이턴시나 미세한 프레임 스터터(Frame Stutter)가 발생할 수 있습니다.

defer:
- 구현을 진행하지 않고 리포트만 안전하게 보관.

덱스 확인 포인트:
- 제스처 상태 안전성을 확보하기 위해, `.onEnded` 뿐만 아니라 시스템 간섭/취소를 감지하는 안전장치로 `@GestureState`를 통해 드래그/핀치 여부를 추적하고, 실제 상태 커밋 및 콜백 트리거는 안전한 `.onChanged`와 분리해 타이밍을 조율해야 합니다.
- 타임라인 드래그 도중 앱을 백그라운드로 보내거나 다이얼로그 팝업을 띄워 제스처가 강제 해제되었을 때, 다음 터치에서 스크롤 및 핀치 줌 기능이 멈추지 않고 즉시 재개되는지 실기기 Interruption 검증이 반드시 필요합니다.
