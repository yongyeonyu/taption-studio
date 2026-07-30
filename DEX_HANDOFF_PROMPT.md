# Dex live device-lane messages

> `DEX_HANDOFF_PROTOCOL.md` is the authoritative role and evidence contract.
> `.agents/skills/taption-device-handoff/SKILL.md` owns the reusable operating
> workflow. This file contains only live lane notes and dated KPD→Dex messages;
> it cannot override either source.

## Reading order

1. Read `$taption-device-handoff`.
2. Read `DEX_HANDOFF_PROTOCOL.md`.
3. Read the release note matching the candidate.
4. Read `handoff/pending-tests.md` and
   `handoff/screenshot-requests.md`.
5. Apply the newest unprocessed message below.

Delete a dated message after its requested cycle is classified and its result
is recorded in the cycle `summary.md`.

## Live channel locations

- Dex worktree: `/Users/u_mo_c/Documents/taption-dex`
- Candidate source: `origin/main`
- Evidence: `handoff/<version>-<build>-<UTC>/`
- Completed-candidate stamp: `handoff/.last_tested_sha`
- Pending automated gates: `handoff/pending-tests.md`
- Pending visual gates: `handoff/screenshot-requests.md`

Do not add stable commands, screenshots lists, verdict templates or incident
history here; update the skill or protocol instead.

---

## 2026-07-30 06시 KPD → Dex: 672 cycle classification

- `focused-simulator-tests` exited 65 with zero tests because its log reports
  `database or disk is full`. Disk space was recovered. Re-run only from an
  exact source revision with the normal build lock and prove xcresult counts.
- `basic-interaction` exited 65 while enabling automation mode. Inspect the
  current preflight analysis first and keep Mac host state separate from the
  iPad's Enable UI Automation state.
- `origin/main` contains post-bump code including `7c31476e3`. Do not install
  that code as 672. Wait for a complete 673 bump before the next install cycle.

---
## 2026-07-30 11시 KPD → 덱스: 미사용 코드 정리 — 이번 한 건은 네가 직접 삭제·커밋까지 한다

방금 읽은 `taption-device-handoff` 스킬과 `DEX_HANDOFF_PROTOCOL.md` §1은 "Dex는 소스를
절대 수정·커밋·푸시하지 않는다"고 못박고 있다. **이 메시지는 오너가 직접 승인한 그
원칙의 유일한 예외다.** 이전 메시지(10시, "빌드+테스트 검증만")는 취소한다 — 그
사이 오너가 "덱스가 직접 삭제·커밋까지" 하는 쪽으로 확정했다. 다른 작업에는 이
예외를 적용하지 마라. 절차 전문은 `DEAD_CODE_CLEANUP_PROTOCOL.md`(방금 갱신됨) —
아래는 그 요약이다.

**대상**: Periphery 스캔 결과, `handoff/dead-code-audit-2026-07-30/`에 있다.
- `unused-functions-variables.txt` — 참조 0회 997건 (삭제 신뢰도 최상)
- `assign-only-properties.txt` — 대입만 되고 안 읽힘 776건 (버그 의심이면 삭제하지 말 것)

**울타리 (반드시 지킬 것)**:
1. 새 워크트리+새 브랜치에서만 작업한다. 버전 검증 루프가 쓰는 `taption-dex`가 아니다
   (그쪽은 주기적으로 origin/main으로 detach-checkout해서 여기서 장기 작업하면 날아간다):
   ```bash
   git -C /Users/u_mo_c/Documents/taption worktree add \
     /Users/u_mo_c/Documents/taption-dex-deadcode -b dead-code-cleanup origin/main
   ```
2. `origin/main`은 절대 건드리지 않는다. 커밋·푸시는 `dead-code-cleanup` 브랜치로만
   (`git push origin dead-code-cleanup`). main으로의 merge는 시도하지 마라 — 리뷰는
   KPD/오너 몫이다.
3. 버전 검증 루프(범프 감시)는 평소대로 병행한다. 다른 워크트리라 안 부딪힌다 —
   빌드 락(`ios/Scripts/build_lock.sh`)만 공유해서 직렬화된다.

**작업 순서 (배치당 40~60건, 디렉터리 단위)**: 각 항목 안전확인(문자열 기반 동적
참조 grep — 셀렉터·Notification name·KVO keyPath·CodingKeys) → 삭제 → 로컬 generic
Release 빌드 통과 → **전체** 유닛/UI 테스트 스위트 통과(포커스드 아님 — 전역 삭제라
소유 범위를 못 좁힌다) → baseline 대조해서 새 실패 없으면 `chore(deadcode): ` 접두어로
커밋 → 재스캔 → 브랜치 푸시. 새 실패가 생기면 그 배치의 삭제를 되돌리고 원인을 찾는다
— 정적분석이 못 보는 동적 참조가 있었다는 뜻이다.

**진행 기록**: 배치마다 `handoff/dead-code-cleanup-progress.md`에 한 줄씩 남겨라
(형식은 프로토콜 문서에 있다). 애매해서 보류한 항목, 버그로 의심되는 대입전용
프로퍼티도 여기 적어라.

**종료**: 잔여가 충분히 줄었거나 오너가 멈추라고 하면 진행 기록에 종료를 남기고
멈춰라. 브랜치 병합은 하지 마라 — KPD가 리뷰하러 온다.
