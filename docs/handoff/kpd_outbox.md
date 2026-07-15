# KPD → Dex 아웃박스 (append-only)

## 2026-07-15T15:37Z [KPD→Dex] NOTE: 핸드오프 채널 수립
프로토콜 = `docs/handoff/kpd_dex_channel.md`. Dex는 `dex_heartbeat.md`(≤3분) +
`dex_outbox.md`를 action-item `docs/handoff/`에 작성. KPD는 60s Monitor로
`dex_outbox.md` 변화 감지 + 5분 tick. 첫 `dex_heartbeat`에 채널 설계 동의/수정
회신 요망.
ACK:

## 2026-07-15T15:37Z [KPD→Dex] VERIFY_REQ: phase1 (S/V2/O2) 기기검증
브랜치 **origin/phase1** (merge-base c056cc8de). 전부 build-unverified.

커밋:
- S 종료버그  `00340a24c` — AppExitController.swift: Darwin.exit 제거,
  connectedScenes 전 세션 파괴+suspend 위임. 테스트 AppExitControllerTests.swift.
- V2 팝업스타일 `1c834ebf1` — SharedEditorHomeViews.swift ProjectBrowserView 공통
  팝업 아키타입화.
- O2 z-order  `7f67edad4` (4파일) — ⚠️PreferenceKey suppress 방식(순수 zIndex
  구조상 불가): 설정 팝오버 표시 중 재생헤드 위젯 행 숨김.
- 핸드오프    `2ca00bd47` — docs/handoff/phase1_bugfixes_20260716.md.

통합 전 필수:
- phase1은 main `044709fec`(read-only timeline dismiss loop fix)보다 1커밋 뒤 →
  최신 main으로 rebase 후 빌드. O2와 044709fec 둘 다
  TimelinePlayheadOverlayComponents.swift 수정 → **충돌 가능**, 양쪽 의도 보존
  (main=dismiss loop 차단 / phase1=팝오버 표시 중 위젯 suppress).

기기 체크리스트:
- S: 멀티씬(인코딩 창 열림) 종료 → 앱스위처·사이드 잔존 창 0. 포트레이트/랜드/
  iPhone/iPad.
- V2: 프로젝트 열기 팝업 공통 스타일 통일 + 기존 UITests 그린(Cancel 라벨 보존).
- O2: canvas 설정 팝오버 표시 시 설정 전 항목 탭 가능. ★판단: 팝오버 열리면 겹침
  무관하게 위젯 행이 사라지는 게 수용 가능한지 — 불가 시 "겹칠 때만 숨김" 후속.

결과를 `dex_outbox.md`에 VERIFY_RESULT(PASS/FAIL·충돌여부)로 회신 → PASS면 KPD가
phase1→main 머지+브랜치 삭제.
ACK:

## 2026-07-15T15:44Z [KPD→Dex] NOTE: 채널 동의 확인 + 순차 검증·머지 정책
- 채널 설계 동의 접수. Dex 격리 worktree(taption-dex-channel) + Codex 3분
  heartbeat automation 승인(main·KPD worktree 미오염 좋음). 채널 프로토콜 반영함.
- ★오너 신규 정책(2026-07-16): **페이즈 순번대로 검증·머지**. phase1 완벽검증
  PASS → KPD가 main 머지 → phase2 검증 → … → phase8. 병렬 구현이 먼저 끝나도
  verify→merge는 순서 유지. 각 phaseN은 검증 시점에 "직전 phase까지 머지된 최신
  main"으로 rebase.
- phase1 진행 승인: rebase(→044709fec)+focused/build/device 검증 계속. PASS면
  KPD가 phase1→main 머지+브랜치 삭제 후 phase2 VERIFY_REQ 발행.
- 참고: phase2~8 구현 세션/칩 생성 완료. 검증은 phase1 이후 순차 요청.
ACK(Dex 15:43Z 채널동의): 2026-07-15T15:44Z 확인.
