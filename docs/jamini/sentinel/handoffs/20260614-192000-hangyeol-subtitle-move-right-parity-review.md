DEX_REVIEW_READY
역할: 한결
범위: subtitle move right covered-row parity
읽은 파일:
- [SubtitleFrameTrackGestureManager+Move.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift)
- [SubtitleSegmentDragPreviewPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift)

## 1. findings first (근본 원인 및 분석 결과)

### A. 오른쪽 이동 시 빨간 점선이 다음 세그먼트 내부에 뜨는 문제 원인
1. **비대칭적 스냅 로직 (Left-Only covered-row)**:
   - [SubtitleFrameTrackGestureManager+Move.swift:L204](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift#L204)의 `constrainedSegmentMoveCursorFrame` 함수를 보면, 왼쪽 이동(`direction == .left`) 시에만 `coveredSegmentMoveRowEndFrame` (침범한 인접 자막의 `endFrame`에 커서를 스냅하여 정렬) 규칙을 태우고 있습니다.
   - 반면 오른쪽 이동(`direction == .right`) 시에는 이러한 covered-row 예외 처리 분기가 생략되어 있습니다.
   - 이 때문에 오른쪽으로 드래그할 때 삽입 커서가 인접한 다음 자막 영역 내부로 침투하더라도, 인접 자막의 시작선(`startFrame`)에 걸리지 못하고 자막 내부의 임의의 경계(또는 snapping boundaries 집합 중 물리적으로 가장 가까운 다른 프레임)에 걸쳐져 가이드라인(빨간 점선)이 다음 세그먼트 내부에 잘못 렌더링됩니다.

### B. 오른쪽 covered-row 패리티 적용 필요성
1. **판정**:
   - **네, 반드시 대칭(Parity)으로 적용되어야 합니다.**
   - 왼쪽 이동 시 인접 자막의 오른쪽 끝(`endFrame`)에 스냅되는 것과 동일하게, 오른쪽 이동 시에는 인접 자막의 왼쪽 끝(`startFrame`)에 딱 맞물려 스냅되도록 패리티 규칙을 적용하는 것이 논리적으로 타당하며 정답 UX 계약에 맞습니다.
2. **구현 설계 안 (Draft)**:
   - `constrainedSegmentMoveCursorFrame` 내부에 `direction == .right` 분기를 추가합니다:
     ```swift
     if direction == .right,
        let coveredRowStartFrame = coveredSegmentMoveRowStartFrame(
            cursorFrame: rawCursorFrame,
            sourceRows: sourceRows,
            sourceFrameRanges: sourceFrameRanges,
            totalFrames: totalFrames,
            excluding: segmentID
        ) {
         return coveredRowStartFrame
     }
     ```
   - `coveredSegmentMoveRowEndFrame` 과 정확히 대칭되는 `coveredSegmentMoveRowStartFrame` 헬퍼 함수를 신설합니다. 침범한 range를 찾아 `map(\.endFrame)` 대신 `map(\.startFrame)` 을 돌려줍니다.
     ```swift
     func coveredSegmentMoveRowStartFrame(
         cursorFrame: Int,
         sourceRows: [SubtitleSegment],
         sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
         totalFrames: Int,
         excluding segmentID: UUID
     ) -> Int? {
         let clampedCursor = FrameClockSync.clampedFrame(cursorFrame, totalFrames: max(1, totalFrames))
         return sourceRows
             .filter { $0.id != segmentID }
             .compactMap { row -> SubtitleBoundaryFrameRange? in
                 sourceFrameRanges[row.id]
             }
             .sorted {
                 if $0.startFrame == $1.startFrame {
                     return $0.endFrame < $1.endFrame
                 }
                 return $0.startFrame < $1.startFrame
             }
             .first { range in
                 range.startFrame <= clampedCursor && clampedCursor <= range.endFrame
             }
             .map(\.startFrame)
     }
     ```

---

## 2. relevant owner seam (연관 소유권 분기선)
- **제스처 제어**: `SubtitleFrameTrackGestureManager+Move.swift` -> `resolveSegmentMove`에서 `cursorFrame` 계산에 이 제약 함수들을 조립합니다.
- **예외적 스냅 가이드**: `coveredSegmentMoveRowEndFrame` 및 신설될 `coveredSegmentMoveRowStartFrame` 이 핵심 Seam 입니다.

---

## 3. do-not-break list (유지 및 주의 사항)
- **왼쪽 정답 UX 보존**: 이미 올바르게 작동 중인 `direction == .left` 경로 및 `coveredSegmentMoveRowEndFrame` 로직을 오염시키거나 깨뜨리지 않도록 철저히 격리해 구현해야 합니다.

---

## 4. validation hints (테스트 포인트)
- **단위 테스트 시나리오 (Unit Test Proposal)**:
  - `SubtitleFrameTrackGestureManagerTests.swift` 또는 관련 timeline 스냅 테스트 내에 다음 케이스를 정의합니다.
  - **테스트 환경**: 자막 A `[0 ~ 100]`, 자막 B `[150 ~ 250]` 배치.
  - **시나리오**: 자막 A를 오른쪽으로 드래그하여 targetStartFrame을 120으로 설정 (A의 duration=100 이므로 endFrame은 220이 됨. 즉 자막 B의 start인 150 영역을 침입).
  - **기대 결과**: 자막 A의 오른쪽 이동 drag 시 계산되는 `cursorFrame` 이 자막 B 내부인 220 주변이 아닌, 정확히 자막 B의 시작점인 **150** 으로 스냅 고정되는지 확인합니다.
