DEX_REVIEW_READY
역할: 한결 (Architect)
범위: Subtitle Move Red Guide vs Commit Semantics Alignment

# Handoff Report — Subtitle Move Red Guide vs Commit Semantics

## 1. Observation
- 자막 전체 이동(Whole Segment Move) 드래그 세션 진행 중, 사용자 화면에 표시되는 빨간 점선 가이드(Red dotted guide)와 드래그 종료 시 실제 커밋에 전달되는 `targetStartFrame`의 의미론적 불일치(Semantic mismatch) 요건이 분석되었습니다.
- 드래그 완료 시 `targetStartFrame`은 실제 이동되는 세그먼트의 시작 프레임(`moved segment start frame`)으로 확고하게 유지되어야 하며, 화면의 빨간 점선 가이드는 `snapFeedback`으로부터 파생된 preview 범위가 아닌 `segmentMoveInsertionCursorFrame`에 근거하여 렌더링되어야 한다는 설계 제안서입니다.

## 2. Architecture & Logic Chain

### A. Commit Semantics (`targetStartFrame`)
- 드래그 종료 시점(`onEnded`)에서 최종 커밋에 전달되는 `targetStartFrame`은 이동된 자막 세그먼트가 실제로 재배치될 대상 위치의 시작 경계 프레임(Start Frame)이어야 합니다.
- 이는 `ContentViewModel` 및 `SubtitleBoundaryAdjustment.resolvedWholeSegmentReorder`에서 자막 데이터를 안전하게 정렬(reorder)하고 타이밍 데이터를 갱신(timing update)하는 가장 근본적인 기준값입니다.

### B. Red Dotted Guide (`segmentMoveInsertionCursorFrame`)
- 기존의 빨간 점선 가이드 렌더링 프레임(`renderedSnapFeedbackFrame`)은 `SubtitleTrackSnapGuideFramePolicy.resolvedFrame`을 거치며 `snapFeedback` 및 `previewFrameRanges`에 의존하여 계산되고 있습니다.
  - 예: `previewRange.startFrame` 혹은 `previewRange.endFrame`을 리턴.
- **리스크 및 오작동**:
  - `snapFeedback` 기반의 프리뷰 범위를 사용하면, 마그네틱 스냅의 감도나 궤적에 따라 점선 가이드의 위치가 비동기로 격렬하게 튀게 됩니다.
  - 특히 이동 대상 인덱스를 판정하는 기준은 `segmentMoveInsertionCursorFrame`인데, 점선은 `snapFeedback` 기반으로 다르게 표현되면 **"사용자가 본 점선 위치와 자막이 실제 드롭되는 위치가 달라지는"** 시각적/경험적 괴리(Semantic misalignment)가 발생합니다.
  - 따라서, 빨간 점선 가이드는 스냅 궤적에서 유도된 preview 범위가 아니라, 물리적인 자막 삽입 경계를 가리키는 `gestureManager.segmentMoveInsertionCursorFrame` 에 단단히 동기화되어 렌더링되어야 타임라인 정렬의 정합성이 일치합니다.

---

## 3. Key Risks & Focused Tests

### 핵심 리스크 (Risks)
1. **경험적 피드백 왜곡 (Visual Feedback Discrepancy)**:
   - 사용자가 드래그를 놓은 순간 빨간 점선이 가리키던 경계선이 아닌 한 칸 옆의 엉뚱한 경계선에 자막이 드롭(Commit)되어 사용성에 심각한 혼란을 유발할 수 있습니다.
2. **스냅 강도 피드백 불안정성**:
   - `snapFeedback`에 기반하여 가이드를 그릴 경우, 스냅 강도 단계(Strength step)가 바뀔 때 가이드가 미세하게 튀거나 번쩍이는 렌더링 Churn 현상이 나타날 위험이 있습니다.

### 필수 유닛 테스트 (Focused Tests)
1. **`SubtitleTrackSnapGuideFramePolicyTests`**:
   - `testResolvedFrameAlignsWithInsertionCursorFrame`: `isSingleSegmentMoveActive`가 활성화되어 있을 때, 스냅 상태에 상관없이 `resolvedFrame`이 `segmentMoveInsertionCursorFrame`에 온전히 수렴하며 preview range의 왜곡에 영향받지 않음을 보장하는 테스트.
2. **`SubtitleFrameTrackGestureManagerTests`**:
   - `testMoveCommitFramePreservesStartBoundary`: 전체 이동 종료 시 `callbacks?.onFinishSubtitleSegmentMove` 로 넘어가는 프레임이 세그먼트의 시작 프레임(`commitTargetStartFrame`)과 정확히 매칭됨을 검증하는 테스트.
   - 실행 명령어:
     ```bash
     xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -quiet
     ```
