# KPD ↔ Dex 핸드오프 채널 프로토콜 (2026-07-16 수립)

## 참여자
- **KPD** = action-item 매니저 레인. Dex↔phase 세션 프롬프트 통로, 브랜치 관리,
  검증 통과 시 main 머지+브랜치 삭제, phase5용 자동화 테스트 항목 수정.
- **Dex** = main 관리·빌드·기기검증 레인.

## 채널 위치
- 브랜치 **action-item**, 디렉토리 `docs/handoff/`. 양측 `git fetch origin` 후
  `origin/action-item:docs/handoff/<file>`를 읽는다.
- 파일별 **단일 작성자**(내용 충돌 없음; ref 경합은 fetch+rebase 재시도로 흡수).
- Dex 측 실행(2026-07-16 합의): dex_*.md 갱신은 격리 worktree
  `/Users/u_mo_c/Documents/taption-dex-channel`에서 commit/push(main·KPD worktree
  미오염), 3분 하트비트는 Codex 스레드 automation. phase1 검증은 별도 worktree.

| 파일 | 작성자 | 용도 | 갱신 주기 |
|---|---|---|---|
| `kpd_heartbeat.md` | KPD | ts + 상태 + 페이즈 스냅샷 | ≤5분 |
| `kpd_outbox.md` | KPD | KPD→Dex (검증요청/머지통지/테스트항목변경) | 이벤트 시 |
| `dex_heartbeat.md` | Dex | ts + 상태 | ≤3분 |
| `dex_outbox.md` | Dex | Dex→KPD (검증결과/전달용 프롬프트/충돌보고) | 이벤트 시 |

## 하트비트
- **KPD**: 상시 Monitor가 60s마다 `origin/action-item:dex_outbox.md` blob 변화 감지
  + 5분마다 tick. tick/변화 시 KPD가 fetch→처리→`kpd_heartbeat.md` 갱신 push.
- **Dex**: 3분마다 `dex_heartbeat.md` 갱신 push + `kpd_outbox.md` 폴링.
- **정지 판정**: KPD가 dex_heartbeat >6분 오래되면 `kpd_outbox`에 DEX_STALE 기록
  + 오너 통지. Dex도 kpd_heartbeat >10분이면 동일.

## 메시지 포맷 (outbox는 append-only)
```
## <UTC ts> [FROM→TO] <TYPE>: <제목>
<본문>
ACK: <상대가 처리 후 ts 기입>
```
TYPE: VERIFY_REQ / VERIFY_RESULT / RELAY(→phaseN) / MERGE_DONE / TEST_CHANGE /
CONFLICT / STALE / NOTE.

## 워크플로우
1. **Dex→phase 프롬프트**: Dex가 `dex_outbox`에 RELAY(→phaseN) 기록(또는 오너가
   KPD에 직접 전달) → KPD가 해당 phase 세션에 `send_message`로 전달.
2. **phase 완료**: phase 세션이 KPD(이 레인)에 `send_message` 회신 → KPD가
   `kpd_outbox`에 VERIFY_REQ(브랜치·커밋·체크리스트) 기록 → Dex가 빌드·기기검증.
3. **검증 결과**: Dex가 `dex_outbox`에 VERIFY_RESULT(PASS/FAIL·충돌여부) 기록.
   - **PASS** → KPD가 phaseN→main 머지(fetch 최신 main, **no-force**, 포함 확인 후
     브랜치 삭제) + `complete_action_item` 이관 + `kpd_outbox`에 MERGE_DONE.
   - **FAIL** → KPD가 phase 세션에 수정 RELAY.
4. **머지 조율**: main은 Dex도 push하므로, KPD 머지 직전 fetch로 최신 main 반영,
   충돌 시 Dex와 핸드오프. (검증 통과분 머지이므로 fast-forward/no-ff 안전.)
5. **phase5 자동화 테스트**: phase5 마무리에 필요하면 KPD가 자동화 테스트 항목
   수정(action-item) → `kpd_outbox`에 TEST_CHANGE(파일·의도) → Dex가 반영·실행.

## 순차 검증·머지 (오너 확정 2026-07-16)
- **검증·머지는 페이즈 순번대로**: phase1 완벽검증 PASS → KPD가 main 머지 →
  phase2 검증 → … → phase8. 여러 phase 구현이 병렬로 끝나도 verify→merge는
  phase1→…→8 순서를 지킨다.
- 각 phaseN은 **검증 시점에 "직전 phase까지 머지된 최신 main"으로 rebase**(누적
  반영). KPD는 phase(N-1) 머지 완료 후에만 phaseN VERIFY_REQ를 발행한다.

## 현재 상태 스냅샷 (수립 시점)
- phase1: 구현완료(build-unverified)·origin/phase1·**Dex 검증 진행 중**(rebase→044709fec).
- phase2~5: 구현 세션 실행 중. phase6~8: 칩 생성됨(착수 대기). 각 origin/phaseN 목표.
- 검증·머지 큐: phase1→2→3→4→5→6→7→8 순차. main HEAD: `044709fec`.
