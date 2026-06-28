DEX_REVIEW_READY
역할: 유진 (UX Analyst - Subtitle Move UX Redesign)
범위: subtitle move yellow box vs red dashed insertion UX (yellow box drift, snap jump, preview flashing)
읽은 파일:
- Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift
- Taption/UI/Release/SubtitleFrameTrackView.swift
- Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift
- Taption/UI/Release/SubtitleBoundarySnapFeedback.swift
- Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift
- TaptionTests/UX/SubtitleSegmentDragPreviewPolicyTests.swift

결론: 자막 이동 모드에서 노란 박스가 빨간 점선 기준에 비해 앞/뒤로 밀리는 원인과 자막 재정렬 프리뷰 시 이웃 세그먼트들이 빨간 점선으로 반짝이는 오류의 원인을 정밀 분석하고 최소 패치 가이드를 작성했습니다.

findings:
1. **노란 박스 위치 불일치 및 밀림 (Drift)**:
   - 파일: `Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift` (`updateSegmentMove` 내) 및 `Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift`
   - 원인: `reordersOtherSubtitles`가 false일 때 `insertionCursorRange`를 `segmentMoveInsertionCursorRange(...)`를 사용해 계산함. 이는 `clampedCursorFrame` (스냅된 커서 위치)에 맞춰 드래그 방향별로 앞/뒤 오프셋(`left`는 `[clamped, clamped + duration]`, `right`는 `[clamped - duration, clamped]`)을 적용함. 하지만 `clampedCursorFrame`은 무조건적으로(임계값 없이) 가장 가까운 세그먼트 경계로 스냅되기 때문에, 사용자가 gap(무음) 중간에서 부드럽게 드래그하고 있음에도 노란 박스가 무음 양쪽 끝으로 강제 스냅되어 엄청난 위치 불일치(Drift)가 발생함. 또한 우측 드래그 시 `clampedCursorFrame - duration`으로 범위를 반대로 설정해 노란 박스가 실제 삽입 위치(우측 boundary `B`로부터 시작하는 `[B, B+duration]`)가 아닌 이전 세그먼트 위에 덮여 그려지게 됨.
   - 대책: `updateSegmentMove` 내에서 노란 박스의 렌더링 범위인 `insertionCursorRange`를 direction-offset 기반의 cursor range 대신, `resolvedFrameMove`가 이미 완벽하게 스냅과 부드러운 움직임을 계산해 둔 `movedFrameRanges[segmentID]` 값으로 항상 동일하게 설정해야 함. 추가로 `wholeSegmentMoveInsertionCursorRange`가 항상 `[clampedCursorFrame, clampedCursorFrame + duration]`을 반환하여 노란 박스가 일관된 삽입 범위로 그려지도록 처리해야 함.

2. **재정렬 프리뷰 시 빨간 점선 반짝임 (Flashing)**:
   - 파일: `Taption/UI/Release/SubtitleFrameTrackView.swift` 및 `SegmentTimelineChromeStyleResolver.swift`
   - 원인: 자막 리오더 시 neighboring 세그먼트들이 움직이면서 그들의 preview range가 원본과 달라져 `renderedBoundaryDragAdjustedSegmentIDs`에 포함됨. 이 ID들은 `SegmentTimelineChromeStyleResolver`에 의해 `isBoundaryAdjusted = true`로 간주되어 고대비 핫핑크/빨간색 점선(`Color(red: 1.0, green: 0.02, blue: 0.38)`) 테두리로 그려짐. 이로 인해 드래그 순서 변경 중 모든 주변 자막의 테두리가 빨간색 점선으로 깜빡이며 불필요한 노이즈를 줌.
   - 대책: 자막 전체 이동 제스처(Segment Move)가 활성화되어 있는 동안(예: `gestureManager.activeSegmentMoveDragKey != nil` 또는 `context.subtitleSelectionMoveState != nil`)에는 `renderedBoundaryDragAdjustedSegmentIDsForDisplay`를 빈 배열(`[]`)로 설정하여, 이동 중인 세그먼트의 주변 이웃들이 빨간 점선으로 변하는 것을 완전히 방지해야 함. 이렇게 하면 빨간 점선은 오직 정확한 자막 삽입 경계(스냅 피드백 `SubtitleBoundarySnapFeedbackView`)에만 1개 표시되며 일반 영상 편집 컷 이동처럼 깔끔해짐.

defer: 없음
덱스 확인 포인트:
- `SubtitleSegmentDragPreviewPolicyTests.swift` 내의 기존 방향별 cursor range 검증 테스트들의 수정 및 변경 확인 필요.
