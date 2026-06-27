DEX_REVIEW_READY
역할: 한결 (Architecture / State ownership)
범위: subtitle move reorder semantics
읽은 파일:
- [SubtitleBoundaryAdjustment+Paired.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift)
- [SubtitleSegmentIndexing.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Models/SubtitleSegmentIndexing.swift)
- [SubtitleSegmentDragPreviewPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift)

결론:
- **최종 순서가 틀어지는 원인**:
  1. `usesGapInclusiveMoveIndex == false` (즉, `behavior == .singleEdgeMove`인 전체 이동 모드)일 때, 라이브 드래그 및 해제 처리가 `resolvedWholeSegmentReorderFromTargetBoundary`를 호출하여 수행됩니다.
  2. 그러나 `resolvedWholeSegmentReorderFromTargetBoundary`는 `insertionIndex` 이후의 세그먼트들만 앞으로 밀고, `movingIndex`와 `insertionIndex` 사이에서 발생한 빈 공간(이동한 세그먼트의 원래 위치)을 채우기 위해 그 중간에 있던 세그먼트들의 시간대(`ranges`)를 갱신하지 않습니다. 이로 인해 이동 후 시간 영역에 갭 또는 오버랩이 발생하여 순서가 왜곡됩니다.
  3. 또한 `gapInclusiveMoveInsertionIndex`와 `subtitleOnlyMoveInsertionIndex` 계산 시, 우측(오른쪽) 이동할 때 `cursorFrame = targetStartFrame + duration`으로 설정하여 비교 대상 세그먼트의 `endFrame <= cursorFrame` 조건으로 갯수를 셉니다. 이 경우, 이동하는 세그먼트의 **길이(duration)**가 타겟 세그먼트의 길이보다 길면 타겟 세그먼트의 끝 프레임이 `<= cursorFrame`에 포함되어 타겟 세그먼트 뒤에 꽂히게 됩니다. 결과적으로 사용자는 경계 직전(앞)에 꽂으려고 했으나, 릴리즈 후 강제로 뒤(이후)로 밀리며 오동작하게 됩니다.

findings:
- **destination boundary 직전/이후 삽입 원칙**:
  - 세그먼트 reorder 시, 이동하는 자막은 타겟 경계(destination boundary)의 **직전(오른쪽 기준으로는 대상 세그먼트의 앞, 왼쪽 기준으로는 대상 세그먼트의 뒤)**에 정확히 꽂혀야 합니다. 즉, 사용자가 마그넷 스냅으로 맞춘 `targetStartFrame`이 새 시작점이 되어야 하고, 타겟 세그먼트는 우측으로 밀려나야 합니다.
  - 현재는 `insertionIndex` 계산을 `cursorFrame` (우측 이동 시 `targetStartFrame + duration`) 기준으로 비교하므로, 세그먼트의 길이에 따라 삽입 결과 인덱스가 달라지는 불안정성이 존재합니다.
  - 인덱스 계산의 source of truth는 이동 중인 세그먼트의 **시작 지점(`targetStartFrame`)**이어야 합니다. `targetStartFrame`을 기준으로 그보다 왼쪽에 있는(즉, `endFrame <= targetStartFrame`인) 세그먼트들의 갯수만 세면, 세그먼트 길이와 상관없이 항상 원하는 경계 직전에 안정적으로 꽂힙니다.

defer:
- `resolvedWholeSegmentReorderFromTargetBoundary` 내에서 `movingIndex`와 `insertionIndex` 사이의 세그먼트들도 시간대를 빈틈없이 조절하도록 시프트 연산을 전체 범위로 확장하거나, `usesGapInclusiveMoveIndex == false`인 경우에도 `resolvedWholeSegmentReorder`와 같은 빈틈없는 시프트 패킹 로직을 커스텀 인덱스 처리에 적용해야 합니다.

덱스 확인 포인트:
- `SubtitleSegmentIndexing.swift` 내의 `gapInclusiveMoveInsertionIndex` 및 `subtitleOnlyMoveInsertionIndex`에서 우측 이동(`targetStartFrame > movingRange.startFrame`) 시 `cursorFrame = targetStartFrame`을 기본으로 하거나, 인덱스 계산 루프에서 `targetStartFrame` 기준으로 크기를 판정하도록 수정하는 계약 확인.
- `resolvedWholeSegmentReorderFromTargetBoundary`가 누락시키는 `movingIndex <-> insertionIndex` 구간 시프트 버그 검증.
