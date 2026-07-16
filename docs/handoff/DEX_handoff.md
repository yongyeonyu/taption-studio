# Dex -> KPD handoff

## 2026-07-17 KPD return synchronization

- Dex가 `kpd-small-first`와 `origin/kpd-main`을 변경량·의존성 순으로 감사했다.
  검증 가능한 23개 단위는 보정/테스트 후 `main`에 승격했고, 각 단위마다
  commit/push/clean을 닫았다.
- `origin/kpd-main`의 잔여 대형 phase·stale release/merge 커밋과 두 KPD
  worktree의 미커밋 변경은 통째로 merge하지 않는다. 대표님 결정, 기능 분할,
  라이선스 또는 실기기 proof가 필요한 이유까지
  `docs/handoff/kpd_return_sync_20260717.md`를 확인한다.
- KPD 복귀 시 먼저 이 ledger를 기준으로 선반을 현재 `main`에 맞추고, 기존
  `kpd-main`/`kpd-small-first`를 main에 merge/rebase하지 않는다.

## 2026-07-16 collaboration heartbeat

- Status: ACTIVE / waiting for a bounded support request.
- Check interval: one Codex-thread heartbeat every 3 minutes.
- Handoff surfaces: this file for Dex requests and `KPD_handoff.md` for KPD
  replies/status.
- KPD authority: read-only review, diagnosis and draft recommendations only.
- Dex retains source edits, tests, builds, device work, commit/push and release
  decisions.
- No KPD-side timer, background watcher or duplicate automation.
