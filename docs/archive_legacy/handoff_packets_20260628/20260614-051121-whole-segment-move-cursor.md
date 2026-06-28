DEX_REVIEW_READY
역할: 유진
범위: whole-segment move cursor anchor review
읽은 파일:
- Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift (mapped to /Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift)
- Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift (mapped to /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift)
- Taption/UI/Release/SubtitleFrameTrackGestureManager.swift (mapped to /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager.swift)
- Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift (mapped to /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- Taption/UI/Release/SubtitleFrameTrackView.swift (mapped to /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- Taption/UI/Release/TimelineDiamondHandleView.swift (mapped to /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)
- TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift (mapped to /Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift)
- TaptionTests/UX/SubtitleSegmentDragPreviewPolicyTests.swift (mapped to /Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleSegmentDragPreviewPolicyTests.swift)

결론:
현재 자막 전체 이동모드(body drag, long press drag, single-edge arrow drag move) 시 yellow insertion cursor의 x좌표는 항상 이동 대상 자막 세그먼트의 왼쪽(시작점) 경계로 고정되어 있습니다. 드래그 방향에 따라 커서의 앵커 시작점을 변경하여, 왼쪽으로 드래그할 때는 세그먼트의 왼쪽(시작) 경계에 위치시키고, 오른쪽으로 드래그할 때는 세그먼트의 오른쪽(끝) 경계에 위치시키는 최소 패치 설계 및 로직을 도출했습니다.

findings:
- **현재 커서 계산 방식**: `SubtitleFrameTrackGestureManager`의 `applySegmentMoveInsertionCursorFrame`에 target/effective start frame(`Int`)을 그대로 전달하여, 뷰 레이어(`SubtitleFrameTrackView`)에서 해당 프레임 값을 기준으로 옐로우 라인 커서를 그리기 때문에 항상 자막의 왼쪽 시작점에 위치함.
- **방향성 판단 메커니즘**: 제스처 시작 시점의 원본 자막 시작 프레임(`originalStartFrame`)과 갱신 시점의 이동 대상 시작 프레임(`effectiveTargetStartFrame`)을 비교하여 드래그 방향을 감지 가능 (`effectiveTargetStartFrame < originalStartFrame` 이면 왼쪽, `effectiveTargetStartFrame > originalStartFrame` 이면 오른쪽).
- **방향별 커서 앵커 조정**: 왼쪽 드래그 시에는 커서 위치를 `effectiveTargetStartFrame`으로 설정하고, 오른쪽 드래그 시에는 `effectiveTargetStartFrame + durationFrames`로 설정하여 오른쪽 끝점에 앵커링이 맞춰지도록 함.
- **적용 대상 및 최소 패치 지점**:
  1. `SubtitleFrameTrackGestureManager+Move.swift` 내 단일 세그먼트 이동 업데이트 함수 `updateSegmentMove`
  2. `SubtitleFrameTrackGestureManager+Move.swift` 내 다중 세그먼트 이동 업데이트 함수 `updateSelectionMove`
  3. `SubtitleFrameTrackGestureManager+Drag.swift` 내 화살표 드래그 시 전체 이동 모드 업데이트 분기인 `updateBoundaryDrag` (behavior == .singleEdgeMove)

defer:
- none

덱스 확인 포인트:
- 드래그 방향 판단에 사용되는 `originalStartFrame`과 `durationFrames` 계산이 프레임 정확도를 보장하는 `FrameClockSync` 헬퍼 메서드들을 정상적으로 거치는지 검토해 주십시오.
- 단일 세그먼트 이동(`updateSegmentMove`), 다중 세그먼트 선택 이동(`updateSelectionMove`), 단일 경계 화살표 기반의 전체 이동(`.singleEdgeMove`) 등 세 가지 진입 경로 모두에 대해 커서 앵커 전환 로직이 누락 없이 대칭으로 작성되었는지 확인하십시오.
- 추가 발굴된 unit test인 `testSegmentMoveInsertionCursorDragLeft`, `testSegmentMoveInsertionCursorDragRight`, `testSelectionMoveInsertionCursorDragRight`가 요구사항의 비즈니스 계약을 충분히 커버하는지 검사해 주십시오.
