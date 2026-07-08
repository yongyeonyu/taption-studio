DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T183559Z-cpd
TIMESTAMP=2026-07-06T18:38:35Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T183559Z-cpd.json

역할: 크피디(KPD)
범위: ACTION_ITEMS proof boundary review after aaa59d2d2 (read-only)

읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (전체 1621줄)
- `docs/planning_queue/complete_action_item.md` (Photos/project-open/touch/NLE 관련 grep)
- `ios/Scripts/audit_live_action_item_gates.py` (전체)
- `ios/Scripts/analyze_photos_project_reopen_log.py` (전체)

결론:
- audit 게이트 자체는 대체로 건강합니다. 16개 중 15개는 `static_blocked_item` 또는 device-preflight로 `safely_blocked`에 고정되어 있어 source/build proof만으로 accepted로 못 넘어갑니다. **구조적으로 위험한 단 하나는 `touch-latency`** 입니다 — 유일하게 report JSON의 row status 문자열만으로 `accepted`(=live item 완전 종료)로 flip될 수 있습니다.
- 지금 Dex가 가장 먼저 막아야 할 false-ok는 (1) touch comprehensive-report의 physical-slice row 신뢰 문제, (2) Photos reopen의 launch-scoped session-id chain stitching입니다.
- owner-decision 혼입은 `app-store-closeout`(#11)과 `commercial-nle-editing-ux-adoption`(#16), 그리고 #12의 purple 팔레트 결정에서 발생합니다.

findings:

**Q1 — source/build proof가 behavior proof로 과장될 위험 (16 live items)**
- `touch-latency-procreate-class-input-pipeline` (최고 위험): `xcui_item()`은 `comprehensive_touch_analysis.touch_proof_passed`가 True면 그 자리에서 `accepted=True`로 item을 닫습니다. 그런데 그 판정은 report JSON의 `status=="passed"` + "two-finger slice" row `=="passed"`만 봅니다 — **`touch_event_source=ui_touch` 여부를 검증하지 않습니다.** replay row는 `physical_model_commit_count==0`으로 잘 격리돼 있으나, 정작 accept 경로인 physical slice row는 문자열만 믿습니다. XCUITest injected/synth touch가 그 row를 "passed"로 찍으면 물리 UITouch 없이 item 전체가 accepted 됩니다.
- `nle-render-engine-restructure` (인간 판단 위험): audit은 slice-1 미구현으로 안전하게 blocked 유지. 다만 slice-0 facts(screenshot diff_pixel_count==0, drag-preview guard, flag/cache freeze)는 전부 simulator/source fixture proof입니다. ACTION_ITEMS 자체가 이미 경고한 대로(line 76–79) `489fd31d6` scrub-seek cadence·display-fps·120Hz "scrub feel"을 retained-surface proof로 착각하는 것이 실제 위험입니다.
- `project-open-time-to-interactive`: `project_open_timing_instrumentation_present`는 source에 event-name 문자열이 있는지 grep일 뿐입니다. 있으면 blocked_reason이 "instrumentation_missing"→"progressive_loading_not_implemented"로 완화됩니다. `connected_ipad_project_open_proof_missing`가 항상 남아 safely_blocked는 유지되나, focused-test/analyzer pass를 진척으로 과대 해석할 소지.
- `manual-vad-*`, `photos-reopen`, `restore-external-keyboard`, `hardware-keyboard-inline`, `nle-project-compatibility`: 모두 source presence / 로컬 fixture 게이트 위에서 static blocked. 과장 위험 낮음(단 아래 Q2 Photos 이슈 별도).
- `recognition`, `high-tier-stt`, `rnnoise`, `future-device`, `app-store`: 외부 audit 모듈이 fail-closed evidence JSON 요구. 구조상 안전.

**Q2 — 지금 가장 먼저 막아야 할 false-ok 조건 (우선순위 순)**
- ① (touch) comprehensive report의 "two-finger slice" row를 `status=="passed"`만으로 신뢰 → item auto-accept. **막을 조건: accept 경로에 `touch_event_source=ui_touch` (current-session, replay 아님) 필드 검증을 추가 요구.** 이게 유일하게 "완전 종료"까지 가는 경로라 최우선.
- ② (Photos) `analyze_photos_project_reopen_log.py`의 `trace_id()`가 per-reopen 필드(`project_open_trace_id`) 부재 시 **launch-scoped `automation_session_id`로 fallback**합니다(line 24–27, 223–228). `chain_step_events`는 alias별 `first_event`만 골라 인과/순서를 안 봅니다 → 한 launch 세션에서 프로젝트 A(성공) + 프로젝트 B(실패)가 같은 session_id를 공유하면 A의 이벤트들이 chain을 채워 B 실패가 false-ok로 통과. `player_ready`의 `item_status=ready_to_play` 하드닝은 잘 돼 있으나 그 ready 샘플이 **현재 reopen 것인지**는 보장 안 됨. **막을 조건: per-reopen trace id를 강제하고, trace가 session-id-only이면 reject(complete_action_item line 110–112, ACTION_ITEMS line 1286–1292의 CPD note와 정확히 일치 — 아직 미강제).**
- ③ (NLE) slice-1을 seek cadence / display-fps 로 닫지 않도록: retained playhead flag-on CPU p95 + frame-drop을 seek cadence와 **분리 측정**해야 함(이미 문서화됨, 게이트화만 남음).
- ④ (project-open) analyzer가 `--max-*` threshold 없는 existence-only 로그를 proof로 못 세도록 유지(문서엔 있으나 audit엔 강제 없음).

**Q3 — owner-decision queue로 분리해야 할 항목이 live implementation에 섞였는지**
- 파일에 이미 `대표님 확인 필요 / Owner Decision Queue` 섹션이 있고 대부분 잘 분리됨(retained engine/Medium replacement/LumaFusion/iPhone/high-tier/RNNoise는 resolved로 이관 완료). 남은 혼입:
  - `app-store-closeout`(#11): live item인데 remaining action이 App Store Connect 계정측 metadata/privacy/screenshots/**paid pricing** 입력 — 문서 스스로 "owner/account decisions"라 명시(line 113–116). 동일 항목이 owner queue(`owner-account-app-store-closeout`)에도 존재 → **이중 등재**. 계정측 부분은 owner queue에만 두고, live엔 로컬 packet/audit 부분만 남기는 게 맞음(진척 이중 계산 위험).
  - `commercial-nle-editing-ux-adoption`(#16): 7개 visible UI/UX 후보가 각각 per-item owner verdict(채택/수정채택/폐기) + owner-protected 파일 per-item grant를 요구(line 1608–1616). 단일 "ready" live item으로 다루기엔 부적절 — 각 slice는 owner 채택 전까지 owner-decision-gated.
  - `#12` NLE clip-length affordance의 **purple armed-state 팔레트**: 기존 silence-region 색과 충돌 가능 → "request an owner palette decision"이 미해결로 live 구현 브리프 안에 박혀 있음(line 1450, 1454). owner 팔레트 결정으로 분리 권장.

defer:
- analyzer 파이썬 스크립트에 실제 게이트 조건을 **추가/수정하는 것은 구현이므로 KPD 범위 밖** — 위 ①②는 Dex가 audit/analyzer에 직접 반영해야 함(파일 수정 금지 계약 준수, 제안만).
- `analyze_project_open_timing.py`, `analyze_nle_perceived_delay.py` 본문 정독은 이번 read-only 범위에서 미수행(ACTION_ITEMS/audit 인용부만 확인). threshold 강제 여부 상세 확인은 후속 slice로 보류.
- touch report 생성기(comprehensive-xcui-device-validation-report.json 발행 경로)에서 slice row가 어떻게 "passed"로 찍히는지는 미확인 — Dex가 발행 코드까지 봐야 ① 위험의 실제 노출도 확정 가능.

덱스 확인 포인트 (채택/수정채택/보류 판단용):
- [채택 후보] ① touch accept 경로에 `touch_event_source=ui_touch` 검증 추가 — 유일한 auto-accept 경로라 최우선.
- [채택 후보] ② Photos analyzer: per-reopen trace id 강제 + session-id-only trace reject (문서엔 이미 요구, 게이트 미반영).
- [수정채택 후보] ③ NLE slice-1 go/no-go에 "seek cadence와 분리된 retained-layer CPU p95/frame-drop" 게이트 명문화.
- [수정채택 후보] Q3-app-store: `app-store-closeout` live item에서 계정측 항목을 owner queue 단독으로 이관, live엔 로컬 packet/audit만.
- [보류/owner 확인] Q3-#16 commercial UX 7 slice의 per-item verdict 방식, #12 purple 팔레트 owner 결정 — owner 판단 필요 사항.
- [정보] audit 16개 순서/카운트는 ACTION_ITEMS `- order:`와 일치, `all_local_gates_accounted` 로직 정상. 구조적 결함은 touch accept 경로 1건뿐.

주의: 본 응답은 stdout advisory이며 파일 수정/커밋/푸시 없음. dirty worktree 미변경(clean 유지). 앱 문구 관련 변경 없음.
