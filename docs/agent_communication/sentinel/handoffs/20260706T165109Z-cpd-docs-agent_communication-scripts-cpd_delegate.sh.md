DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T165109Z-cpd
TIMESTAMP=2026-07-06T16:52:15Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T165109Z-cpd.json

역할: 크피디
범위: docs/agent_communication/scripts/cpd_delegate.sh, docs/agent_communication/cooperation.md, AGENTS.md CPD sections
읽은 파일:
- AGENTS.md (전체; 특히 L85–145 협업 체계, L95–99/117 KPD 정의, L142–144 cpd helper)
- docs/agent_communication/cooperation.md (전체)
- docs/agent_communication/scripts/cpd_delegate.sh (전체 L1–337)
- docs/agent_communication/sentinel/handoff.md (index, L1–139)
- docs/agent_communication/sentinel/handoffs/20260706T164900Z-cpd-cpd-handoff-probe.md (직전 probe 산출물)

결론:
- CPD handoff 경로는 **동기(synchronous) request→capture→write** 모델이다. `cpd_delegate.sh`는 Claude Code를 `-p --output-format json`으로 1회 호출하고, JSON `result`를 회수해 물리 handoff 파일로 저장한다. **stalled/no-response를 감지하는 realtime health 계층은 존재하지 않는다** — CPD에는 Jammini의 `*_watchdog.sh`(`--status/--once/--watch/--handoff-probe`)에 해당하는 watchdog이 없다. "health"는 사실상 `--status`(bin 존재 확인) + `--probe`(1회 왕복 확인) 두 가지 point-in-time check뿐이다.

findings:
- **status/probe/delegate flow** (`cpd_delegate.sh`):
  - `--status` (L214–227): Claude Code 실행파일 해석만 확인(`CLAUDE_CODE_BIN` → `command -v claude` → `~/.local/bin/claude`). 성공 시 `status=ready`, 실패 시 `status=no-claude-code`+`expected_path`. 라우팅/파일 저장은 검증하지 않는 **liveness-only** 체크.
  - `--probe` (L138–140, 325–328): `delegate_prompt`을 그대로 재사용하되 scope=`cpd handoff probe`, request=고정 문구로 실제 1회 왕복 + 물리 파일 저장 + index prepend까지 수행하는 **end-to-end route 확인**. 직전 산출물이 이를 정상 증명함(위 probe 파일).
  - delegate (L329–332): `--request` 필수, `--role/--scope/--file` 옵션. `delegate_prompt`으로 HANDOFF_CONTRACT(7개 조항)를 주입.
  - 공통 저장 경로(L229–263): `run_id=<UTC>-cpd`, JSON은 `docs/agent_communication/runtime/cpd/`, 물리 handoff는 `docs/agent_communication/sentinel/handoffs/<run_id>-<slug>.md`. `write_handoff`(L159–212)가 `DEX_REVIEW_READY` 헤더+`SOURCE/RUN_ID/TIMESTAMP/JSON_RESULT` 메타를 얹고, `handoff.md` index 최상단에 `Latest KPD Handoff` 포인터를 prepend(기존 Latest는 Previous로 강등, 기존 내용 비파괴).
- **무엇이 stalled/no-response인가**:
  - 코드상 명시적 정의 없음. 실질적 실패 신호는 (a) `--status`의 `no-claude-code`(L216–219), (b) `call_claude_json` non-zero exit(L252–254), (c) JSON payload의 `is_error` 또는 `subtype != success`(L64–66 → `json_result_to_stdout` exit 2 → L256–258)뿐이다.
  - **timeout/hang guard가 없다**: `set -euo pipefail`이지만 Claude 호출에 시간 제한이 없어, CLI가 무응답으로 매달리면 wrapper도 무한 대기한다. 이 경우 handoff 파일 자체가 생성되지 않으므로, cooperation.md의 원칙("물리 handoff 파일이 source of truth")대로 **"파일 부재 = no-response"** 로 판정해야 한다.
  - AGENTS.md L118–119(잼민이 대상)과 cooperation.md L54–62의 신호 규칙상 채팅 ACK/WORKING noise는 proof가 아니며, CPD는 기본 chat route가 없다(cooperation.md L56). 따라서 CPD의 "응답 있음/없음"은 오직 물리 파일 존재 + `DEX_REVIEW_READY` 첫 줄 여부로 확정한다.
- **source of truth 파일**:
  - CPD 산출물의 truth: `docs/agent_communication/sentinel/handoffs/*.md` 개별 파일(AGENTS.md L117, cooperation.md L25–26/60). JSON/runtime 로그(`runtime/cpd/*.json|*.err`)는 보조 증거일 뿐.
  - 라우팅 index: `docs/agent_communication/sentinel/handoff.md`(포인터 목록, 비파괴 prepend).
  - 필수 최종 마커: 반환 첫 줄 `DEX_REVIEW_READY`(cooperation.md L60, contract 조항 2). 없으면 미완/오류로 취급.
  - 판정 권한: Dex만 `채택/수정채택/보류/폐기`로 마킹(cooperation.md L16–18). 그 전까지 CPD 산출은 advisory.
- **CPD가 피해야 할 task 크기/종류** (HANDOFF_CONTRACT + cooperation.md Hard Boundaries L33–52):
  - 직접 파일 수정 금지 — stdout만 반환, 기본 tool은 `Read,Grep,Glob`이고 `Bash,Edit,Write`는 차단(AGENTS.md L98, script L147–148).
  - final patch application / final validation 금지.
  - release·commit·push·TestFlight·App Store·AdMob·StoreKit·payment·tax·legal·account·API key·credential 결정 금지.
  - broad implementation, speculative rewrite, 넓은 폴더 이동, save/load 포맷 변경, 자막 timing semantics 변경 금지.
  - owner가 요청하지 않은 visible UI/UX 결정 금지.
  - recurring timer / background watcher / idle ping 생성 금지(contract 7) — 즉 **CPD는 스스로 realtime health loop를 만들면 안 된다**. 이것이 CPD에 watchdog이 없는 이유와 정합적이다.
  - 적정 크기: 좁은 read/search, file-scoped review, QA 체크리스트, draft/handoff 초안 같은 bounded support slice 1건.

defer:
- 실제 route 정상 여부는 CPD 단독으로 확정 불가 — wrapper 측 `--probe`(또는 `--status`) 실행 결과가 있어야 확정. 이번 리뷰는 read-only이므로 스크립트를 실행하지 않았고, 파일 텍스트/직전 probe 산출물로만 판단했다.
- 파일 수정 없음. dirty worktree(`handoff.md`, `ACTION_ITEMS.md` M, probe 파일 ??) 보존.

덱스 확인 포인트:
- **health gap 판정 필요**: CPD 경로에 hang/timeout guard와 watchdog이 없다. realtime health를 원한다면 (a) Claude 호출에 timeout wrapper 추가, (b) `--probe`를 Dex 측에서 주기 실행(단, CPD 자체가 만들면 contract 7 위반), (c) "파일 부재 = no-response" 규칙을 cooperation.md에 명문화 — 중 어느 정책을 채택할지 결정 요망.
- stalled 정의를 문서에 고정할지 결정: 현재 코드상 stalled/no-response의 성문 정의가 없다.
- 이 stdout이 `handoffs/*.md`로 정상 저장되고 `handoff.md` Latest 포인터가 prepend되는지 wrapper 측 확인, 이후 `채택/수정채택/보류/폐기` 판정.
