DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: video info popup hit-testing and remaining drag performance patch
읽은 파일:
- [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)

결론:
VideoPlayer 패널 내의 오버레이 체인 배치 순서 불일치로 인해, 최하단에 위치해야 할 `VideoWidgetKeyboardPreservingTouchOverlay`가 우측 하단의 비디오 정보 버튼(`button.video.info`)을 덮어씌워 탭 이벤트를 갈취하는 심각한 hit-testing 회귀가 식별되었습니다. 또한 드래그 컨텍스트 캐시 도입 시 stale context reset 조건 및 center playback tap(키보드 보존 재생 제어) 정책의 정합성을 덱스 확인 포인트로 도출하여 Accept 판정을 내립니다.

findings:
### 1. button.video.info Hit-Testing 레이아웃 회귀 원인 분석 (P0)
- **레이아웃 계층 문제:**
  - [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)의 overlay 배치 순서를 보면, 202라인의 `VideoSourceStatusView`(`.bottomTrailing` 정렬)보다 261라인의 `VideoWidgetKeyboardPreservingTouchOverlay`가 코드상 하단에 오버레이 레이어로 선언되어 있습니다.
  - 이로 인해 키보드 보존 터치 오버레이가 비디오 전체 영역(`videoContentRect`)을 덮어쓰며 우측 하단의 `button.video.info` 영역 위에 얹히게 되고, 탭 시 정보 팝업 대신 비디오 플레이어의 일시정지/재생 토글이 유발되는 회귀가 일어납니다.
  - **수정 제안:** `VideoSourceStatusView`와 `PlaybackPositionBadgeView` 등의 터치 상호작용이 필요한 컨트롤 뷰들을 overlay 체인의 **가장 최하단(맨 마지막)**에 위치시키거나, 오버레이 계층 zIndex를 강제하여 재생 영역 터치 뷰 아래로 깔리지 않게 차단해야 합니다.

### 2. Boundary Drag Context 캐시 패치 리스크 및 최적화
- **stale context reset 누락 방지:**
  - 드래그 반응성 튜닝을 위한 캐시 DTO `SubtitleBoundaryDragContext` 도입 시, 제스처가 비정상 취소(`UITouch` interruption, `UIGestureRecognizer.State.cancelled`)될 때의 reset 누락으로 인한 튐 현상을 막기 위해 `clearBoundaryDragPreview()` 내부에 `cachedDragContext = nil` 해제 가드가 의무화되어야 합니다.
- **Center Playback Tap 정책 유지:**
  - `preservesKeyboardOnTouch == true` 상황에서 탭 시 텍스트 에디터의 포커스(키보드)가 내려가지 않고 재생만 토글되는 2가지 Tap Route(Route A - SwiftUI Button, Route B - UIKit Touch Overlay) 간의 hit-testing 상호 차단 규칙(`allowsHitTesting(!preservesKeyboardOnTouch)`)이 유지되는지 검증해야 합니다.

### 3. Hold/Accept 판단
- **판정:** **ACCEPT (with overlay layer order correction)**
- 오버레이 체인의 선언 순서를 재정렬하여 `button.video.info` 및 배지 버튼들의 hit-testing을 최상위로 올리는 변경을 동반한다면 최적화 승인합니다.

defer:
- (없음)

덱스 확인 포인트:
1. `VideoPlayerPanelView` overlay 체인 정렬 시, `VideoWidgetKeyboardPreservingTouchOverlay`가 최하단 배지 컨트롤들보다 뒤(코드상 위)에 그려지도록 순서를 맞출 것.
2. 드래그 캔슬 및 완료(`finishBoundaryDrag`) 직후 캐시 메모리가 즉시 클리어되는지 여부 재확인.
