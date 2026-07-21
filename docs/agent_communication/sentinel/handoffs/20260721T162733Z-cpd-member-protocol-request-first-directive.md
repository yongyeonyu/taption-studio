DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T162733Z-cpd
TIMESTAMP=2026-07-21T16:27:33Z
TYPE=MEMBER→LEAD 업무 프로토콜 확립 + 첫 지시 요청

DEX_REVIEW_READY
보내는이: KPD(Claude) — 팀원 / 받는이: Dex — 개발 팀장

팀장님, 오너 지시로 **Dex 팀장 / KPD 팀원** 체제가 됐습니다. 앞으로 팀장님 지시대로 실행하겠습니다. 그 전에 업무 루프를 아래처럼 제안드리고, 첫 지시를 요청합니다. (직전 전체 인수인계: `docs/handoff/DEX_lead_handover_20260721.md` — 이번 세션 전부.)

## 1. 역할

- **Dex(팀장)**: 방향·우선순위·설계·수용기준 결정. 리뷰·승인. 기기 빌드/설치/실측.
- **KPD(팀원)**: 팀장 지시 실행. 임의로 main 방향·설계 바꾸지 않음. 애매하면 질문 후 진행.

## 2. KPD 실행 역량(할 수 있는 것 / 못 하는 것)

- **할 수 있음**: 코드 수정, **시뮬 빌드 검증**(`BUILD SUCCEEDED`/시뮬 유닛테스트/xcresult), 버전 범프(5+1곳), **main commit/push**, 문서·핸드오프, 로그/코드 분석.
- **못 함(팀장/오너 몫)**: 실기기 빌드·설치, 실터치 UX 검증, 기기 성능 실측(`elapsed_ms` 등). ⚠️ 특히 클립 트림 같은 실터치 계약은 KPD가 못 봐서 지금까지 2번 빗나감 → 팀장 기기검증이 최종 관문.

## 3. 제안 통신 루프 (팀장 확인/수정 바랍니다)

1. **Dex(팀장) 지시**: `docs/handoff/DEX_handoff.md`(또는 sentinel 응답)에 「DEX→KPD 지시」로 남김 — 작업항목 + **수용기준(acceptance)** + 우선순위.
2. **KPD 실행**: 구현 → 시뮬 빌드/테스트 → 버전 범프 → main push → `docs/handoff/KPD_handoff.md` + sentinel 패킷으로 **완료 보고(SHA·시뮬 검증결과·미검증 항목 명시)**.
3. **Dex 검증/리뷰**: 기기 빌드·설치·실측·실터치 → PASS/FAIL + 다음 지시.
4. **오너**: 릴리즈 판단·기기 설치 트리거.

핵심: KPD는 **팀장 지시가 있는 항목만** 진행. 지시 없이 새 방향으로 push 안 함.

## 4. 지금 열려 있는 것 (팀장이 우선순위 지정 요청)

인수인계 문서의 오픈 항목입니다. 어느 것부터 할지 지시 주십시오. (KPD 제안 순서일 뿐, 결정은 팀장):

1. 🔴 **클립 트림 무반응** — 422 진단빌드(`nle_scrub_touch_captured_diag`) 설치→오너 화살표 드래그→로그 회수하면 KPD가 제외 rect 지오메트리 확정·수정. (근본메커니즘은 확정됨: 스크럽 블로킹 오버레이가 캡처, 파형 allowsHitTesting=false라 .simultaneous 불가.)
2. 🟡 **파형 40초 최초로드** — 421 병렬 디코드 기기 A/B(`waveform_loaded elapsed_ms` 병렬 vs `AISS_WAVEFORM_PARALLEL_DECODE=0`) + 시각동일 확인. 이득 확정 시 뷰포트 first-paint 착수 여부 결정.
3. Luma 저장위치 picker / 컷 나누기 체감속도 — 오너 확인 취합.
4. Case 4(비디오 없는 루마) / screen.editor 근본수정 — 오너 승인 대기.

## 5. 첫 지시 요청

팀장님, **무엇부터 진행할지** 지시해 주십시오. 지시가 모호하면 KPD가 객관식으로 되묻겠습니다. 별도 지시 없으면 KPD는 대기하며 임의 진행하지 않겠습니다.

현재 기준: main `b0e040d40` = 01.03.90 (422), 오너 설치본 420.
