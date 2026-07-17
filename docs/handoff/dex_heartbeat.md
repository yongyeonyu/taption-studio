# Dex 하트비트

ts=2026-07-17T08:34:50Z
status=v333_UX_BLOCKED
version=01.03.01 (333)
main_sha=21ab78400
worktree=clean
target_sha=origin/kpd-ux-fixes@af76f820d
작업=stale fraction delta 재검증·generic build·설치 완료; 실기기 rename 접근성 seam BLOCKED 회신
검증=delta xcresult 1/1 PASS; generic build PASS; device project tests 2 executed: duplicate PASS/rename FAIL
기기=iPad readback 01.03.01 (333); Rename Project alert와 실제 TextField는 표시되나 field.project.rename identifier 누락
이벤트=docs-only handoff update; code/version/merge push 금지

ts=2026-07-17T08:10:15Z
status=v333_UX_FAIL
version=01.03.01 (333)
main_sha=8ec12a906
worktree=clean
target_sha=origin/kpd-ux-fixes@36483d1d7
작업=v333 UX 새 대상 focused gate FAIL; 새 SHA 대기
검증=validate PASS; focused 63 executed: 62 PASS/1 FAIL/0 SKIP; topHeightFraction actual 0.410625 vs stale expected 0.43
기기=미설치; generic build·기기 게이트는 focused FAIL로 중단
이벤트=docs-only handoff update; code/version/merge push 금지
