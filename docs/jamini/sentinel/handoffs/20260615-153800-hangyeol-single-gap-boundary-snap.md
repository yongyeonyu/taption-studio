DEX_REVIEW_READY
역할: 한결
범위: single-gap boundary snap during whole segment move
읽은 파일:
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- [SubtitleBoundarySnapFeedback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift)
- [SubtitleBoundarySnapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift)

결론:
앞쪽 무음 구간(Gap)이 있는 상태에서 드래그 시 자석(Magnet) 설정과 무관하게 이전 자막 끝으로 강제 스냅되는 오작동은 `singleGapAttachmentFrameIfNearOneGapClose` 내의 느슨한 `closesExplicitGap` 조건 범위와 `SubtitleBoundarySnapFeedback` 내의 무조건적인 `isAttached` 판정 로직에 기인합니다.

findings:
1. **무제한 강제 접착 Seam (`closesExplicitGap`)**:
   - `SubtitleFrameTrackGestureManager+Drag.swift` 538라인 `singleGapAttachmentFrameIfNearOneGapClose` 함수에서:
     `closesExplicitGap` 변수가 드래그 좌표(`requestedFrame`)가 이전 자막의 `startFrame`과 현재 자막의 `startFrame` 사이에 있기만 하면 `true`가 됨.
     이로 인해 자석 옵션의 강도나 거리 조건(`snapDistance` 이내)을 완전히 무시하고 이전 자막의 끝(`previousRange.endFrame`)으로 프레임을 강제 워프(snap)시킵니다.
2. **피드백 라인 조건 미싱 (`isAttached`)**:
   - `SubtitleBoundarySnapFeedback.swift` 274라인 `attachedCandidateKind` 함수에서:
     `isAttached = abs(range.startFrame - frame) <= 1 || abs(range.endFrame - frame) <= 1` 조건이 자석 설정(`enableMagnetSnapping`) 상태를 조회하지 않아, 자석 기능이 꺼진 상태에서도 1프레임 이하 근접 시 형광색 스냅 피드백선이 강제로 그려지는 혼선을 유발합니다.

제안사항:
- `closesExplicitGap` 조건에서 드래그 프레임 감지 범위를 이전 자막 전체 구간이 아닌 `snapDistance` 또는 `snapThresholdFrames` 이내로 좁혀 자석 강도가 정상 작동하게 보정해야 합니다.

defer:
- 1프레임 미만의 VAD snap 보정이나 복수 Gap(multi-gap) 리오더링 상황은 본 이슈 범위인 단일 gap(single-gap) boundary snap과 분리하여 별도 QA 후순위로 이관(defer).

덱스 확인 포인트:
- `singleGapAttachmentFrameIfNearOneGapClose` 내의 `closesExplicitGap`을 단순 삭제하거나, 감도 단계(`magnetSnappingStrengthStep`)의 multiplier에 맞춰 boundary snap 범위를 좁히는 튜닝 방향성이 타당한지 검증 바랍니다.
