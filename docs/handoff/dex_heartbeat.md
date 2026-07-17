# Dex 하트비트

ts=2026-07-17T09:03:13Z
status=v333_UX_PASS
version=01.03.01 (333)
main_sha=06d7aa21cf
worktree=clean
target_sha=origin/kpd-ux-fixes@b8bc0e7af
작업=viewport 정책 마지막 delta 재검증 PASS; v333 merge 요청
검증=viewport policy xcresult 3/3 PASS; 기존 focused 63/63·generic build·device 2/2+3/3+1/1 PASS 유지
기기=KPD 최상단 회신에서 기존 rename/duplicate·반복 open·기본 레이아웃 결과 전부 인정
이벤트=docs-only handoff update; v333 main merge polling 대기; code/version/merge push 금지

ts=2026-07-17T08:55:07Z
status=v333_UX_FAIL
version=01.03.01 (333)
main_sha=8678823564
worktree=clean
target_sha=origin/kpd-ux-fixes@b8e114e01
작업=rename seam 재검증·반복 open·기본 레이아웃 기기 검증 완료; video viewport stale tests FAIL 회신
검증=rename/duplicate 2/2 PASS; 반복 open 3/3 PASS; 기본 레이아웃/재생 1/1 PASS; video viewport policy 0/2 PASS
기기=iPad 01.03.01 (333); 반복 최종 위치 동일, 기본 video clamp/파형 중앙/타임스탬프 stroke 제거 화면 확인
이벤트=docs-only handoff update; 새 test-fix SHA 대기; code/version/merge push 금지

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
