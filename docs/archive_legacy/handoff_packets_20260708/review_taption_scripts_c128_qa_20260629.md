DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: ios/Scripts analyzer runner matrix tests only (C128 Playback Boundary Snapshot)

## 1. 좁은 작업 범위
- **목표**: C128 Playback Boundary Snapshot (PBS) 최적화에 맞춘 Python 및 Shell 검증 스크립트(`analyze_device_timeline_log.py`, `run_changed_feature_device_validation.py`)의 telemetry 필드 검증 조건 설계 및 테스트 게이트 수립.
- **검사 대상 스크립트**:
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/run_changed_feature_device_validation.py`
  - `ios/Scripts/run_nle_validation_matrix.sh`
- **코드 수정 여부**: 코드 수정 없음 (No code edits). 분석 및 조건 설계만 수행.

## 2. 읽은 파일
- `ios/Scripts/analyze_device_timeline_log.py`
- `ios/Scripts/run_changed_feature_device_validation.py`
- `ios/Scripts/run_nle_validation_matrix.sh`

## 3. 필드 연결 누락/불일치 위험 (Field Wiring Risks)
- **Zero Division Risk (0 나누기 오류)**: 재생이 즉시 중지되거나 자막이 없어서 재생 틱 수가 0일 경우, `hit_count + miss_count`가 0이 되어 hit ratio 계산 시 DivisionByZero 오류가 발생할 수 있습니다. Python 분석기에서 분모가 0일 때의 예외 처리가 반드시 필요합니다.
- **Scrubbing/Seek Miss Count Spike (스크러빙/점프 시 미스 발생)**: 타임라인 드래그나 점프(seek) 조작 시 Snapshot 인터벌이 매번 재배치되어 `miss_count`가 일시적으로 스파이크를 일으킵니다. 이로 인해 steady playback 상태가 아님에도 hit ratio 규격(>= 95%)을 충족하지 못해 테스트가 실패(False Fail)할 위험이 있습니다.
  - **대응책**: `isPlaying && !isScrubbing` 조건일 때만 hit/miss 텔레메트리를 누적하도록 Swift 단에서 격리하거나, 분석기에서 스크러빙 세션 필드를 감지하여 제외하도록 설계해야 합니다.

## 4. 수정 대상 파일 및 함수 위치 (Exact Likely Files/Functions)
- **`ios/Scripts/analyze_device_timeline_log.py`**:
  - `main()` 또는 `parse_args()`: `--require-c128-playback-boundary-snapshot-evidence` 및 `--min-c128-playback-boundary-snapshot-hit-ratio` 명령행 플래그 추가.
  - `class TimelineAnalysis` 또는 로그 파싱 루프: `c128_playback_boundary_snapshot` 관련 텔레메트리 필드 누적 변수 추가.
  - 검증 평가 조건 루프: `hit_ratio = hit_count / (hit_count + miss_count)` 검증 로직 구현.
- **`ios/Scripts/run_changed_feature_device_validation.py`**:
  - Constant 선언 영역: `C128_ANALYZER_REQUIREMENT = "--require-c128-playback-boundary-snapshot-evidence --min-c128-playback-boundary-snapshot-hit-ratio 0.95"` 추가.
  - `setup_plan_env()`: `nle_playback` 플랜의 `NLE_ANALYZER_ARGS` 인자 끝에 `C128_ANALYZER_REQUIREMENT` 추가.

## 5. QA 체크리스트 및 매트릭스 검증 규칙 (Formatted QA Checks)
- **필수 텔레메트리 매핑 규격**:
  - `is_c128_playback_boundary_snapshot_active`: `true`
  - `c128_playback_boundary_snapshot_hit_count`: >= 50
  - `c128_playback_boundary_snapshot_miss_count`: <= 5
  - `c128_playback_boundary_snapshot_hit_ratio`: >= 0.95 (95% 이상 캐시 히트율)
- **Matrix Verification 게이트**:
  - `run_nle_validation_matrix.sh`를 통한 snap-on 및 snap-off 동시 구동 시, 두 케이스 모두 `hit_ratio` 규격 통과 보증.
  - `playhead_grip_line_desync_px_max == 0.0` 정합성 강제 유지 확인.
