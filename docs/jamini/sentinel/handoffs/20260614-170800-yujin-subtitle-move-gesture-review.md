DEX_REVIEW_READY
역할: 유진
범위: Subtitle move gesture owner files
읽은 파일:
- [SegmentTimelineBlockView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift)
- [SegmentTimelineBlockView+Gestures.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift)
- [SubtitleFrameTrackGestureManager+Move.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift)
- [SubtitleSegmentDragPreviewPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift)

## 1. findings first (핵심 분석 결과)

### A. 흰색 원 경계 스냅 시 한 칸 더 넘어가는 현상 (오차 원인)
1. **닫힌 구간 경계 판정 문제 (`coveredSegmentMoveRowEndFrame`)**:
   - [SubtitleFrameTrackGestureManager+Move.swift:L270](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift#L270)의 `range.startFrame <= clampedCursor && clampedCursor <= range.endFrame` 구문이 원인입니다.
   - 드래그하여 이동 중인 `clampedCursor`가 인접 자막 경계선에 딱 닿는 즉시 `=` 조건에 걸려 인접 자막 내부로 침투했다고 판단하고, 해당 자막의 `endFrame`으로 강제 스냅시킵니다.
   - 이로 인해 경계를 넘지 않고 딱 맞닿기만 한 상태에서도 1프레임 안으로 들어간 것처럼 판정되어 스냅이 한 칸 더 진행된 위치에 걸리는 시각적 정렬 불일치가 발생합니다.

2. **반올림 정합성 오차**:
   - [SubtitleSegmentDragPreviewPolicy.swift:L27](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift#L27) 및 [L144](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift#L144)의 `rounded()` 처리 시 스크롤/드래그 오프셋에 대해 정밀한 내림(`floor`) 대신 반올림을 수행하므로, 경계에 아슬아슬하게 닿기 전에 이미 다음 프레임으로 정밀 계산 상 앞서 스냅되는 현상이 기여합니다.

### B. 손가락 touch anchor 보존 필요성
1. **현상**:
   - `SegmentTimelineBlockView+Gestures.swift`에서 `translation.width`를 기준으로 계속해서 누적 물리 이동량을 추적하여 `unclampedTargetStartFrame`을 계산합니다.
2. **판정**:
   - **반드시 보존되어야 합니다.**
   - touch anchor를 보존하지 않고 매 스냅마다 앵커를 현재 스냅 프레임에 맞춰 리셋하게 되면, 사용자가 스냅 영역을 이탈하기 위해 손가락을 더 움직일 때 자막 블록이 갑자기 툭 튀는 **Jumping/Lurching 현상**이 발생합니다.
   - 현재 구현된 `segmentMovePauseLock` 및 `bodyMoveFrameSmoother`가 이 보존된 touch anchor와 물리 오프셋 간의 완충(pause 및 lock-release) 역할을 제대로 제어하고 있으므로, touch anchor를 리셋하거나 파괴해서는 안 됩니다.

### C. Red Guide(빨간 점선) vs 실제 Commit의 Owner Split
1. **Red Guide (빨간 점선 가이드)**:
   - 드래그 중에 실시간 스냅 조건이 반영된 `@Published` 필드 `segmentMoveInsertionCursorFrame` (혹은 `activeBoundarySnapFeedback.snapFrame`)을 감시하여 그 프레임 위치에 빨간 점선을 렌더링합니다.
2. **실제 Commit (데이터 저장)**:
   - 제스처가 끝나는 `finishSegmentMove` 호출 시 `resolution.commitTargetStartFrame` (즉, `cursorRange.startFrame`)을 최종 인자로 하여 `callbacks?.onFinishSubtitleSegmentMove(segmentID, ...)`로 메인 뷰모델에 전달 및 상태 커밋합니다.
3. **Owner Split Seam**:
   - **UI Layer**: 드래그 중인 임시 스냅 상태 피드백을 화면 가이드로 표출.
   - **UX/Core Layer**: 최종 드롭된 위치의 커밋 계산 범위를 트랜잭션으로 확정하여 디스크 및 히스토리에 반영.

---

## 2. relevant owner seam (연관 소유권 분기선)
- **제스처 매핑**: `SegmentTimelineBlockView+Gestures.swift` -> `DragGesture(minimumDistance: 10, ...)` 가 사용자 입력을 캡처하여 `onUpdateSegmentMove` 콜백을 호출합니다.
- **좌표/프레임 변환**: `SubtitleSegmentDragPreviewPolicy.swift` -> `wholeSegmentMoveTargetStartFrame`이 픽셀 변위(`translationX`)를 프레임으로 변환합니다.
- **스냅 및 방향 제어**: `SubtitleFrameTrackGestureManager+Move.swift` -> `resolveSegmentMove`가 최종 방향에 따른 스냅 프레임 및 커서 범위를 결정해 최종 커밋 값을 생성합니다.

---

## 3. do-not-break list (유지 및 주의 사항)
- **`segmentMovePauseLock` 동작 보존**: 스냅 제스처 시 스냅 영역에서의 일시 정지(Pause Lock)가 정상 작동하여 부드러운 스냅 경험을 줍니다. 이 락의 상태 머신 로직을 깨뜨리지 마십시오.
- **`wholeSegmentMoveInsertionCursorFrame` 방향성**: 오른쪽 이동 시 `start + duration`, 왼쪽 이동 시 `start` 로 분기 처리되는 삽입 규칙을 유지하여 충돌 없는 자막 삽입을 보장하십시오.

---

## 4. validation hints (검증 가이드)
- **경계 정밀도 검증**:
  - 자막의 바로 옆 경계로 왼쪽 드래그 스냅 시, 1프레임 더 덮어쓰거나 한 칸 넘어가서 스냅되는지 확인합니다.
  - `coveredSegmentMoveRowEndFrame` 내 `>=` 및 `<=` 경계 조건 범위를 조절하여 1프레임 오차를 잡는 단위 테스트를 `SubtitleTimelineRowsTests.swift` 또는 관련 제스처 테스트에 추가해 검증할 수 있습니다.
