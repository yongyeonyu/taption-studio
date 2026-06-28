DEX_REVIEW_READY
역할: 서린
범위: move guide and gap overwrite regression
읽은 파일:
- [SubtitleFrameTrackGestureManager+Move.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift)
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- [SubtitleBoundaryAdjustment+Paired.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift)
- [SubtitleSegmentMergeProposal.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentMergeProposal.swift)
- [lesson_n_learned.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/lesson_n_learned.md)

## 1. findings first (원인 후보 분석)

### A. 오른쪽 이동 시 빨간 점선이 다음 세그먼트 내부에 뜨는 문제
1. **원인 후보**:
   - `SubtitleFrameTrackGestureManager+Move.swift` 의 `constrainedSegmentMoveCursorFrame` 에서 `direction == .left` 인 경우에만 `coveredSegmentMoveRowEndFrame` 을 태워 침범 세그먼트의 `endFrame` 에 스냅시킵니다.
   - 오른쪽 이동(`direction == .right`)에 대해서는 인접 세그먼트 침범 시 `coveredSegmentMoveRowStartFrame` 대칭성 규칙이 결여되어 있어, 커서가 인접 자막 내부로 파고들 때 시작선(`startFrame`)에 달라붙지 못하고 엉뚱한 내부 경계에 스냅되어 빨간 점선 가이드라인이 비정상 표시됩니다.
2. **QA 관점의 Test Gap (False Confidence)**:
   - 기존의 드래그 스냅 테스트 suite가 왼쪽 드래그 위주로만 작성되어 있어, 오른쪽 드래그 시의 covered-row 경계 판정에 대한 어설션 누락이 빌드 및 테스트 통과에 가려져 있던 False Confidence 상태입니다.

### B. 무음 세그먼트 존재 시 덮치기/Overwrite 팝업이 다시 뜨는 회귀 문제
1. **원인 후보 1: 원본 rows 재캡처에 의한 계약 위반 (L78-80)**:
   - 자막 경계 드래그 중 long-press에 의해 `singleEdge` 제스처가 `singleEdgeMove` 로 승격(promotion)될 때, `originalSubtitles` (드래그 시작 원본)를 현재 preview 상태의 rows로 다시 캡처하는 버그가 존재할 가능성이 있습니다.
   - 이로 인해 이미 무음 세그먼트가 닫힌 상태가 새로운 "원본"이 되어버려, 덮치기/오버라이트 판단의 출발점이 왜곡되고 팝업 판단이 앞당겨집니다.
2. **원인 후보 2: Smoothed Frame에 오염된 Release 판정 (L39-41)**:
   - 손가락을 놓는(Release) 시점에 `frameSmoother`에 남은 직전 1프레임 오버라이트 잔상 값이 실제 사용자의 마지막 물리 릴리즈 위치를 덮어씁니다.
   - 이로 인해 마지막 손가락 위치는 무음 경계에 딱 맞춘 `single-gap close` 영역임에도 불구하고, 1프레임 미세 겹침이 발생했다고 오판되어 `SubtitleSegmentMergeProposal` 팝업이 열리게 됩니다.
3. **원인 후보 3: `SubtitleBoundaryAdjustment+Paired.swift` 내 Gap Close 판정 조건 완화 누락**:
   - single-gap close 근처(1~4프레임 오차 범위 내)에서 흔들리는 near-boundary close 상황 시 팝업을 억제하고 gap만 삭제하는 가드 로직이 올바르게 라우팅되지 못하고 일반 자막 덮어쓰기 분기로 누출되고 있습니다.

---

## 2. relevant owner seam (연관 소유권 분기선)
- **제스처 승격 및 원본 유지**: `SubtitleFrameTrackGestureManager+Drag.swift` -> `promoteToSingleEdgeMove` 등에서 원본 rows(`originalSubtitles` / `dragContext`)의 재캡처를 차단하고 최초 상태를 이어받는 분기.
- **릴리즈 최종 판정**: `SubtitleFrameTrackGestureManager+Drag.swift` -> `finishBoundaryDrag` 에서 smoothed frame 대신 raw release frame을 기준으로 single-gap close 여부를 판정하는 seam.
- **팝업 생성 차단**: `SubtitleSegmentMergeProposal.swift` -> `isSingleGapClose` 또는 `isInsideOrNearSingleGapClose` 에 의존한 popup 억제 분기.

---

## 3. do-not-break list (유지 및 주의 사항)
- **자석 오프 상태 가이드 보존 (L19-21)**: `enableMagnetSnapping == false`인 경우 single-gap close 전용 강제 attach도 동반 종료되어야 합니다.
- **기존 자막 덮어쓰기 팝업 계약**: 무음이 아닌 진짜 자막을 확실히 깊게 침범한 경우에만 Overwrite 팝업이 열리는 기존 2x2 팝업 계약을 훼손하지 말아야 합니다.

---

## 4. validation hints (테스트 포인트)

### A. 오른쪽 이동 covered-row 테스트
- **테스트 케이스**: 자막 A `[0 ~ 100]`, 자막 B `[150 ~ 250]` 가 있을 때 자막 A를 오른쪽 드래그하여 A의 endFrame이 220이 되는 시나리오.
- **검증 어설션**: 드래그 가이드 `cursorFrame` 이 정확히 자막 B의 `startFrame` 인 **150** 으로 스냅되는지 확인합니다.

### B. 무음 1개 덮기(Single-Gap Close) 팝업 억제 테스트
- **테스트 케이스**: 자막 A `[0 ~ 100]`, 무음 B `[100 ~ 150]`, 자막 C `[150 ~ 250]` 배치.
- **시나리오 1 (Normal Close)**: 자막 A의 오른쪽 경계를 150에 맞춰 드롭.
- **시나리오 2 (Near-Boundary Noise)**: 자막 A의 오른쪽 경계를 152까지 일시적으로 밀었다가 148에서 릴리즈.
- **시나리오 3 (Promotion Carry-over)**: `singleEdge` 드래그 중 0.5초 대기로 `singleEdgeMove`로 승격된 후 150에서 릴리즈.
- **검증 어설션**: 세 시나리오 모두 `SubtitleSegmentMergeProposal` 팝업 객체가 `nil` 임을 보장하고, 결과 데이터에서 무음 B가 삭제되며 자막 A가 150까지 늘어나는지 검증합니다.
