DEX_REVIEW_READY
역할: 한결
범위: playhead handle first-touch inverse movement
읽은 파일: [TimelineInputOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift), [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift), [TimelineInputRouter.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputRouter.swift), [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
결론: ADOPT (원인 규명 및 패치 방향 제안)

findings:
- **반대로 튀는(Inverse Movement) 원인 분석 (Root Cause)**:
  1. **좌표계 라벨 오염과 역방향 오프셋 적용 (Sign Mismatch)**:
     - `SubtitleFrameTrackView.swift`에서 `TimelineInputOverlayView`를 생성할 때 `coordinateSpace: .content`를 전달합니다.
     - 그러나 `TimelineInputOverlayUIView`가 보고하는 `sample.location`은 단순 `point.x - bounds.minX` 변환만 거친 **뷰포트(Viewport) 좌표**입니다.
     - `TimelineInputOverlayPlayheadRoutingPolicy.route` 내부에서 `preview.coordinateSpace`가 `.content`이므로, 이를 다시 뷰포트 좌표로 변환하기 위해 `location.x + layout.contentOffsetX` 계산을 수행합니다.
     - 타임라인이 오른쪽으로 스크롤되어 있을 때 `contentOffsetX`는 **음수(Negative)** 값(예: `-150.0`)을 가집니다. 따라서 실제 터치 위치에서 스크롤량만큼이 빼지게 되어, 플레이헤드가 뷰포트 왼쪽(역방향)으로 크게 튀는 현상이 발생합니다.

  2. **초동 앵커/오프셋 계산 누락 (Missing Initial Anchor)**:
     - `TimelineInputOverlayPlayheadRoutingPolicy` 및 `SubtitleFrameTrackView` 내의 플레이헤드 라우팅 흐름은 상태가 없는(Stateless) 구조입니다.
     - 터치 시작(`.began`) 시점의 터치 좌표와 플레이헤드 실제 물리 중심 위치 간의 상대적 차이(Touch Offset/Anchor)를 저장하거나 활용하지 않고, 터치 이동(`.moved`) 좌표를 매 프레임 직접 프레임으로 변환하여 전달합니다.
     - 이로 인해 사용자가 플레이헤드 핸들의 중심이 아닌 가장자리를 터치할 때, 첫 번째 드래그 프레임에서 플레이헤드가 손가락 위치로 순간이동(Snap Jump)하는 현상이 병행됩니다.

- **비교 분석 (Legacy Trackpad Path)**:
  - 레거시 트랙패드 드래그(`TimelineTrackpadView.swift`)의 경우, `beginPlayheadDrag` 시점에 `playheadDetailDragAnchor`에 `anchorFrame`과 터치 시작 `targetX`를 기록하고, `scrubPlayhead` 시점에 `targetX - anchor.x`로 드래그 변위(Translation)만을 계산하여 프레임 변화량을 구하므로 순간이동 렉이 발생하지 않습니다.

defer:
- **아키텍처 개선안 (Suggested Patch Direction)**:
  - **좌표계 정합성 일치**: `SubtitleFrameTrackView.swift`에서 `TimelineInputOverlayView` 생성 시 `coordinateSpace`를 `.viewport`로 일치시키거나, `TimelineInputOverlayUIView`에서 `.content` 전달 시 실제 content space 좌표(offset이 더해진 좌표)로 변환하여 전송하도록 수정해야 합니다.
  - **플레이헤드 드래그 앵커 도입**: `SubtitleFrameTrackView` 내에 `inputOverlayPlayheadDragAnchorFrame` 또는 `inputOverlayPlayheadTouchOffsetX` 상태 변수를 도입하여, `.began` 시점의 오프셋을 캡처하고 `.moved` 시점에 해당 오프셋을 감산한 후 프레임을 변환하도록 설계해야 합니다.

덱스 확인 포인트:
- `TimelineInputOverlayPlayheadRoutingPolicy.route`에서 `preview.coordinateSpace == .viewport`로 가정한 채 `location` 좌표를 다이렉트로 매핑하도록 우회 테스트 시, 역방향으로 튀는 현상이 즉시 사라지는지 확인해야 합니다.
