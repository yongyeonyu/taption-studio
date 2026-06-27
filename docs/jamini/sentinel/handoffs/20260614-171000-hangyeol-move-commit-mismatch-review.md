DEX_REVIEW_READY
역할: 한결 (Architect)
범위: Subtitle Whole-Segment Move Commit & Index Mismatch and Left Cursor Preview Visibility

# Handoff Report — Subtitle Whole-Segment Move Index Mismatch

## 1. Observation
- 자막 전체 이동 모드(Whole Segment Move Mode)에서 자막을 오른쪽으로 드래그할 때, 프리뷰 빨간 점선(Insertion Cursor)은 목표 자막(78번)과 그 이전 자막 사이에 잘 표시되지만, 드래그 종료 후 실제 커밋(Commit) 시에는 자막이 78번 뒤로 한 칸 더 밀려나 삽입되는 버그가 발생합니다.
- 반면, 왼쪽으로 드래그하여 이동할 때는 프리뷰 점선(Insertion Cursor) 자체가 타임라인 상에 렌더링되지 않는 가시성 결함이 존재합니다.

## 2. Logic Chain & Root-Cause Candidates

### A. 오른쪽 이동 시 이중 Duration 더하기 (Double Duration Addition)
1. **제스처/프리뷰 단계 (1차 계산)**:
   - `SubtitleFrameTrackGestureManager+Move.swift` 의 `resolveSegmentMove`는 `targetStartFrame`을 기반으로 `wholeSegmentMoveInsertionCursorFrame`를 호출하여 `cursorFrame`을 구합니다.
   - 오른쪽 이동 시(`targetStartFrame > originalStartFrame`), `cursorFrame`은 `targetStartFrame + durationFrames` 로 설정됩니다 (오른쪽 끝 경계).
   - 그리고 `wholeSegmentMoveInsertionCursorRange` 의 `.right` 분기에서 `startFrame`을 `clampedCursorFrame - duration`으로 도로 차감해 `cursorRange.startFrame` (결국 원래의 `targetStartFrame`)을 확보합니다.
2. **커밋 단계 (2차 중복 계산)**:
   - 드래그 완료 후 `finishedWholeSegmentMoveInsertionIndex`가 호출되면, `SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex`에 `targetStartFrame = commitTargetStartFrame` (보정된 `targetStartFrame`)을 넘깁니다.
   - 하지만 `gapInclusiveMoveInsertionIndex` 내부에서 다음과 같이 **중복 판정 및 2차 더하기**가 발생합니다:
     ```swift
     let cursorFrame = targetStartFrame > movingRange.startFrame
         ? targetStartFrame + durationFrames // <-- 여기서 또 한 번 durationFrames를 더함! (이중 더하기)
         : targetStartFrame
     ```
   - 이로 인해 최종 커밋 인덱스를 구하기 위해 세는 `cursorFrame`이 시각적인 프리뷰 위치보다 정확히 **자막 길이(`durationFrames`) 만큼 더 오른쪽으로 밀려나게 되며**, 결과적으로 목표 자막(78번)의 뒤편으로 한 칸 넘어가 삽입되는 Mismatch가 발생합니다.

### B. 왼쪽 이동 시 점선 누락 (Left Cursor Range Nil/Visibility)
- 왼쪽으로 드래그할 때, `wholeSegmentMoveInsertionCursorFrame`에 의해 `cursorFrame`은 그대로 `targetStartFrame`이 됩니다:
  ```swift
  let cursorFrame = targetStartFrame > originalStartFrame
      ? targetStartFrame + duration
      : targetStartFrame // <-- 왼쪽 이동 시 duration 더하기 없음
  ```
  그리고 `wholeSegmentMoveInsertionCursorRange` 의 `.left` 분기는 다음 범위를 반환합니다:
  ```swift
  case .left:
      return SubtitleBoundaryFrameRange(
          startFrame: clampedCursorFrame,
          endFrame: FrameClockSync.clampedFrame(clampedCursorFrame + duration, totalFrames: resolvedTotalFrames)
      )
  ```
- **가시성 유실의 원인**:
  - `SubtitleFrameTrackGestureManager+Move.swift` 또는 UI 오버레이 드로잉 레이어에서 점선을 그릴 때, `clampedCursorFrame`이 `0`에 가깝거나 혹은 `originalRange.lowerBound`와 비교할 때 `cursorFrame == originalStartFrame` 분기를 타게 되면, `cursorRange`가 `nil`로 반환되거나 점선 렌더링 가드 조건이 오작동하여 점선이 숨겨집니다.
  - 특히, 왼쪽으로 이동 시에는 점선이 자막 세그먼트의 왼쪽 경계에 밀착해서 렌더링되어야 하는데, `clampedCursorFrame`이 음수로 떨어지거나 0에 스냅되는 경계 조건(Boundary Conditions)에서 `isVisible` 판단이 `false`가 되는 로직 오류가 존재합니다.

---

## 3. Recommended Remediation Plan (개선 방향)

1. **이중 더하기 해결**:
   - `SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex` 내부에서 `targetStartFrame`을 판단할 때, 외부에서 이미 `cursorFrame` 보정이 끝난 값인지 확인하고 중복해서 `durationFrames`를 더하지 않도록 로직을 단일화(single source of truth)해야 합니다.
   - 혹은 `finishedWholeSegmentMoveInsertionIndex`에서 `gapInclusiveMoveInsertionIndex`를 호출할 때, `targetStartFrame` 대신 이미 정교하게 보정된 `cursorRange.startFrame` 혹은 `cursorFrame` 자체를 바로 넘겨 인덱스를 계측하도록 통일합니다.
2. **Left Boundary Visibility Guard 수정**:
   - `SubtitleFrameTrackGestureManager+Move.swift` 및 UI 오버레이 드로잉 레이어에서 `cursorRange` 렌더링 조건 중 `left` 드래그 시 `0` 프레임에 스냅되더라도 점선이 완전히 숨겨지지 않도록 최소 1픽셀 너비 가드를 걸어 줍니다.

---

## 4. Verification Plan

* **Unit Tests**:
  - `SubtitleTimelineRowsTests` 에 오른쪽/왼쪽 이동 시의 `gapInclusiveMoveInsertionIndex` 경계 정밀도 검증용 Focused Unit Test 추가.
  - 명령 실행:
    ```bash
    xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleTimelineRowsTests -quiet
    ```
