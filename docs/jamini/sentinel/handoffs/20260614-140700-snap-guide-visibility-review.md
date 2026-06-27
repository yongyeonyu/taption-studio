# DEX_REVIEW_READY

역할: 유진
범위: ios/Taption/UI/Release/SubtitleFrameTrackView.swift, ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift, ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift

읽은 파일:
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift
- ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift
- ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift

결론: 왼쪽 드래그 시 빨간 점선 가이드가 보이지 않는 현상은 `shouldSuppressGapCandidateSnap` 함수가 좌측 드래그(`isMovingLeft`) 시 이전 세그먼트 중 무음(Gap)이 존재할 경우 Gap 스냅 가이드를 강제로 차단(Suppress)하기 때문입니다. 스타일 시인성은 `SubtitleBoundarySnapFeedbackView`에서 불투명도(0.5 -> 0.85)와 두께(1.2 -> 2.0)를 조정하여 개선할 수 있습니다.

findings:
1. **Narrowest Owner Seam (가이드 실종 원인 Seam)**:
   - 파일: [SubtitleBoundaryAdjustment+Paired.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift)
   - 함수: `shouldSuppressGapCandidateSnap(from:ranges:segmentID:targetStartFrame:)` (Line 420-452)
   - **원인 분석**:
     자막을 좌측으로 드래그할 때(`isMovingLeft`), 이전 세그먼트 배열에서 무음(Gap) 세그먼트가 존재하면 항상 `true`를 반환하도록 설계되어 있습니다. Taption의 타임라인 데이터 특성상 자막 사이사이에 Gap이 빈번하게 있으므로, 좌측으로 드래그할 때는 스냅 억제가 과도하게 활성화되어 `resolveSegmentMove`에서 스냅 피드백을 `nil`로 반환하게 되며, 이로 인해 가이드선이 표시되지 않습니다.
   - **해결을 위한 Seam**: 해당 함수의 `isMovingLeft` 조건 분기 내 Gap 탐색 범위 또는 억제 조건을 완화하여 인접 1단계 스냅은 허용하도록 수정해야 합니다.

2. **Dashed Style Visibility Seam (가이드선 시인성 개선 Seam)**:
   - 파일: [SubtitleBoundarySnapFeedback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift)
   - 구조체: `SubtitleBoundarySnapFeedbackView`의 `body` 프로퍼티 (Line 305-320)
   - **스타일 개선 제안 (No Patch / Style Adjustments)**:
     - **오퍼시티(Opacity)**: `Color.red.opacity(0.5)` -> `Color.red.opacity(0.85)` (더 선명하고 확실한 빨간색 지정)
     - **두께(Width)**: `lineWidth: 1.2` -> `lineWidth: 2.0` (1.6배 두껍게 렌더링하여 모바일 화면 시인성 확보)
     - **점선 간격(Dash)**: `dash: [4, 5]` -> `dash: [6, 4]` (더 굵고 밀도 있는 대시선 적용)

3. **False-Confidence Risk (검증 상의 위험 요소)**:
   - **시뮬레이터 렌더링 오차**: 고해상도 Mac 모니터 기반의 Simulator에서는 1.2px 두께의 0.5 오퍼시티 빨간 점선이 충분히 식별 가능한 것처럼 보일 수 있습니다.
   - **실기기 시인성 저하**: 그러나 실제 iPad(LCD 디스플레이 및 반사율 환경)에서는 어두운 회색 타임라인 배경 위에서 해당 가이드라인이 거의 시인되지 않아 사용자가 스냅 작동 여부를 인지하기 어렵습니다. 실기기 화면 기준의 색상 및 두께 튜닝 검증이 요구됩니다.

defer: 없음

덱스 확인 포인트:
- `shouldSuppressGapCandidateSnap` 내 `isMovingLeft` 조건 완화 필요성에 대한 동의 여부
- `SubtitleBoundarySnapFeedbackView` 의 불투명도 및 두께 조정을 통한 스타일 개선안 승인 여부
