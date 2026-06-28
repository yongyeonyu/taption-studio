DEX_REVIEW_READY
역할: 유진
범위: Taption P0 video L-handle topmost touch target proof
읽은 파일:
- [EditorCanvasView+LandscapeEditingFrames.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift)
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
비디오 플레이어 L-handle 최상단 터치 배치(`FrontmostLHandleHitView` 및 Window Pan 제스처)의 아키텍처적 유효성 및 Normal/Edit 모드별 타겟 노출 구조를 감사하고, UI 간섭 및 제스처 누수에 대한 QA 리스크 검토를 완료했습니다.

findings:
1. **L-handle Topmost Hit-Test & Overlay 구현 감사**
   - **UIKit 계층 선점**: `FrontmostLHandleHitView` 내 `promoteToFront()`를 통해 `layer.zPosition = CGFloat(EditorLayoutLHandleTouchTarget.topmostZIndex)`를 설정하고 superview 최상단에 bring 하여 드로잉 층위를 선점.
   - **Window 레벨 터치 가로채기**: `installWindowGestureIfNeeded()`를 통해 UIKit UIWindow 인스턴스에 직접 `windowPanGR` 제스처를 설치, 하위 타임라인/자막 뷰포트 내부 스크러빙 제스처가 터치를 선점하려 해도 최상단 Window 레벨에서 무브를 먼저 낚아채어 드래그 핸들링으로 강제 라우팅(`handleWindowPan`).

2. **Normal-mode vs Edit-mode 구현 차이**
   - **Normal Mode**: 기본 뷰포트 배치 하에서 L-handle 크기를 44x44로 고정하여 HUI Guideline 준수.
   - **Edit Mode**: 키보드 노출 등으로 왼쪽 하단 모서리가 가려지는 상황에서, visible corner 및 키보드 에지 위로 타겟을 동적 밀어 올리는 clamped video start X 좌표를 보정 적용하여 `handle.video.bottom_left_resize` 터치 영역을 상시 노출.

3. **최소 Proof 명령 및 자동화 로그 인수**
   - **XCUI Test**:
     ```bash
     cd ios && xcodebuild test \
       -project taption.xcodeproj \
       -scheme Taption \
       -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
       -only-testing:TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease \
       -quiet
     ```
   - **자동화 로그 인수**: 수합된 `latest.jsonl` 내에 `editor_layout_l_handle_hit_surface_ready` 및 `editor_layout_l_handle_drag` 이벤트가 정상 출현하고, `hit_test_priority == "frontmost_l_handle"` 인지 대조.

4. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **제스처 누수 리스크**: `willMove(toWindow:)` 생명주기 타이밍에 `removeWindowGesture` 가 정상 처리되지 않거나 윈도우 소멸 시 좀비 제스처가 남아 메모리 릭 및 타 뷰 제스처 교착(Touch block)을 유발하는 리스크.
   - **UI Hijacking 리스크**: L-handle이 최상단 zIndex 및 window gesture를 선점함에 따라, SwiftUI 최상단 덮어쓰기 경고 모달(Modal overwrite warning popup)이 발생하여 L-handle 영역 위에 덮였음에도 L-handle이 클릭을 먼저 가로채어 모달 뒤의 비디오 리사이즈를 임의 구동하는 역전 부작용 리스크. (방어: 경고 모달 활성 감지 시 L-handle의 `isUserInteractionEnabled = false` 연동 차단 장치 필요)

defer: (none)
덱스 확인 포인트:
- 모달/팝업 경고 활성화 시 `FrontmostLHandleHitView` 의 터치 비활성화 바인딩 결합 상태 점검.
