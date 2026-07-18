DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260718T040217Z-cpd
TIMESTAMP=2026-07-18T04:46:18Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260718T040217Z-cpd.json

역할: 크피디
범위: owner UI batch B plus edit-mode layout C and keyboard-scroll device-contract fix

읽은 파일:
- AGENTS.md / docs/agent_communication/README.md / docs/handoff/README.md / docs/handoff/DEX_handoff.md
- docs/agent_communication/runtime/cpd/dex-owner-keyboard-ui-batch-355.md (owner A/B/C packet)
- ios/Reports/Logs/playback-stop-diagnosis-20260718-122445/…-input.jsonl + 오너 스크린샷 10장(12.26.44~12.37.09, 12.52.03)

결론: **오너 full-execution 지시대로 A7(디바이스 로그 증명 스크롤-가상화 실패) + B3/B4/B5/B6/B7/B8 + C1/C2/C3를 단일 피처브랜치에서 구현·통합해 `01.03.24 (356)`로 main에 push했습니다. main = origin/main = `3c6b78cd1` (product `d8de0cc11` + docs). generic iOS build PASS(exit 0), validate_version PASS(01.03.24), `git diff --check` clean, 피처브랜치 삭제, worktree clean, `kpd-main` 비접촉. B1/B2 두 건만 device-blocked로 남겼습니다 — 355의 전면 defer와 달리 8/8 B 중 6건 + A7 + C 전부 랜딩.**

findings:
- **A7 (device-proven fix):** 수동 자막리스트 스크롤 → 포커스 행 가상화 → UITextView dismantle → retention 미장착 → will-hide가 explicit hide로 오분류 → 편집모드 종료가 근본원인. 0.4s `subtitleListScrollRetentionMaximumAge` 실드 + 패널 manual-scroll 통지 + dismantle retention 브랜치 + hide-classifier 실드로 편집모드·키보드 유지(계약 7). **A8**은 소스 검증상 이미 정상(전송 경로가 normal 미경유, 기존 테스트가 락) → 코드 변경 0.
- **B3~B8:** recent=프로젝트명 basename / Projects 다이얼로그 리스타일+lazy·cached 썸네일(폴백 아이콘) / 오픈 시 triangle 줌 seed / 비디오 배지 축소+타임라인 배지 플레이헤드 우측 밀착 / 행 배경 leading edge까지 / 다중행=행높이만·Del 높이추종·1행폭 고정.
- **C1/C2/C3:** 비디오 하단=waveform-bottom 앵커(최대높이+ㄴ핸들), 컨트롤 컬럼 top 상향, 트랜스포트 8버튼 full-width. EditorFrameLayout/Playhead/Keyboard 테스트 갱신.

defer (device-blocked, 릴리즈노트에 정확 포인터):
- **B1**: 좌측 blank band = 하드코딩 16:9 스테이지 우측정렬. 무크롭 fix는 실제 source 종횡비를 layout에 배선 필요(substantial). Canvas 바 위 stray 세로선 범위도 기기 식별 필요.
- **B2**: 캐노니컬 divider 메트릭은 이미 존재하나 노랑 불일치선 draw site를 소스만으로 특정 불가 — 후보에 load-bearing `panelBackground` 마스크선(삭제금지)이 포함. 마스크 회귀 없이 겨누려면 기기 스크린샷 1장 필요.
- 로컬 full `TaptionTests` 미실행(`Import.swift:677` crash) — generic build만. device/test는 Dex.

덱스 확인 포인트:
1. main `3c6b78cd1` / `01.03.24 (356)`에서 focused(`KeyboardUserInitiatedHidePolicyTests`, `SubtitleEditorTapGesturePolicyTests`, `PlayheadVisualStateTests`, `EditorFrameLayoutTests`, `PlaybackStopCaretRestorePolicyTests`) + generic/device build + iPad 설치·readback `com.taption.app 01.03.24 (356)`.
2. 실기기 관찰: A7(편집 중 수동 스크롤에도 편집모드·키보드 유지, iOS hide 키만 종료), B3~B8 시각, C 레이아웃(12.52.03 대비).
3. B1/B2: 기기 스크린샷으로 좌측 band 종횡비/노랑 구분선 draw site 특정해 회신 → KPD fast-follow.
