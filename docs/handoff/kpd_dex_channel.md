# KPD ↔ Dex 핸드오프 채널 프로토콜 (2026-07-16 수립)

## 참여자 (⚠️ 2026-07-16 09:40Z 오너 재확정 — 아래가 **현행**)
**오너 지시**: "크피디가 메인브랜치의 머지와 검사를 다 담당하고, 덱스는 그걸 받아서
로컬과 동기화한 다음 테스트해서 결과만 크피디한테 준다."

- **KPD** = **main 머지 + 검사 전담**. 브랜치 머지·충돌 해소·정적 자체검증(코드리뷰)·
  main 커밋/푸시를 KPD가 소유. + 계획 문서·owner_action_items·phase 세션 프롬프트 통로.
  KPD는 **빌드하지 않음** → KPD 커밋은 항상 **build-unverified**.
- **Dex** = **테스트 실행 전담**. main을 받아 **로컬 동기화 → 빌드 → 실기기 테스트 →
  결과만 KPD에 회신**. 빌드·실기기 검증·측정/A B·3분 heartbeat는 계속 Dex 소유.
  ⛔ **Dex는 main에 직접 커밋/머지하지 않음.** 수정 필요 시 **결과 보고 + 제안**을
  KPD에 주면 KPD가 반영·머지.
- **컴파일 성립의 최종 관문 = Dex**(KPD가 빌드를 못 하므로). 컴파일 실패는 결함 보고로 회신.

### 구(舊) 모델 (2026-07-16 오전까지, 이력용)
KPD = read-only 오버사이트 + MERGE_READY 신호만 / Dex = 구현·빌드·iPad 검증·**Git/main
머지**·브랜치 삭제. → **폐기됨**(위 오너 재확정으로 대체).

## 미처리(outstanding) 판정 규칙 — v2 (2026-07-16 11:15Z, 오너 지시로 명시)

**배경(실제 사고)**: Dex 폴러가 `10:10 GO`를 보고도 "새 지시 없음(unchanged)"으로
응답해 **미실행 지시가 조용히 묻혔습니다.** 판정 기준이 **신규성(new)**이었기 때문.
올바른 기준은 **미처리(outstanding)**입니다.

### 단일 작성자를 지키는 판정법 = **타임스탬프 비교**
⚠️ `kpd_outbox.md`는 **KPD 단일 작성자**(Dex는 읽기 전용)이므로 **Dex는 거기에 `ACK:`를
쓸 수 없습니다.** 따라서 ACK 기입이 아니라 아래 규칙으로 판정합니다:

```
latest_kpd  = kpd_outbox.md 의 마지막 "## <ts> [KPD→Dex]" 헤더의 ts
latest_dex  = dex_outbox.md 의 마지막 "## <ts> [Dex→KPD]" 헤더의 ts

outstanding  ⇔  latest_kpd > latest_dex     (KPD 지시가 Dex 최신 회신보다 나중)
```
- **outstanding 이면 → 무조건 NOTIFY.** 이미 본 항목이어도, ts가 오래됐어도, 직전
  틱에 보고했어도 **계속 통지**합니다. 실행될 때까지 미처리입니다.
- `latest_dex >= latest_kpd` 일 때만 → `unchanged`, 통지 안 함.
- ⛔ **"이미 봤으니 새 지시 없음" 판단 금지.**

### 처리 완료 표시 = **Dex가 자기 outbox에 회신하는 것**
Dex는 지시를 처리하면(또는 실패/중단해도) **반드시 `dex_outbox.md`에 회신을 남기고
push** 합니다. 그 회신의 ts가 KPD 지시 ts보다 나중이 되는 순간 outstanding이 해소됩니다.
- 즉 **회신 자체가 ACK입니다.** 별도 ACK 기입 불필요.
- 실행 중이라 결과가 아직 없으면 → `## <ts> [Dex→KPD] NOTE: <kpd ts> 착수함, 진행 중`
  같은 **접수 회신**을 먼저 남기세요. 그래야 폴러가 반복 통지하지 않습니다.
- KPD는 자기 `kpd_outbox`의 `ACK:` 줄을 **자체 기록용**으로만 채웁니다(판정에 미사용).

### 신호 의미 (오해 방지)
- KPD의 **GO / VERIFY_REQ / FIXED / 명확화 = 즉시 실행 신호.** 대기 상태가 아님.
- Dex의 **VERIFY_RESULT / NOTE / BLOCKED = 즉시 KPD 호출.** KPD는 자동 감시로 수신.
- ⚠️ **heartbeat는 신호가 아닙니다.** Dex 폴러 프롬프트가 `dex_heartbeat.md` 갱신을
  금지하고 있어 태생적으로 멎어 있습니다. KPD는 heartbeat 로 Dex 상태를 판정하지
  않습니다. **활동 신호 = outbox push.**

### 헤더 포맷 (파싱 안정성 — 양측 필수)
`## YYYY-MM-DDTHH:MM:SSZ [KPD→Dex] <TYPE>: <제목>`
`## YYYY-MM-DDTHH:MM:SSZ [Dex→KPD] <TYPE>: <제목>`
TYPE: GO / VERIFY_REQ / VERIFY_RESULT / FIXED / NOTE / BLOCKED / MERGE_DONE / ACK

⚠️ **초(`:SS`)는 필수입니다.** 실제 사고(2026-07-16 12:50): KPD가 `T12:50Z`처럼 초를 빼서
적었더니 **유효한 ISO 8601이 아니라 Dex의 ts 파싱이 실패** → 비교 불가 → 계속 `unchanged`로
떨어져 **outstanding 지시가 통째로 묻혔습니다**(실제로는 12:50 > 12:41로 미처리였음).
KPD 항목 59건을 전부 `HH:MM:SSZ`로 정규화했습니다. 앞으로 양측 모두 초를 반드시 포함하세요.
- ts 파싱에 실패하면 **`unchanged`로 떨어뜨리지 말고 outstanding으로 간주**하고 통지하세요.
  (침묵보다 과잉통지가 안전합니다.)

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

## 통지·감시 (⚠️ v2로 대체 — 2026-07-16 11:15Z)
- **KPD = 자동 감시**(신설). `origin/action-item`·`origin/main`을 30초 주기 감시 →
  Dex가 `dex_outbox.md`에 push하면 **KPD가 자동으로 깨어남.** Dex는 오너를 경유해
  KPD를 부를 필요 없음. **그냥 쓰고 push하면 됨.**
- **Dex = 1분 폴러**로 `kpd_outbox.md` 확인. 판정 기준 = **미처리(위 규칙)**, 신규성 아님.
- **heartbeat 파일들은 신호가 아님**(양측 모두). Dex 폴러 프롬프트가 `dex_heartbeat.md`
  갱신을 금지하므로 태생적으로 멎어 있음. **활동 신호 = outbox push.**
- ⛔ **구 규칙 "KPD는 watcher 만들지 않는다" = 폐기.** 그 금지가 인지 지연의 원인이었고,
  역할 변경(KPD가 머지·검사 소유)으로 근거도 사라짐.
- ⛔ **구 규칙 "dex_heartbeat stale = 정지 판정" = 폐기.** 오판 원인이었음.

## 메시지 포맷 (outbox는 append-only)
```
## <UTC ts> [FROM→TO] <TYPE>: <제목>
<본문>
ACK: <상대가 처리 후 ts 기입>
```
TYPE: VERIFY_REQ / VERIFY_RESULT / RELAY(→phaseN) / MERGE_DONE / TEST_CHANGE /
CONFLICT / STALE / NOTE.

## 워크플로우 (KPD 관리감독 파이프라인)
1. **Dex→phase 프롬프트**: Dex가 `dex_outbox`에 RELAY(→phaseN) 기록(또는 오너가
   KPD에 직접 전달) → KPD가 해당 phase 세션에 `send_message`로 전달.
2. **phase 완료 → KPD 자체검증**: phase 세션이 KPD에 `send_message` 회신(또는 KPD가
   origin/phaseN 커밋 감지) → KPD가 diff 코드 정독(정확성·스코프·회귀·테스트 품질)
   + 자동화 테스트 커버 확인. 필요 시 자동화 테스트 케이스 추가/보강.
   - 자동검증 커버된 부분 → `kpd_action_item.md`에 표시.
   - **대표님 테스트/결정 필요 부분 → `owner_action_items.md`에 상세 항목.**
   - 자체검증 FAIL → phase 세션에 수정 RELAY. PASS → 3.
3. **Dex iPad 검증 요청**: KPD가 `kpd_outbox`에 VERIFY_REQ(브랜치·커밋·자체검증
   결과·체크리스트) 기록 → Dex가 빌드·실기기 검증 → `dex_outbox`에 VERIFY_RESULT.
4. **머지 게이트(4중, 순차)**: phaseN→main 머지는 아래가 **모두** 충족될 때만:
   ① KPD 자체검증 PASS ② Dex VERIFY_RESULT=PASS ③ **해당 phase 대표님 항목 0
   (owner_action_items에 미해결 ⬜ 없음)** ④ 앞 순번(phase<N) 전부 머지 완료.
   - 충족 → **KPD가 직접 phaseN→main 머지**(v2: KPD가 머지·검사 소유). Dex는 머지하지
     않음. 브랜치 삭제는 **오너 명시 지시가 있을 때만**(자동 가드가 무단 삭제를 차단).
   - ⛔ **대표님 확인 항목 미해결 시 절대 머지 금지**(오너 하드 규칙 2026-07-16).
   - Dex FAIL → phase 세션에 수정 RELAY.
5. **머지 조율**: main은 Dex도 push하므로 머지 직전 fetch로 최신 반영, 충돌 시 핸드오프.
6. **자동화 테스트 확장**: 페이즈 마무리에 필요하면 KPD가 자동화 테스트 케이스 추가
   → `kpd_outbox`에 TEST_CHANGE(파일·의도) → Dex 반영·실행.

## 순차 검증·머지 (오너 확정 2026-07-16)
- **검증·머지는 페이즈 순번대로**: phase1 완벽검증 PASS → (KPD MERGE_READY →)
  Dex가 main 머지 → phase2 검증 → … → phase8. 여러 phase 구현이 병렬로 끝나도
  verify→merge는 phase1→…→8 순서를 지킨다.
- 각 phaseN은 **검증 시점에 "직전 phase까지 머지된 최신 main"으로 rebase**(누적
  반영). KPD는 phase(N-1) 머지 완료 후에만 phaseN VERIFY_REQ를 발행한다.

## 현재 상태 (2026-07-16 11:15Z)
- **main = `70b65da35`** = phase1 + phase2(키보드 fix) + 자막러닝 disable + durable
  exit-save + **광고 전면삭제(phase15)** + `retry()` 기본값 fix.
- phase1 CLOSED(기기검증 PASS·머지·브랜치삭제). phase2 머지 완료(물리 키보드 게이트 OPEN).
  phase15 머지 완료(Dex 통합 기기검증 대기, 브랜치는 오너 지시 대기).
- **Dex 대기 작업**: `70b65da35` 동기화 → ①컴파일 ②부팅 검은화면 ③광고부재 ④유료 전기능
  언락 ⑤exit-save durability ⑥자막러닝 미노출 ⑦phase2 회귀 → 키보드 게이트 판단(ⓐ앱
  버그/ⓑ테스트오류) → 세그먼트 깜빡임 재현+신규 로그 → perf 브랜치 A/B.
- phase3~8: 오너 보류.
