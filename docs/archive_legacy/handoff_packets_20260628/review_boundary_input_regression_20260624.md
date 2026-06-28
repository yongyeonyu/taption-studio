DEX_REVIEW_READY
역할: 한결
범위: TimelineInputOverlayView/SubtitleFrameTrackView boundary input regression
읽은 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [TimelineInputOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift)
- [TimelineInputRouter.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputRouter.swift)
- [TimelineRenderPerformanceTuning.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift)
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)

결론:
현재 dirty 변경에서 `defaultUsesUIKitTimelineInputOverlay = true` 및 `defaultUsesMetalBoundaryHandleChrome = true` 프로모션이 적용됨에 따라 기존 SwiftUI 핸들 뷰들이 언마운트되었으며, 모든 터치 interaction이 UIKit Overlay(`TimelineInputOverlayView`) 및 `TimelineInputRouter`를 통해 라우팅됩니다. 이 라우팅 과정에서 자막 비편집 상태 시 타겟 데이터 생성 누락, 롱프레스 지터 취약성, 그리고 힛테스트/캡처 판정의 불일치가 겹쳐 자막 길이 조정, 다이아몬드 조정, singleEdgeMove 자막 이동이 차단되는 회귀 현상이 발생합니다.

findings:
1. **자막 비편집 상태 시 `boundaryInputTargets` 생성 누락 (핵심 원인)**
   - `SubtitleFrameTrackView.swift` (L646-L803)에서 `boundaryInputTargets`를 구성할 때, 자막 편집 모드가 아닐 때(`preservesKeyboardOnTouch == false`)는 `supportsDirectBoundaryEditing` 및 `showsBoundaryArrows`가 모두 `false`가 되어 다이아몬드와 화살표 핸들 타겟이 `boundaryInputTargets` 배열에 아예 포함되지 않습니다.
   - 이로 인해 키보드가 없는 일반 상태에서 사용자가 핸들을 터치 및 드래그하려고 해도, `TimelineInputRouter.hitTest`에서 유효한 boundary handle target을 찾지 못해 터치 입력이 무시됩니다.

2. **`singleEdgeMove` (자막 전체 이동) 제스처의 롱프레스 감도 결함**
   - `TimelineInputOverlayView.swift` (L1241-L1269) 내 `updateBoundaryLongPressTrackingIfNeeded`에서 롱프레스 유지 기간(0.4초) 동안 손가락/마우스의 미세한 움직임(`travel`)이 `10pt`를 초과하면 롱프레스 작업을 취소하도록 하드코딩되어 있습니다.
   - 사용자가 터치 다운 후 드래그를 시도할 때 미세 지터(retina subpixel 흔들림)로 인해 `travel > 10pt`가 쉽게 발생하여 `singleEdgeMove` 모드 진입이 원천 취소됩니다.

3. **`hitTest`와 `boundaryHandleTarget` 간의 Tolerance 및 Capture 판정 불일치**
   - `TimelineInputRouter.swift` (L70-L72)의 `hitTest`는 28pt tolerance x좌표 기반으로 boundaryHandle을 우선 감지하지만, 실제 capture 여부를 결정하는 `hasBoundaryInputTarget`은 `boundaryHandleTarget(at:)`의 `rect.contains(contentPoint)` 결과에 의존합니다.
   - 다이아몬드 핸들의 경우, rect contains 검사는 실패했으나 x좌표 tolerance 28pt 내에 들어와 `hitTest`가 `.boundaryHandle`을 반환하더라도 `hasBoundaryInputTarget = false`가 되어 `overlayCaptureDecision`에서 터치를 캡처하지 않고 하위 뷰로 관통(passthrough)시키는 오동작이 발생합니다.

defer:
(none)

덱스 확인 포인트:
1. **안전한 Rollback 지점**:
   - `TimelineRenderPerformanceTuning.swift` (L677, L684)에서 프로모션된 디폴트 플래그를 원복:
     - `defaultUsesUIKitTimelineInputOverlay = false`
     - `defaultUsesMetalBoundaryHandleChrome = false`
   - 이 변경으로 UIKit overlay가 비활성화되고 기존에 완벽히 검증된 SwiftUI 핸들 및 제스처 경로가 정상 복구됩니다.
2. **안전한 Fix 지점**:
   - `SubtitleFrameTrackView.swift` 내 `boundaryInputTargets` 생성 시 `preservesKeyboardOnTouch` 가드 조건 완화 (비편집 모드에서도 최소한의 interaction target을 상시 제공하도록 변경).
   - `TimelineInputOverlayView.swift` 내 롱프레스 travel 임계값 상향 조정 (`10pt` -> `20pt` 이상) 또는 velocity 가드 도입.
   - `TimelineInputRouter.swift` 내 `hitTest`와 `boundaryHandleTarget` 간의 판정 불일치를 해소하여, target 캡처가 불가한 경우 `hitTest`도 `.boundaryHandle`을 반환하지 않도록 정합성 수정.
