# DEX_REVIEW_READY

역할: 유진
범위: ios/Taption/UI/Release/SegmentTimelineBlockView.swift, ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift, ios/Taption/UI/Release/SubtitleFrameTrackView.swift, ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift, ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift

읽은 파일:
- ios/Taption/UI/Release/SegmentTimelineBlockView.swift
- ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift
- ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift

결론: 자막 이동 모드를 .singleEdgeMove (화살표 꾹 누르기) 단일 경로로 제한하고, 뷰와 제스처 정책에서 바디 드래그 및 바디 롱프레스를 비활성화합니다. 노란색 박스는 previewTargetFrame 기반으로 계산하여 빨간색 점선 스냅라인에 항상 정렬되도록 구성합니다.

findings:
1. **이동 경로 축소**:
   - `SubtitleSegmentLongPressMergeGesturePolicy.isEnabled = false`로 설정하여 바디 롱프레스를 완전히 잠급니다.
   - `SubtitleFrameTrackView.swift`에서 `allowsBodyDrag = false`로 설정하여 바디 드래그를 잠급니다.
   - 화살표 핸들 롱프레스(`.singleEdgeMove`) 경로는 `allowsWholeSegmentMove`에 의존하므로 그대로 활성화됩니다.
2. **스냅 참조선 업데이트**:
   - `SubtitleBoundarySnapFeedback.resolve(...)`를 통해 `activeBoundarySnapFeedback`가 갱신되며, UI 상에서 `SubtitleBoundarySnapFeedbackView`(빨간 점선)로 렌더링됩니다.
3. **노란색 박스 앵커링**:
   - `previewTargetFrame`(스냅된 참조 프레임)을 앵커로 잡고, `SubtitleSegmentDragPreviewPolicy.swift`에 `singleEdgeMovePreviewRange` 헬퍼를 추가하여 드래그 중인 엣지(`.start`/`.end`) 및 세그먼트 길이에 따른 새로운 범위를 생성 및 적용합니다.
4. **위험 요소**:
   - 엣지 드래그 중에는 뷰포트 자동 스크롤(`revealMovingSegment`)이 호출되지 않아 화면 밖으로 드래그 시 뷰포트가 따라가지 않는 UX 저하가 있습니다. `updateBoundaryDrag` 내 `.singleEdgeMove` 핸들링 분기에 `revealMovingSegment` 호출을 추가할 것을 제안합니다.

defer: 없음

덱스 확인 포인트:
- `SubtitleFrameTrackView.swift` (Line 383)의 `allowsBodyDrag = false` 변경
- `SubtitleSegmentLongPressMergeGesturePolicy.swift` (Line 5)의 `isEnabled = false` 변경
- `SubtitleSegmentDragPreviewPolicy.swift`에 `singleEdgeMovePreviewRange` 헬퍼 추가 및 `SubtitleFrameTrackGestureManager+Drag.swift` (`.singleEdgeMove` 분기) 연동
