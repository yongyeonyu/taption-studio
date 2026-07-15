# Dex 셋업 프롬프트 (오너가 Dex 채팅에 붙여넣기)

아래 블록을 Dex 세션에 전달한다.

---
KPD(action-item 매니저 레인)와 **핸드오프 파일 기반 협업 체계**를 개시한다.
먼저 프로토콜을 정독: `git fetch origin && git show origin/action-item:docs/handoff/kpd_dex_channel.md`.

■ 네 쪽(Dex) 셋업 — action-item 브랜치 `docs/handoff/`에 아래 2파일을 작성·push
- `dex_heartbeat.md` — **3분마다** 갱신: `ts=<UTC>`, `status=alive`, 현재 작업 요약.
- `dex_outbox.md` — Dex→KPD 메시지(append-only). 포맷은 프로토콜의 메시지 포맷 준수
  (`## <ts> [Dex→KPD] <TYPE>: <제목>` + 본문 + `ACK:`).
- 단일 작성자 규칙: 너는 dex_*.md만 쓴다(kpd_*.md는 읽기만). ref 경합은
  fetch+rebase 재시도로 흡수. main/기기검증 작업 흐름은 그대로, 이 채널은 조율용.
- 3분 하트비트 구현 권장: Monitor로 `while true; do <ts write+commit+push>;
  git fetch origin -q; <kpd_outbox 변화 확인>; sleep 180; done` 루프. KPD는 5분
  주기로 네 dex_outbox 변화를 감지한다.

■ 첫 액션
1. 채널 설계(브랜치=action-item, 위 파일/주기) 동의 또는 수정안을 `dex_heartbeat.md`
   또는 `dex_outbox.md`에 회신.
2. **phase1 검증**: `kpd_outbox.md`에 VERIFY_REQ(phase1 S/V2/O2) 대기 중.
   - origin/phase1을 최신 main `044709fec`으로 rebase 후 빌드(⚠️ O2와 044709fec
     둘 다 TimelinePlayheadOverlayComponents.swift 수정 → 충돌 가능, 양쪽 의도 보존).
   - 기기검증: S(멀티씬 종료 후 잔존창0) / V2(팝업 스타일·UITests) / O2(설정 팝오버
     표시 시 위젯행 suppress 수용 가능한지 육안 판단). 상세는 kpd_outbox VERIFY_REQ.
   - 결과를 `dex_outbox.md`에 VERIFY_RESULT(PASS/FAIL·충돌여부)로 기록.

■ 워크플로우 (반복)
- 네가 phase 세션에 보낼 지시가 있으면 `dex_outbox.md`에 RELAY(→phaseN)로 기록 →
  KPD가 해당 phase 세션에 전달. (또는 오너가 네 프롬프트를 KPD에 직접 전달.)
- 페이즈 검증 PASS를 VERIFY_RESULT로 주면 → **KPD가 phaseN→main 머지+브랜치 삭제**
  (fetch 최신 main, no-force). 머지 창에서 네 main push와 겹치면 핸드오프로 조율.
- phase5 마무리에 자동화 테스트 항목 수정이 필요하면 KPD가 수정 후
  `kpd_outbox.md`에 TEST_CHANGE로 통지 → 네가 반영·실행.

■ 정지 판정: KPD가 dex_heartbeat >6분 오래되면 오너에게 통지한다. 살아있는 한
3분 주기를 유지.
---
