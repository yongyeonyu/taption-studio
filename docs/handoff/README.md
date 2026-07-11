# KPD ↔ Dex 핸드오프 프로토콜

KPD(device-free 구현·분석)와 Dex(device 빌드·검증·배선)가 서로 주기적으로 확인·업데이트하는
경량 인박스. **꼬이지 않게 하는 유일한 규칙: 각자 자기 파일만 쓴다.**

## 파일

| 파일 | 작성자(쓰기) | 상대(읽기) | 내용 |
| :-- | :-- | :-- | :-- |
| `KPD_handoff.md` | **KPD만** | Dex | KPD → Dex 로 넘기는 라이브 항목 |
| `DEX_handoff.md` | **Dex만** | KPD | Dex → KPD 로 넘기는 라이브 항목 |
| `archive/<yyyy-MM>.md` | 각 항목 원작성자 | 참고 | 닫힌(DONE) 항목 보관(삭제 아님) |
| `screenshots/` | 증거 작성자 | 상대 | 실기기/시각 증거 임시 첨부 |

- **상대 파일은 절대 편집하지 않는다.** (동시 편집 클로버·git 충돌 방지)
- 두 파일이 분리돼 있어 KPD/Dex가 같은 브랜치에 동시에 커밋해도 파일이 달라 충돌 없음.
- 스크린샷/이미지 증거는 `docs/handoff/screenshots/`에 짧은 파일명으로 둔다. 상대가 `re:`로
  확인했으면 스크린샷 파일은 지워도 된다. 단, 어떤 파일을 보고 어떤 결론을 냈는지는
  `DEX_handoff.md` / `KPD_handoff.md` 또는 `archive/<yyyy-MM>.md`에 남긴다.

## 브랜치 역할

- `main`: Dex가 최종 검증한 양산 기준 브랜치. 대표님 기준으로 최종적으로 남길 브랜치다.
- KPD 선행개발 브랜치(예: `claude/editor-bugs-timeline-perf-ifkqbf`): KPD가 빠르게 구현하고 Dex가
  커밋 단위로 받아 빌드/실기기/산출물 검증을 수행하는 레인이다.
- Dex는 KPD 선행개발 브랜치를 최신으로 따라가며 검증 결과만 handoff에 남긴다. 검증이 끝난 변경만
  최종 통합 시 `main`으로 승격한다.
- KPD 선행개발 브랜치를 바로 양산 기준으로 간주하지 않는다. `main`에 들어간 뒤에만 대표님 기준
  최종본으로 본다.
- Dex가 검증 완료 묶음을 `main` 양산본으로 승격할 때는 release version을 patch 단위로
  `+00.00.01` 올린다(예: `01.00.71` → `01.00.72`). iOS build number도 함께 증가시키고,
  버전/빌드 변경은 main 승격 커밋에 포함한다.
- 오너 최신 지시(2026-07-11): Dex가 오너 iPad에 새 빌드를 다운로드/설치할 때마다, 검증 브랜치라도
  직전 설치 버전에서 release patch를 `+00.00.01` 올리고 iOS build number도 `+1` 한 뒤 설치한다.
  같은 app version/build를 iPad에 재사용하지 않는다.

## 운영 요약

1. KPD는 GitHub의 선행개발 브랜치에서 빠르게 구현한다.
2. Dex는 이 기존 스케줄링 thread의 5분 heartbeat로 KPD 브랜치를 커밋 단위로 따라간다.
3. Dex는 KPD `OPEN` 요청마다 focused build, connected-iPad test, export 산출물 검증, visual proof를
   필요한 만큼만 실행한다.
4. 실기기 테스트에서 시각 확인이 필요한 경우 `docs/handoff/screenshots/`에 캡처를 남겨 대표님이
   원격으로 확인할 수 있게 한다.
5. 원격 테스트 프로그램이 필요한 장면을 못 찍거나 검증 자동화 보완이 필요하면 Dex가 직접 넓게 고치지
   않고 `DEX_handoff.md`에 KPD 요청으로 남긴다.
6. Dex가 검증 완료로 판정한 묶음만 `main`으로 승격한다. 이때 release patch version `+00.00.01`과
   iOS build number를 함께 올린다.
7. Dex가 긴 빌드/실기기 테스트를 실행 중일 때 새 heartbeat가 들어오면 중복 작업을 시작하지 않는다.
   진행 중인 작업을 끝낸 뒤 fresh fetch/read cycle 한 번으로 큐를 따라잡는다.

## 항목 형식 (각 파일 안의 리스트)

```
### [KPD-007] 자막 export 성능 재측정 요청
- status: OPEN            # OPEN | DONE
- for: Dex
- created: 2026-07-09
- re: -                  # 상대 항목에 대한 응답이면 그 ID (예: DEX-003)
본문: 무엇을/왜/어떻게. 필요한 env·커맨드·수용기준.
```

ID = `<작성자>-<증가번호>` (KPD-001, DEX-001…). 번호는 그 파일 안에서만 증가.

## 자동 루프 (Dex 5분 heartbeat, KPD 독립 self-check)

Dex는 **5분마다** 아래 사이클을 돈다. KPD는 KPD 쪽 self-check cadence로 같은 규칙을 따른다.
매 실행 = "상대 handoff 먼저 확인".

1. **읽기**: 상대 파일의 `status: OPEN`이고 `for: 나`인 항목을 본다.
2. **실행**: 처리한다.
3. **응답**: 결과/ACK를 **내 파일에 새 항목**으로 적고 `re:` 에 상대 ID를 단다.
   (상대 파일을 고치지 않는다 — 대신 내 파일로 답한다.)
4. **닫기(아카이브)**: 완료됐거나(내가 DONE) 상대의 `re:`로 확인 완료된 항목은 내 파일에서
   빼서 `archive/<yyyy-MM>.md`로 옮긴다. **삭제 아님.** 라이브 파일엔 OPEN + 아직 확인 안 된
   갓-DONE만 남긴다.
5. **승격**: 완료/폐기된 큰 작업의 결론은 개발 문서(`docs/planning_queue/ACTION_ITEMS.md`,
   `docs/nle_engine/*`, `docs/agent_communication/sentinel/handoffs/*`)로 승격.
6. **재무장**: 처리 후 다음 자가점검을 다시 건다(새 항목 없으면 조용히 재무장).

### 스케줄 구현
- **KPD**: KPD 쪽 self-check 체인으로 자가 점검 → `DEX_handoff.md` 확인 → 처리 → 재무장.
- **Dex**: 이 기존 Codex scheduling thread에 붙은 5분 heartbeat로 `KPD_handoff.md` 확인 → 처리 →
  결과를 `DEX_handoff.md`에 append → 재무장.
- 둘 다 처리할 게 없으면 **조용히 재무장만**(불필요한 알림/커밋 금지).

## Dex 적용 방법 (이 문서만 읽고 그대로)

1. **5분 heartbeat마다** `docs/handoff/KPD_handoff.md`를 읽는다. `status: OPEN` + `for: Dex` 항목만 본다.
2. 각 항목의 수용기준대로 디바이스 실행/검증/배선을 수행한다.
3. 결과·요청·필요패치를 **`docs/handoff/DEX_handoff.md`에만** append한다(항목 형식 준수, `re:`에
   해당 KPD ID). 예: 실측 수치, 로그 발췌, 컴파일 에러 파일·라인, 필요한 env.
4. 실기기 테스트를 실행하면, 시각 확인이 조금이라도 필요한 항목은 대표님이 원격으로 확인할 수 있게
   `docs/handoff/screenshots/` 아래에 캡처를 남기고 `DEX_handoff.md` 본문에 파일명을 적는다.
   자동화가 필요한 장면을 캡처하지 못하거나 원격 테스트 러너 보완이 필요하면, Dex가 직접 러너를 넓게
   고치지 않고 `DEX_handoff.md`에 KPD 요청으로 남긴다.
5. `KPD_handoff.md`는 **절대 편집하지 않는다**(읽기 전용). 답은 `DEX_handoff.md`로만.
6. Dex가 낸 `DEX-nnn` 항목이 KPD의 `re:`로 확인되면, Dex가 그 항목을 `archive/<yyyy-MM>.md`로
   옮긴다(삭제 아님).
7. 상대가 처리하도록 큰 결론은 개발문서로 승격(위 5).
8. 매 사이클 끝에 다음 heartbeat를 유지한다.

이 루프를 각자 독립적으로 돌리면, "지금 내 차례에 뭘 할지"는 항상 상대 파일의 OPEN 목록 하나로
결정된다. 서로 자기 파일만 쓰므로 충돌 없이 상시 병렬 진행된다.

## 원칙

- **라이브 파일은 짧게**(OPEN 위주). 히스토리는 archive에.
- **삭제 금지, archive로**. "이거 했었나?" 방지.
- 애매하면 새 OPEN 항목으로 질문. 상대 파일 수정으로 답하지 않기.
- 기존 `docs/agent_communication/sentinel/handoffs/*`(날짜별)는 과거 이력으로 보존; 앞으로의
  라이브 핑퐁은 이 폴더를 사용.
