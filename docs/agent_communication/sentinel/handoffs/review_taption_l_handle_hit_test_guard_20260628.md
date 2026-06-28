DEX_REVIEW_READY
역할: 서린
범위: Taption L-handle window hit-test guard follow-up
읽은 파일:
- [EditorCanvasView+LandscapeEditingFrames.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
결론:
Window Pan 제스처 기동 전에 `window.hitTest` 소유권을 대조하여 모달/팝업 터치 하이재킹을 방지하는 방안을 감사하고, action items 및 검증 이력에 기반한 3대 proof wording 규격을 정비했습니다.

findings:
1. **`window.hitTest` 소유권 검토를 통한 모달/팝업 방어**
   - **메커니즘**: `gestureRecognizerShouldBegin` 내부에서 `window.hitTest(windowPoint, with: nil)`를 직접 구동하여, 터치 시작 지점의 최전방 뷰를 탐색.
   - **효과**: 만약 SwiftUI Overwrite warning 팝업 모달 등이 화면을 덮고 있다면 `window.hitTest`는 모달 내부의 팝업 배경 또는 버튼을 반환하게 되므로, 반환 뷰가 L-handle(`self` 혹은 그 하위)이 아님을 판정하여 window Pan 제스처 기동을 자동으로 실패(Fail)시킴. L-handle 드래그 조작성은 확보하면서도 투명 영역을 뚫고 모달 터치를 가로채는 부작용을 UIKit Seam 차원에서 완벽히 방지함.

2. **ACTION_ITEMS 및 test_result 기준 Proof Wording (검증 문구 규격)**
   - **route/plan**: `beta-model-diagnostics-gate` 또는 `dense-nle-snap` 시나리오 플랜 하에서, L-handle resize 궤적의 topmost drag 가 확실하게 분리되어 로깅되는 정합성 표기.
   - **beta model assertion**: `AISS_PRODUCT_SURFACE == "beta"` 상태에서 기기 launch diagnostics log 내 `product_surface: "beta"` 이 존재하고, `hit_target: "video_bottom_left_resize"` 와 `hit_test_priority: "frontmost_l_handle"` 가 일관되게 교차 검증됨을 증명하는 어설션 표기.
   - **literal coordinate topmost drag separation**: UI 테스트 시 단순 픽셀 좌표(`.coordinate(withNormalizedOffset: ...)`) 드래그 대신, L-handle 뷰의 고유 identifier `handle.video.bottom_left_resize` 를 직접 쿼리하여 hit-test 계층에서 topmost 분리 여부를 입증하는 정합성 표기.

3. **최소 Proof 명령 (플레이스홀더 제외)**
   - **Focused Test**:
     ```bash
     cd ios && xcodebuild test \
       -project taption.xcodeproj \
       -scheme Taption \
       -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
       -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests \
       -quiet
     ```

defer: (none)
덱스 확인 포인트:
- window.hitTest 호출 시 UIKit coordinate conversion 상의 safe area 오프셋 보정 누락 여부 확인.
