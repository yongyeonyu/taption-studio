# DEX_REVIEW_READY

역할: 유진
범위: ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift, ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift, ios/TaptionTests/UX/SubtitleSegmentDragPreviewPolicyTests.swift

읽은 파일:
- ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift
- ios/TaptionTests/UX/SubtitleSegmentDragPreviewPolicyTests.swift

결론: 우측 자막 이동 시 노란색 프리뷰 박스가 빨간 dashed cursor에서 끝나지 않고 시작하는 위치로 잘못 설정되어, 자막이 오른쪽으로 1단계 overshoot되는 버그가 맞습니다. `wholeSegmentMoveInsertionCursorRange` 함수에서 `direction` 파라미터를 활용하여 우측 이동(`.right`) 시에는 cursorFrame이 프리뷰의 끝(End)이 되도록 패치해야 하고, 이를 방치하고 있던 기존의 모순된 단위 테스트도 함께 정정해야 합니다.

findings:
1. **Owner Function (담당 함수)**:
   - 파일: [SubtitleSegmentDragPreviewPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift)
   - 함수: `wholeSegmentMoveInsertionCursorRange(cursorFrame:direction:durationFrames:totalFrames:)` (Line 116-129)
   - **현재 문제점**: `direction` 파라미터를 입력받고 있지만, 본문 내에서는 이를 전혀 타지 않고 항상 `startFrame: clampedCursorFrame`, `endFrame: clampedCursorFrame + duration`을 리턴하여 우측 드래그 시 1단계 오버슈트가 발생하고 있습니다.

2. **개선 타당성 및 패치 방향 (Interaction Parity)**:
   - **우측 드래그 시 (`direction == .right`)**:
     자막을 오른쪽으로 드래그할 때는 자막의 **우측(End)** 경계가 타겟(빨간 dashed cursor)에 정렬되어야 합니다.
     따라서 프리뷰 박스의 **끝(End)**이 `cursorFrame`이 되고, **시작(Start)**은 `cursorFrame - duration`이 되는 것이 논리적으로 타당합니다.
     ```swift
     let start = direction == .right ? clampedCursorFrame - duration : clampedCursorFrame
     let end = direction == .right ? clampedCursorFrame : clampedCursorFrame + duration
     return SubtitleBoundaryFrameRange(
         startFrame: FrameClockSync.clampedFrame(start, totalFrames: resolvedTotalFrames),
         endFrame: FrameClockSync.clampedFrame(end, totalFrames: resolvedTotalFrames)
     )
     ```
   - **좌측 드래그 시 (`direction == .left` / `.none`)**:
     자막을 왼쪽으로 드래그할 때는 자막의 **좌측(Start)** 경계가 타겟에 정렬되므로 기존처럼 `startFrame: clampedCursorFrame`, `endFrame: clampedCursorFrame + duration`으로 정렬되는 것이 맞습니다.

3. **단위 테스트 오류 분석 (Broken Unit Test)**:
   - 파일: [SubtitleSegmentDragPreviewPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleSegmentDragPreviewPolicyTests.swift)
   - 함수: `insertionCursorRangeMatchesSubtitleDuration` (Line 154-180)
   - **원인**: 기존 단위 테스트는 `rangeRight` (`direction: .right`)의 기대값을 `startFrame == 110`, `endFrame == 140`으로 잘못 지정하여, 버그가 있는 현재의 오버슈트 동작 방식을 검증 규격으로 인정하고 있었습니다.
   - **정정 방향**: `rangeRight` 검증 기대값을 `startFrame == 80`, `endFrame == 110`으로 정정해야 올바른 상호작용 프리뷰에 부합합니다.

4. **False-Confidence Risk (검증 오판 위험)**:
   - 기존의 잘못 설계된 단위 테스트가 버그 동작을 통과시키도록 작성되어 있어, 단순히 `xcodebuild test`가 성공(Green)하는 것만으로는 이 버그를 감지하지 못하는 False-Confidence 상태였습니다.

defer: 없음

덱스 확인 포인트:
- `wholeSegmentMoveInsertionCursorRange` 내 `direction`에 따른 분기 로직이 올바르게 설계되었는지 확인
- `SubtitleSegmentDragPreviewPolicyTests.swift` 내 `rangeRight` 기대 검증값 정정 필요성 확인
