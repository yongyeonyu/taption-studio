# DEX_REVIEW_READY

역할: 한결
범위: ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift, ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift

읽은 파일:
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift
- ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift

결론: 자막 이동 모드에서 드래그 중인 엣지 타입(Start/End) 대신 원래 자막 영역(Original Range) 대비 이동된 위치(Moved Target Frame)의 변위(Displacement delta)를 판정 기준으로 삼아, 왼쪽으로 이동 시 빨간 선이 노란 박스의 Start에 오고 오른쪽으로 이동 시 End에 오도록 최소 안전 패치를 제안합니다.

findings:
1. **최소 안전 패치 포인트**:
   - 파일: `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift`
   - 함수: `wholeSegmentInsertionCursorRange` (Line 334-360)
   - 패치 방향:
     기존 `switch edge`로 노란 박스의 앵커를 결정하던 방식을 아래와 같이 원래 자막의 엣지 프레임 대비 변위(`delta = anchorFrame - originalEdgeFrame`)를 비교하는 방식으로 변경합니다.
     ```swift
     guard let originalSegment = source.first(where: { $0.id == segmentID }) else { return nil }
     let originalRange = FrameClockSync.segmentFrameRange(for: originalSegment, fps: fps)
     let originalEdgeFrame = (edge == .start) ? originalRange.lowerBound : originalRange.upperBound
     let delta = anchorFrame - originalEdgeFrame

     let isMovingLeft: Bool
     if delta < 0 {
         isMovingLeft = true
     } else if delta > 0 {
         isMovingLeft = false
     } else {
         isMovingLeft = (edge == .start) // 제자리일 때는 원래 드래그 엣지 기준 fallback
     }

     if isMovingLeft {
         return SubtitleBoundaryFrameRange(
             startFrame: anchorFrame,
             endFrame: anchorFrame + durationFrames
         )
     } else {
         return SubtitleBoundaryFrameRange(
             startFrame: anchorFrame - durationFrames,
             endFrame: anchorFrame
         )
     }
     ```

2. **추가 테스트 케이스 설계**:
   - 파일: `ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift`
   - 추가할 테스트:
     - **`.start` 핸들을 오른쪽으로 드래그할 때**: 원래 `[30, 60]` 범위의 세그먼트의 `.start` 엣지를 `90` 프레임으로 드래그한 경우, displacement는 `+60`이므로 오른쪽 이동 판정입니다. 따라서 빨간 선(`90`)이 노란 박스의 End에 위치해 박스 범위는 `[60, 90]`이 되어야 합니다.
     - **`.end` 핸들을 왼쪽으로 드래그할 때**: 원래 `[30, 60]` 범위의 세그먼트의 `.end` 엣지를 `0` 프레임으로 드래그한 경우, displacement는 `-60`이므로 왼쪽 이동 판정입니다. 따라서 빨간 선(`0`)이 노란 박스의 Start에 위치해 박스 범위는 `[0, 30]`이 되어야 합니다.

defer: 없음

덱스 확인 포인트:
- `SubtitleFrameTrackGestureManager+Drag.swift` 내의 `wholeSegmentInsertionCursorRange` 함수가 변위 계산을 정확히 수행하는지 검증
- 추가될 테스트 케이스를 통한 검증 및 빌드 정상 여부 확인
