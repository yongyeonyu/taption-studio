DEX_REVIEW_READY
역할: 서린 (QA Specialist - False Confidence Auditor)
범위: 01.00.44 C128 closeout false-confidence audit

## 1. 좁은 작업 범위
- **목표**: C128 Playback Boundary Snapshot (PBS) closeout의 최종 false-confidence audit 검토 완료 및 텔레메트리 왜곡/렌더링 게이트 오타 Blocker 분석.
- **수행 항목**:
  - `run_nle_text_visible_playback_probe.sh` 및 `test_run_nle_text_visible_playback_probe.py` 내용 대조.
  - `analyze_device_timeline_log.py` 텔레메트리 히트율 누적 로직 검토.
  - 코드 수정 없음 (No code edits).

## 2. 읽은 파일
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift`
- `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
- `ios/Scripts/analyze_device_timeline_log.py`
- `ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- `ios/Scripts/run_nle_text_visible_playback_probe.sh`

## 3. Key Findings & Blocker 요인 (거짓 신뢰 위험 분석)

### 3.1 [P0 Blocker] 텍스트 레이어 커버리지 비율 오타 (10% Coverage Ratio Typo)
- **현상**: `run_nle_text_visible_playback_probe.sh` 및 `test_run_nle_text_visible_playback_probe.py`에서 자막 텍스트 레이어 화면 표시 검증용 임계값 `--min-c121-visible-content-coverage-ratio`가 기존 `0.99` (99%)에서 `0.100` (10%)으로 잘못 설정되어 있습니다.
- **위험**: 자막 레이어가 최대 90% 잘리거나 누락되어 표시되는 치명적인 렌더링 결함이 발생해도 검증을 무사통과하는 심각한 거짓 신뢰 요인입니다. 반드시 `0.99`로 원복(Restore)해야 합니다.

### 3.2 [P1] 텔레메트리 히트율 계산식의 세션 리셋 왜곡 (Telemetry Counter Reset Max() Issue)
- **현상**: `analyze_device_timeline_log.py`에서 히트율(`c128_playback_boundary_snapshot_hit_ratio`) 계산 시 히트 수와 미스 수의 리스트 각각에 `max()`를 씌워 계산합니다.
- **위험**: Swift 모델은 재생이 멈출 때마다 카운터를 리셋하므로, 단일 세션 내에 여러 번 재생(Multi-run)하는 시나리오가 포함될 경우, 재생 1의 최대 미스 수와 재생 2의 최대 히트 수가 조합되어 실체와 다른 왜곡된 히트율 지표를 산출하게 됩니다.

### 3.3 [P1] 타임라인 드래그/스크러빙 시 Miss Count 스파이크 노이즈 (Scrubbing/Dragging Miss Spike)
- **현상**: 재생 중 사용자가 타임라인을 드래그하면 (`timelineDragSession != nil` && `isPlaying == true`) `shouldUseBoundarySnapshot`이 `false`가 되어 `playbackBoundarySnapshotMissCount`가 강제 증가합니다.
- **위험**: 이는 정상적인 제스처 동작에 의한 우회임에도 불구하고 단순 미스로 기록되어, 검증 기준 스펙인 `max-c128-playback-boundary-snapshot-miss-count 0`을 위반하고 무조건적인 테스트 실패를 유발합니다. 드래그가 활성화된 프레임에서는 수집을 유예하거나 카운트 완화가 필요합니다.

### 3.4 텔레메트리 및 레이아웃 검증 (Telemetry & Layout Integrity)
- **실기기 지표**: iPad 기기 동작 결과 PBS hit_ratio 1.0 (100%), 0 misses, 최대 탐색 시간 ~0.012 ms로 성능 타겟(8.0 ms 예산)을 매우 안정적으로 달성했습니다.
- **레이아웃 정합성**: 이번 C128 변경 사항은 뷰 레이아웃 파일을 수정하지 않아 너비 계약조건(grip desync = 0.0px, time widget >= 108.0pt, preview widget >= 240.0pt)에 영향이 없음을 확인했습니다.

## 4. 검증 결과 및 테스트 통과 현황
- `ios/Scripts/` 하위 테스트 253개 유닛 테스트는 100% 정상 통과함을 확인했습니다. (Ran 253 tests - OK)
