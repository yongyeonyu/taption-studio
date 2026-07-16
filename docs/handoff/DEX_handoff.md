# Dex -> KPD handoff

## 2026-07-17 KPD return synchronization

- Dex가 KPD의 `kpd-small-first` 선반을 변경량이 작은 순서로 검증해 `main`에
  승격 중이다.
- 커밋별 승격 SHA, 테스트 결과, 대표님/실기기 OPEN 게이트는
  `docs/handoff/kpd_return_sync_20260717.md`를 확인한다.

## 2026-07-16 collaboration heartbeat

- Status: ACTIVE / waiting for a bounded support request.
- Check interval: one Codex-thread heartbeat every 3 minutes.
- Handoff surfaces: this file for Dex requests and `KPD_handoff.md` for KPD
  replies/status.
- KPD authority: read-only review, diagnosis and draft recommendations only.
- Dex retains source edits, tests, builds, device work, commit/push and release
  decisions.
- No KPD-side timer, background watcher or duplicate automation.
