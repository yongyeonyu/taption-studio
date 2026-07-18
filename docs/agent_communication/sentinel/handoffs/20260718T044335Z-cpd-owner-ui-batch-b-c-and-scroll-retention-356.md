DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260718T044335Z-cpd
TIMESTAMP=2026-07-18T04:43:35Z

역할: 크피디
범위: owner UI batch B plus edit-mode layout C and keyboard-scroll device-contract fix

읽은 파일:
- AGENTS.md / docs/agent_communication/README.md / docs/handoff/README.md / docs/handoff/DEX_handoff.md
- docs/agent_communication/runtime/cpd/dex-owner-keyboard-ui-batch-355.md (owner packet A/B/C)
- docs/agent_communication/sentinel/handoffs/20260718T034122Z-cpd-…-355 (prior 355 defer notes)
- ios/Reports/Logs/playback-stop-diagnosis-20260718-122445/…-input.jsonl
- 오너 스크린샷 9장(~/Downloads/…12.26.44~12.37.09) + 12.52.03(C 레퍼런스)
- 소스: EditorTextInputNavigationController / KeyboardNavigationOverlayPolicy / SubtitleEditorPanelView·RowView·RowComponents / EditorCanvasView(+Keyboard/+Widgets) / VideoPlayerPanelView·Overlays / TimelinePlayheadView / TimelineZoomState / EditorFrameLayout+LandscapeEditing / SharedEditorHomeViews / ContentViewModel(+FCPXMLSave/+ProjectImports)

결론: **오너 full-execution 지시대로 A7(디바이스 로그 증명 스크롤-가상화 실패) + B3/B4/B5/B6/B7/B8 + C1/C2/C3를 단일 피처브랜치에서 구현·통합해 `01.03.24 (356)`로 main에 push했습니다. main = origin/main = `d8de0cc11` (product; 이 핸드오프 docs 커밋이 main tip). generic iOS build PASS(exit 0, 0 errors), validate_version PASS(01.03.24), git diff --check clean, 피처브랜치 삭제, worktree clean, kpd-main 비접촉. B1(소스 종횡비 배선)·B2(load-bearing 구분선 마스크)만 device-blocked로 남기고 정확한 포인터를 릴리즈노트에 남겼습니다 — 미검증 픽셀 추정으로 미디어 크롭/마스크 회귀를 production main에 얹는 리스크를 피했습니다(355의 전면 defer와 달리 8/8 B 중 6건+A7+C 랜딩).**

findings:
- **A7 (구현):** 수동 자막리스트 스크롤이 포커스 행을 materialized 윈도우 밖으로 가상화→UITextView dismantle→retention 미장착→후속 will-hide가 explicit user hide로 오분류→편집모드 종료가 근본원인. 수정: `noteSubtitleListScrollActivity()`/`hasRecentSubtitleListScroll()`(0.4s `subtitleListScrollRetentionMaximumAge` 실드), 패널이 manual 스크롤(`scrollDriver.isManualScrollActive`) 시 `onSubtitleListScrollActivity`로 컨트롤러에 통지, `unregisterDismantledTextView`에 스크롤-dismantle retention 브랜치(`text_view_dismantled_subtitle_scroll_preserved` 로그), `isUserInitiatedKeyboardHide`에 `hasRecentSubtitleListScrollRetention` 실드(양 콜사이트 배선). 계약 7 충족.
- **A8 (검증, 코드변경 0):** 편집 중 다른 행 탭은 `SubtitleEditorTapGesturePolicy.intent==.beginTextEditing`→`beginSubtitleTextEditingCommon`가 editorMode를 새 타깃으로 직접 세팅+키보드 유지, `.select`(normal 종료) 브랜치는 활성세션 없을 때만 도달. 기존 테스트가 이미 락(`singleTapOnSubtitleTextTransfersEditingWhenAnotherSessionIsActive` 등). 계약 8 충족.
- **B3:** recent 카드=프로젝트 파일 basename(확장자 strip), 브라우저와 일치(FCPXMLSave `recordProject(displayName:)`).
- **B4:** ProjectBrowserView를 표준 다이얼로그 아키타입(darkPopupSurface+square accentPrimaryBorder)으로 리스타일 + 신규 `ProjectThumbnailProvider`(NSCache, bounded 144×81 AVAssetImageGenerator 포스터, in-flight coalescing, off-actor decode)로 lazy/cached 썸네일, 미디어 부재/`ph://`/디코드실패 시 doc.text.fill 폴백. `projectBrowserEntries`가 sidecar `project_graph_clips[].sourceURL`로 videoPath best-effort 채움(mtime 캐시).
- **B5:** 프로젝트 오픈 시 저장된 줌 무시하고 triangle 프리셋 seed(`TimelineZoomState.triangleZoomScale`), 자막/미디어 타이밍 불변(순수 뷰포트).
- **B6a:** 비디오 배지(PlaybackPositionBadgeView) 고정 82/98×30 박스 제거→fixedSize+6/3 패딩(우/하 여백 제거). **B6b:** 타임라인 시간/프레임 배지가 플레이헤드 tail 오른쪽에 밀착(placement policy normal+time-only 브랜치 `x+playheadGap`, 자막 프리뷰 오른쪽으로 reflow), 테스트 flip 반영.
- **B7:** 행 alt/gap/overlap 배경이 패널 leading edge까지(`-selectionChromeLeadingOverflow`).
- **B8:** 다중행=행높이만 증가, Del=행높이 추종(신규 `OutlineButton.fillsAvailableHeight`, 타 콜사이트 기본 false)+intrinsic one-line 폭, marker/warning 고정폭 유지.
- **C1/C2/C3:** landscape 편집 percent-rect — 비디오 하단을 waveform-bottom 라인(`landscapeEditingSegmentStripTopY`=61%)에 앵커(기본 최대높이, ㄴ핸들 재앵커·축소 유지), 컨트롤 컬럼 top을 동일 라인으로 상향(special maxY 70→51, zoom 70…80→51…61), 트랜스포트 폭 확대(halfWidth 18→24)로 8버튼 full-width 무절단. EditorFrameLayoutTests 기대 rect 갱신.

변경 파일(26): 위 소스 22 + `RELEASE_v01.03.24.md`(신규) + `ProjectThumbnailProvider.swift`(신규) + AppVersion/pbxproj(356 ×8/×8) + 이전 355 cpd 핸드오프 문서 2건(handoff.md/prior packet) clean 통합.

focused selectors (Dex 실행 권장):
- `KeyboardUserInitiatedHidePolicyTests`(scroll 실드 param+arm/short-window)
- `SubtitleEditorTapGesturePolicyTests`(A8 기존 커버)
- `PlayheadVisualStateTests`(B6b `timeFrameWidgetPlacementStaysRightOfPlayheadWhenSpaceAllows`)
- `EditorFrameLayoutTests`(C 지오메트리)
- `PlaybackStopCaretRestorePolicyTests`(355 유지)

defer:
- **B1 (device-blocked):** 좌측 blank band는 `VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect`가 하드코딩 16:9 스테이지를 우측정렬하는 결과 + `makePadLandscapeLayout`도 16:9로 컨테이너 폭 산정. 무크롭 fix는 실제 source 종횡비를 `EditorWidgetLayout+PadLandscape`/viewport policy에 배선해야 함(substantial). Canvas 바 위 stray 세로선은 `EditorPanelBoundaryLayer` 세로 divider — 정확 범위는 기기 식별 필요.
- **B2 (device-blocked):** 캐노니컬 메트릭은 이미 존재(`interWidgetDividerThickness`+`palette.divider`). 노랑(불일치)선 vs 빨강(레퍼런스)선을 소스만으로 특정 불가 — 후보에 `VideoTimelinePanels`의 load-bearing `panelBackground` 마스킹선(삭제금지)이 포함되어 1px Y 오프셋이 유력 원인. 마스크 회귀 없이 캐노니컬 메트릭을 정확 draw site에 겨누려면 기기 스크린샷 1장 필요.
- 로컬 full `TaptionTests` 미실행(packet: `Import.swift:677` retained crash) — generic build만. device/test는 Dex.

덱스 확인 포인트:
1. main `d8de0cc11` (product; 이 핸드오프 docs 커밋이 main tip) / `01.03.24 (356)`에서 focused(위 셀렉터) + generic/device build + 지정 iPad 설치·readback `com.taption.app 01.03.24 (356)`.
2. 실기기 관찰: A7(편집 중 자막리스트 수동 스크롤→포커스 행 가상화돼도 편집모드·키보드 유지, iOS hide 키만 종료), B3~B8 시각(recent 이름/다이얼로그+썸네일/triangle 줌/배지/행 배경/다중행 Del), C 레이아웃(12.52.03 대비 비디오·컬럼·트랜스포트).
3. B1/B2: 기기 스크린샷으로 좌측 band 소스 종횡비와 노랑 구분선 draw site를 특정해 회신하면 KPD가 fast-follow로 랜딩.
