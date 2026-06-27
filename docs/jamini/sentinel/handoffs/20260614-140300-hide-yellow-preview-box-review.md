# DEX_REVIEW_READY

역할: 유진
범위: ios/Taption/UI/Release/SubtitleFrameTrackView.swift

읽은 파일:
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift

결론: 자막 이동 모드에서 동작(이동/스냅 등) 로직을 건드리지 않고 노란색 프리뷰 박스의 그리기만 중단하는 가장 좁고 안전한 렌더링 솔기는 `SubtitleSegmentMoveInsertionCursorView` 구조체의 `body` 프로퍼티입니다.

findings:
1. **The Narrowest Render Seam (가장 좁은 렌더링 솔기)**:
   - 파일: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
   - **권장 패치 지점**: `SubtitleSegmentMoveInsertionCursorView` 구조체의 `body` (Line 958-977)
   - **패치 방향**:
     노란색 오버레이 사각형을 그리는 `body`의 내부 렌더링을 완전히 제거하고 `EmptyView()`를 리턴하도록 교체합니다.
     ```swift
     struct SubtitleSegmentMoveInsertionCursorView: View {
         let startX: CGFloat
         let endX: CGFloat
         let topY: CGFloat
         let bottomY: CGFloat

         var body: some View {
             EmptyView()
         }
     }
     ```
   - **이 지점이 가장 좁은 Seam인 이유**:
     - `SubtitleFrameTrackView` 메인 뷰 내부의 ZStack 구조, 레이아웃 조건식(`if let cursorRange`), zIndex 등 본문 레이아웃 배치 코드를 전혀 건드리지 않습니다.
     - 오직 드래그 시 프리뷰 박스 렌더링만 전담하는 Leaf 뷰의 픽셀 그리기를 차단하므로, 컴파일 안정성이 가장 높고 사이드 이펙트가 최소화됩니다.

2. **Alternative Seam (대안 패치 지점)**:
   - `SubtitleFrameTrackView` 본문 내부의 인스턴스화 조건절 (Line 595-613)을 스킵하는 방안입니다.
     ```swift
     // SubtitleFrameTrackView.swift
     if let cursorRange = gestureManager.segmentMoveInsertionCursorRange {
         // SubtitleSegmentMoveInsertionCursorView를 렌더링하는 대신 EmptyView() 처리
         Color.clear.frame(width: 1, height: 1)
     }
     ```
   - 메인 파일 본문을 수정하므로 권장안보다 범위는 넓지만, 추후 노란색 프리뷰 기능을 다시 복구할 때 코드 주석을 해제하기에 직관적이라는 장점이 있습니다.

3. **이동 로직 영향 검증 (Logic Parity)**:
   - `gestureManager` 내부의 세그먼트 프레임 계산, 제스처 좌표 추적(`translationX`), 스냅 임계값 적용 등 코어 비즈니스 로직은 `gestureManager.segmentMoveInsertionCursorRange` 상태값을 통해 그대로 유지됩니다.
   - 따라서 프리뷰 박스의 시각적 렌더링만 멈추고 실제 자막 이동 기능은 영향 없이 100% 동일하게 작동합니다.

4. **False-Confidence Risk (검증 상의 위험 요소)**:
   - 화면에 박스가 보이지 않게 되므로, UI 테스트나 스냅샷 테스트 중 노란색 상자의 픽셀/색상 존재를 단언(assert)하는 로직이 있다면 빌드는 성공하더라도 런타임 테스트 실패를 유발할 수 있습니다.
   - 패치 후 전체 단위 테스트 및 핵심 UI smoke test를 한 번 돌려 회귀 여부를 사전 검사해야 합니다.

defer: 없음

덱스 확인 포인트:
- `SubtitleSegmentMoveInsertionCursorView` 내에 `EmptyView()`를 적용하여 노란색 박스를 그리지 않는 방향에 대한 동의 여부
- UI 스냅샷 회귀에 영향이 없는지 UI 테스트 실행 결과 확인
