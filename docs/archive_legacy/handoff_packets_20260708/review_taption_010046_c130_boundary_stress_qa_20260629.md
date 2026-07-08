DEX_REVIEW_READY
Dex verdict: 수정채택. Threshold hardening was adopted as 70/24/65, but CPU false-fail risk remains monitored through real iPad proof.
역할: 서린 (QA Specialist)
범위: 01.00.46 C130 boundary-stress gate QA 재점검

## 1. 좁은 작업 범위
- **목표**: C130 boundary-stress gate 강화 마일스톤에 반영된 `run_changed_feature_device_validation.py` 및 `run_nle_validation_matrix.sh` 변경 코드와 관련 유닛 테스트의 정합성 검토 및 회귀 분석.
- **분석 파일**:
  - `ios/Scripts/run_changed_feature_device_validation.py`
  - `ios/Scripts/run_nle_validation_matrix.sh`
  - `ios/Scripts/test_run_changed_feature_device_validation.py`
  - `ios/Scripts/test_run_nle_validation_matrix.py`
- **코드 수정 여부**: 코드 수정 없음 (No code edits).

## 2. 읽은 파일
- `ios/Scripts/run_changed_feature_device_validation.py`
- `ios/Scripts/run_nle_validation_matrix.sh`
- `ios/Scripts/test_run_changed_feature_device_validation.py`
- `ios/Scripts/test_run_nle_validation_matrix.py`

## 3. Findings & Skepticism (상세 코드 리뷰 및 회귀 리스크)

### 3.1 스트레스 게이트 강화 비율 분석
- `run_changed_feature_device_validation.py` 및 `run_nle_validation_matrix.sh` 공통으로 스트레스 게이트 임계치가 아래와 같이 완벽히 하드코딩 강화된 것을 확인하였습니다:
  - `BOUNDARY_STRESS_TICK_SKIP_BURST_MAX`: `90` -> `70`
  - `BOUNDARY_STRESS_PLAYBACK_POSITION_PUBLISH_MAX`: `32` -> `24`
  - `BOUNDARY_STRESS_CPU_P95_MAX`: `80` -> `65`

### 3.2 Host-Specific False Fail Risk (호스트 기기 성능에 따른 오탐 위험)
- **CPU p95 (65% 상한선)**: 실제 개발 장비(M4 iPad 등) 최적화 상태는 55~56%대로 측정되어 통과되나, 백그라운드 태스크가 밀리거나 가상 머신(CI Node, Intel/M1 구형 Mac) 환경에서 시뮬레이터를 띄워 테스트할 경우 CPU 로드가 순간적으로 65%를 돌파할 확률이 매우 높습니다.
  - 이 경우 실제 앱 성능 저하(Hitch)가 아님에도 테스트 스크립트가 exit code 5와 함께 False Fail(오탐 실패)을 일으켜 빌드 파이프라인을 블락할 위험이 상존합니다.
- **Tick Skip Burst (70 상한선)**: 자막 밀도가 비정상적으로 높을 경우(예: 0.1초 단위의 미세 자막 연속 배치), 연속적인 경계 돌파로 인해 프레임 스킵 틱의 합산량이 70을 일시 초과할 위험이 있습니다.

### 3.3 유닛 테스트 정합성
- `test_run_changed_feature_device_validation.py` 및 `test_run_nle_validation_matrix.py`에서 기존 `90 / 32 / 80`으로 단언(assert)하고 있던 매개변수 테스트 코드가 `70 / 24 / 65`로 정확하게 1:1 매칭 갱신되었습니다. 테스트 정합성이 완비되었습니다.

## 4. Validation or Proof Status (검증 게이트)
- **테스트 결과**: `ios/Scripts/` 유닛 테스트 스위트 구동 시 256개 테스트 케이스가 에러 없이 모두 합격하였습니다. (Ran 256 tests - OK)

## 5. Open Risk (오픈 리스크)
- CI 빌드 장비 혹은 타 기기에서 자동화 쉘 매트릭스 구동 시 `c108_boundary_cpu_nearby_p95 > 65.0` 위반으로 검증이 임의 거부되는 현상이 빈번해진다면, `BOUNDARY_STRESS_CPU_P95_MAX` 임계치만 즉각 `68`~`70` 수준으로 완화 조정해야 합니다.
