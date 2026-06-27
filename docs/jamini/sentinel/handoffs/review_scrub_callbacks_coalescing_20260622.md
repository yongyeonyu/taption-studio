DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: TimelineViewportCanvas scrub callbacks
읽은 파일:
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [TimelineTrackpadGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift)

결론:
- `TimelineViewportCanvas`의 SwiftUI `scrubGesture` 내 `onChanged`에서 `onScrubSelectionChanged(true)`와 `onUserNavigationStarted()`가 불필요하게 틱마다 중복 호출되는 문제는 성능 저하 및 State Churn을 유발하므로 세션 단위로 Coalesce(1회만 실행)하는 것이 적절합니다.
- 단, SwiftUI `DragGesture`는 제스처 취소(Cancellation) 이벤트 발생 시 `onEnded`가 누락될 리스크가 크므로, 상태 변수가 `true`로 영구 고정되어 다음 드래그 시 기능이 오작동(재생 중 드래그 시 일시정지 실패 등)하는 사이드 이펙트에 대한 완화책이 검증 포인트로 동반되어야 합니다.

findings:
1. **SwiftUI DragGesture 취소(Cancel) 누락 리스크**
   - `@State` 플래그를 통해 `onChanged` 시점에 최초 1회만 콜백을 유발하도록 바꿀 경우, 디바이스 회전, 시스템 알림, 혹은 상위 뷰 스크롤 간섭 등으로 제스처가 취소되면 `.onEnded`가 호출되지 않아 플래그가 여전히 `true` 상태에 고착될 위험이 큽니다.
   - 플래그 고착 시, 다음 드래그 시작 시 `onUserNavigationStarted()`가 호출되지 않아 비디오가 재생되는 중에 타임라인을 잡고 늘려도 비디오가 멈추지 않는 P1 사용자 경험 오류가 발생합니다.
2. **SwiftUI 렌더 레이턴시 및 프레임 점프 리스크**
   - `@State` 변수의 변경은 즉각적인 SwiftUI Layout/Render Pass 무효화를 발생시킵니다. 드래그 시작 프레임에서 이 변수 변경과 `onScrubFrame` 틱이 겹치면서 첫 드래그 변위 계산이 튀는 프레임 드랍(Frame Jump) 현상이 발생할 수 있습니다.
3. **UIKit 오버레이와의 이중 최적화 체크**
   - `TimelineViewportScrubTouchOverlay`의 `Coordinator`는 이미 터치 상태 기계(.began, .moved, .ended, .cancelled)를 통해 완벽히 세션화(Coalesced)되어 있습니다.
   - 따라서 이 변경은 주로 예비용이나 특수 제스처 모드로 동작하는 SwiftUI `scrubGesture` 경로에만 영향을 미치므로, 실사용 시 체감 성능 향상 폭 대비 상태 고착 리스크가 더 클 수 있습니다.

defer:
- 구현을 진행하지 않고 리포트만 안전하게 보관.

덱스 확인 포인트:
- SwiftUI `DragGesture` 취소 누락 문제를 해결하기 위해, 뷰의 `onDisappear` 시점이나 드래그 완료 후 일정 시간 타임아웃 발생 시, 혹은 `followsPlaybackCentered`나 `videoState.isPlaying` 등의 상태 변화 `onChange` 이벤트를 가드로 삼아 `isSwiftUIScrubbing` 상태를 강제 복구(Reset)해주는 안전 Seam 설계가 포함되어야 합니다.
- 재생 중에 타임라인을 급격히 스크러빙하는 자동화 테스트 또는 수동 기기 테스트를 통해 재생 중단 및 하이라이트 동기화가 풀리지 않는지 점검이 필수적입니다.
