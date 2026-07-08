DEX_REVIEW_READY
Dex verdict: 수정채택. Snap-off risk was covered by the C130 NLE matrix; C129 nonzero deferral interaction proof is deferred outside this gate-only slice.
역할: 서린 (QA Specialist)
범위: 01.00.46 C130 boundary-stress gate QA 재점검

## 1. 좁은 작업 범위
- **목표**: 01.00.46 C130 boundary-stress gate 강화 마일스톤에 대한 QA 및 거짓 신뢰(False Confidence) 위험요소 분석 및 재점검.
- **대상 파일**:
  - `ios/Scripts/run_changed_feature_device_validation.py`
  - `ios/Scripts/run_nle_validation_matrix.sh`
  - `ios/Scripts/test_run_changed_feature_device_validation.py`
  - `ios/Scripts/test_run_nle_validation_matrix.py`
  - `docs/planning_queue/ACTION_ITEMS.md` (subtitle-boundary-playback-hitch)
- **코드 수정 여부**: 코드 수정 없음 (No code edits).

## 2. 읽은 파일
- `ios/Scripts/run_changed_feature_device_validation.py`
- `ios/Scripts/run_nle_validation_matrix.sh`
- `ios/Scripts/test_run_changed_feature_device_validation.py`
- `ios/Scripts/test_run_nle_validation_matrix.py`
- `docs/planning_queue/ACTION_ITEMS.md`

## 3. 결론
- **판단**: **수정채택 (Adopt with modifications)**
- **False-Confidence Risk (거짓 신뢰 위험)**:
  1. `run_changed_feature_device_validation.py`는 오직 `FORCE_MAGNET_SNAPPING="1"`(snap-on) 상황만 검증하고 있어 snap-off 상태에서의 성능 퇴화(Hitch)를 잡지 못하는 사각지대가 있습니다. `run_nle_validation_matrix.sh`처럼 snap-on/off 둘 다 검증하도록 변경해야 합니다.
  2. C129 Playback Deferral의 유예 카운트가 실제 런타임에 0으로 기록되더라도 검증이 통과됩니다. 실제 스크러빙/경계 조정 시 비동기 작업 유예 및 플러시가 실제 정상 작동하는지(카운터가 제대로 갱신되는지) 실기기 터치 동작 테스트 케이스를 통해 입증해야 합니다.
- **Threshold Risk (임계값 위험)**:
  - 최근 C129 실기기 테스트 결과(CPU p95: ~55.9%, tick skip max: 62, publish max: 18) 대비 강화된 임계값(CPU p95: 65, tick skip: 70, publish: 24)은 타이트하고 적절합니다. 다만 호스트 기기의 배터리 상태, 백그라운드 프로세스, CPU 써멀 쓰로틀링 등에 의해 일시적인 CPU p95 스파이크가 발생할 수 있어 실기기/CI 환경 성능 편차로 인한 오탐(False Fail) 방지를 위해 CPU p95는 `68%` ~ `70%` 수준으로 유연성을 두는 것이 더 안전합니다.
- **iPad Proof 필수 항목**:
  - `playhead_time_widget_min_width_violation_count == 0` 및 `subtitle_preview_widget_min_width_violation_count == 0` 검증과 `playhead_grip_line_desync_px_max == 0.0` 상태 유지를 위해 playhead/preview 위젯의 최소 너비(각각 108.0pt, 240.0pt)가 보장되는지 실기기 UI 렌더링 검증이 필수적입니다.
- **누락된 로그 필드**:
  - 현재 `run_changed_feature_device_validation.py` 및 `analyze_device_timeline_log.py`에서 C129 deferral 카운터를 검증할 때 단순히 필드 존재 여부만 체크하고 있으나, 특정 인터랙션 시나리오(예: 드래그/스크러브 수동 플러시 발생 시)에서 유예된 카운터가 양수(> 0)로 오르는 구간 검증이 누락되었습니다.

## 4. findings
### 4.1 C130 Boundary-Stress Gate 강화 파라미터 점검
- `run_changed_feature_device_validation.py`와 `run_nle_validation_matrix.sh` 모두 C130에서 다음 임계값을 강제합니다:
  - `BOUNDARY_STRESS_TICK_SKIP_BURST_MAX = "70"` (기존 90 대비 강화)
  - `BOUNDARY_STRESS_PLAYBACK_POSITION_PUBLISH_MAX = "24"` (기존 32 대비 강화)
  - `BOUNDARY_STRESS_CPU_P95_MAX = "65"` (기존 80 대비 강화)
- 파이썬 스크립트와 쉘 스크립트의 변수 정의가 일치하며, 관련 유닛 테스트(`test_run_changed_feature_device_validation.py`, `test_run_nle_validation_matrix.py`)에서도 동일한 70/24/65 값을 엄격하게 단언(assert)하고 있음을 확인했습니다.

### 4.2 Playhead/Preview 위젯 너비 제약의 실재성 검토
- `TimelinePlayheadView.swift` 소스코드에서 `minimumTimeWidgetWidth`는 `108`로 하드코딩되어 있으며, `minimumSubtitleWidgetWidth`는 `PlayheadSubtitleMeasurementPolicy.fallbackWidth`인 `240`을 가져오도록 구현되어 있습니다.
- `analyze_device_timeline_log.py`가 런타임 로그에서 `playhead_time_widget_min_width_violation`과 `subtitle_preview_widget_min_width_violation` 필드를 검출하여 누적 횟수가 0인지 확인하는 방식으로 레이아웃 침범을 안전하게 방어하고 있습니다.

## 5. defer
- 실제 third-party 패키지나 Apple SpeechAnalyzer API 연동에 관한 STT 관련 QA 항목은 이번 NLE boundary-stress QA 범위 밖이므로 차후로 보류합니다.

## 6. 덱스 확인 포인트
- `run_changed_feature_device_validation.py`에서 snap-off (`FORCE_MAGNET_SNAPPING=0`) 검증도 함께 수행할 수 있도록 스크립트 실행 루프 확장을 검토해 주십시오.
- 호스트의 일시적 부하 상태에 의한 CPU p95 오탐을 방지하기 위해 임계치를 `68%`로 상향하거나 캘리브레이션을 동반하는 방안을 점검해 주십시오.
