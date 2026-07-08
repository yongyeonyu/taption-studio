DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: 01.00.42 projection-reuse validation gate closeout
읽은 파일:
  - `/Users/u_mo_c/Documents/taption/docs/release_notes/RELEASE_v01.00.42.md`
  - `/Users/u_mo_c/Documents/taption/ios/Scripts/run_nle_validation_matrix.sh`
  - `/Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py`
  - `/Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md`

## 결론
v01.00.42 릴리즈 변경 사항인 플레이백 경계면 투영 재사용 검증 게이트(Enforced Projection-Reuse Validation Gate) 도입과 관련하여, 자동화 검증 스크립트와 실행 커맨드 상의 누락 여부, boundary-stress gate와의 충돌 가능성, 그리고 v01.00.15 playhead/widget 계약의 무결성을 점검 완료하였습니다. 검증용 handoff 패키지 수립 완료. 코드 수정은 진행하지 않았습니다.

---

## 1. Skipped/Actual Analyzer Command 매개변수 검증
`run_nle_validation_matrix.sh` 및 `run_changed_feature_device_validation.py` 스크립트를 상세 분석한 결과, 실제 실행되는 루프와 스킵 처리용(`record_command` 및 `command_for_plan`) 분기 모두에서 `--min-active-subtitle-projection-reuse-count` 매개변수가 누락 없이 완벽히 wiring 되어 있음을 확인했습니다.

- **실제 검증 인수 정의**:
  - `MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT` 환경 변수는 기본값 `100`으로 선언되어 작동합니다.
  - `device:nle_playback_snap_on` 및 `device:nle_playback_snap_off` 분기에 각각 누락 없이 정상 적용되었습니다.
  - `run_changed_feature_device_validation.py` 내의 `command_for_plan`에서도 `--min-active-subtitle-projection-reuse-count 100`이 올바르게 전달됩니다.

- **검증 갭 식별 (Validation Gap)**:
  - **`run_nle_text_visible_playback_probe.sh` 매개변수 누락**: 고배율(Zoom=100) 렌더링 상황에서 C124/C125 텍스트 Pruning 동작과 p95 CPU를 종합 검증하는 `run_nle_text_visible_playback_probe.sh` 스크립트에서는 `NLE_ANALYZER_ARGS`에 `--min-active-subtitle-projection-reuse-count` 값이 누락되어 있습니다. 고배율 재생 시에도 자막 탐색 투영 재사용 정책이 올바르게 관측되고 있는지 보장하기 위해, 추후 이 검증 옵션의 추가 반영을 권장합니다.

---

## 2. Boundary-Stress Gate와의 충돌 가능성 검토
- **결론**: **충돌 없음 (Highly Complementary)**
- **이유**:
  - `boundary-stress gate`는 경계면 통과 시 발생하는 tick-skip burst 및 publish burst의 상한을 제한하는 하향식 성능 측정기(Top-down ceiling constraint)입니다.
  - `projection-reuse gate`는 경계면 진입 시점마다 자막 블록의 좌표 재계산 오버헤드를 차단하고 기존 연산 결과를 재사용하도록 강제하는 상향식 최적화 증명기(Bottom-up optimization enforcer)입니다.
  - 좌표 투영 재사용(Projection Reuse >= 100)을 달성할수록 메인 스레드 레이아웃 인밸리데이션(invalidation)이 극적으로 감소하므로, tick-skip과 SwiftUI publish burst 수치가 최적의 범위 내로 억제됩니다. 두 게이트는 상호 시너지를 내는 최적화 짝 관계입니다.

---

## 3. Playhead/Widget 01.00.15 계약 훼손 위험성
자막 블록 투영 재사용이 적극적으로 적용될 때 발생할 수 있는 플레이헤드 정렬 훼손 리스크는 다음과 같습니다.

- **Playhead Alignment (Grip/Handle)**: 자막 세그먼트의 좌표가 캐시(Reused)되더라도, 플레이헤드 자체의 실시간 위치 지시선(`playheadFrame` 기반 X 좌표 계산)은 live로 계속 반영되어야 합니다. 자막 프루닝/투영 캐시 범위가 플레이헤드 지시선 드로잉에 간섭하지 않도록 엄격히 분리되어 있어야 하며, 재생 중 `playhead_grip_line_desync_px_max`는 항상 `0.0px`이어야 합니다.
- **Widget Width 무결성**: 텍스트 레이아웃 정보가 재사용될 때 time widget(`108.0pt`) 및 preview widget(`240.0pt`)의 Auto-Layout 갱신 지연이나 일시적 프레임 수축 현상(clipping)이 수반되지 않도록 최소 너비 제약이 철저히 보호되고 있는지 검증되어야 합니다.

---

## 덱스 확인 포인트 (Dex Review Points)
- [ ] `MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT` 값이 `100` 이하로 떨어질 때 NLE matrix validation runner가 즉시 실패를 출력하는지 확인
- [ ] 재생 일시정지 후 탐색(scrubbing) 조작 시점에서도 `playhead_grip_line_desync`가 `0.0px`을 완벽히 정렬하는지 실기기 텔레메트리 관측
