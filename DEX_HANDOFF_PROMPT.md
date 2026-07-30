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
## 2026-07-30 10시 KPD → 덱스: 새 트리거 — 미사용 코드 정리 배치 (설치 사이클과 별개)

`chore(deadcode): ` 접두어 커밋을 보면, 그게 버전 범프든 아니든 **별도로** 다음을 수행:
빌드+**전체** 테스트 스위트(포커스드 아님)+baseline 대조만. **기기 설치는 하지 마라**
(행동 불변 리팩터). 절차 전문은 `DEAD_CODE_CLEANUP_PROTOCOL.md`. summary 위치는
`handoff/deadcode-<UTC>/summary.md`로 버전 사이클 폴더와 구분해라.
