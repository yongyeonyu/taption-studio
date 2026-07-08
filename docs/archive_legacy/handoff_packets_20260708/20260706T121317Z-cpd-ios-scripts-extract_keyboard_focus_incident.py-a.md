DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T121317Z-cpd
TIMESTAMP=2026-07-06T12:14:32Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T121317Z-cpd.json

역할: 크피디 (KPD / Claude Code CLI bounded support delegate)
범위: ios/Scripts/extract_keyboard_focus_incident.py and ios/Scripts/test_extract_keyboard_focus_incident.py

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- ios/Scripts/extract_keyboard_focus_incident.py
- ios/Scripts/test_extract_keyboard_focus_incident.py

결론:
- Read-only review 완료. 파일 미수정, dirty worktree 보존. 앱 문구 변경 없음.
- 현재 `summarize()`는 keyboard-*stays-up* 방향만 판정한다: `stuck_candidate = final_visible AND final.keyboard_retention_active`. `ipad-keyboard-spurious-popup-stuck-dismissal`의 반대 signature — **keyboard가 height 0으로 붕괴했는데 text-focus commit이 없었던** 상황 — 을 잡는 파생 신호가 하나도 없다. 이게 딱 요청한 non-overlapping gap이다.
- 제안: 기존 key는 전부 그대로 두고, **additive 신호 1개**만 추가한다 (출력 호환성 유지). 이름 예: `keyboard_collapse_candidate` (bool) + 보조 카운트 `keyboard_height_zero_record_count` (int). 하나의 논리 단위이므로 "small non-overlapping improvement 1건"으로 본다.

findings:
1. (핵심, non-overlapping) height-zero / no-focus-commit incident 미탐지
   - 위치: `summarize()` (extract_keyboard_focus_incident.py:126–208), 특히 최종 판정 블록 170–204.
   - 근거: `final_visible`가 False가 되는 경로(= keyboard 붕괴)는 `stuck_candidate`만으로는 항상 False가 되어 spurious-dismissal 케이스가 통계에 드러나지 않는다. `keyboard_focus_acquisition_pending`은 `KEYBOARD_FIELDS`와 `compact_record` keep_keys(108, 이하)에 이미 존재해 raw record로 접근 가능하지만 어떤 aggregate에도 반영되지 않는다.
   - 제안 로직 (미적용, 스케치만):
     - `keyboard_height_zero_record_count` = keyboard record 중 `numeric_value(keyboard_height) == 0` (또는 `applied_keyboard_height == 0`) 인 record 수.
     - `keyboard_collapse_candidate` = `final_keyboard_record`가 존재하고 `final_height == 0` (붕괴) 이면서, focus가 커밋되지 않은 경우 True:
       `(text_focus_focused_count == 0) or bool_value(final.keyboard_focus_acquisition_pending)`.
     - 이렇게 하면 height-zero(=popup 사라짐)와 no-text-focus-commit 두 dimension을 하나의 파생 신호로 결합한다.
   - 호환성: 신규 key 추가만 하고 기존 field/의미는 불변 → 기존 6개 test 모두 그대로 통과. `stuck_candidate`와 상호배타적(하나는 final_visible True, 하나는 final_height 0)이라 개념적으로도 non-overlapping.

2. (proving tests, 추가 제안)
   - `test_keyboard_collapse_candidate_when_height_zero_and_focus_uncommitted`: 마지막 keyboard record `keyboard_height=0`, `keyboard_focus_acquisition_pending=True`, focus commit 없음(`text_focus_event_is_focused` 없음/ False) → `keyboard_collapse_candidate` True, `keyboard_height_zero_record_count >= 1`, `stuck_candidate` False 동시 검증(상호배타 증명).
   - `test_committed_focus_is_not_collapse_candidate`: focused_event(`text_focus_event_is_focused=True`) 후 keyboard_height>80 유지 → `keyboard_collapse_candidate` False.
   - regression guard: 기존 `test_extracts_keyboard_focus_chain_and_stuck_candidate` payload에 신규 key 부재 assert가 없으므로 그대로 green (수동 확인함).

defer:
- 실제 구현/패치 적용은 덱스 owner 범위 (HANDOFF_CONTRACT 3, hard boundary: final patch application). 여기서는 draft/review만 수행.
- 필드 네이밍 최종 확정(`keyboard_collapse_candidate` vs `spurious_dismissal_candidate`)은 덱스가 ACTION_ITEMS 용어와 맞춰 결정.
- cross-record "focus 요청→미커밋" 시퀀스 상관(단순 count 이상의 상태머신)은 이번 slice 범위 밖 — additive scalar 1개로 제한.

덱스 확인 포인트:
- 추가 field를 `stuck_candidate`와 상호배타(final_visible True vs final_height 0)로 두는 정의에 동의하는지.
- discriminator를 `text_focus_focused_count == 0` OR `final.keyboard_focus_acquisition_pending`로 묶는 게 실제 로그 signature와 맞는지(최신 `ios/Reports/Automation/*-input.jsonl` 대조 권장).
- 신규 key 2개(`keyboard_collapse_candidate`, `keyboard_height_zero_record_count`)가 다운스트림 runbook writer/gates JSON 소비자와 충돌하지 않는지 (additive라 안전하다고 판단하나 소비 측 스키마 확인은 덱스 몫).
