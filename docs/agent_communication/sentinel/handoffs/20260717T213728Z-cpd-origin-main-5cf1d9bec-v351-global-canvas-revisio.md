DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260717T213728Z-cpd
TIMESTAMP=2026-07-17T21:43:09Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260717T213728Z-cpd.json

Worktree clean, main in sync with origin at `25390f5af`.

DEX_REVIEW_READY
역할: 크피디
범위: origin/main v351 global-canvas revision-cache validation failure (test call-site fix-forward)

읽은 파일:
- `AGENTS.md`, `docs/handoff/DEX_handoff.md`
- `ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift` (geometry 시그니처)
- `ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift` (프로덕션 호출부)
- `ios/TaptionTests/UX/SubtitleGlobalCanvasSnapshotTests.swift` (대상 테스트)
- `docs/release_notes/RELEASE_v01.03.19.md`, `RELEASE_v01.03.20.md`

결론: **테스트 컴파일 FAIL을 main에 fix-forward했고 focused 13/13 PASS로 게이트 복구했습니다. 제품·버전 파일 비접촉이라 main은 `01.03.20 (352)` 그대로이며, push 완료(`25390f5af`)입니다.**

findings:
- 원인 확정: 351 perf 변경이 `geometry(...)`에 필수 인자 `subtitlesRevision: Int`를 추가했으나 테스트 5개 호출부(251/267/309/316/323)가 구 시그니처라 `TaptionTests` 타깃이 컴파일 실패 → xcresult 0-executed. 289/290 `\.isSelected` key-path 오류는 geometry 반환 타입 미해결의 연쇄였고, 호출부 수정만으로 소멸했습니다.
- 참고: packet의 `5cf1d9bec`(351) 이후 main이 이미 `b7dd0fbbd`(352, 01.03.20)로 전진했으나, 대상 3파일은 351↔352 tip 간 diff 0 — 컴파일 실패가 그대로 이월되어 있었습니다. 그래서 352 tip 위에서 그대로 fix-forward했습니다.
- 5개 호출부 전부 `subtitlesRevision:` 배선.
- 요청대로 revision 계약 보강:
  - `geometryCacheReusesSubtitleAndClipGeometryAcrossPlayheadFrames`: 동일 revision(4) → cache HIT (rebuild 1 / hit 1).
  - `geometryCacheRebuildsWhenSubtitleOrClipGeometryChanges`: 자막 이동 시 revision 1→2 증가로 rebuild, 이후 동일 revision + 클립 trim으로 rebuild (rebuild 3 / hit 0).
  - 신규 `geometryCacheKeysOnRevisionNotSubtitleContent`: O(1) 핫패스 불변식 락 — **stale revision + 변경된 자막 내용 = HIT(콘텐츠 재해싱 없음)**, revision 증가 시에만 rebuild.
- 검증: iPad Pro 11-inch (M5) 시뮬레이터 focused `SubtitleGlobalCanvasSnapshotTests` → xcresult **13 executed / 13 PASS / 0 FAIL**. `git diff --check` PASS, `validate_version` = 01.03.20 (비변경).
  - xcresult: `ios/Reports/TestResults/v353-global-canvas-cache-fixforward-20260718T064101.xcresult`
  - log: 동일 폴더 `.log`

defer (범위 밖 — 확장 안 함):
- **`dex/keyboard-hide-caret` 재시퀀스**: 349 무렵부터 정체된 키보드 브랜치가 있으나, main이 352로 이동했으니 오너 설치 승인 시 그 위로 재-merge + 버전 범프가 필요합니다. 이번 packet 범위(테스트 fix-forward)와 무관하여 손대지 않았습니다.
- 버전 범프 안 함: 테스트-only 변경이라 새 iPad 설치가 없어 patch/build 비접촉이 맞습니다. 별도 설치가 필요하면 오너 신호 시 범프하겠습니다.

덱스 확인 포인트:
1. main `25390f5af` 위에서 `SubtitleGlobalCanvasSnapshotTests` focused 재실행 → xcresult 실행 수 13, PASS 13 재확인 (괄호 포함 셀렉터).
2. generic iOS build PASS 재확인(제품 소스 비접촉이라 회귀 없어야 함).
3. v351 게이트가 이제 GREEN이므로 오너 승인 시 v352(01.03.20) iPad 설치 진행 여부 판단 — 이 커밋은 버전을 올리지 않았습니다.
