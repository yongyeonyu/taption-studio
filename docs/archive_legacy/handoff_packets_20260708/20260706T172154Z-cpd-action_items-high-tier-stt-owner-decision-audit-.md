DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T172154Z-cpd
TIMESTAMP=2026-07-06T17:24:13Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T172154Z-cpd.json

역할: 크피디
범위: ACTION_ITEMS high-tier STT owner decision audit mismatch

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md (orientation)
- docs/planning_queue/ACTION_ITEMS.md — `high-tier-stt1-stt2-vad-ensemble` section (lines 1441–1477) + live order (line 48/136)
- docs/validation_evidence/whisper_ensemble_mode_proof.json
- ios/Scripts/audit_high_tier_ensemble_exposure_gate.py
- ios/Scripts/audit_live_action_item_gates.py (high_tier_item + wiring)

결론:
- 이건 **audit 버그가 아니라 doc ↔ evidence(JSON) mismatch**다. 감사기는 입력대로 정확히 동작 중이고, "owner enablement decision is not present"는 evidence JSON 필드가 아직 `false`이기 때문에 나온다.
- ACTION_ITEMS.md prose는 owner 승인으로 업데이트됐지만, **audit이 실제로 읽는 machine-readable 필드는 ACTION_ITEMS.md가 아니라 whisper_ensemble_mode_proof.json이다.** 그 필드는 여전히 `false`. doc만 고쳐서는 audit이 절대 바뀌지 않는다(설계상 evidence-first / fail-closed).
- 단, 필드를 `true`로 뒤집는 것은 안전하지 않을 수 있다(아래 false-confidence risk). public/default exposure enablement은 hard boundary(release/exposure decision)이므로 KPD/Jammini가 결정하지 않는다. Dex/owner 판단 사항으로 defer한다.

findings:

1) mismatch를 만드는 정확한 source lines
- Evidence(원인 필드):
  - `docs/validation_evidence/whisper_ensemble_mode_proof.json:137` → `"owner_enablement_decision_present": false`
  - 같은 파일 `:255` remaining_limitations[0] = "High-tier ensemble remains hidden/internal until an explicit owner enablement decision."
  - 같은 파일 `:256` remaining_limitations[1] = "...public/default exposure still needs an explicit owner enablement decision."
  - 같은 파일 `:305` jammini_handoff.deferred = "owner-approved public/default high-tier ensemble enablement"
- Audit 로직(필드 소비 지점 — 정상):
  - `ios/Scripts/audit_high_tier_ensemble_exposure_gate.py:117` → `owner_enablement_present = final_gate.get("owner_enablement_decision_present") is True`
  - `:258` → `accepted = exposure_gates_passed and owner_enablement_present and mitigation_present`
  - `:284–293` → `owner_enablement_present`이 False라서 blocked_reasons에 "owner enablement decision is not present" 삽입
  - `ios/Scripts/audit_live_action_item_gates.py:1476,1480` → 이 blocked_reason을 그대로 표면화
- Doc(evidence와 충돌하는 prose):
  - `docs/planning_queue/ACTION_ITEMS.md:1445–1447` → "Owner decision now allows public/default exposure after internal proof passes..."
  - `:1460–1462` remaining action 1 → "...after that, owner approval is no longer a separate blocker for public/default exposure."

2) 현재 live gate 상태 (읽은 값 기준)
- `mitigation_present` = **True** (JSON `:138 cold_large_prepare_mitigation_present:true`, `:170 status:passed`, `:187 stt2_prepare_elapsed_sec≈0.00063 (<30)`, `:186 cache_hit:true`, `:184 dedicated_prewarm_status:ok`) → 그래서 mitigation 관련 blocked_reason은 안 나온다.
- `owner_enablement_present` = **False** (JSON `:137`).
- 따라서 live audit는 정확히 **한 개의** blocked_reason("owner enablement decision is not present")만 남긴 blocked 상태. 태스크 관찰과 일치.

3) 이 mismatch의 성격
- Primary: **doc/evidence mismatch** (doc은 승인 반영, evidence JSON 필드/remaining_limitations는 stale).
- Secondary(설계 특성, 버그 아님): audit gate는 doc prose를 전혀 읽지 않는다 → doc 편집만으로는 audit이 영원히 안 풀린다. 이건 의도된 fail-closed(machine-readable evidence = source of truth).

safest fix options (ranked, KPD 추천순):

- **Option A — 가장 안전 / 추천: doc를 evidence 현실에 맞춰 톤다운, audit은 blocked 유지.**
  ACTION_ITEMS.md에 "owner가 조건부 go는 줬지만, machine-readable `owner_enablement_decision_present`는 남은 internal proof(license, quality, connected-device performance, privacy/App Review)가 캡처되고 owner가 evidence JSON에 최종 enablement를 기록하기 전까지 false로 유지된다"를 명시. exposure는 계속 fail-closed. evidence/audit 무변경. → 위험 최소.

- **Option B — evidence를 doc 의도에 맞추되 guard: JSON 필드 flip + 기록 보강.**
  `whisper_ensemble_mode_proof.json:137`을 `true`로 바꾸고 owner-decision record(date/scope) 추가 + `:255–256 remaining_limitations`와 `:305 deferred` 문구 갱신. **단 doc이 명시한 나머지 internal proof(license/quality/connected-device perf/privacy/App Review)가 실제로 캡처됐음을 먼저 확인한 뒤에만.** flip 시 audit은 `accepted`로 전환됨(mitigation 이미 True, 코드-구조 gate·fail-closed catalog gate가 모두 True인 한). → owner/Dex 명시 승인 필요.

- **Option C — audit 시맨틱 분리(가장 큰 변경): "owner decision recorded" ↔ "internal proof complete"를 별도 게이트로.**
  doc의 새 2단 프레이밍(owner pre-approved / exposure는 proof로 계속 게이팅)을 코드에 반영. 게이트가 약해질 위험이 커서 리뷰 부담 큼. 지금 단계에선 비추천.

false-confidence risks:
- **B의 핵심 위험**: 이 exposure audit은 regional STT2의 license/privacy/App Review를 직접 게이트하지 **않는다** — `stt2_regional_model_catalog_fail_closed`(catalog가 fail-closed인지)만 본다. 그런데 doc 자신이 승인 조건으로 "license, quality, connected-device performance, privacy/App Review evidence"를 요구한다. 따라서 필드만 flip하면 그 proof들이 실제로 없더라도 audit이 `accepted`로 떠서 **public exposure 승인처럼 보이는 false confidence**가 생긴다.
- doc 문장이 자기모순 소지: `:1445` "allows public/default exposure after internal proof"인데 `:1450` "stays hidden/internal until connected-device memory/thermal/performance proof passes" + catalog fail-closed(`:1454–1458`). owner 의도가 "지금 즉시 노출 허용"인지 "proof 끝나면 별도 승인 없이 자동 노출"인지 Dex가 owner에게 확정 필요.
- `remaining_limitations`(JSON `:255–256)와 `deferred`(`:305`)를 안 고치고 필드만 바꾸면 evidence 내부에서도 자기모순 → 다음 audit/리뷰가 또 stale 판단.

proof boundary:
- 정적 read-only 검사만 수행. audit을 실행하지 않았고 파일도 수정하지 않음. 필드 값은 파일 직접 읽기로 확인.
- doc이 요구하는 나머지 internal proof(license/quality/connected-device performance/privacy/App Review)가 다른 곳에 실제로 캡처됐는지는 **요청 범위 밖이라 미확인** — Option B 안전성 판단의 전제이므로 flip 전 반드시 확인 필요.
- `mitigation_present=True`, `owner_enablement_present=False` 판정은 읽은 JSON 값 + 코드 조건 대조 기반의 결론이며, 실제 runtime audit 출력과의 일치는 별도 실행으로만 최종 확증 가능.

덱스 확인 포인트:
1. owner 의도 확정: "지금 즉시 public/default 노출 허용"인가, 아니면 "남은 proof 통과 시 별도 owner 승인 없이 자동 노출"인가? 이에 따라 A vs B 선택이 갈림.
2. B를 택할 경우, JSON 필드 flip은 hard boundary(exposure enablement)이므로 owner/Dex 명시 승인 후 Dex가 직접 수행. flip 시 `:255–256`, `:305`도 같은 배치에서 갱신하고, exposure audit이 license/privacy/App Review를 실제로 게이트하지 않는다는 점을 보완할지 결정.
3. doc 자기모순(`:1445 vs :1450`) 정리 여부.
4. KPD 추천은 Option A(doc 톤다운, audit blocked 유지) — fail-closed 보존.

defer:
- 실제 파일 수정(어느 옵션이든)은 Dex owner 몫. KPD는 미수정.
- 나머지 internal proof 존재 여부 실사(license/quality/connected-device perf/privacy/App Review)는 별도 범위.
