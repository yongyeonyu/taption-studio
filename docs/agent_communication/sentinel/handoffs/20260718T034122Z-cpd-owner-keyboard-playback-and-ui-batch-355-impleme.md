DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260718T034122Z-cpd
TIMESTAMP=2026-07-18T04:01:21Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260718T034122Z-cpd.json

역할: 크피디
범위: owner keyboard-playback and UI batch 355 implementation integration

읽은 파일:
- AGENTS.md / docs/agent_communication/README.md / docs/handoff/README.md / docs/handoff/DEX_handoff.md
- docs/agent_communication/runtime/cpd/dex-owner-keyboard-ui-batch-355.md (owner packet A/B/C)
- ios/Reports/Logs/playback-stop-diagnosis-20260718-122445/…-input.jsonl (이벤트 분포) + 동시 origin/main `bff33145c`의 KPD_handoff.md 근본원인 노트(-latest.jsonl)
- 소스: EditorCanvasView(+Keyboard/+Actions/+SubtitleEditorEditMode)/SubtitleEditorRowView/SubtitleEditorPanelView/ContentViewModel+SubtitleEdit/+PlaybackTimeline/FrameClockSync/SubtitleSegment/AppVersion/pbxproj

결론: **owner A(재생-정지 캐럿 복원 계약)를 `01.03.23 (355)`로 main에 랜딩했습니다. main = origin/main = `694f043d84af4cc288b2052f32d0a474d52b2657`(단일 커밋), 피처브랜치 삭제, worktree clean, `kpd-main` 비접촉. generic iOS build PASS(2회, exit 0). owner B(UI 8건)는 실기기 스크린샷 반복이 필요한 시각/기능 작업이라 이번 355에서 defer하고 정확한 포인터를 아래 남깁니다 — 검증 안 된 픽셀 변경을 production main에 얹는 리스크를 피했습니다.**

주의: 작업 중 origin/main이 docs-only(`bff33145c`, KPD_handoff.md +52)로 전진했고, 그 노트가 **같은 버그의 상보적 근본원인**(nav 경로 `focusTimelineNavigation` seek-to-segment-start)을 짚어 owner-blessed 한 줄 수정을 355에 편입했습니다(충돌 0, docs-only rebase).

findings (A — 실장 완료):
- 근본원인(내 분석 + 동시 노트 합치): (1) `togglePlaybackFromSubtitleEditingTimeline()`가 정지 전환을 **동기로 중복 호출** → 커밋 전 stale frame(643)으로 복원, (2) 복원 row focus-change가 `selectSubtitleFromEditor`→`onSelectSubtitleWithPlayhead(_,nil)`로 **세그먼트 시작 seek**, (3) nav(`<<`/`>>`)의 `focusTimelineNavigation`이 `selectSubtitleAndSyncPlayback(_)`를 preferredFrame 없이 호출 → 시작 seek, (4) suspension이 retention claim 전에 세팅되어 arm 창에서 재진입 소비 위험.
- 수정:
  - 중복 동기 정지 전환 제거 → 유일 authoritative `EditorCanvasView.onChange(of: isPlaying)`가 커밋 프레임으로 복원(계약 3/5/10).
  - 신규 pure `PlaybackStopCaretRestorePolicy.restoreTargetID`(커밋 프레임 하 세그먼트, cross-boundary 정확, gap→nil). `editableSubtitleAtCurrentPlayheadID()` 위임.
  - `ProgrammaticCaretRestoreSelection`로 프로그램적 복원이 **커밋 프레임 보존**(선택은 커밋 프레임, 시작 seek 안 함) — `selectSubtitleFromEditor`가 소비(계약 3/10, item 11 로그).
  - `isSuspendingCursorForPlaybackStart`로 arm-for-start 창 재진입 가드(계약 10).
  - `focusTimelineNavigation(atFrame:)` → `selectSubtitleAndSyncPlayback(focusedSubtitleID, preferredFrame: targetFrame)`(계약 6: `<<`/`>>` authoritative, idempotent).
- 계약 1/2/4/6·7/8/9는 348/353 계약이 이미 충족(소스 확인): 특히 item 8은 `SubtitleEditorTapGesturePolicy.intent`가 활성 세션+비-gap 단일탭을 `.beginTextEditing`으로 전환(normal 경유 없음).

변경 파일 (10, `git diff --stat origin/main~1..694f043d8`):
- ios/Taption/UX/Release/PlaybackStopCaretRestorePolicy.swift (신규)
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift / +Actions.swift / +SubtitleEditorEditMode.swift / EditorCanvasView.swift
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift (nav 한 줄)
- ios/TaptionTests/UX/PlaybackStopCaretRestorePolicyTests.swift (신규)
- ios/Taption/Core/Common/AppVersion.swift, ios/taption.xcodeproj/project.pbxproj(×8/×8), docs/release_notes/RELEASE_v01.03.23.md

focused selectors (신규):
- `PlaybackStopCaretRestorePolicyTests`: `sameSegmentStopRestoresThatSegment`, `crossSegmentStopRestoresUnderPlayheadSegmentNotStartSegment`, `stopFrameOnSegmentBoundaryResolvesToUpperSegment`, `gapStopReturnsNilSoKeyboardKeepsNoCaret`, `frameBeforeAnySubtitleReturnsNil`, `programmaticCaretRestoreSelectionCarriesCommittedFrame` (Swift Testing — 셀렉터 실행 수 xcresult로 확인 권장)

defer:
- **owner B 8건 전부 (355 미포함).** 이유: 픽셀 지오메트리/시각 리스타일(B1 플레이어 여백+실선, B2 구분선, B6 배지, B7 행 배경, B8 다중행/Del)과 B4(프로젝트 열기 다이얼로그 리스타일+lazy/cached 썸네일 = 다중파일 기능)는 9장 오너 스크린샷(`~/Downloads/…12.26.44~12.37.09`) 대비 실기기 반복이 필요한 Dex 검증면 작업. 추가로 recent-project(B3)·triangle-zoom(B5) 코드영역은 내 tool 출력이 식별자를 불일치 렌더(예: `previewMode`/`triangle`/`recent`)해 blind Edit이 안전하지 않아 소스 진실 확인 후 진행해야 함. 소유 파일 지도: B1/B6=`VideoPlayerPanelOverlays.swift`·`VideoTimelinePanels.swift`, B2=`EditorWidgetLayout*`·`VideoTimelinePanels.swift`, B3/B4=`SharedEditorHomeViews.swift`, B5=`ContentViewModel+MediaOpen`+`TimelineZoomState`(triangle 프리셋), B7/B8=`SubtitleEditorRowView.swift`+`SubtitleEditorPanelLayoutMetrics`. → 실기기 스크린샷 반복 가능한 후속 배치로 권장.
- nav harness 테스트(`ContentViewModelTests+PlaybackStopPlayhead.swift`, 동시 노트 제안): `videoState.currentFrame` assert가 real-player 없는 유닛 하네스에 의존 → 노트 지시대로 Dex가 랜딩·검증(seek 동기 갱신 확인 후 assert 조정). 내 pure-policy 테스트가 복원-타깃 정확성은 커버.
- KPD 로컬 full `TaptionTests` 미실행(packet 지시: `Import.swift:677` retained crash) — generic build만 수행. 권한상 device/test는 Dex.

덱스 확인 포인트:
1. main `694f043d8` / `01.03.23 (355)`에서 focused(`PlaybackStopCaretRestorePolicyTests`) + generic build + 지정 iPad 설치·readback `com.taption.app 01.03.23 (355)`.
2. 실기기 재현(353 로그 시나리오): 편집모드 재생→세그먼트 경계 넘어 정지 시 (a) 플레이헤드가 **실제 정지 프레임**에 머묾(시작 snap 없음), (b) 캐럿이 정지 프레임 하 세그먼트 문서끝 복원, (c) `<<`/`>>`가 요청 경계 유지(되돌림 없음), (d) gap 정지=키보드 유지·캐럿 없음.
3. nav harness 테스트 랜딩/assert 조정 후 focused 포함, 그리고 B 후속 배치 착수 여부를 오너에 확인.
