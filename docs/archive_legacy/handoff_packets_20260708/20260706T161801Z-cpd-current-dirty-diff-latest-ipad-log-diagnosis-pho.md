DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T161801Z-cpd
TIMESTAMP=2026-07-06T16:23:07Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T161801Z-cpd.json

I have enough evidence across all four requests. Here is the review.

```
DEX_REVIEW_READY
역할: 크피디
범위: current dirty diff, latest iPad log diagnosis, Photos project restore, max refresh-rate playback/drag policy, playhead slice action popup, NLE clip split subtitle timing alignment

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/agent_communication/sentinel/handoffs/20260706T155050Z-cpd-read-only-latest-ipad-logs-and-current-dirty-dif.md
- ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift (2080–2298)
- ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift (18–537)
- ios/Taption/UX/Release/PlaybackRefreshClock.swift (전체), TimelineRenderClock.swift (전체)
- ios/Taption/UI/Release/TimelineViewportCanvas.swift(571–686), VideoTimelinePanels.swift(1828–1855)
- ios/Taption/UI/Release/EditorCanvasView+Popups.swift(612–660,931–949)
- ios/Taption/UI/Release/EditorCanvasView+Actions.swift(566–606,663–804,806–830)
- ios/Taption/UI/Release/EditorCanvasView+Widgets.swift(278–306), EditorCanvasView.swift(1526–1530)
- ios/Taption/UI/Release/TouchWidgetPopupViews.swift(71–88,623–654)
- ios/TaptionTests/UX/PlaybackRefreshClockTests.swift, ContentViewModelTests+Import.swift, NLEClipStripTimelineLayoutTests.swift

결론:
네 owner 요청 모두 현재 dirty worktree에 실제 구현되어 있고, 이전 핸드오프(20260706T155050Z)가 지적한 silent-failure/false-OK도 코드상 닫혔습니다. 다만 (a) deferred NLE-reattach 라우팅/false-OK 가드에 직접 단위테스트가 없고, (b) 요청 3·4 검증이 소스 문자열 grep 테스트에 의존하며, (c) Clip Split이 Tab 경로를 재사용하면서 subtitle merge proposal 팝업을 부수효과로 띄울 수 있는 점이 남은 리스크입니다. 전반 판정: 요청1·2 채택, 요청3·4 채택(테스트 품질 수정필요).

findings:

[요청1] Photos/앨범 프로젝트 재열기 — 채택(테스트 일부 수정필요)
- ph:// source URL이 없는 clip 대응 확인: shouldRestorePhotoLibraryVideoDirectlyForProjectLoad가 videoClipCount>0 && photoVideoClipCount==0 && project-level id 존재 시 direct restore=true (ContentViewModel+ProjectImports.swift:521–525), 그리고 videoClipCount==0 케이스도 true(:512–514). direct restore는 attachNLEPhotoLibraryRuntimeAsset(..., attachesUnidentifiedPhotoClips: true)로 라우팅되어(:465–470) 미식별 video runtime clip에 project asset을 부착(NLEMulticlip.swift:2258–2271). → owner가 말한 "project photo id는 앨범 영상을 가리키는데 NLE clip은 ph:// source가 없음" 케이스가 커버됨.
- 이전 handoff의 silent failure 닫힘: granted + asset_not_found 분기가 이제 .limited 전용이 아님. NLEMulticlip.swift:2216–2238에서 .limited는 limited picker, full-access(그 외)는 statusMessage(사용자 노출) + `nle_photo_library_runtime_reattachment_recovery_needed` 로그를 emit.
- false-OK(유령 ok 0/0) 닫힘: reattachNLEPhotoLibraryRuntimeAssets가 완료 로그 직전 `if Task.isCancelled { return }`(:2143)로 취소 task를 조기 반환, status 산정도 reattached==targets ? ok : (empty ? failed : partial)(:2179–2183)로 교정.
- 테스트 근거: ContentViewModelTests+Import.swift:1172 importingProjectLevelPhotoLibraryAISSProjectRestoresSplitClipsWithoutPHSourcePaths(=정확히 owner 케이스), :823 AuthorizedMissingAssetKeepsMissingMediaFailure, :791 LimitedMissingAssetPresentsLimitedPicker 등 다수.
- 리스크/테스트 갭(수정필요): 위 성공/실패 테스트들은 대부분 direct-restore 경로(restorePhotoLibraryVideoForProjectLoad / routePhotoLibraryProjectRestoreFailureIfNeeded)를 겨냥. BMW iX3 로그가 탄 deferred→NLE runtime 경로의 새 라우팅(routePhotoLibraryReattachFailureIfNeeded, NLEMulticlip.swift:2206–2239)과 Task.isCancelled false-OK 가드에는 직접 unit test가 없음. granted+asset_not_found deferred 경로에서 statusMessage/recovery_needed emit + status "failed" 를 재확인하는 테스트가 없으면 false-OK 회귀가 다시 조용히 통과할 수 있음.
- false-ok 경계: granted+asset_not_found는 여전히 "자산이 실제 삭제/미해상"일 수 있음(이전 handoff 경고 유효). 라우팅/문구는 고쳐졌으나 복원 자체는 실패할 수 있으므로 "UI만 붙이면 복원됨"으로 오판 금지.

[요청2] refresh 정책 30Hz 캡 아님 — 채택
- PlaybackRefreshClock: minimumDisplayFPS=30은 floor(캡 아님), maximumDisplayFPS=240, supportedDisplayFPS는 UIScreen.main.maximumFramesPerSecond 정규화(:15–34). preferredFrameRateMinimum는 min(80, display)로 ProMotion demotion 방지(:36–39).
- drag/scrub/playback 실경로(legacy clock)에 device-max 적용 확인: TimelineViewportCanvas.swift:671–686, VideoTimelinePanels.swift:1828–1855가 CAFrameRateRange(min: preferredFrameRateMinimum, max/preferred: supportedDisplayFPS).
- 테스트 근거: PlaybackRefreshClockTests.swift:39 displayFPSUsesDeviceMaximumWithoutEnergyDemotion, :45 preferredFrameRateMinimumAvoidsThirtyHertzDemotionOnHighRefreshDisplays(120→80, 60→60, 30→30).
- false-ok 경계: TimelineRenderClock의 max-refresh CADisplayLink는 TimelineRenderSpinePolicy.defaultIsEnabled=false(TimelineRenderClock.swift:169)로 default OFF. 즉 실사용 max-refresh는 render spine이 아니라 위 legacy clock들이 담당. "render spine 켜져서 개선됨"으로 보고하면 오류 — spine은 미사용, legacy clock 정책이 진짜 경로.

[요청3] upward handle → 즉시 삭제 대신 메뉴 — 채택(테스트 수정필요)
- 즉시 삭제 제거 확인: upward handle 콜백이 requestPlayheadSliceActionMenu로 라우팅. EditorCanvasView+Widgets.swift:288–294(playhead_slice_handle), EditorCanvasView+Actions.swift:589–594(timeline_trackpad_upward_handle).
- 메뉴 순서 owner 요청과 일치: PlayheadSliceActionPopupView가 "Subtitle Delete" 먼저(TouchWidgetPopupViews.swift:630–636) → "Clip Split"(:637–643). Clip Split 버튼은 canSplitClip==false 시 disable(:640).
- 리스크(수정필요): 요청3 검증이 소스 문자열 grep 테스트에만 의존 — NLEClipStripTimelineLayoutTests.swift:522 upwardHandleSlicePresentsDeleteOrClipSplitMenu는 source.range(of:) substring 확인이지 실제 동작(즉시삭제 미발생 / pendingPlayheadSliceAction 설정)을 구동하지 않음. confirmPlayheadSliceSubtitleDelete/confirmPlayheadSliceClipSplit 동작 단위테스트 부재.

[요청4] Clip Split이 Tab/현위치 자막정렬 경로 재사용 — 채택(리스크 있음)
- 재사용 확인: requestNLEClipSplitFromPlayhead가 split 성공 후 alignsSubtitleTiming일 때 handleTabPressed(source: "..._subtitle_timing_alignment") 호출(EditorCanvasView+Actions.swift:799–801). handleTabPressed = onTabPressed 위임(EditorCanvasView.swift:1526–1530) = Tab 경로 그대로. 세 진입점 모두 alignsSubtitleTiming:true 전달(+Actions.swift:599, +Popups.swift:650, +Widgets.swift:301).
- 리스크1(부수효과): Tab 경로(onTabPressed)는 반환값이 있으면 subtitle MERGE proposal 팝업을 띄움(EditorCanvasView.swift:1527–1528 → requestSubtitleMergeProposal). 즉 Clip Split 확정 직후 자막 merge proposal 팝업이 뜰 수 있음. owner가 "동일 behavior 재사용"을 명시했으므로 의도된 재사용이나, split→merge팝업 연쇄가 UX상 의도인지 덱스 확인 필요.
- 리스크2(정렬 range 검증 위치): "동일 range/behavior"는 onTabPressed에 위임되므로 이 diff만으로 정렬 범위 동일성은 독립 증명되지 않음(위임으로 충족). onTabPressed 구현이 이번 배치 밖이면 정렬 range 회귀는 이 diff 테스트로 안 잡힘.
- 리스크3(테스트): 요청4도 소스 문자열 테스트 의존(NLEClipStripTimelineLayoutTests.swift:532,547 `alignsSubtitleTiming: true` substring 확인). split 후 실제 자막 timing이 Tab 경로와 동일 프레임으로 정렬되는 behavioral 테스트 부재.

defer:
- asset_not_found 근본원인(삭제된 PHAsset vs identifier 포맷) 판정 — 데이터/식별자 문제 가능성, KPD 단정 불가(이전 handoff와 동일).
- git diff 실제 델타 대조 — KPD 허용툴(Read/Grep/Glob)로 워킹트리 현재 소스 상태만 검토, HEAD 대비 delta 미열람. clock 파일이 instrumentation-only인지 덱스가 `git diff --stat`로 최종 확인.
- append vs replace(앨범 버튼 선택 시 timeline append) behavior 결정 — 이전 handoff F2 hot path 근본 트리거이나 이번 4개 요청 범위 밖.
- 요청2의 picker/project-open "stutter" 자체(rebuild 캐스케이드, frame-x cache 폭주)는 refresh 정책과 별개 원인 — 이번 diff는 refresh 정책만 다룸, stutter hot path defer 여부 덱스 판단.

action-item 문서 정리 후보:
- ACTION_ITEMS.md에 요청1의 deferred-path 라우팅/false-OK 재발 방지 테스트를 남은 게이트로 추가(현 테스트는 direct-restore 경로만 커버).
- 요청3·4의 source-substring 테스트를 behavioral 테스트로 승격하는 후속 항목 등록(false confidence 방지).

덱스 확인 포인트:
- [요청1] deferred→NLE reattach 경로(granted+asset_not_found) statusMessage/recovery_needed emit + status "failed"를 재확인하는 direct unit test를 이번 배치에 추가할지.
- [요청4] Clip Split 확정 후 handleTabPressed가 subtitle merge proposal 팝업을 띄우는 연쇄가 의도된 UX인지 확정.
- [요청3·4] source-substring 테스트를 실동작 테스트로 대체/보강할지, 아니면 이번 릴리즈는 현행 유지할지.
- [요청2] TimelineRenderSpinePolicy default OFF 유지 확인(실경로는 legacy clock), git diff --stat로 clock 파일 instrumentation-only 최종 검증.
- 현재 dirty worktree 보존됨(편집/커밋 없음).
```
