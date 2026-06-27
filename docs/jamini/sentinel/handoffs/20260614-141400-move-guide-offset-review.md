# DEX_REVIEW_READY

역할: 유진
범위: ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift, ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift, ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift, ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift

읽은 파일:
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift
- ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift
- ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift
- ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift

결론: 자막 이동 모드에서 드래그 방향과 무관하게 항상 시작(`.start`) 엣지 스냅 피드백을 우선 리턴하도록 하드코딩되어 있어, 왼쪽 이동 시 가이드선이 자막 오른쪽(`.end`)에 앵커링되어 1단계 오버슈트하고, 오른쪽 이동 시 가이드선이 자막 왼쪽(`.start`)에 앵커링되어 1단계 언더슈트하는 문제가 발생합니다. 드래그 방향에 따라 충돌 평가 엣지 우선순위를 뒤집도록(reversed) 정규화하는 패치를 제안합니다.

findings:
1. **Narrowest Owner Seam (방향성 오프셋 유발 Seam)**:
   - 파일: [SubtitleBoundarySnapFeedback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift)
   - 함수: `resolveSegmentMove(from:segmentID:previewFrameRanges:enableMagnetSnapping:suppressGapCandidateAttachment:)` (Line 87-110)
   - **원인 분석**:
     자막 이동 시 스냅 대상 경계를 결정할 때, 드래그 방향을 인지하지 못하고 무조건 `.start` 엣지 스냅을 먼저 평가한 후 실패하면 `.end` 엣지를 평가합니다.
     - **우측 드래그 시**: 자막의 우측 경계(`.end`)가 정렬되어야 하나 왼쪽(`.start`) 엣지 스냅이 먼저 걸려 가이드가 자막 좌측에 노출되므로, 자막 길이만큼 처져 보이는 **1단계 언더슈트**가 됩니다.
     - **좌측 드래그 시**: 자막의 좌측 경계(`.start`)가 정렬되어야 하나 뒤쪽 `.end` 엣지가 걸려 가이드가 우측에 노출되므로, 자막 길이만큼 튀어 보이는 **1단계 오버슈트**가 됩니다.

2. **개선 방향 (Directional Normalization)**:
   - 스냅 판단 함수에 드래그 방향(`direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection`) 파라미터를 추가 주입합니다.
   - 드래그 방향에 맞추어 평가 대상 엣지(`edge`)의 우선순위를 역전(reversed)시킵니다:
     - **우측 드래그(`.right`)**: `.end` 엣지 스냅을 1순위로 평가.
     - **좌측 드래그(`.left` / `.none`)**: `.start` 엣지 스냅을 1순위로 평가.
     ```swift
     let firstEdge: SubtitleBoundaryEdge = direction == .right ? .end : .start
     let secondEdge: SubtitleBoundaryEdge = direction == .right ? .start : .end

     return resolvePreviewAttachment(..., edge: firstEdge)
         ?? resolvePreviewAttachment(..., edge: secondEdge)
     ```
   - 이 패치가 적용되면 드래그 충돌 면과 빨간 점선 가이드의 앵커가 정확하게 일치하게 됩니다.

3. **테스트 보완 포인트 (TaptionTests)**:
   - 파일: [SubtitleFrameTrackGestureManagerTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift)
   - 이동 방향에 따른 스냅 피드백 결과의 앵커 엣지가 올바르게 대칭 검증되도록 테스트 케이스 추가 및 정정이 필요합니다.

4. **False-Confidence Risk (검증 상의 위험 요소)**:
   - 기존의 단위 테스트 스위트에서 단방향 혹은 엣지가 고정된 스냅 피드백 조건만 통과시키도록 구현되어 있을 경우, 실제 런타임 비대칭 오버슈트 버그를 감지하지 못하고 빌드만 통과(False-Confidence)할 수 있습니다.
   - 좌/우 슬라이딩 스냅 피드백의 대칭성 검증을 커버하도록 테스트를 강화해야 합니다.

defer: 없음

덱스 확인 포인트:
- `resolveSegmentMove`에 `direction` 파라미터를 인입하여 1순위 스냅 엣지(`firstEdge`)를 드래그 방향에 맞춰 다이나믹하게 역전시키는 패치안의 승인 여부
- 해당 패치 도입에 따른 `SubtitleFrameTrackGestureManagerTests`의 대칭적 테스트 수정 동의
