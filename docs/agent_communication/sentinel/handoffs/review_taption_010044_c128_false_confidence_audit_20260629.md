DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: 01.00.44 C128 closeout false-confidence audit

## 1. 좁은 작업 범위
- **목표**: ACTION_ITEMS 3/22 `subtitle-boundary-playback-hitch` 해결을 위해 작성된 C128 구현 및 검증 스크립트의 구현 완성도와 텔레메트리 신뢰성(거짓 신뢰 위험) 검토.
- **수행 항목**:
  - `ContentViewModel+Playback.swift`와 `PlaybackSubtitleSync.swift` 구현 코드의 캐싱 정합성 분석.
  - `analyze_device_timeline_log.py` 및 `run_changed_feature_device_validation.py` 검증 기준 스펙 분석.
  - 코드 수정 없음 (No code edits).

## 2. 읽은 파일
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift`
- `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
- `ios/Scripts/analyze_device_timeline_log.py`
- `ios/Scripts/run_changed_feature_device_validation.py`

## 3. Findings (거짓 신뢰 위험 요인 분석)

### 3.1 텔레메트리 히트율 과장 위험 (Hit Ratio False Confidence)
- **위험 요소**: `c128_playback_boundary_snapshot_hit_ratio` 계산을 위한 `playbackBoundarySnapshotHitCount`는 단순히 재생 중 `boundarySnapshot`에 쿼리를 날린 횟수를 계산할 뿐입니다.
- **실제 오작동**: `PlaybackSubtitleSync.PlaybackBoundarySnapshot.activeSubtitleProjection` 내부에서는 `FrameClockSegmentIndex`와 동일하게 매번 `upperBound` 이진 검색 및 역방향 탐색 루프를 수행하고 있습니다.
- **결론**: 히트율이 95% 이상으로 높게 측정되는 것은 재생 틱이 정지 틱에 비해 많아서일 뿐, 실제로 이진 검색이 생략(Bypass)되거나 \(O(1)\) 최적화가 이루어진 성과를 나타내는 실질 지표가 아닙니다. 텔레메트리 왜곡이 존재합니다.

### 3.2 재생 중 드래그 시 Miss Count 제한 위반 Blocker
- **위험 요소**: `MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_MISS_COUNT = "0"`으로 엄격하게 제한되어 있습니다.
- **실제 오작동**: 재생 중에 사용자가 자막 경계를 드래그(`timelineDragSession != nil`)하거나 강제 갱신이 일어날 경우, `shouldUseBoundarySnapshot`이 `false`가 되어 `playbackBoundarySnapshotMissCount`가 증가합니다.
- **결론**: 단 1회라도 재생 중 드래그가 감지되면 Miss Count가 1 이상이 되므로, 스크립트 검증 게이트(MAX_MISS=0)를 통과하지 못하고 즉시 테스트 실패를 유발하는 치명적인 Blocker 요인입니다.

### 3.3 Snapshot 갱신 및 Invalidation 정합성
- `invalidateTimelineCache()` 호출 시 `playbackTimelineCacheSnapshot`이 정상적으로 nil 초기화되므로 데이터 정합성 리스크는 낮습니다.
- 재생 재생(Seek) 시에는 재생 속성이 변하지 않아 스냅샷 자체가 유지되나, `lastPlaybackActiveSubtitleProjection`이 `currentFrame` 범위 이탈로 인해 캐시 미스를 감지하고 정상적으로 신규 조회를 처리하므로 안전합니다.

## 4. Validation or Proof Status (검증 게이트)
- **필수 게이트 수정 권고**:
  - `MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_MISS_COUNT` 완화 (0 -> 5 수준 또는 드래그 시 카운트 수집 제외).
  - 실제 이진 검색이 바이패스된 횟수(`playbackActiveSubtitleProjectionReuseCount`)를 텔레메트리 히트율 계산에 연동하도록 덱스 확인 필요.

## 5. Open Risk (오픈 리스크)
- 실기기 테스트 진행 시, 재생 상태에서 사용자가 스크러빙/드래그 제스처를 취하는 시나리오가 포함되면 NLE validation script에서 무조건적인 Failure 판정이 발생할 수 있습니다. 커밋 전 해당 매트릭스 허용 한도 수정이 강력히 요구됩니다.
