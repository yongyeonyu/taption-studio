DEX_REVIEW_READY
역할: 한결 (Architect)
범위: Subtitle Whole-Segment Move Index Mapping Rewrite & Export Integrity

# Handoff Report — Subtitle Move-Mode Index Mapping Rewrite

## 1. Observation
- 자막 전체 이동 모드(Whole Subtitle Move Mode)에서 사용자가 자막을 좌우로 드래그하여 재정렬할 때, 무음/공백 세그먼트(Gap)가 타임라인 배열(`rows`)에는 존재하지만 인덱스 계산(`wholeSegmentMoveInsertionIndex`)에서는 배제되는 오류가 식별되었습니다.
- 기존 로직은 `otherRealRows` (실자막만 필터링한 배열) 상의 개수 `k`를 구해 `destinationIndex`로 반환하지만, 실제 재정렬을 수행하는 `resolvedWholeSegmentReorder`에서는 Gap을 포함하는 전체 `rows` 배열에 이 `k`를 직접 삽입(`insert(..., at: destinationIndex)`)하므로, Gap의 개수만큼 인덱스가 누락/왜곡되는 인덱스 불일치가 발생합니다.
- 이에 따라 자막을 이동할 때 엉뚱한 위치로 재배치되거나 순서 정렬이 깨지는 오동작이 일어납니다.

## 2. Proposed Architecture & Logic Chain

### A. Gap 세그먼트의 '일반 행' 승격 (Timeline Reordering Layer)
- 타임라인 상에서 자막의 물리적 재배치(Reorder)와 프레임/타이밍 데이터 싱크는 Gap을 특별 취급하여 배제하지 않고, 일반 자막 행과 완벽하게 동일한 **일반 행(Ordinary Rows)**으로 매핑하여 인덱스를 계산해야 합니다.
- `wholeSegmentMoveInsertionIndex` 와 `finishedWholeSegmentMoveInsertionIndex` 내부에서 `otherRealRows`로 필터링하지 않고, Gap을 포함한 전체 `rows` 상의 실제 삽입 인덱스를 반환하도록 수정합니다.

### B. Export / SRT 정합성 분리 (Export Layer)
- 타임라인 내부 정렬 시에는 Gap을 포함하여 올바르게 순서가 바뀌어야 하지만, 자막 파일(SRT) 포맷팅 및 비디오 Export 시에는 **실제 자막만(Real-subtitle-only)**의 순서로 1부터 인덱싱되어야 합니다.
- 다행히 `SRTFormatter.swift` 의 `format` 메소드는 이미 `shouldFormat(segment)`을 통해 Gap을 완벽히 필터링하고 있으며, 루프 내에서 자체 `cueIndex = 1` 변수를 증가시키며 파일에 출력하고 있어 세그먼트 내부 `.index` 값에 의존하지 않습니다.
- `SubtitleVideoExportRenderer.swift` 도 동일하게 `!$0.isGap` 필터를 적용하므로, 타임라인 내부에서 Gap을 포함한 인덱스 재정렬이 일어나더라도 최종 export 결과물에는 영향을 미치지 않고 완벽한 인덱스 정합성이 보장됩니다.

### C. Refactored Code Draft

`ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift` 내의 두 헬퍼 함수를 다음과 같이 리라이팅하도록 제안합니다.

```swift
    static func wholeSegmentMoveInsertionIndex(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        movingIndex: Int,
        targetCursorFrame: Int
    ) -> Int {
        guard rows.indices.contains(movingIndex) else {
            return movingIndex
        }

        let movingRange = ranges[rows[movingIndex].id] ?? SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 0)
        let durationFrames = max(1, movingRange.endFrame - movingRange.startFrame)
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            targetCursorFrame < movingRange.startFrame
            ? .left
            : (targetCursorFrame > movingRange.startFrame ? .right : .none)

        let cursorFrame = switch direction {
        case .left:
            targetCursorFrame
        case .right:
            targetCursorFrame + durationFrames
        case .none:
            movingRange.startFrame
        }

        if cursorFrame == movingRange.startFrame {
            return movingIndex
        }

        // Gap을 포함한 전체 rows를 순회하며 cursorFrame 기준 삽입 위치 계산
        var insertionIndex = 0
        for (offset, segment) in rows.enumerated() {
            guard offset != movingIndex else { continue }
            guard let range = ranges[segment.id] else { continue }

            let isAheadOfCursor: Bool = switch direction {
            case .right:
                range.startFrame <= cursorFrame
            case .left:
                range.endFrame <= cursorFrame
            case .none:
                false
            }

            if isAheadOfCursor {
                insertionIndex += 1
            }
        }

        return min(max(insertionIndex, 0), max(0, rows.count - 1))
    }
```

- `finishedWholeSegmentMoveInsertionIndex` 도 이와 일치하게 Gap 필터링을 제거하고 전체 rows를 순회하는 방식으로 대칭 수정합니다.

## 3. Verification Plan & Test Scenarios

### 시나리오 A: Gap이 없는 타임라인 내 자막 좌측 이동
- **Input Rows**: `[S1(0-10s), S2(10-20s), S3(20-30s)]`
- **Action**: `S3`를 `12s` (즉, S2의 중간 지점)으로 이동
- **Expected Index Calculation**:
  - `direction` = `.left`, `cursorFrame` = 12s
  - S1(0-10s) endFrame 10s <= 12s -> ahead (`+1`)
  - S2(10-20s) endFrame 20s > 12s -> not ahead (`+0`)
  - **Resulting InsertionIndex**: `1` (S1과 S2 사이) -> 결과 배열: `[S1, S3, S2]` (정상)

### 시나리오 B: Gap이 존재하는 타임라인 내 자막 좌측 이동 (Gap 영역으로 진입)
- **Input Rows**: `[S1(0-10s), Gap(10-15s), S2(15-25s)]`
- **Action**: `S2`를 `12s` (Gap 영역 내)로 이동
- **Expected Index Calculation**:
  - `direction` = `.left`, `cursorFrame` = 12s
  - S1(0-10s) endFrame 10s <= 12s -> ahead (`+1`)
  - Gap(10-15s) endFrame 15s > 12s -> not ahead (`+0`)
  - **Resulting InsertionIndex**: `1` (S1 바로 뒤, Gap 바로 앞) -> 결과 배열: `[S1, S2, Gap]` (정상)

### Unit Test Draft (for `SubtitleTimelineRowsTests` or similar)
```swift
func testWholeSegmentMoveIndexWithGaps() {
    let s1 = SubtitleSegment(id: UUID(), index: 1, start: 0, end: 10, text: "S1")
    let gap = SubtitleSegment(id: UUID(), index: 2, start: 10, end: 15, text: "", isGap: true)
    let s2 = SubtitleSegment(id: UUID(), index: 3, start: 15, end: 25, text: "S2")
    let rows = [s1, gap, s2]

    var ranges: [UUID: SubtitleBoundaryFrameRange] = [:]
    ranges[s1.id] = SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 300)      // 30fps 기준
    ranges[gap.id] = SubtitleBoundaryFrameRange(startFrame: 300, endFrame: 450)
    ranges[s2.id] = SubtitleBoundaryFrameRange(startFrame: 450, endFrame: 750)

    // S2를 12초(360프레임)로 이동할 때 insertion index 계산
    let index = SubtitleBoundaryAdjustment.wholeSegmentMoveInsertionIndex(
        rows: rows,
        ranges: ranges,
        movingIndex: 2,
        targetCursorFrame: 360
    )

    XCTAssertEqual(index, 1, "S2 should be inserted at index 1 (between S1 and Gap)")
}
```

## 4. Caveats & Risks
- **No Patch**: 이 보고서는 아키텍처 분석 및 설계 제안서이며, 실제 소스코드에는 어떠한 커밋이나 패치도 적용하지 않았습니다.
- **Timing Edge Cases**: Gap과 실자막의 경계 프레임이 맞닿아 있는 경우, 부동소수점 오차에 의해 경계 판정이 1프레임 미세하게 밀릴 수 있으므로 `FrameClockSync` 스냅 헬퍼를 적극 활용해야 합니다.
- **Language**: 화면에 표시되는 텍스트 및 에러 경고 등은 모두 영어로 일관되게 적용되어야 합니다.
