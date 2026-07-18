DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260718T055033Z-cpd
TIMESTAMP=2026-07-18T05:50:33Z

역할: 크피디
범위: ui356 remaining owner UI (B1/B2) + edit-mode layout completion (C) and XCUI fast-follow to 357

읽은 파일:
- AGENTS.md / docs/agent_communication/README.md / docs/handoff/README.md / docs/handoff/DEX_handoff.md
- docs/agent_communication/runtime/cpd/dex-owner-ui356-fast-follow-357.md (owner B1/B2/C/XCUI packet)
- ios/Reports/TestResults/owner-ui356-sim-xcui-visual-20260718T045752Z-attachments/*.png (project-open / project-browser 캡처)
- owner 파일: EditorFrameLayout(+LandscapeEditing) / EditorCanvasView(+Widgets, +LandscapeEditingFrames) /
  VideoPlayerPanelView(+Overlays) / VideoTimelinePanels / WaveformPanelView / EditorWidgetLayout(+PadLandscape) /
  EditorWidgetLayoutHandleView / EditorChromePalette / TrackpadSpecialTouchAreaView / SharedEditorBottomMenuViews /
  TaptionUITests.swift + 인접 focused tests

결론: **오너 지시대로 B1/B2를 device-blocked로 재defer하지 않고, 356 캡처/소스로 draw site와 실제 frame relation을
확정해 B1·B2·C·XCUI 4건을 단일 피처브랜치에서 구현·통합했습니다. main = origin/main = 통합 후 SHA, 버전
`01.03.24 (356)` → `01.03.25 (357)`. generic/simulator build-for-testing PASS(exit 0, app+두 테스트 타깃 컴파일),
validate_version PASS(01.03.25), `git diff --check` clean, 변경 focused 스위트 전건 PASS(유일 사전존재 FAIL 1건은
아래 명시), 피처브랜치 삭제, worktree clean, `kpd-main` 비접촉.**

findings:
- **C (edit-mode video bottom = REAL waveform bottom):** 356의 `landscapeEditingSegmentStripTopY`(flat 61% =
  80−0.38·50)는 자식 timelineStack의 실제 렌더 waveform 높이 `min(max(54, h·0.38), h−72)`(54pt 바닥/72pt
  글로벌세그먼트 바닥 clamp)를 무시. 이제 `EditorFrameLayout.landscapeEditingWaveformHeight(forTimelineStackHeight:)`가
  단일 캐노니컬 소스이고, `landscapeEditing(...)`가 `make` 후 video/zoom/special 슬롯을
  `timelineStack.minY + waveformHeight(stackHeight)` 픽셀 라인에 정확히 재앵커. video top·X·중앙 8버튼
  transport·no-overlap 불변. edit-mode 뷰(EditorCanvasView+LandscapeEditingFrames)는 캐노니컬 함수로 위임.
- **B1 (좌측 blank band 무크롭 제거):** `VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect`가 로드된
  `sourceSize` 종횡비로 컨테이너를 산정(우측정렬, widget 초과 시 letterbox·무크롭; 미로드/0/비유한은 16:9 폴백).
  `makePadLandscapeLayout` 기본 비디오폭 = `displayHeight × resolvedPadLandscapeVideoAspectRatio`로 기본 split이
  프레임을 hug → 밴드 제거. `specs`/`padLandscapeLayout`에 `sourceAspectRatio` 배선, EditorCanvasView
  `loadedVideoSourceAspectRatio`에서 전달. overlay/Canvas·Adjust/리사이즈 핸들/hit target 불변.
  Canvas 바 위 stray 세로선 = `EditorPanelBoundaryLayer` 중앙 divider가 `topReservedHeight`부터 topHeight
  전체를 그리며 헤더밴드로 뻗던 것 → 이제 `topReservedHeight + topMenuBarHeight`부터 시작해 헤더 구간 제거,
  load-bearing 인터랙티브 split/scroll rail(EditorLayoutSplitHandleLayer)은 비접촉.
- **B2 (캐노니컬 수평 divider 2건):**
  - (2a) 자막에디터/타임라인 상단 경계선: `WaveformPanelView`가 2pt divider에 1px만 예약해 stack 1px 오버플로우
    (오프셋 이중선) → `interWidgetDividerThickness` 전량 예약으로 정확 경계.
  - (2b) waveform·글로벌세그먼트/터치서피스 경계선: 기존 `touchWidgetBorder`(white 0.12)@1pt → 공유 경계에
    캐노니컬 `palette.divider`(white 0.14)@`interWidgetDividerThickness` 라인을 서피스 아웃라인 상단 위에
    덧그림(오프셋 이중선 없음). 삭제금지 `panelBackground` 마스크 보존.
- **XCUI (item 4):** edit-mode special widget는 backspace/space/cursor_left/cursor_right만 소유(next 은퇴,
  네비게이션=메인 transport). `testLandscapeTimelineEditInteractionSmoke...`를 `button.video.nextCut`(0.13s
  boundary-jump throttle 초과 페이싱)로 갱신 + special-next 부재 assert, keyboard/cursor/diamond 커버리지 유지.
  신규 `testLandscapeEditModeScrollVirtualizesFocusedRowThenRowTapTransfersKeepingKeyboard`: 포커스 행
  가상화까지 스크롤→편집모드·키보드 유지(no hide/recreate)→다른 가시 행 탭→키보드 유지한 채 편집 이전(A7 계약).
- **stale pin 정정:** `uiBatch3OwnerChromeMetricsStayPinned`의 배지 프레임 assert(`.frame(width: compact ? 82 : 98,
  height: 30`)는 356 B6a(배지=텍스트 hug `.fixedSize()`)로 이미 소스와 불일치(356 main 사전존재 FAIL).
  현행 계약(고정프레임 부재 + `label.video.position`)으로 갱신.

자동검증 (KPD 로컬):
- `bash Scripts/validate_version.sh` → `Version OK: 01.03.25`. `git diff --check` clean.
- simulator `build-for-testing` (iPad Pro 11-inch (M5)) → EXIT 0 (app + TaptionTests + TaptionUITests 컴파일 PASS).
- focused 재검증(직렬, `-parallel-testing-enabled NO`): `EditorFrameLayoutTests`, `VideoPlayerPanelViewportPolicyTests`,
  `EditorWidgetLayoutTests`, `NLEClipStripTimelineLayoutTests` — 신규/변경 케이스 전건 PASS(부동소수 exact-eq는
  tolerance로 교정). 유일 FAIL = `subtitleEditorFollowsActiveSubtitleDuringPlaybackWithoutPublishingSelection()`,
  이는 344/356 핸드오프에 기록된 origin/main 사전존재 playback-centering 소스핀 불일치로 이번 변경과 무관.

defer / device-only gates (Dex):
- 실기기 오너 관찰: 비-16:9 소스에서 좌측 band 소실·무크롭(B1), 두 수평 divider가 캐노니컬 단일선(B2),
  edit-mode 비디오 하단이 waveform 하단에 정확 일치(C).
- 물리 XCUI: 갱신·신규 landscape edit-mode 테스트 실행(356 물리 XCUI는 `Timed out while enabling automation
  mode`로 제품 미진입 = 인프라 이슈).
- 로컬 full `TaptionTests` 미실행(`Import.swift:677` crash) — 요청대로 focused만 추가/갱신.

덱스 확인 포인트:
1. 통합 main SHA / `01.03.25 (357)`에서 focused(`EditorFrameLayoutTests`, `VideoPlayerPanelViewportPolicyTests`,
   `EditorWidgetLayoutTests`, `NLEClipStripTimelineLayoutTests`) + generic/device build + iPad 설치·readback
   `com.taption.app 01.03.25 (357)`.
2. physical XCUI: `testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext`(갱신) +
   `testLandscapeEditModeScrollVirtualizesFocusedRowThenRowTapTransfersKeepingKeyboard`(신규).
3. 오너 시각: B1 좌측 band/무크롭, B2 divider 단일 캐노니컬선, C edit-mode 비디오 하단=waveform 하단.
