DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: ios validation scripts/tests only
읽은 파일:
  - `/Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py`
  - `/Users/u_mo_c/Documents/taption/docs/release_notes/RELEASE_v01.00.41.md`

## 결론
v01.00.41의 boundary-stress gate 도입 이후, 현재 자동화 검증 스크립트(`analyze_device_timeline_log.py`)가 자막 경계면 히치 유발 인자들을 정밀하게 구분하여 판정할 수 있는지 확인하기 위해 검증 무결성 분석을 수행했습니다. 분석 결과 몇 가지 핵심적인 validation-proof gap을 식별하였으며, 이를 보완할 수 있는 권장 필드와 검증 인수 명세를 제안합니다. 코드 수정은 진행하지 않았습니다.

---

## 1. 현재 검증 스크립트의 항목별 구별/검증 능력 평가

### 1) Boundary Projection Reuse (경계면 투영 재사용)
- **현황**: `active_subtitle_projection_reuse_count`를 로그로부터 파싱하여 집계(`+= int(value)`)하고 있습니다.
- **갭 (Proof Gap)**: 파싱 및 누적은 이루어지나, 이를 검증하는 **Pass Gate 인수(예: `--min-projection-reuse-count`)가 누락**되어 있습니다. 즉, 재사용률이 0이 되어 매 프레임 좌표 투영을 재계산하더라도 검증기는 실패로 감지하지 못합니다 (False Confidence).

### 2) Localized Visual Transaction Count (국소 시각 트랜잭션 수)
- **현황**: C110 검증 옵션들을 통해 localized visual transaction의 존재 비율(`--min-c110-boundary-localized-transaction-ratio`)을 체크합니다.
- **갭 (Proof Gap)**: 경계면 통과 시 업데이트되는 자막 셀의 개수(`c110_boundary_visual_transaction_cell_update_count`)가 수집은 되지만, **개별 경계면당 최대 셀 업데이트 개수의 상한을 제한하는 검증 장치**가 없습니다. 경계면 통과 순간 트랙 내 20개 이상의 셀이 동시에 업데이트되어 히치를 유발하더라도 검증을 통과할 수 있습니다.

### 3) Diagnostic Emission Count (진단 로그 배출량)
- **현황**: `c107b_playhead_widget_diagnostic_coalesced_count` 등을 통해 위젯 배치 진단 로그 개수를 추적합니다.
- **갭 (Proof Gap)**: 경계면 부근에서 진단 로그 발행 빈도가 순간적으로 폭발(spike)하여 I/O 병목을 일으킬 때, 이를 검증하는 **경계면 인접 진단 발행 개수 상한(Maximum Boundary-Near Diagnostic Emission Count) 제약 조건**이 스크립트에 구현되어 있지 않습니다.

### 4) Playhead/Widget Contract (위젯 계약 무결성)
- **현황**: `widget width violations` 및 `playhead handle/grip desync`가 `0`인지를 전체 재생 세션 단위로 검사합니다.
- **갭 (Proof Gap)**: 전체 세션 검사로 인해 포괄적인 방어는 되지만, **자막 경계면 통과 순간(Boundary Crossing Event)에 타깃팅된 국소적 desync 측정**이 이루어지지 않습니다. 일반 재생 시에는 0.0px을 유지하다가, 경계면 전환 프레임에서만 미세하게 desync가 발생한 후 즉시 복구되는 히치 현상을 포착하기 어렵습니다.

---

## 2. 권장되는 검증 확장 필드 및 인수 규격

향후 검증 스크립트 고도화 시 추가 적용해야 할 핵심 인수 규격은 다음과 같습니다:

1. **`--min-active-subtitle-projection-reuse-ratio`**:
   - *설명*: 총 재생 틱 대비 투영 좌표 재사용 횟수의 비율을 검증 (합격 목표치 >= `0.90`)
2. **`--max-c110-boundary-cell-update-limit`**:
   - *설명*: 경계면 통과 당 최대 갱신 셀 개수를 제한 (합격 목표치 <= `2`개)
3. **`--max-boundary-near-diagnostic-records`**:
   - *설명*: 경계면 전후 100ms 내에 기록되는 진단 로그의 최대 허용 개수를 제한
4. **`--require-boundary-specific-alignment`**:
   - *설명*: 전체 세션 최대치 대신, 경계면 인접 100ms 윈도우 내에서의 `playhead_handle_line_desync_px` 최대치가 `0.0px`인지 격리 검사
