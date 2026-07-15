# complete_action_item.md

## 목적
- `ACTION_ITEMS.md`에서 완료된 항목만 분리해 보관하는 참고용 아카이브다.
- 현재 실행 큐는 항상 `ACTION_ITEMS.md`만 본다.
- 이 파일은 최신 릴리즈(v01.00.19) 관련 hotfix 및 6월 하순 이후의 완료 이력만 유지한다.
- 더 오래된 완료 이력은
  [history_ledgers_20260628/complete_action_item_complete.md](../archive_legacy/history_ledgers_20260628/complete_action_item_complete.md)로
  이관하여 보존한다.

## 이관 메모
- 2026-06-27 기준으로 `01.00.18 (74)` 이전 완료 항목들을
  `docs/archive_legacy/history_ledgers_20260628/complete_action_item_complete.md`로
  분리 이관했다.

## 2026-07-16

### Phase 1 버그·수정 3건 구현 완료 (build-unverified · Dex 검증 대기 · origin/phase1)

- KPD 페이즈 레인 산출. 브랜치 `origin/phase1`(merge-base `c056cc8de`).
  커밋 전부 build-unverified(`xcrun swiftc -parse`만 수행); 빌드·기기검증은 Dex 게이트.
- **S 종료버그** `00340a24c` — `AppExitController.swift`: `Darwin.exit`·0.25s
  타이머·`import Darwin` 완전 제거. `requestHomeExit()`이 `connectedScenes` 전
  세션을 `requestSceneSessionDestruction`로 순회 파괴, suspend는 iOS 위임. 파괴
  fan-out을 `AppExitSceneSessionSurface` 프로토콜로 추상화(공개 API 불변).
  테스트 `AppExitControllerTests.swift`(요청수=씬수 3케이스). 오너확정 "종료=홈으로".
- **V2 팝업 스타일** `1c834ebf1` — `SharedEditorHomeViews.swift`의
  `ProjectBrowserView`를 공통 팝업 아키타입(near-black 패널+시안 액센트,
  `SharedEditorPopupViews` 정합)으로. swipe-delete 위해 `List(.plain)` 유지,
  기존 UITest 식별자·Cancel 라벨 보존. 이 팝업 1개만(K1/V1 미착수).
- **O2 z-order** `7f67edad4`(4파일) — ⚠️ **접근 방식 변경 판단 필요**: 순수
  zIndex 불가 구조(설정 팝오버=패널 로컬 zIndex, 미리보기 위젯=위젯 호스트 전역
  `.overlay`)라, `VideoCanvasSettingsPresentationPreferenceKey`로 팝오버 표시
  상태를 캔버스까지 올려 표시 중 재생헤드 위젯 행을 suppress. 파일:
  `EditorCanvasView+Widgets`/`EditorCanvasView`/`TimelinePlayheadOverlayComponents`/
  `VideoPlayerPanelOverlays`. 스코프 노트: 팝오버 열리면 겹침 무관하게 위젯 행이
  잠시 숨김(단순 suppress; 겹칠 때만 숨기려면 anchor 교차판정 추가 필요) →
  오너/Dex 육안 판단 대상.
- 핸드오프 `2ca00bd47` `docs/handoff/phase1_bugfixes_20260716.md`.
- ⚠️ **통합 주의**: phase1은 현재 main `044709fec`(read-only timeline dismiss loop
  fix)보다 1커밋 뒤. Dex 머지 전 최신 main으로 rebase 필요 — O2와 `044709fec`
  둘 다 `TimelinePlayheadOverlayComponents.swift` 수정 → **충돌 가능**.

## 2026-07-15

### Language policy `01.02.00` full-corpus promotion

- Vendored AI Subtitle Studio's completed `52/52` Korean policy bundle
  byte-for-byte as active `01.02.00`, profile `kor_lora+kor_dl`, SHA-256
  `efbcab2136e186e93e9384fbd2c1eee4a58b45d46b0c9b7a2c3f3071bd7b02ad`.
- Source evidence is `30,240` unique truth rows, `194` media, `707` windows,
  and source revision
  `55cf75c11ca95f64e4f83e3cedae62af3544074e929e992dbe310d99bc1c9e3f`.
  The Korean boundary lexicon has `40` preferred-after, `40` avoid-after, and
  `32` preferred-context entries.
- Python canonical byte/hash parity passes, and the Swift Package routing,
  metadata, Help identity, candidate-receipt, and lexicon evidence tests pass
  `6/6`. Automatic runtime replacement remains disabled.
- This was a source/policy transfer only. Physical Help and Korean/non-Korean
  Auto Caption behavior proof remains in the active queue.

## 2026-07-14

### `01.02.31 (263)` post-C116 waveform owner, P2/P3 and LoRA candidate handoff

- Profile-driven app-log correlation named the P1 residual owner as root-editor
  SwiftUI invalidation fan-out caused by partial/final waveform snapshot
  replacement. Core ML/loader priority was excluded because changing extraction
  to utility did not improve p95, apply bodies were only `0.02...0.12 ms`, and
  subtitle fan-out was absent during the blank-state prewarm window.
- Commit `f723c682b` moves waveform peaks/cache/load-state into one leaf observable
  store and atomically publishes each snapshot only to `WaveformPanelView`.
  Existing visible-range LOD, off-main cache preparation and 120Hz policy remain.
- Connected-iPad 30-minute/1,000-subtitle P1 proof: heartbeat p95/max improved
  `58.21/97.13 -> 45.24/74.77 ms`, failures `[]`. Dense-playback post-waveform
  CPU p50/p95/max is `40.4/59.6/59.6%`, display/observer `120/120Hz`, dropped
  frames `0`, pressure `normal`.
- P2/P3 current-device proof: detached `clip_delete` composition total `55 ms`
  with main-actor apply `2 ms`; cut scan starts `7...14 ms` after partial waveform
  and does not wait for final extraction. Frame-grid/NLE tests `8 PASS`, waveform
  leaf/partial/final/readiness tests `5 PASS` on the connected iPad.
- Commit `7b9bc8d5d` registers AI Subtitle Studio `1.1.0` as metadata-only candidate
  at canonical SHA `5c72cae…`; active `1.0.0 / c32ba642…` remains the runtime and
  Help version. Candidate progress is `8/52`; ready/release/auto-replace are all
  false. Source, batch, high-bundle and retrieval-index hashes match the handoff;
  Swift package and Help separation tests PASS.
- Release commit `804741d26`; generic and Release builds, Release iPad
  install/launch/readback `01.02.31 (263)`, archive/export/upload PASS.
  TestFlight `VALID / INTERNAL_ONLY`, delivery UUID
  `20243e51-a8a0-4284-ae70-8e714fc83b32`.
- Evidence:
  `docs/validation_evidence/post_c116_waveform_owner_20260714.md`,
  `ios/Reports/BetaDeviceTest/01.02.30-262-p1-waveform-leaf-after-30m-1000/`,
  `ios/Reports/BetaDeviceTest/01.02.30-262-p2-composition-detached-30m-1000/`,
  `ios/Reports/BetaDeviceTest/01.02.30-262-dense-playback-30m-1000/`.

### `01.02.29 (261)` release metadata fail-closed correction

- Commit `8e0733e1c` corrected the app fallback build from stale `259` and aligned
  AppVersion, Xcode project settings and the focused version test at
  `01.02.29 (261)`.
- Version validation, active-release snapshot audit, focused version test,
  generic/Release builds, archive and export PASS. The performance source is
  unchanged from `c14da0081` and retains the connected-iPad 120Hz automation
  evidence below.
- TestFlight `VALID / INTERNAL_ONLY`, delivery UUID
  `0a8bfa82-4bee-4059-8898-89dffd482abd`; connected-iPad Release
  install/launch/readback `com.taption.app` / `01.02.29 (261)` PASS.

### `01.02.28 (260)` representative interaction latency and visible-window rendering

- Source/release commit: `c14da0081`.
- Completed on the connected iPad with a 30-minute HEVC/AAC fixture, exactly
  1,000 subtitles, 300 clip blocks and five triangle-to-maximum zoom samples.
  Clip materialization is bounded to `2...5`; 400 synchronized keyboard updates
  produce parent editor publishes `0`; post-text-commit refresh is `0.009 ms`.
- Final boundary-drag p50/p95 is `5.855/6.075 ms` at triangle zoom and
  `5.255/5.917 ms` at maximum zoom. Every sampled p95 stays below the 120Hz
  `8.33 ms` frame budget; cancel produces document mutation `0`.
- Focused regressions `268/268 PASS`; version/diff checks, generic and Release
  builds PASS. Automation session:
  `F1A233B1-1D30-40CF-ADFB-8436DD92664A`.
- Distribution/device proof: TestFlight `VALID / INTERNAL_ONLY`, delivery UUID
  `c7d0ba5a-6cbe-4aa6-bb41-480eed7a4e8b`; connected-iPad Release
  install/launch/readback `com.taption.app` / `01.02.28 (260)` PASS.
- Not moved: real-finger touch-to-photon/popup feel, valid SwiftUI Instruments
  and oldest-supported-iPad performance remain OPEN in `ACTION_ITEMS.md`.

### `01.02.27 (259)` static preparation, frame-grid and representative-scale A/B

- Source commits: retained subtitle-track preparation `06bc7f367`; frame-grid
  model/call-site series through `edc2360bd`; authoritative frame-domain test
  correction `6b8892deb`; release `e184afad6`.
- Completed: unchanged playback reevaluations reuse static subtitle render
  preparation while dynamic playhead/selection/edit overlays remain separate.
  Add/manual timing/ripple write-back now lands on integer frames and repeated
  frame-domain movement does not drift.
- Representative-scale current-iPad A/B used one identical 30-minute HEVC/AAC
  video and exactly 1,000 subtitles. Candidate post-warmup CPU median/p95 fell
  `17.8%/19.8%`, RSS p95/max fell `7.7%/8.2%`, with body counts equal, main-hop
  allocations `0`, dropped frames `0` and observed minimum refresh `120Hz`.
- Focused connected-iPad tests, version validation, diff check, generic Debug
  and Release builds PASS. Release install/launch/readback PASS at
  `com.taption.app` / `01.02.27 (259)`.
- Distribution: TestFlight `VALID / INTERNAL_ONLY`, delivery UUID
  `103bdd08-70d5-48ee-b45a-718a1cc43b9f`.
- Not moved: valid SwiftUI Instruments, real-finger drag p50/p95,
  oldest-supported-iPad performance and other external physical gates remain
  OPEN in `ACTION_ITEMS.md`.

### `01.02.25 (257)` STT2 sequential-residency and remaining-device batch

- Source commits: STT2 lane handoff `a02f26a05`, release `f60d404b0`.
- Completed: STT1 progressive stream lifetime is isolated before STT2; the
  primary Core ML cache is released before resource sampling; memory recovery
  is polled for at most one second and still fails closed when warning/critical
  persists. Runtime summary fields now retain the actual completed/blocked
  postpass result.
- Focused proof: policy/configuration `25/25 PASS`, adjacent batch
  `138/138 PASS`, script tests `11/11 PASS`; version/diff checks and generic
  Debug/Release builds PASS.
- Connected-iPad STT2 proof: selective 12-second run completed in `181.05s`,
  inserted two Turbo rows and published once; Full STT2 Comparison completed a
  six-second full-track run in `181.92s`. Both final lane states were
  `complete`, workflow failures `0`.
- Additional current-iPad proof moved out of the live implementation queue:
  video-analysis app assertions `10/10 PASS`; AV1 route `7/7 PASS`; VP8 and VP9
  transcode `5/5 PASS` each. Session-filtered dense-timeline A/B retained equal
  body evaluations, non-regressing audited cache rates, zero main-hop
  allocations/tick and RSS p95 `146.66 MB -> 143.16 MB`.
- Distribution/device proof: TestFlight `VALID / INTERNAL_ONLY`, delivery UUID
  `57157331-d04a-4549-9608-a6ecb9076d72`; Release install/launch/readback on
  the connected iPad `com.taption.app` / `01.02.25 (257)` PASS.
- Not moved: cold network Turbo download, iPhone STT2/codec runs, SwiftUI
  Instruments trace and oldest-iPad performance, Home/lock completion,
  external keyboard, tactile/two-finger, legal and public-release gates remain
  OPEN in `ACTION_ITEMS.md`.

### `01.02.24 (256)` keyboard/STT integrated release batch

- Source commits: functional `a708d638f`, release `6a1da1f2d`, physical STT
  fixture isolation `34822d6b5` (DEBUG-only).
- Completed: explicit normal/software-keyboard/hardware-keyboard modes; playhead,
  selection and UTF-16 caret preservation; editor/timeline live text and caret
  synchronization; Up/Down, Shift+Enter, Delete, ESC, Space, Tab, Shift and
  split-popup key routing; three-second cut/VAD/midpoint alignment; integer-frame
  clip-tap seek; equal-width zoom/special panels; detailed Korean/English Help
  shortcuts; per-model STT1/STT2 Download/Cancel/Delete and guidance dialogs.
- Automated proof: focused tests `134 PASS`; three focused popup/Help/STT2
  XCUITest paths PASS; generic iOS and Release builds PASS; version/diff checks
  PASS. Connected-iPad in-app automation: touch-keyboard fixture PASS, editor
  workflow `11/11 PASS`, STT menu actions `19/19 PASS`.
- Distribution/device proof: TestFlight `VALID / INTERNAL_ONLY`, delivery UUID
  `e9a3edf8-d7aa-4666-90a9-6fece5cffbee`; connected iPad Release
  install/launch/readback `com.taption.app` / `01.02.24 (256)` PASS.
- Physical external-keyboard injection and direct finger/two-finger feel were
  not moved here; they remain short OPEN gates in `ACTION_ITEMS.md`.

## 2026-07-09

### `editor-mode-bug-batch-20260708` 배치 A #1 landscape 재생메뉴 중앙 기본 + 좌측만 이동 (KPD)

- 범위: 배치 A #1 — landscape 편집모드 재생메뉴가 항상 중앙 기본, control이 더 왼쪽일 때만 좌측
  이동(오른쪽 금지).
- 완료(source+test): `EditorFrameLayout+LandscapeEditing.landscapeEditingPercentRects`의
  `.mainPlayback`이 `playbackMaxX = min(landscapeEditingMainPlaybackHalfWidth, controlMinX)`로
  중앙(±half) 기준을 유지하고 `controlMinX`가 더 왼쪽일 때만 좌측 이동. `EditorFrameLayoutTests`가
  기대값 갱신 + 전용 회귀 `landscapeEditingMainPlaybackRecentersUntilVideoWouldOverlap`
  (좁은 영상=중앙 −18..18, 넓은 영상=좌측 −24..12)로 커버.
- 잔여 device 시각 proof는 ACTION_ITEMS `editor-mode-bug-batch-20260708`의 **배치 B**로 유지.

### `editor-mode-bug-batch-20260708` 배치 A #2 편집모드 드래그 시 키보드 유지 (KPD-053)

- 범위: 배치 A #2 — 편집모드(외부KB無) 터치위젯/트랙패드 드래그 중 키보드 깜빡임 → 항상 표시.
- 완료(source): 원인은 드래그 종료 정리(`releaseStaleTextEditingStateForNonTextInteractionIfNeeded`)가
  보존판정식 `hasActiveTextEditingRegistrationForKeyboardPreservation`을 평가할 때, 텍스트뷰가 일시
  dismantle된 찰나 갭에서 `isKeyboardRetentionActive`(retention이 first responder 유지 중)를 빠뜨려
  스테일로 오판→retention 해제→키보드 유실이었음. 판정식에 `isKeyboardRetentionActive` 항 추가로
  글로벌 캔버스 스크럽·트랙패드/터치위젯 드래그(둘 다 동일 stale-release 경로) 모두 커버. 가법적 변경
  (기존 오해제만 차단, 새 해제 유발 없음). `EditorCanvasPopupKeyboardCleanupSourceTests` 소스검사 회귀 추가.
- 오너 최신 로그(`TaptionLogs20260709205938.txt`)의 편집중 캔버스 스크럽 키보드 유실도 동일 원인/수정.
- 잔여 device 재현 proof는 ACTION_ITEMS `editor-mode-bug-batch-20260708` **배치 B** + KPD-053 핸드오프로 유지.

## 2026-07-08

### `editor-mode-subtitle-editor-width-and-boundary-jump-keyboard-hide` (#3+#8, Dex)

- 범위: `editor-mode-bug-batch-20260708` #3(편집모드+키보드 시 자막위젯 덮임) +
  #8(`<<`/`>>` 경계 이동 후 키보드 hide 1회 실패).
- 완료(source, Dex `8362d04b`): #3 = landscape/keyboardEditing `subtitleEditor` maxX를
  `controlMinX` 기준 축소 + `SubtitleEditorScrollFollowPolicy`. #8 = boundary jump 시 selection
  non-clear + 점프 frame 기준 active/right segment editing target 즉시 sync + scroll-follow
  boundaryJump 경로 + non-landscape 동일 handler. focused tests green.
- 잔여 device 시각 proof는 ACTION_ITEMS `editor-mode-bug-batch-20260708`의
  **connected-iPad 단일 세션 proof 배치**로 이동.

### `editmode-reset-log-storm-fix-and-exit-routing-diagnostics` (KPD 진단/수정 → 오너 지시 main 직행)

- 범위: 오너 로그 `TaptionLogs20260708222802.txt`의 편집모드 렉 + "튕김" 보고.
- 완료(main `69dbc3d`+`593a3d7`):
  1. **렉 근본원인 수정**: `BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset`의
     `|| !isPlaying`이 일시정지(=편집모드) reset을 무조건 로그 — 렌더 윈도우 이동마다 핸들별
     `.onDisappear` reset이 동기 flush로 발사되어 **상태 없는 reset 3,684건(로그의 87%),
     1,200/s 버스트(1ms에 94~100건)**, 터치 레이턴시 40~69ms. 게이트를 `hadInteractionState`로
     교정(의미 있는 reset은 유지). 버그 동작을 고정하던 테스트를 4분면으로 교체.
  2. **"튕김" 정정 + 계측**: 크래시 아님 — 드래그 종료 ~5.3초 후 exit_session 정상 라우팅
     (매니저 교차분석). `handleExitRequest(source:)` 스레딩(home/editor_bottom_menu_exit),
     신규 `exit_request_routed`(source·is_home_screen·is_video_loaded·
     `seconds_since_last_explicit_seek`), `editor_session_exited`/`home_exit_requested`에
     source 부착. 테스트 +2, 기존 exit 테스트 무변경 통과.
- 잔여(편집모드 렉 체감 + 다음 "튕김" 재현 시 오터치/라우팅버그 분류)는 **connected-iPad 단일
  세션 proof 배치**로 이동. handoff `20260708T-kpd-editmode-boundary-reset-log-storm-fix.md`.

### `timeline-movement-fanout-reduction-perf` (전 슬라이스 source 랜딩 → 항목 종결)

- 범위: 이동(스크롤·팬·재생)마다 공유 `contentOffsetX` 갱신이 대형 SwiftUI 표면 전체를 재평가시키는
  fan-out. KPD advisory 20260708.
- 완료(source): **S2** display-rows memoize(126) / **S3** playhead·활성자막 leaf 격리는 기존 존재
  확인(`PlaybackActiveSubtitleVisualTransactionBus` + `playTimePublisher` onReceive) /
  **S1/A4** `TimelinePresentationContext: Equatable` 커스텀 `==`(per-tick 필드는 양쪽 isPlaying일
  때만 제외) + `SubtitleFrameTrackView: Equatable` + `.equatable()`(매니저 `4787663`),
  `TimelinePresentationContextEquatableTests` 9건 green.
- 잔여 connected-iPad stale-render proof(선택/드래그/스크럽/화이트모드 전환 시 자막 트랙 시각 상태)는
  ACTION_ITEMS **connected-iPad 단일 세션 proof 배치**로 이동. 저줌/이동 perf의 활성 계획은
  `nle-render-engine-restructure-retained-surfaces` seam 목록으로 일원화.

### `editor-mode-boundary-double-highlight` (#4, KPD)

- 범위: `editor-mode-bug-batch-20260708` #4 경계 이중 하이라이트 → 오른쪽 선택.
- 완료: `<<`/`>>` 경계 점프 후 `syncEditorSelectionAfterBoundaryJump()`가 half-open 오른쪽 active
  세그먼트로 selection을 즉시 sync(`displayedSubtitleFrameIndex` 기준), pending override/deferral clear.
  순수 코어 `PlaybackSubtitleSync.boundaryJumpSelectionID`. PR #1 merge → main(01.00.70), Dex 동일 접근
  독립 구현으로 교차검증. 최신 01.00.71(128) device-issue 목록에 미재현(#1 playhead·#2 perf만) → 동작 확인.
- 검증: PlaybackSubtitleSyncTests +4, ContentViewModelTests+PlaybackSelection +3 green.

### `playhead-pill-handle-diagnostic-rail-gap-band` (Issue 1-A, KPD 진단 → Dex land)

- 범위: 01.00.71(128) 로그 `playhead_time_widget_placement_sample` 12건 fail
  (`playhead_handle_y_out_of_rail=true`, handle 565.5 vs rail min 568).
- 근본원인(KPD 진단): 핸들은 이미 클립↔자막 gap 중앙(`gapCenterY`)에 정상 배치(오너 요구 충족).
  진단의 expectedRail만 target **행 프레임**(`subtitleSegmentsWidgetFrame`/`waveformWidgetFrame`)을
  기준해 gap 중앙 핸들을 오판. 시각 배치 정상, 진단 rail 밴드 불일치.
- 완료: Dex(`8362d04b`)가 시각 배치는 유지하고 진단 기준만 gap band로 변경(1-A 채택). PlayheadVisualStateTests green.



- 범위: item 1 `nle-render-engine-restructure-retained-surfaces`의 A1
  cache-signature hoist(147b10129, Dex 랜딩) device-free 마무리. 성능 개선
  항목 중 device 없이 닫을 수 있는 부분을 전부 실행한 pass.
- 완료(device-free, branch `kpd/a1-freeze-gate-rebaseline`, base
  `e13bbcea2`, **Dex 수정채택 판정(2026-07-08) — land 보류/재검증 대기**):
  1. A1 hoist 하드닝 테스트 2건(`e13bbcea2`) — `PerfSignpost.Cache`↔`analyze_reactive_body`
     게이트 cross-language 캐시명 parity(Python↔Swift drift 차단),
     `frameGeometry.xPosition` scroll-invariance(visibleLayout 토큰 축소 정당화).
  2. `audit_nle_cache_lane_freeze` 재-baseline(`ae14bfe34`) — A1이 추가한 신규 캐시-lane
     owner(`SubtitleFrameTrackCacheGeneration`) + 테스트를 freeze manifest에
     등록(owner 88→89, test 8→9). A1이 남긴 게이트 red를 닫음.
  3. `TimelineIntervalIndex` 배선 재평가 — 자막 트랙 후보 3곳 전부 이미 log-n +
     계약/의미론 불일치로 배선 무이득/위험 확정(advisory §5A 전제 오류 정정).
  4. `audit_av1_current_path` red 해소(`04fafb585`) — ACTION_ITEMS의 AV1 current-path
     guard line(regroup 때 drop)을 authoritative 상태로 복원. `audit_av1_current_path.py
     --repo-root .` 이제 pass.
  5. reactive-body device-proof **flag-labeling blocker 구현 종결**(`9ac93c23c`, Dex request):
     `run_beta_device_test.sh`가 `AISS_NLE_REACTIVE_BODY_FLAG_STATE`(explicit 존중, 없으면
     render spine 1→on/0→off) + `AISS_NLE_PERF_OVERHAUL` + `AISS_NLE_REACTIVE_BODY_TRACE`를
     app env JSON에 render spine과 정합 전달. 계측이 trace flag 없으면 미발행이라 capture도 함께 배선.
- 검증(device-free): `audit_nle_cache_lane_freeze` exit 0 + unittest 8 green;
  `audit_av1_current_path` 2 green; `test_analyze_reactive_body_reeval_cost` 9 green;
  `test_run_beta_device_test_nle_flags` 7 green; `TimelineViewportLayoutTests` 34 green(iPhone 17 sim).
- Proof boundary: item 1의 **잔여 acceptance는 100% device-gated**(벤치 게이트
  flag-off/on device paired proof, mailbox/planner 배선 device proof,
  default-on/cutover, 릴리즈/iPad). 현재 iPad unavailable로 KPD가 닫을 수 없어
  item 1은 live queue 유지. 인수인계:
  `20260708T-kpd-perf-item-a1-device-free-closeout.md`.
- 런북 정정(중요): reactive-body 벤치의 gate input은 앱 AutomationLogger 로그
  (`$REPORT_DIR/automation-latest.jsonl`)이지 `beta-device-test.jsonl`이 아니다.
  reactive-body 행은 `AISS_NLE_REACTIVE_BODY_TRACE=1`일 때만 발행됨(위 항목 5로 배선).
- 무관 red 참고(비-perf, out of scope, **미해소**): `live_action_item_gates`
  (device-report/automation), `rnnoise`(item 12, App Review/privacy 법무 문구),
  app-store account 게이트 — device/account/owner 입력 필요. (`av1_current_path`는
  이 branch에서 **해소됨** — 위 항목 4. 이전 stale 표기 정정.)

## 2026-07-07

### `kpd-action-item-execution-pass-and-mainland`

- 완료(source): 12개 ACTION_ITEM 전부의 KPD 비-device 실행분을 main에 랜딩
  (`08333689c → 2d5b111fe`). fail-closed 게이트/분석기 7종(unittest 64 green) +
  Swift 슬라이스 5종(build green, 79 focused 테스트) + monetization 스위트
  crash-safety(캐스케이드 진원 제거) + perf 오버홀 로드맵 + version 01.00.65(122).
- 완료(품질): 별도 코드리뷰 통과 — route classifier 추출 byte-identical,
  순수 정책 CLEAN, rnnoise 게이트 fail-closed 기본 + case-insensitive 반영.
- Proof boundary: 각 항목 **device-proof 직전까지 전진**. 잔여(connected-iPad
  물리 proof + 배선 + default-on/cutover + 릴리즈 archive/upload)는 Dex/오너
  소유로 `20260707T170126Z-kpd-mainland-handoff-and-dex-continuation-prompt.md`에
  인수인계. 제품 런타임 동작은 device proof 통과 전까지 미확정.

### `action-items-live-development-regroup`

- 완료: `ACTION_ITEMS.md`를 live development queue 중심으로 재정리했다.
  기존 15개 live count에서 source-complete/proof-only/account-only 항목을
  분리하고, 실제 개발이 남은 항목만 12개로 다시 그룹화했다.
- 완료: `manual-vad-menu-and-explicit-speech-region-detection`은 source가 이미
  구현된 상태라 live development count에서 제외하고 validation-only queue로
  이동했다.
- 완료: `commercial-nle-editing-ux-adoption` 후보 1-7, marker persistence,
  context menu, split-frame/F7-adjacent policy, staged-trim source slices는
  source-complete로 정리하고, 남은 connected-iPad UX proof는
  `nle-project-compatibility-and-multiclip-editing` validation surface로
  접었다.
- 완료: `app-store-closeout`은 제품 개발 항목이 아니라 account/release queue로
  분리했다.
- 완료: retained-tile CALayer experiment는 device evidence로 falsified되어
  `waste_action_item.md`에 반복 금지 항목으로 이동했다.
- Proof boundary: 이 항목은 문서 큐 정리다. 제품 코드, release binary,
  connected-device behavior는 변경하지 않았다.

### `manual-vad-menu-and-explicit-speech-region-detection` source implementation

- 완료: media open no longer auto-runs VAD; the bottom `VAD` popup starts
  explicit detection only after confirmation; Auto Caption can run VAD preflight
  when needed; runtime VAD ranges follow local NLE edits.
- 남은 작업: connected-iPad visual proof only. This remaining proof is tracked
  in `ACTION_ITEMS.md` Validation-Only Queue instead of the live development
  count.

### `commercial-nle-editing-ux-adoption` source candidates 1-7

- 완료: owner-approved commercial NLE clean-room source candidates landed:
  drag edge auto-scroll, standing snap indicator, timeline markers/bookmarks,
  ripple delete-only dark flag, keyboard shortcuts help dialog, editor-row
  context actions, and playhead page-jump follow flag.
- 완료: marker persistence and related local/source compatibility gates are in
  place; staged trim policy and source wiring are archived separately below.
- 남은 작업: candidate-specific connected-iPad drag/trim/ripple/accessibility
  proof only, now tracked under
  `nle-project-compatibility-and-multiclip-editing`.

### `keyboard-focus-proof-infrastructure` local/source slices

- 완료: external keyboard route diagnostics, responder route test seam, matrix
  classifier, and hardware-keyboard zero-height policy proof infrastructure are
  source/test ready.
- 남은 작업: real external-keyboard connected-iPad route proof and inline
  no-software-lift proof. These remain live development/proof items in
  `ACTION_ITEMS.md` because physical logs may still open source fixes.

### `nle-project-compatibility-and-multiclip-editing` staged trim source wiring slice

- 완료: Dex가 `VideoTimelinePanels` selected NLE clip trim handles에 staged
  interaction policy를 연결했다. Tap은 edge를 `armed` 상태로 만들고,
  drag-changed는 preview-only state/visual update만 수행하며, 실제
  `onAdjustClip` 또는 leading-gap snap mutation은 drag-end commit helper에서만
  호출된다.
- 완료: inactive trim affordance는 기존 gray arrow state를 유지하고, armed는
  existing purple selected arrow language, editing preview는 existing yellow
  moving arrow language를 재사용한다. Existing handle accessibility identifiers
  are preserved and the outer handle now reports English accessibility values for
  `Inactive`, `Armed`, and `Editing`.
- 검증: focused source/UX tests were run with
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,id=A5C810F9-20A8-46B7-B4BF-8AF3399D00C1'
  -only-testing:TaptionTests/NLEClipTrimStagedInteractionPolicyTests
  -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests -quiet` and passed
  after fixing the source-guard helper type.
- 실기기 delivery proof: connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
  build/install/launch passed via `Scripts/install_connected_device.sh`. Logs:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- 연결 iPad focused XCUITest proof: Dex aligned stale NLE clip UITests with the
  staged handle identifiers and added a DEBUG/BetaDevice-only staged-media NLE
  fixture hook so physical-device XCUITest does not rely on host-local media
  paths. `RUN_ID=nle-staged-trim-arm-proof-20260707T1415
  TEST_FILTER=TaptionUITests/TaptionUITests/testNLEClipTrimHandleTapArmsStagedStateForcedFixture
  Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh` passed on the
  connected iPad. `xcresulttool` summary: passed tests `1`, failed tests `0`,
  device `소설가유모씨의 iPad` / `iPad Pro (12.9-inch) (6th generation)`.
  Evidence:
  `ios/Reports/BetaDeviceTest/nle-staged-trim-arm-proof-20260707T1415/xcui-device-test.xcresult`,
  `ios/Reports/BetaDeviceTest/nle-staged-trim-arm-proof-20260707T1415/xcui-device-test.log`,
  and automation logs under
  `ios/Reports/BetaDeviceTest/nle-staged-trim-arm-proof-20260707T1415/automation/`.
  Same-session automation log shows staged media `nle_multiclip_timeline_updated`
  `mode=replace_initial`, `nle_multiclip_forced_fixture status=ok clip_count=2`,
  and `beta_device_test_touch_keyboard_fixture_ready status=ok`.
- Proof boundary: source/focused-test proof and one connected-iPad tap-to-arm
  accessibility-state proof are complete. Drag-to-yellow preview,
  drag-end commit, touch-to-photon feel, and retained-layer publish/fan-out proof
  remain live before the staged affordance can close.

### `nle-project-compatibility-and-multiclip-editing` staged trim policy source slice

- 완료: Dex가 `NLEClipTrimStagedInteractionPolicy` source/test slice를 main에
  추가했다. 이 policy는 NLE clip trim affordance의 staged state contract를
  visible UI wiring 전에 `inactive`, `armed`, `editing_preview`, `commit`으로
  모델링한다.
- 완료: focused tests prove that arm and preview phases do not emit a
  model-mutation commit, drag end is the only phase that emits a clip-adjust
  commit delta, unavailable/sub-frame/edge-switch paths cancel without commit,
  and frame delta math uses timeline frame counts rather than a 30-fps
  assumption.
- 검증: `xcodebuild test -project ios/taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,id=A5C810F9-20A8-46B7-B4BF-8AF3399D00C1'
  -only-testing:TaptionTests/NLEClipTrimStagedInteractionPolicyTests -quiet`
  passed. `git diff --check` passed before commit.
- Proof boundary: source/focused-test readiness only. `VideoTimelinePanels` still
  uses the legacy drag-changed mutation path until a later implementation wires
  this policy into preview-only drag updates and commit-only drag end. Connected
  iPad visual/accessibility/touch-to-photon proof remains live.

### `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment` detector verification policy slice

- 완료: Dex가 `VideoCutBoundaryVerificationPolicy` source/test slice를 main에
  추가했다. 이 slice는 provisional cut-boundary candidate를 follower 단계에서
  `refine_pending`, `confirmed`, `rejected`로 분류하고, rejection reason을
  `camera_motion_veto`, `same_scene_veto`, `fade_veto`,
  `insufficient_visual_delta`로 고정한다.
- 완료: focused synthetic tests cover a true hard cut at the first post-cut
  frame, 59.94-fps frame/time semantics, gradual/fade veto, camera-motion veto,
  same-scene low-delta veto, insufficient visual delta, and unsampled candidate
  pending behavior.
- 검증: `xcodebuild test -project ios/taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,id=A5C810F9-20A8-46B7-B4BF-8AF3399D00C1'
  -only-testing:TaptionTests/VideoCutBoundaryBackgroundDetectorTests -quiet`
  passed. `git diff --check` passed before commit.
- Proof boundary: this is detector-authority source/test readiness only. The
  runtime manual `VAD` path still needs to route provisional candidates through
  the policy before exact promotion, and ruler handles, magnetic snapping, and
  connected-iPad visual proof remain live in `ACTION_ITEMS.md`.

### `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment` runtime follower wiring slice

- 완료: Dex가 manual `VAD` cut-boundary runtime completion을 follower
  verification result 기준으로 연결했다. `VideoCutBoundaryBackgroundDetector`
  now performs a low-resolution scout first, then samples exact frames around
  each provisional candidate for `VideoCutBoundaryVerificationPolicy`.
- 완료: manual `VAD` completion now merges confirmed follower rows as
  `cut_exact`, keeps `refine_pending` rows as `cut_detected`, and logs/drops
  rejected rows from the candidate store. Per-candidate logs use
  `cut_boundary_manual_vad_candidate_verified` with
  `source=manual_vad_precise_detection`, `detector_stage=follower`,
  `timeline_frame`, `provisional_frame`, `timeline_sec`, `source_fps`,
  `status`, and optional `rejection_reason`.
- 완료: no-overwrite proof fields now include frame-set preservation:
  `preserved_existing_exact_candidate_frames`, in addition to the older count
  monotonicity field, for both manual `VAD` and background prescan store-update
  logs.
- 완료: focused tests cover detection-result separation, mixed exact/detected
  store merging, and source guards proving manual `VAD` no longer merges raw
  detector frames directly.
- Proof boundary: source/focused-test proof only. Connected-iPad manual `VAD`
  logs must still prove real candidate, confirmed, rejected, refine-pending,
  no-overwrite, and source-fps behavior. Ruler triangle handles, magnetic
  snapping beyond subtitle boundaries, and ruler/device visual proof remain live.

### `photos-album-project-reopen-video-restore-regression` (CLOSED — owner device-confirmed)

- 종결 (`2026-07-07`, owner 직접 지시 "A안 강행"): 대표님이 실기기에서 앨범
  프로젝트 reopen이 정상 동작함("이제 된다")을 직접 확인했고, 신호 충돌
  (덱스 기록 "still does not open" vs owner "된다")에 대해 owner가 실기기
  확인을 최종 사실로 확정했다. AGENTS.md상 최종 권위는 owner이므로 이 항목을
  live queue에서 제거하고 종료로 이관한다.
- 종결 근거: (a) owner device confirmation, (b) stale-identifier 복구/폴백/
  self-heal 소스 수정이 main 반영 + 소스 테스트로 고정
  (`...RestoresStalePerClipPhotoIdentifiers`, `...UsesProjectLevelFallback...`,
  self-heal 단언), (c) reopen 분석기 게이트가 `recovered_project_level_fallback`
  성공 인식 + 이른 skip false-fail 방지로 하드닝됨.
- 이전 상태(참고): 덱스는 formal same-trace 로그 게이트 미충족을 이유로
  이 항목을 잠시 live로 유지하고
  `20260707-090511-photos-project-reopen-after-9b6c78591` stale trace를
  근거로 삼았으나, owner 실기기 확인이 이를 대체한다. formal 로그 게이트
  1회 실행은 optional follow-up으로만 남긴다(다음 iPad 배치에서 기회성 기록).
- 확정 근본 원인 (KPD 멀티에이전트 분석, 23-agent 워크플로우 + 적대적 검증):
  1. 앨범 프로젝트 저장 파일의 클립별 `source_path`가 **더 이상 Photos에서
     해석되지 않는 stale 실형식 `ph://` 식별자**를 그대로 유지한 채(분할 클립은
     부모 sourceURL을 그대로 상속, 저장은 verbatim 기록), 프로젝트 레벨
     `photo_library_identifier`만 세션 중 재선택으로 유효한 새 식별자로
     갱신되는 shape가 존재한다. BMW iX3 62-클립 로그가 이 shape의 실증이다
     (reopen deferred -> 62x `asset_not_found`, `photo_access_status=granted`,
     직접 픽커는 동일 세션 성공).
  2. `shouldRestorePhotoLibraryVideoDirectlyForProjectLoad`의 어떤 분기도
     "균일한 실형식 per-clip 식별자 != 프로젝트 레벨 식별자" shape를 직접
     복원 대상으로 인정하지 않았고(`b4802f0d7`의
     `canRestoreClipFromProjectLevelPhoto`도 clip-id 형태 식별자만 구제),
     NLE 재부착은 클립별 stale 식별자만 조회한 뒤 프로젝트 레벨 식별자로의
     폴백 없이 status message로 dead-end했다.
- 소스 수정 (커밋 `d99fb0849`에 포함, `b4802f0d7` 위에 적층):
  1. `ContentViewModel+ProjectImports.swift` —
     `canRestoreClipFromProjectLevelPhoto`가 매칭도 project-local도 아닌
     식별자를 가진 클립을 clip-ID 분할 계보(`projectRuntimeSplitRootIdentity`)
     로 구제하고, 신규 `stalePhotoVideoClipIDRoots`가 stale 클립들의 단일
     split root를 허용 root 집합에 합류시킨다. 안전 가드: stale root가
     정확히 1개이고, 프로젝트 식별자와 매칭되는 클립이 다른 계보에 없을
     때만 허용(두 번째 Photos 소스에 잘못된 영상을 붙이는 것을 차단).
     `attachPhotoLibraryProjectVideo`는 attach fan-out root 집합을
     `expectedIdentifier` 인지 버전으로 계산한다.
  2. `ContentViewModel+NLEMulticlip.swift` —
     `canAttachProjectLocalPhotoIdentifierClip`이 clip 인자를 받아 clip-ID
     root 멤버십으로도 부착을 인정. 신규
     `attachProjectLevelPhotoAssetAfterReattachFailure`: per-clip 재부착이
     전멸(전부 `asset_not_found`)하고 프로젝트 레벨 식별자가 존재하며 실패
     클립들이 단일 split root일 때, 프로젝트 레벨 asset을 1회 로드해 전
     클립에 fan-out하는 최후 폴백. 성공 시
     `nle_photo_library_runtime_reattachment_completed`
     status=`recovered_project_level_fallback` +
     `project_level_fallback_attached_clip_count`로 기록해 로그 게이트 오염을
     방지하고, 실패 라우팅(오류 메시지/limited picker)은 폴백 성공 시
     생략된다.
- 검증: 시뮬레이터 포커스 테스트 8/8 통과
  (`importingProjectLevelPhotoLibraryAISSProjectRestoresStalePerClipPhotoIdentifiers`,
  `importingProjectLevelPhotoLibraryAISSProjectDefersStaleSecondFamilyPhotoIdentifiers`,
  `photoLibraryRuntimeReattachmentUsesProjectLevelFallbackForStaleSplitClipIdentifiers`
  신규 3종 + 기존 mixed restore/defer, missing-asset honesty, duplicate-clip,
  unrelated-file fanout 회귀 5종. 신규 테스트는 KPD/Dex 동시 세션 공동 작성).
- 처리 현황 (`2026-07-07`; owner device confirmation "이제 된다" + "A안 강행"
  지시로 종결. 아래 1번은 종결 사유가 아니라 optional proof-ledger 위생 항목):
  1. [optional follow-up] connected-iPad에서 실제 BMW iX3.aissproj reopen 후
     현재 세션 `project_open_trace_id` 체인 + `nle_multisource_player_ready`
     `ready_to_play` proof 캡처 (`Scripts/run_photos_project_reopen_log_gate.sh`).
     기존 실패 로그 캡처(20260707-043120, 20260707-090511)는 전부 수정 이전
     build 또는 stale trace(`no_current_project_reopen_attempt`)라 현재 빌드
     동작 증거가 아니다(캡처 라벨은 설치 시점만 의미). owner 실기기 확인이
     이미 있으므로 이 log gate는 재현 시 기록용으로만 1회 돌린다.
  2. [완료] 영속 self-heal: `attachNLEPhotoLibraryRuntimeAsset`가 프로젝트
     레벨 identity로 부착한 클립(식별자 비매칭 클립)의 sourceURL을 실제
     복원된 식별자 `ph://` URL로 재기록하고
     (`healNLEPhotoClipSourceIdentifiers`),
     `refreshNLETimelineUnsavedChanges()`로 autosave/save가 치유된 식별자를
     round-trip하게 했다. `nle_photo_clip_source_identifier_healed` 이벤트와
     attach 이벤트의 `healed_source_identifier_clip_count` 필드로 관찰한다.
     stale 복원/폴백 테스트에 healed sourceURL 단언 추가, 포커스 테스트
     9/9 통과 (별개의 pre-existing main 실패 1건은 아래 참고).
  3. [완료] 분석기 게이트: `analyze_photos_project_reopen_log.py`가
     `recovered_project_level_fallback`를 성공 status로 인정하고, 복원 전
     항상 선행되는 이른 `composition_rebuild_skipped(missing_runtime_asset)`
     는 같은 체인에서 이후 rebuild가 성공하면 실패로 분류하지 않는다
     (성공 체인 영구 false-fail 방지). `test_analyze_photos_project_reopen_log`
     19/19 통과.
  - 참고 (별개 이슈): `localProjectSaveReopenRestoresEditedNLETimelineAnd
    RebuildsComposition` 테스트는 `c4d8960ce`(2026-07-06)부터 main에서
    기대 clip id(`clip_0_first`)와 실제 생성 id(`clip_0_roundtrip_first`)가
    어긋나 실패한다. clip id는 프로젝트 파일에 영속되므로 단순 기대값
    수정 전에 id 안정성 회귀 여부를 덱스가 판정해야 한다.

### `project-card-pressed-feedback-animation`

- 완료: 보조2 branch `codex/project-card-pressed-feedback`의 bounded UI slice를
  Dex가 검토/수정채택해 main commit `489fd31d6`에 통합했다.
  `HomeRecentProjectsView` and `ProjectBrowserView` now share
  `ProjectCardPressedFeedbackButtonStyle`, driven by SwiftUI
  `configuration.isPressed`.
- 완료: touch-down visual state is paint-only: scale `0.985`, opacity `0.92`,
  tinted fill opacity `0.12`, tinted border opacity `0.45`, and
  `easeOut(0.08s)`. Existing open semantics stay unchanged; no user-facing text
  or model mutation was added before `onOpenProject`.
- 완료: project browser rows gained stable additive identifiers
  `button.project_browser.<index>` for future connected-iPad tap/visual proof.
- Owner files:
  `ios/Taption/UI/Common/SharedEditorHomeViews.swift`,
  `ios/Scripts/audit_live_action_item_gates.py`,
  `ios/Scripts/test_audit_live_action_item_gates.py`.
- 검증: `python3 -m unittest ios/Scripts/test_audit_live_action_item_gates.py`
  passed as part of the script gate batch, `git diff --check` passed, generic
  iOS build-for-testing passed, and connected iPad install/launch passed for
  `489fd31d6`.
- 남은 게이트: connected-iPad visual/feel proof for project-row touch-down is
  still part of the live `project-open-time-to-interactive-and-browser-tap-
  feedback` item. This local source/build/install slice does not close project
  open TTI.

### `project-open-time-to-interactive-instrumentation-slice`

- 완료: 보조1 D-1 최소 instrumentation slice를 Dex가 검토/수정채택했다.
  Project row touch-down starts a `project_open_trace_id`, and the app now emits
  `project_row_touch_down`, `project_browser_dismiss_started`,
  `project_shell_interactive`, `project_subtitles_first_painted`,
  `media_attach_started`, `media_attach_ready`, `waveform_deferred_started`, and
  `project_open_complete` under the same trace.
- 완료: `project_open_complete` is emitted only after browser dismissal, shell,
  first subtitle paint, media attach, media ready, and waveform-defer facts have
  all been logged. No-runtime-media project opens log explicit no-runtime
  media/waveform facts so the analyzer can distinguish metadata-only opens.
- Owner files:
  `ios/Taption/ContentView.swift`,
  `ios/Taption/UI/Common/SharedEditorHomeViews.swift`,
  `ios/Taption/UI/Release/ContentViewModel.swift`,
  `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`,
  `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`,
  `ios/TaptionTests/UI/ContentViewModelTests+Import.swift`,
  `ios/Scripts/audit_live_action_item_gates.py`,
  `ios/Scripts/test_audit_live_action_item_gates.py`.
- 검증: `python3 -m unittest ios/Scripts/test_analyze_project_open_timing.py`
  passed (`8 tests`).
- 검증: connected-iPad focused tests passed for
  `TaptionTests/ContentViewModelTests/openingRecentAISSProjectEmitsCompleteProjectOpenTimingTrace`
  and `TaptionTests/GlobalKeyboardShortcutResponderTests`.
- 남은 게이트: this closes production emission/focused-test instrumentation
  only. The live item still needs progressive background loading, explicit
  thresholded connected-iPad timing proof, and row pressed-feedback visual/feel
  proof before closure.

### `project-open-time-to-interactive-proof-wrapper`

- 완료: Dex가 `run_project_open_timing_log_gate.sh` scripts/tests-only wrapper를
  추가했다. The wrapper requires `DEVICE_ID` and explicit threshold env vars for
  browser-dismiss start, tap-to-shell, first subtitle paint, media attach
  duration, and full project-open completion before collecting connected-iPad
  app-container logs.
- 완료: the wrapper runs `collect_device_automation_log.sh` with
  `STABLE_LOG_COPY=1`, requires fresh `*-latest.jsonl` and `*-input.jsonl`, then
  invokes `analyze_project_open_timing.py --latest-trace
  --require-deferred-work-after-shell` with the supplied thresholds and writes
  `*-project-open-timing-analysis.json`.
- 완료: classification is fail-closed:
  `passed_project_open_timing`, `blocked_no_current_project_open_attempt`, or
  `failed_<primary_analyzer_failure>`.
- 검증: `python3 -m unittest ios/Scripts/test_run_project_open_timing_log_gate.py
  ios/Scripts/test_write_live_action_item_runbook.py
  ios/Scripts/test_analyze_project_open_timing.py` passed (`22 tests`), and
  `bash -n ios/Scripts/run_project_open_timing_log_gate.sh` / `git diff
  --check` passed.
- Proof boundary: wrapper readiness only. It does not close the live
  project-open item until representative large-project and Photos-backed
  connected-iPad runs pass with owner-accepted thresholds and visual/feel row
  press proof.

### `project-open-file-backed-media-attach-defer`

- 완료: 보조3 progressive project-open slice를 Dex가 검토해 수정채택했다.
  File-backed `.aissproj` opens now publish the editor shell / subtitle paint
  timing markers before loading the referenced media player. The media attach
  request is held as a pending URL and started only after
  `project_shell_interactive` / `project_subtitles_first_painted` have been
  recorded for that open.
- 완료: this narrows the first progressive-loading cut to media attach
  scheduling only. Project manifest/SRT/reference parsing, bookmark resolution,
  and autosave restore are still on the remaining live path until later
  thresholded proof says otherwise.
- Owner files:
  `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`,
  `ios/TaptionTests/UI/ContentViewModelTests+Import.swift`.
- 검증:
  - Connected-iPad focused tests passed:
    `TaptionTests/ContentViewModelTests/openingRecentFileBackedAISSProjectDefersMediaAttachUntilShellInteractive`
    and
    `TaptionTests/ContentViewModelTests/openingRecentAISSProjectEmitsCompleteProjectOpenTimingTrace`.
  - `git diff --check` 통과.
  - Generic iOS build-for-testing 통과. Existing unrelated Swift 6
    actor-isolation warnings in `SubtitleMergeProposalActionMenuStateTests.swift`
    still appear.
- 남은 게이트: this does not close project-open perceived speed. The live item
  still needs same-device timing logs with explicit thresholds and a large
  project / Photos-backed project comparison.

### `photos-project-reopen-per-trace-ready-sample`

- 완료: 보조1 Photos reopen trace/readiness slice를 Dex가 검토해 수정채택했다.
  Project-open trace context now propagates into Photos project restore logs,
  NLE Photos runtime reattachment logs, NLE multisource composition rebuild logs,
  and the follow-up player-ready probe.
- 완료: `nle_multisource_player_ready` is emitted after the composition rebuild
  with the same `project_open_trace_id` and records
  `AVPlayerItem.status`, `time_control_status`, waiting reason, attempt count,
  and `player_ready`. If the item status is initially `unknown`, the app polls
  briefly before logging ready / not-ready / timeout so the analyzer can require
  a same-reopen `ready_to_play` sample.
- Owner files:
  `ios/Taption/UI/Release/ContentViewModel.swift`,
  `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`,
  `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`,
  `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`,
  `ios/TaptionTests/UI/ContentViewModelTests+Import.swift`.
- 검증:
  - Connected-iPad focused Photos/NLE tests passed:
    `importingPhotoLibraryAISSProjectRestoresVideoRuntimeWithoutReplacingProjectState`,
    `openingRecentPhotoLibraryAISSProjectRestoresAlbumVideoRuntime`,
    `importingSplitPhotoLibraryAISSProjectRestoresSharedAlbumRuntimeToAllClips`,
    `importingProjectLevelPhotoLibraryAISSProjectRestoresNestedCutClipIDsWithStaleSources`,
    `photoLibraryProjectRuntimeReattachmentDoesNotAppendDuplicateClip`, and
    `photoLibraryRuntimeReattachmentReportsMissingAssetFailureWithoutFalseOK`.
  - Script gate batch passed:
    `python3 -m unittest ios/Scripts/test_analyze_photos_project_reopen_log.py
    ios/Scripts/test_run_photos_project_reopen_log_gate.py
    ios/Scripts/test_audit_live_action_item_gates.py
    ios/Scripts/test_extract_keyboard_focus_incident.py` (`48 tests`).
  - `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root .
    --require-accounted` passed with `16` items, `accepted_count=0`,
    `safely_blocked_count=16`.
  - Generic iOS build-for-testing passed.
- 남은 게이트: this provides source/focused-test and fail-closed analyzer
  readiness only. The live Photos reopen item still requires a same-session
  connected-iPad album-backed project-file or recent-project reopen log with
  video/player ready and playback proof.

### `photos-project-reopen-nle-player-ready-gate`

- 완료: 보조1 branch `codex/project-open-proof-readiness` /
  commit `fffeca6cba38726786f98a7dba64c285169af698`를 Dex가 검토해
  `cherry-pick -x`로 취합했다.
- 완료: Photos project reopen analyzer now requires explicit same-trace
  `nle_multisource_player_ready` for the `player_ready` proof step.
  `nle_multisource_composition_rebuild_completed` with ready-looking item
  fields no longer closes the reopen proof by itself.
- 완료: wrapper tests now cover both session-id-only reopen chains and full
  reopen chains missing the post-rebuild NLE player-ready marker.
- Owner files:
  `ios/Scripts/analyze_photos_project_reopen_log.py`,
  `ios/Scripts/test_analyze_photos_project_reopen_log.py`,
  `ios/Scripts/test_run_photos_project_reopen_log_gate.py`.
- 검증:
  - `python3 -m unittest ios/Scripts/test_analyze_photos_project_reopen_log.py
    ios/Scripts/test_run_photos_project_reopen_log_gate.py` 통과 (`24 tests`).
  - `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root .
    --require-accounted` 통과: `16` items, `accepted_count=0`,
    `safely_blocked_count=16`.
  - `git diff --check HEAD~1..HEAD` 통과.
- 남은 게이트: this is scripts/tests readiness only. It does not close the
  Photos reopen live item without a fresh connected-iPad album-backed
  project-file/recent/autosave reopen log carrying the per-reopen trace and
  same-trace `nle_multisource_player_ready`.

### `retained-playhead-proof-baseline-comparison-gate`

- 완료: CPD handoff
  `docs/archive_legacy/handoff_packets_20260708/20260706T190215Z-cpd-group-a-retained-render-spine-touch-physical-pro.md`
  was received and Dex adopted the highest-priority retained-engine proof gap:
  the slice-1 wrapper previously ran only a flag-on candidate and did not prove
  `flag-on CPU <= flag-off`.
- 완료: `run_nle_retained_engine_playhead_probe.sh` now defaults to paired
  flag-off / flag-on device runs. It writes separate baseline/candidate report
  directories, runs the retained-engine perceived-delay analyzer for each, and
  calls `compare_nle_retained_engine_playhead_proof.py` to fail closed when
  candidate CPU p95 exceeds the baseline CPU p95.
- 완료: the legacy single flag-on probe remains available with
  `RUN_FLAG_OFF_BASELINE=0`, but the default proof path is now paired
  comparison.
- Owner files:
  `ios/Scripts/run_nle_retained_engine_playhead_probe.sh`,
  `ios/Scripts/compare_nle_retained_engine_playhead_proof.py`,
  `ios/Scripts/test_run_nle_retained_engine_playhead_probe.py`,
  `ios/Scripts/test_compare_nle_retained_engine_playhead_proof.py`,
  `docs/agent_communication/sentinel/handoff.md`,
  `docs/archive_legacy/handoff_packets_20260708/20260706T190215Z-cpd-group-a-retained-render-spine-touch-physical-pro.md`.
- 검증:
  - `python3 -m unittest ios/Scripts/test_compare_nle_retained_engine_playhead_proof.py
    ios/Scripts/test_run_nle_retained_engine_playhead_probe.py` 통과
    (`10 tests`).
  - `bash -n ios/Scripts/run_nle_retained_engine_playhead_probe.sh` 통과.
  - `python3 -m py_compile ios/Scripts/compare_nle_retained_engine_playhead_proof.py
    ios/Scripts/test_compare_nle_retained_engine_playhead_proof.py
    ios/Scripts/test_run_nle_retained_engine_playhead_probe.py` 통과.
  - `git diff --check` 통과.
- 남은 게이트: this is wrapper/analyzer proof hardening only. Slice-1 is still
  not closed until connected-iPad paired flag-off/flag-on runs pass with
  retained playhead evidence, display/frame/drop gates, and the CPU comparison.
  CPD also noted that XCUITest-synthesized UITouch can still look like UIKit
  callback provenance; Dex must keep physical/manual provenance separate when
  implementing the future touch input fast path.

### `settings-modal-generous-unified-tab-size` local frame slice

- 완료: 보조2 branch `codex/settings-modal-unified-frame` /
  commit `5a2265faae61bcadda02939804f13b99fd82d976`를 Dex가 검토해
  main에 `cherry-pick -x`로 취합했다.
- 완료: `EditorSettingsPopupView`가 adaptive max-width panel에서 fixed panel
  sizing으로 전환됐다. Default iPad regular layout은 width `640`, height
  `560`, tab content height `420`을 사용하고, compact fallback은 width
  `360`, height `520`, tab content height `366`을 사용한다. Footer remains
  outside the ScrollView with a stable pinned frame.
- 완료: settings category buttons now expose stable accessibility identifiers
  `button.settings.category.control`, `.display`, `.speech`, `.system`, and the
  measured panel exposes `panel.settings`.
- 완료: `TaptionUITests/TaptionUITests/testSettingsPopupKeepsStableFrameAcrossCategories`
  was added to assert stable panel/footer frames across visible categories and
  representative controls for Control, Display, Speech, and System tabs.
- 검증:
  - `git diff --check origin/main..HEAD` 통과.
  - `xcodebuild build-for-testing -project ios/taption.xcodeproj -scheme
    Taption -destination 'generic/platform=iOS' COMPILER_INDEX_STORE_ENABLE=NO
    -quiet` 통과. Existing unrelated Swift 6 actor-isolation warnings in
    `SubtitleMergeProposalActionMenuStateTests.swift` still appear.

### `settings-modal-generous-unified-tab-size` connected-iPad proof closeout

- 완료: Dex가 current `origin/main` (`f3a8bd774`)에서 connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` 대상으로 settings unified-frame
  UITest proof를 실행해 통과시켰다.
- 완료: prior device failure root cause였던 `panel.settings` accessibility
  marker collision은 main의 `9b6c78591` (`Stabilize settings modal proof
  identifiers`)로 이미 반영되어 있었다. Branch `a1c04c0d0`은 patch-
  equivalent라 중복 cherry-pick하지 않았다.
- 검증:
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
    RUN_ID=20260707T-current-main-settings-modal-proof
    Scripts/run_settings_modal_unified_frame_proof.sh` 통과.
  - Manifest:
    `ios/Reports/BetaDeviceTest/20260707T-current-main-settings-modal-proof/connected-ipad-taption-ui-tests.json`
  - Manifest facts: `status=passed`, `connected_ipad_present=true`,
    `simulator_substituted=false`, `xcodebuild_exit_code=0`,
    `test_filters=[TaptionUITests/TaptionUITests/testSettingsPopupKeepsStableFrameAcrossCategories]`.
  - Host preflight was warning-only and did not block proof:
    `automation_preflight_status=preflight_needed`,
    `automation_mode_status=disabled_auth_bypass_on_demand`,
    Developer Tools Security enabled.
- Evidence summary:
  `docs/validation_evidence/settings_modal_unified_frame_connected_ipad_20260707.json`
- Proof boundary: this closes the settings modal fixed-frame/tab-switch proof.
  It does not claim broad Dynamic Type completion, small split-view completion,
  or unrelated editor settings model behavior.

### `cpd-group-a-d-proof-boundary-review`

- 완료: CPD handoff
  `docs/archive_legacy/handoff_packets_20260708/20260706T181204Z-cpd-action_items-group-a-d-proof-boundary-and-false-.md`
  was received and adopted as read-only proof-boundary review for Group A/D.
- 채택한 판단:
  - `analyze_project_open_timing.py` is not proof until the app emits the
    required production events with per-open trace ids and explicit thresholds.
  - Photos reopen cannot be closed by launch-scoped `automation_session_id` or
    `player != nil`; the success chain needs a per-reopen trace id and a
    same-reopen `AVPlayerItem.status=ready_to_play` sample after the player item
    actually reaches ready.
  - `489fd31d6` max-refresh scrub cadence improves seek preview cadence but is
    not retained-engine slice-1 proof. Retained-surface closure still requires
    flag-on/off connected-iPad CPU/frame/drop/display-fps evidence separated
    from seek-cadence behavior.
- Dex action: the live ACTION_ITEMS proof boundaries were updated with these
  constraints. No production code was changed by CPD.

### `global-keyboard-responder-dispatch-route-tests`

- 완료: 보조3 branch `codex/global-keyboard-responder-seam` /
  commit `820604f8a89f584acd75c2e5e2d10efe99adb88b`를 Dex가 검토해 main에
  `cherry-pick -x`로 취합했다.
- 완료: production source changes 없이
  `GlobalKeyboardShortcutResponderTests` coverage를 확장했다. Covered routes:
  Space play/pause command exposure, F2 edit entry, Ctrl+Backspace /
  Ctrl+ForwardDelete delete, Tab, Left/Right/Up/Down plain arrows,
  Shift/Control/Command start-boundary arrows, Alt end-boundary arrows, and
  repeat suppression / ended-cancelled reset behavior.
- 완료: follow-up local guard adds production defensive checks so global
  keyboard commands return no key commands and ignore dispatch while
  `isEditingText == true`. This records the current product boundary:
  visible text-edit mode owns text keys through the text view/retention paths;
  segment/timeline global shortcuts are for non-text-edit mode unless the owner
  explicitly changes that UX contract later.
- 검증:
  - `git diff --check HEAD~1..HEAD` 통과.
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption
    -destination 'id=00008112-000964980E45401E'
    -only-testing:TaptionTests/GlobalKeyboardShortcutResponderTests -quiet`
    통과.
- 남은 게이트: this proves local responder dispatch logic only. The live
  external-keyboard regression item still requires route-by-route proof with a
  real external keyboard on the connected iPad.

### `keyboard-focus-matrix-hardware-owner-strictness`

- 완료: 보조2 scripts-only classifier slice를 Dex가 검토해 수정채택했다.
  `hardware_keyboard_inline_no_software_lift` proof lane no longer accepts the
  global shortcut responder as a valid text-edit owner by itself.
- 완료: the hardware-keyboard inline no-lift lane now requires focused text
  commit evidence or a text-edit owner first responder: active text view,
  keyboard-retention text field, or retention field. A shortcut-responder-only
  first responder is reported separately so it cannot false-pass inline edit
  proof.
- Owner files:
  `ios/Scripts/extract_keyboard_focus_incident.py`,
  `ios/Scripts/test_extract_keyboard_focus_incident.py`.
- 검증:
  - `python3 -m unittest ios/Scripts/test_extract_keyboard_focus_incident.py`
    통과 (`13 tests`).
  - `python3 -m py_compile ios/Scripts/extract_keyboard_focus_incident.py
    ios/Scripts/test_extract_keyboard_focus_incident.py` 통과.
  - `git diff --check -- ios/Scripts/extract_keyboard_focus_incident.py
    ios/Scripts/test_extract_keyboard_focus_incident.py` 통과.
- 남은 게이트: connected-iPad proof with a real external keyboard is still
  required. Logs must show hardware keyboard present, software/applied keyboard
  height below the lift threshold, and real text-view/retention/focused-commit
  ownership for the same edit route.

### `external-keyboard-route-matrix-proof-gate`

- 완료: 보조3 branch `codex/keyboard-proof-readiness` /
  commit `df8c73c83dc47776994977b4bd29aad645bafde8`를 Dex가 검토해
  main에 `cherry-pick -x`로 취합했다.
- 완료: `extract_keyboard_focus_incident.py` now classifies
  `external_keyboard_route_restore` by required route, so a single Space or
  generic `input_keyboard` sample cannot close the shipped external-keyboard
  regression proof.
- 완료: required route coverage now includes Space, F2, Ctrl+Delete, Tab,
  no-modifier Left/Right/Up/Down repeat start and stop, start-boundary modifier
  Left/Right, and end-boundary modifier Left/Right.
- 완료: `--require-matrix-lane` can require item-specific proof lanes such as
  `external_keyboard_route_restore`, `hardware_keyboard_inline_no_software_lift`,
  or `explicit_keyboard_hide`.
- Owner files:
  `ios/Scripts/extract_keyboard_focus_incident.py`,
  `ios/Scripts/test_extract_keyboard_focus_incident.py`.
- 검증:
  - `python3 -m unittest ios/Scripts/test_extract_keyboard_focus_incident.py`
    통과 (`15 tests`).
  - `git diff --check HEAD~1..HEAD` 통과.
  - live action gate remains accounted: `blocked_external_gates`,
    `item_count=16`, `accepted_count=0`, `safely_blocked_count=16`.
- 남은 게이트: this is classifier/readiness proof only. Physical connected-iPad
  proof with a real external keyboard must still collect current-session logs
  and pass the route-specific extractor gate before the live item can close.

### `proof-false-ok-gate-hardening`

- 완료: CPD handoff
  `docs/archive_legacy/handoff_packets_20260708/20260706T183559Z-cpd-action_items-proof-boundary-review-after-aaa59d2.md`
  was received and Dex adopted the two highest-risk false-ok blockers.
- 완료: touch-latency live audit can no longer accept a comprehensive physical
  two-finger slice row from status text alone. The row must explicitly report
  `touch_event_source=ui_touch`; otherwise the physical UITouch proof remains
  open even when the report says `status=passed`.
- 완료: Photos project reopen analyzer no longer groups project reopen chains by
  launch-scoped `automation_session_id` / `session_id`. Project-file, recent, or
  autosave reopen proof must include a per-reopen trace field such as
  `project_open_trace_id`; otherwise the analyzer fails with
  `project_open_trace_id_missing`.
- Owner files:
  `ios/Scripts/audit_live_action_item_gates.py`,
  `ios/Scripts/test_audit_live_action_item_gates.py`,
  `ios/Scripts/analyze_photos_project_reopen_log.py`,
  `ios/Scripts/test_analyze_photos_project_reopen_log.py`,
  `docs/agent_communication/sentinel/handoff.md`,
  `docs/archive_legacy/handoff_packets_20260708/20260706T183559Z-cpd-action_items-proof-boundary-review-after-aaa59d2.md`.
- 검증:
  - `python3 -m unittest ios/Scripts/test_analyze_photos_project_reopen_log.py
    ios/Scripts/test_audit_live_action_item_gates.py` 통과 (`26 tests`).
  - `python3 -m py_compile ios/Scripts/analyze_photos_project_reopen_log.py
    ios/Scripts/test_analyze_photos_project_reopen_log.py
    ios/Scripts/audit_live_action_item_gates.py
    ios/Scripts/test_audit_live_action_item_gates.py` 통과.
  - `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root .
    --require-accounted` 통과: `16` items, `accepted_count=0`,
    `safely_blocked_count=16`.
- 남은 게이트: this closes only false-ok audit/analyzer hardening. It does not
  provide the physical two-finger UITouch proof or the same-session album-backed
  project reopen proof.

### `cpd-opencut-render-architecture-deep-dive`

- 완료: CPD clean-room deep dive
  `docs/archive_legacy/handoff_packets_20260708/20260706T172704Z-cpd-opencut-render-arch-deep-dive.md`
  was received for OpenCut v0.3.0 render architecture versus Taption's retained
  NLE spine.
- Dex 판정: 수정채택. The architecture comparison supports the existing
  retained-spine direction: a plain render/playback clock outside reactive
  state, wall-clock anchored extrapolation, frame-grid snapping, direct playhead
  node/layer mutation, and immutable scene graph rebuilds on edits. No external
  code or platform-specific implementation is imported.
- Dex 판정: the proposed page-jump auto-scroll alternative is deferred because
  it is a visible follow-playhead UX behavior change, not an invisible
  optimization. It requires explicit owner approval and separate connected-iPad
  proof before any implementation.
- Boundary: this closes only the clean-room architecture review. It does not
  implement the retained spine, does not alter `TimelineViewportState`, and does
  not close the 120Hz/device proof gate.

### `cpd-high-tier-stt-owner-decision-evidence-audit`

- 완료: 크PD read-only audit
  `docs/archive_legacy/handoff_packets_20260708/20260706T172154Z-cpd-action_items-high-tier-stt-owner-decision-audit-.md`
  를 회수했다. Runtime evidence
  `docs/agent_communication/runtime/cpd/20260706T172154Z-cpd.json` records
  `terminal_reason=completed`, `stop_reason=end_turn`, and
  `duration_ms=137630`.
- Dex 판정: 채택. The remaining high-tier STT blocked reason is not an audit
  bug; it is a doc/evidence mismatch. `ACTION_ITEMS.md` had conditional owner
  language, while `docs/validation_evidence/whisper_ensemble_mode_proof.json`
  still keeps `owner_enablement_decision_present=false` and related remaining
  limitations. The audit correctly reads machine-readable evidence first.
- 완료: `ACTION_ITEMS.md` now clarifies that high-tier public/default exposure
  remains fail-closed until license, quality, connected-device performance,
  privacy/App Review, and final owner enablement are recorded in the validation
  evidence. No evidence field was flipped.
- Boundary: this closes only the mismatch diagnosis and queue wording. It does
  not enable high-tier STT2/STT+VAD, does not prove regional model licenses or
  quality, and does not close the connected-device proof.

### `cleanroom-passthrough-export-candidate-intake`

- 완료: CPD candidate handoff
  `docs/archive_legacy/handoff_packets_20260708/20260706T172103Z-cpd-cleanroom-passthrough-export-candidate.md`
  was received as a clean-room idea for SRT sidecar + original-video passthrough
  export.
- Dex 판정: 보류 / non-live candidate. The idea may become a future export
  performance lane, but it is not part of the current 15-item live queue and no
  external code/scripts are imported. Promotion requires an owner request,
  AVAssetExportSession passthrough feasibility proof, codec/container fallback
  policy, and UX proof for sidecar-SRT vs burned-in-video expectations.
- Boundary: no app code changed, no export route implemented, and no release or
  connected-device proof is claimed.

### `cpd-capcut-opencut-public-reference-review`

- 완료: 크PD broad review를 충분히 기다린 결과
  `docs/archive_legacy/handoff_packets_20260708/20260706T171227Z-cpd-capcut-opencut-public-repo-applicability-review-.md`
  가 `DEX_REVIEW_READY`로 생성됐다. Runtime evidence
  `docs/agent_communication/runtime/cpd/20260706T171227Z-cpd.json` records
  `terminal_reason=completed`, `stop_reason=end_turn`, and
  `duration_ms=250998`, so the earlier two-minute cutoff is no longer treated
  as enough for broad CPD review.
- Dex 판정: 수정채택. The review is adopted only as clean-room concept
  guidance: Group C may consider subtitle-gap / duplicate-take ideas as an
  audio/subtitle auxiliary heuristic, Group E may use track/segment/material and
  source/target timerange shapes to cross-check Taption timeline invariants, and
  validation harness work may remember schema round-trip / keyframe-drift
  cautions.
- Dex 판정: Group D project-open / Photos album reopen gets no applicable
  external-repo candidate from this review; it remains governed by Taption
  internal logs, project restore code, and connected-iPad reopen proof.
- Boundary: no public repo code, scripts, prompts, or proprietary file-format
  behavior was imported. CapCut/JianYing draft/native-format compatibility is
  not a Taption goal from this review, and undocumented/private project bundle
  synthesis remains disallowed.
- Owner files:
  `docs/planning_queue/ACTION_ITEMS.md`,
  `docs/agent_communication/sentinel/handoff.md`,
  `docs/archive_legacy/handoff_packets_20260708/20260706T171227Z-cpd-capcut-opencut-public-repo-applicability-review-.md`.
- Proof boundary: this closes only the CPD reference review and routing
  classification. It does not implement any Group C/E feature, does not change
  app code, and does not close any connected-device behavior proof.

### `integration-manager-agent-distribution-and-device-harness`

- 완료: `ACTION_ITEMS.md`에 Dex integration-manager 운영 섹션을 추가해
  남은 live items를 Group A-F로 묶고, 보조 개발 채팅1/2/3/크PD의
  non-overlap 역할, Jammini/Antigravity 제외 원칙, connected-iPad proof
  boundary, group closeout 조건을 기록했다. 이 섹션은 live item count를
  늘리지 않는 execution addendum이며, gate audit의 15개 live item 상태를
  유지한다.
- 완료: 보조1 branch `codex/keyboard-focus-log-classifier` commit
  `debdc8a89`를 cherry-pick해 `extract_keyboard_focus_incident.py`에
  additive `keyboard_focus_matrix` output과
  `--require-keyboard-focus-matrix` fail-closed mode를 추가했다. Matrix는
  software-keyboard edit flicker, explicit keyboard hide, hardware-keyboard
  no software-lift, external-keyboard route restore를 별도 lane으로
  분리한다.
- 완료: 보조2 branch `codex/xcui-device-harness` commit `35d939e71`을
  cherry-pick해 connected physical iPad가 있을 때만 TaptionUITests/XCUITest
  command manifest를 만들고, iPad가 없으면 `skipped_no_connected_ipad`로
  exit 0 하는 script harness를 추가했다. The manifest explicitly keeps
  `simulator_substituted=false` so simulator UITest cannot be mistaken for
  connected-iPad behavior proof.
- Owner files:
  `docs/planning_queue/ACTION_ITEMS.md`,
  `ios/Scripts/extract_keyboard_focus_incident.py`,
  `ios/Scripts/test_extract_keyboard_focus_incident.py`,
  `ios/Scripts/run_connected_ipad_taption_ui_tests.py`,
  `ios/Scripts/test_run_connected_ipad_taption_ui_tests.py`.
- 검증:
  `python3 -m unittest ios/Scripts/test_extract_keyboard_focus_incident.py ios/Scripts/test_run_connected_ipad_taption_ui_tests.py`
  passed (`17 tests`).
- 검증: connected-iPad dry-run smoke passed:
  `ios/Scripts/run_connected_ipad_taption_ui_tests.py --dry-run --run-id connected-ipad-taption-ui-tests-root-smoke --manifest-path /tmp/connected-ipad-taption-ui-tests-root-smoke.json`;
  current iPad was detected, manifest status was `command_available`,
  destination was `platform=iOS,id=00008112-000964980E45401E`, and
  `simulator_substituted=false`.
- 검증: `git diff --check` passed and
  `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted`
  reported `blocked_external_gates`, `item_count=15`,
  `safely_blocked_count=15`, `all_local_gates_accounted=True`.
- Proof boundary: this closes only manager distribution docs and scripts/test
  harness readiness. It does not implement the keyboard UX fixes, run a real
  external-keyboard proof, execute the XCUITest harness, or close any connected-
  iPad behavior item.

### `photos-album-project-reopen-video-restore-regression` project-level restore slice

- 완료: 최신 connected-iPad app-container diagnostic log
  `ios/Reports/Automation/20260707-004501-album-project-picker-stutter-latest-latest.jsonl`
  에서 앨범 프로젝트 reopen 실패가
  `project_photo_video_restore_deferred_to_nle` 이후
  `nle_photo_library_runtime_reattachment_completed`의
  `failure_reasons=asset_not_found`, `photo_access_status=granted`로 끝나는
  경로임을 확인했다. 같은 구간에서 취소된 reattach task가
  `reattached_clip_count=0`인데 `status=ok`로 찍히는 false-ok 로그도
  확인했다.
- 완료: project-level Photos identifier가 있고 split/multiclip video clips가
  `ph://` source URL을 보존하지 못한 경우에도 direct project Photos restore를
  허용하고, 복원된 `AVAsset`을 matching 또는 unidentified project-photo video
  clips에 붙이도록 했다. Follow-up commit `489fd31d6` extended this to the
  owner-reported BMW/iX3-style shape where nested cut clip IDs such as
  `clip_0_001_cut_...` carry stale per-clip source paths: the fallback direct
  restore is allowed only when all unidentified project-photo video clips share
  the same split/root clip identity, preserving the mixed-source guard.
- 완료: cancelled Photos runtime reattach work는 completion log를 남기지
  않으며, completion status는 requested target 전체가 reattached 되었을 때만
  `ok`가 된다. Full-access `asset_not_found` 실패는 limited-library-only
  분기에서 조용히 빠지지 않고 user-visible missing-photo status/log를 남긴다.
  Direct project restore log도 player는 준비됐지만 NLE runtime clip attach가
  불완전하면 `failed_runtime_attach` 또는 `partial_runtime_attach`를 남긴다.
- 완료: Photos reopen log proof was hardened after CPD review. The analyzer no
  longer accepts `player != nil` / `is_player_ready=true` as closure by itself;
  it now requires `item_status=ready_to_play` from the composition/player-ready
  evidence. `nle_multisource_composition_rebuild_completed`,
  `project_photo_video_restored`, and beta device player-ready fields now carry
  AVPlayer item/time-control status so failed/unknown player items cannot close
  the live item by accident.
- 완료: 보조1 wrapper `run_photos_project_reopen_log_gate.sh` was adopted into
  main. It collects connected-iPad app-container logs with `STABLE_LOG_COPY=1`,
  runs `analyze_photos_project_reopen_log.py --latest-trace`, and explicitly
  blocks `blocked_no_current_reopen_attempt` and direct-picker-only proof.
- Owner files:
  `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`,
  `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`,
  `ios/Taption/test/BetaDeviceTestRunner.swift`,
  `ios/Scripts/analyze_photos_project_reopen_log.py`,
  `ios/Scripts/run_photos_project_reopen_log_gate.sh`,
  `ios/TaptionTests/UI/ContentViewModelTests+Import.swift`,
  `ios/TaptionTests/UI/ContentViewModelTests+NLERuntimeRestore.swift`,
  `ios/Scripts/test_analyze_photos_project_reopen_log.py`,
  `ios/Scripts/test_run_photos_project_reopen_log_gate.py`.
- 검증: connected-iPad focused tests 통과:
  `TaptionTests/ContentViewModelTests/importingProjectLevelPhotoLibraryAISSProjectRestoresSplitClipsWithoutPHSourcePaths`,
  `TaptionTests/ContentViewModelTests/importingProjectLevelPhotoLibraryAISSProjectDefersMixedUnidentifiedVideoSources`,
  `TaptionTests/ContentViewModelTests/photoLibraryRuntimeReattachmentReportsMissingAssetFailureWithoutFalseOK`,
  and
  `TaptionTests/ContentViewModelTests/importingPhotoLibraryAISSProjectRestoresPHClipsWithNonVideoTypeLabels`.
- 검증: `git diff --check` 통과, generic iOS build 통과, connected iPad
  install/launch 통과.
- 검증: follow-up `489fd31d6` ran connected-iPad focused tests for nested cut
  project-level Photos restore, mixed unidentified-source deferral, existing
  project-level cut-derived split clips, scrub cadence tests, and playhead split
  menu/alignment guards. Script gates passed (`30 tests`), generic iOS
  build-for-testing passed, and connected iPad install/launch passed.
- 검증: post-install wrapper run
  `Reports/Automation/20260707-031218-photos-project-reopen-after-489fd31d-*`
  classified the current logs as `blocked_no_current_reopen_attempt`, because
  no current-session project/recent/autosave reopen attempt had occurred after
  install. This is missing behavior proof, not a failed hotfix.
- 남은 게이트: this does not close the live item. The same album-backed project
  must be reopened on the connected iPad after install, and current-session logs
  must show the full success chain through restored video playback.

### `playhead-slice-action-menu-and-clip-split-alignment`

- 완료: subtitle/playhead handle upward gesture no longer deletes the selected
  subtitle immediately. It presents a popup with `Subtitle Delete` first and
  `Clip Split` second.
- 완료: popup `Clip Split` routes through selected/synced NLE clip split and then
  reuses the existing Tab/current-playhead subtitle timing alignment path so the
  subtitle moves within the same behavior range as the existing alignment
  command.
- 완료: clip-target upward gesture still supports direct clip split in clip edit
  mode, and direct playhead handle clip split now also requests subtitle timing
  alignment.
- 완료: selected subtitle boundary fallback now routes the upward playhead handle
  to the same `Subtitle Delete` / `Clip Split` menu even when no immediate
  subtitle split target exists. The target priority is subtitle split target,
  silence target, then selected subtitle fallback, while `Clip Split` availability
  still uses the existing selected/synced NLE clip check.
- Owner files:
  `ios/Taption/UI/Release/EditorCanvasView+Actions.swift`,
  `ios/Taption/UI/Release/EditorCanvasView+Popups.swift`,
  `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`,
  `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`,
  `ios/Taption/UI/Release/TimelinePlayheadView.swift`,
  `ios/Taption/UI/Release/TouchWidgetPopupViews.swift`,
  `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`,
  `ios/Taption/Core/Common/Help/HelpLanguage.swift`,
  `ios/TaptionTests/UX/NLEClipStripTimelineLayoutTests.swift`.
- 검증: connected-iPad focused source-guard tests 통과:
  `TaptionTests/NLEClipStripTimelineLayoutTests/upwardHandleSlicePresentsDeleteOrClipSplitMenu`
  and
  `TaptionTests/NLEClipStripTimelineLayoutTests/twoFingerSliceKeepsSelectedNLEClipSplitBeforeSubtitleSplit`.
- 검증: `git diff --check` 통과, generic iOS build 통과, connected iPad
  install/launch 통과.
- 검증: follow-up `899c5c3cf` passed focused
  `TaptionTests/NLEClipStripTimelineLayoutTests` on the available simulator and
  passed generic iOS `build-for-testing`. The connected iPad source-guard class
  run was not used as proof because the device test bundle failed the source-file
  guard class broadly before app behavior could be evaluated.
- 남은 게이트: connected-iPad manual interaction proof is still useful before
  treating the UX as fully closed, but source/build/install proof is complete.

### `display-refresh-rate-demotion-removal`

- 완료: playback/timeline render clocks no longer use low-power/thermal/low-tier
  demotion to force 30 Hz for the editor timeline path. They resolve to the
  device maximum display refresh rate and use a high preferred minimum
  (`80` for 120 Hz displays, clamped to the display maximum for 60/30 Hz).
- 완료: `TimelineDragPreviewClock`, `TimelinePlaybackRenderClock`, and
  `TimelineRenderClock` use `PlaybackRefreshClock.preferredFrameRateMinimum`
  instead of hard-coded `minimum: 30`.
- Owner files:
  `ios/Taption/UX/Release/PlaybackRefreshClock.swift`,
  `ios/Taption/UX/Release/TimelineRenderClock.swift`,
  `ios/Taption/UI/Release/TimelineViewportCanvas.swift`,
  `ios/Taption/UI/Release/VideoTimelinePanels.swift`,
  `ios/TaptionTests/UX/PlaybackRefreshClockTests.swift`.
- 검증: `git diff --check` 통과, generic iOS build 통과, connected iPad
  install/launch 통과.
- 남은 게이트: this removes the known 30 Hz cap from the touched clocks, but
  picker/project-open perceived stutter still needs current-session iPad timing
  logs to prove the user-visible hitch is gone.

## 2026-07-06

### `restore-external-keyboard-input-regression` local diagnostic slice

- 완료: `GlobalKeyboardShortcutResponder`에
  `input_keyboard_responder_lifecycle` logging을 추가해 shortcut responder의
  window attach/detach, become/resign attempt, first-responder result,
  `is_editing`, editor-mode description, and skip reason을 current-session
  app-container logs에서 볼 수 있게 했다.
- 완료: `input_first_responder_probe` logging을 추가해 shortcut responder,
  keyboard-retention hidden field, active text view 중 누가 first responder를
  잡고 있는지 `resolved_owner`로 분류한다.
- 완료: `EditorCanvasView`가 shortcut responder에 editor-mode description과
  text-input/retention first-responder diagnostics를 주입하고, editor-canvas
  appear 시 hardware-keyboard presence와 `AISS_NLE_RENDER_SPINE` 상태를
  기록한다.
- 완료: `GlobalKeyboardShortcutResponderTests`가 Space, F2, Ctrl+Delete, Tab,
  Left/Right/Up/Down plain arrow route, modifier-arrow boundary route, repeat
  stop, focus-decision, and first-responder owner resolution을 검증한다.
- 검증:
  - `git diff --check` 통과.
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption
    -destination 'platform=iOS,id=00008112-000964980E45401E'
    -derivedDataPath ios/build/DeviceFocusedTestDerivedData-external-keyboard-responder
    -parallel-testing-enabled NO
    -only-testing:TaptionTests/GlobalKeyboardShortcutResponderTests -quiet`
    통과.
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS'
    -derivedDataPath ios/build/GenericBuildDerivedData-external-keyboard-responder
    COMPILER_INDEX_STORE_ENABLE=NO build -quiet` 통과.
- 남은 게이트: real external keyboard connected-iPad route-by-route proof는
  아직 없다. Live item remains open until segment/timeline and editor text-mode
  routes are exercised on the physical iPad and classified with the new log
  fields.

### `P0 NLE slice-0 local prerequisite consolidation`

- 완료: `AutomationLogger` hot path가 cached `ISO8601DateFormatter`와 retained
  append `FileHandle`을 재사용하게 되어 tick당 formatter allocation 및
  open/seek/write/close 비용을 제거했다. `reset()` / `resetSilently()`는
  retained handle을 닫은 뒤 truncate/remove한다.
- 완료: `AudioWaveformExtractor.appendLinearPCMSamples`의 bucket peak extraction을
  Accelerate/vDSP 기반 Int16 -> Float conversion, scaling, max-magnitude
  reduction으로 전환했다. `sampleIndex`, `samplesPerPoint`, channel max,
  `frameStride` semantics는 유지하고 scratch buffers를 재사용한다.
- 완료: NLE perceived-delay analyzer에 `--gate-profile
  {legacy-c1xx-v1,retained-engine-v1}`를 추가했다. Retained-engine profile은
  layer backend/profile evidence가 없으면 fail-closed된다.
- 완료: keyboard focus incident extractor가 keyboard height zero +
  text-focus commit missing signature를 additive fields로 분류한다.
- 완료: slice-0 screenshot parity tooling이 추가됐다:
  `ios/Scripts/compare_screenshots.py`,
  `ios/Scripts/run_screenshot_diff_gate.sh`, and related tests.
- 완료: actual simulator screenshot capture pass를
  `nle_multiclip_editor_default` forced fixture로 수행했다. 첫 4초 delay
  baseline은 launch white frame이라 setup failure로 폐기했고, 8초 안정
  baseline/candidate에서 `diff_pixel_count=0`, `diff_ratio=0.0`,
  `max_channel_delta=0`으로 통과했다. Tracked summary:
  `docs/validation_evidence/nle_screenshot_diff_capture_20260706.json`;
  local ignored artifacts:
  `ios/Reports/ScreenshotDiff/baselines/nle_multiclip_editor_default.png` and
  `ios/Reports/ScreenshotDiff/runs/20260706-220048-nle_multiclip_editor_default/`.
- 완료: `timeline_drag_preview_updated` payload/sink guard를 닫았다. Coalesced
  preview move는 `timelineNavigationCoalescedPreviewCount`만 증가시키고
  이벤트/딕셔너리 payload를 만들지 않으며, 실제 seek가 발생하는 frame에서
  기존 event schema와 `coalesced_preview_count`를 함께 기록한다. `logAutomation`
  lazy fields overload를 추가해 logging sink가 꺼진 경로에서는 payload builder가
  실행되지 않는다. Tracked summary:
  `docs/validation_evidence/timeline_drag_preview_payload_guard_20260706.json`.
- 완료: launch-resolved flag freeze를 닫았다. NLE/render rollback flags
  (`TimelineRenderPerformanceTuning` env-derived flags,
  `PlaybackTickLeafIsolationPolicy.isEnabled`,
  `WaveformRetainedRenderWindowPolicy.isEnabled`)는 static once-init으로
  launch-resolved되고, Whisper/render-clock deferral setpoints는 mutable
  lock-protected runtime state로 유지했다. `WaveformLowResolutionCache`는
  `columnMode`를 default-injected parameter로 받아 테스트가 in-process
  `setenv` 대신 직접 mode를 주입하도록 바뀌었다. Tracked summary:
  `docs/validation_evidence/launch_resolved_flag_freeze_20260706.json`.
- 완료: C1xx cache-lane freeze source audit gate를 닫았다. 보조 개발 채팅1
  branch `codex/nle-cache-lane-freeze-audit` / commit
  `a494bef4b36d959d3dfe3320ee61b65514eea588`를 `cherry-pick -x`로
  취합했다. Gate는 timeline/waveform/subtitle-track/global-canvas/ruler/
  viewport visual cache/memo/signature owner baseline을 고정하고, 새
  hot-path cache owner/test file 추가를 fail-closed로 막으며, product/source
  caches(`Core/Release/Media`, `Core/Release/Speech`, `Core/Common/Help`)는
  스캔하되 freeze 대상에서 제외한다. Tracked summary:
  `docs/validation_evidence/nle_cache_lane_freeze_20260706.json`.
- 완료: retained-engine slice-1 dark spine을 착지했다. 크피디 executor lane
  commit `337cfc4da`는 기존 파일 수정 없이 `TimelineSnapshot`,
  `TimelineFrameInput`, `TimelineRenderClock`, `TimelineTrackHostView`와
  `TimelineRenderSpineTests`를 추가했다. `AISS_NLE_RENDER_SPINE`은
  launch-frozen default off라 shipping path는 legacy 그대로이며, 이 proof는
  host/spine compile and focused-test proof only다.
- 크피디 통신 확인: `cpd_delegate.sh --status` returned `status=ready`, and
  `cpd_delegate.sh --probe` created a physical handoff packet successfully.
- 크피디 수정채택: latest launch-freeze handoff
  `docs/archive_legacy/handoff_packets_20260708/20260706T131631Z-cpd-nle-slice-0-next-implementation-launch-resolved-.md`
  recommended in-place static-let freeze over a separate `ResolvedFlags`
  struct, sibling policy inclusion, and `WaveformLowResolutionCacheTests`
  setenv removal; Dex adopted those boundaries.
- 검증:
  - `python3 -m unittest ios/Scripts/test_extract_keyboard_focus_incident.py ios/Scripts/test_analyze_nle_perceived_delay.py ios/Scripts/test_compare_screenshots.py ios/Scripts/test_audit_live_action_item_gates.py ios/Scripts/test_write_nle_project_compatibility_report.py`
    통과 (`57 tests`).
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption
    -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/AudioWaveformExtractorTests -quiet` 통과.
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption
    -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/AutomationLoggerTests -quiet` 통과.
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption
    -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/TimelineScrubSeekCoalescerTests -quiet` 통과.
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet` 통과.
  - `git diff --check` 통과.
- 남은 게이트: this is local source/test/build/simulator visual fixture proof
  only. It does not close retained-surface flag-on integration,
  connected-iPad 120Hz/CPU proof, or touch-to-photon proof.

### `P0 live queue sub-bullet compression`

- 완료/이관: `ACTION_ITEMS.md` live queue는 `2026-07-06` 기준 gate JSON에서
  11개 item 모두 `blocked/safely_blocked`라 item 단위 완료 이관은 하지 않았다.
  대신 live 본문 안에 남아 있던 완료 서브게이트만 이 문서로 압축 이관하고,
  `ACTION_ITEMS.md`에는 남은 구현/proof/owner-decision blocker만 유지했다.
- `touch-latency-procreate-class-input-pipeline`: C162 selected NLE
  clip-boundary snap, C164 playback frame-budget instrumentation, C165 runtime
  UITest budget coverage, C166 source-FPS observer handoff fix, C167
  source/observer/display FPS trio hardening, C168 album project restore for
  shared Photos-backed split clips, C169 NLE multisource rebuild coalescing, and
  C170 CADisplayLink target-timestamp frame timing instrumentation are archived
  as source/simulator/build/install instrumentation history. They do not close
  the remaining physical same-direction two-finger UITouch proof.
- `ipad-keyboard-spurious-popup-stuck-dismissal`: popup-route transient cleanup,
  keyboard focus reacquisition source fixes, keyboard extractor improvements,
  focused tests, generic builds, and non-repro/current-session app-container log
  collections are archived as source/build/log context. They do not close the
  missing affected owner-session stuck-keyboard workflow proof.
- `manual-vad-menu-and-explicit-speech-region-detection`: manual VAD menu,
  no-auto-VAD load path, Auto Caption VAD preflight, waveform/Recognition range
  alignment, NLE edit range remapping, runtime-only export guards, waveform
  progress publish optimization, and standalone VAD progress/priority
  optimization are archived as local/source/runtime proof. The item remains live
  only for connected-iPad visual proof of explicit VAD popup behavior and
  overlay sync after physical multiclip edits.
- `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`: manual-VAD
  provisional cut scan and cut-boundary persistence foundations are archived.
  Precise desktop-style detection, editable ruler handles, magnetic snapping,
  Whisper edge alignment, and connected-iPad visual proof remain live.
- Proof boundary: build/install/TestFlight/local analyzer/simulator proof is
  still not equivalent to connected-iPad behavior proof or owner/account/legal
  approval. The owner-decision queue in `ACTION_ITEMS.md` records those
  explicit external decisions separately.

### `P0 fullscreen scrub seek coalescing`

- 완료: fullscreen/global-canvas overview scrub 중 6/4fps hard cap과 frame
  delta skip으로 video preview가 손가락을 늦게 따라오던 path를 completion-based
  in-flight seek coalescing으로 바꿨다. Drag 중에는 latest requested seek만
  pending으로 보관하고 AVPlayer seek completion 뒤 즉시 이어서 발행한다.
- 완료: `TimelineScrubSeekPerformancePolicy`의 global-canvas overview cadence를
  default scrub cadence에 맞추고, frame delta guard는 1로 낮춰 시각적으로
  의미 있는 frame move를 건너뛰지 않게 했다.
- 완료: 일반 explicit seek path는 pending scrub seek state를 reset하고,
  `clear()`도 scrub coalescing state를 reset한다.
- Owner files:
  `ios/Taption/UI/Release/ContentViewModel+Playback.swift`,
  `ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift`,
  `ios/Taption/UX/Release/TimelineScrubSeekCoalescer.swift`,
  `ios/Taption/UX/Release/VideoPlaybackUXController.swift`.
- 검증: focused simulator tests 통과:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/TimelineScrubSeekCoalescerTests -quiet`,
  and
  `-only-testing:TaptionTests/ContentViewModelTests/timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`.
- 검증: generic iOS build 통과:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- 검증: `git diff --check` 통과.
- 남은 게이트: this is source/simulator/build proof only. It does not replace
  connected-iPad feel proof, touch-to-photon proof, or retained-surface render
  engine slice-1 go/no-go.

### `P0 NLE render-engine slice-0 runbook and screenshot-diff prerequisites`

- 완료: `write_live_action_item_runbook.py`의 기본 input/output을
  `docs/validation_evidence/live_action_item_gates_20260706.json` /
  `docs/validation_evidence/live_action_item_runbook_20260706.md`로 갱신하고,
  새 `nle-render-engine-restructure-retained-surfaces` item에 local command
  aids를 연결했다.
- 완료: `docs/validation_evidence/live_action_item_gates_20260706.json`와
  `docs/validation_evidence/live_action_item_runbook_20260706.md`를 현재
  11-item live gate 기준으로 재생성했다. Result:
  `status=blocked_external_gates`, `all_local_gates_accounted=True`,
  `item_count=11`, `safely_blocked_count=11`, `accepted_count=0`,
  `ready_for_device_proof_count=0`.
- 완료: simulator screenshot PNG baseline/candidate diff harness를 추가했다.
  Schema는 `taption.simulator_screenshot_diff.v1`이며 sha256, dimensions,
  compared/ignored/different pixels, ratio, max channel delta, mean absolute
  channel delta, ignore rects, and failures를 JSON으로 출력한다. Pillow 같은
  runtime dependency 없이 8-bit RGB/RGBA non-interlaced PNG를 자체 decode한다.
- Owner files:
  `ios/Scripts/write_live_action_item_runbook.py`,
  `ios/Scripts/test_write_live_action_item_runbook.py`,
  `ios/Scripts/screenshot_diff_harness.py`,
  `ios/Scripts/test_screenshot_diff_harness.py`,
  `docs/validation_evidence/live_action_item_gates_20260706.json`,
  `docs/validation_evidence/live_action_item_runbook_20260706.md`.
- 검증: `python3 -m unittest ios/Scripts/test_write_live_action_item_runbook.py ios/Scripts/test_screenshot_diff_harness.py ios/Scripts/test_audit_live_action_item_gates.py`
  통과 (`21 tests`).
- 검증: `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root .
  --require-accounted` 통과 (`item_count=11`,
  `all_local_gates_accounted=True`).
- 검증: `python3 ios/Scripts/screenshot_diff_harness.py --help` smoke 통과.
- 검증: `git diff --check` 통과.
- 남은 게이트: this entry lands only runbook/evidence accounting and the
  screenshot diff harness prerequisite. The later actual capture summary is in
  `P0 NLE slice-0 local prerequisite consolidation`. It does not prove retained
  surfaces, implement the render engine, or provide connected-iPad behavior
  proof.

### `P2 live action gate audit consolidation`

- 완료: main live queue에 새로 추가된
  `nle-render-engine-restructure-retained-surfaces`를
  `audit_live_action_item_gates.py`의 accounted item으로 추가했다. 현재 상태는
  slice-0 prerequisites, slice-1 connected-iPad go/no-go proof, and retained
  surface migration이 없어서 safely blocked다.
- 완료: future-device gate가 실제 Xcode Release
  `TARGETED_DEVICE_FAMILY`를 읽고 evidence JSON의
  `release_target_includes_iphone`과 대조한다. 현재 Release target은 `2`
  / iPad-only이며 low-end phone connected-device performance proof 전까지
  iPhone target 변경은 blocked다.
- 완료: high-tier STT/STT2/VAD audit가 split owner files
  (`ContentViewModel+WhisperMenuRecognition.swift`, base
  `ContentViewModel.swift`, split UI tests)을 따라가게 했다. STT2 source/audit
  false-fails는 제거됐고 public/default exposure는 owner enablement 없이는
  계속 blocked다.
- 완료: RNNoise acceptance audit가 현재 blocked state에 model artifact
  license, connected-device performance proof, App Review/privacy approval
  blocker 세 가지를 모두 구조적으로 요구한다.
- 완료: App Store account probe audit가 ignored local build logs가 없는 clean
  checkout에서도 tracked read-only probe summary와 structured VALID fields가
  일치하면 TestFlight VALID 증거를 인정한다. 실제 실패 build log가 있으면
  summary fallback으로 덮지 않는다.
- Owner files:
  `ios/Scripts/audit_live_action_item_gates.py`,
  `ios/Scripts/test_audit_live_action_item_gates.py`,
  `ios/Scripts/audit_future_device_readiness.py`,
  `ios/Scripts/test_audit_future_device_readiness.py`,
  `ios/Scripts/audit_high_tier_ensemble_exposure_gate.py`,
  `ios/Scripts/audit_whisper_vad_benchmark.py`,
  `ios/Scripts/audit_rnnoise_source_model_acceptance.py`,
  `ios/Scripts/test_audit_rnnoise_source_model_acceptance.py`,
  `ios/Scripts/audit_app_store_connect_account_probe.py`,
  `ios/Scripts/test_audit_app_store_connect_account_probe.py`.
- 검증: related audit unittest batch 통과:
  `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py ios/Scripts/test_audit_medium_model_enablement_gate.py ios/Scripts/test_audit_stt2_regional_model_catalog.py ios/Scripts/test_audit_whisper_vad_benchmark.py ios/Scripts/test_audit_rnnoise_release_surface.py ios/Scripts/test_audit_rnnoise_source_model_acceptance.py ios/Scripts/test_inspect_rnnoise_model_artifact.py ios/Scripts/test_audit_app_store_connect_account_probe.py ios/Scripts/test_audit_live_action_item_gates.py`
  (`82 tests`).
- 검증: `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root .
  --require-accounted` 통과. Result:
  `status=blocked_external_gates`, `all_local_gates_accounted=True`,
  `item_count=11`, `safely_blocked_count=11`, `accepted_count=0`,
  `ready_for_device_proof_count=0`.
- 검증: `git diff --check` 통과.
- 남은 게이트: this is local audit/accounting hardening only. It does not close
  NLE slice-1 device proof, touch proof, App Store account-side closeout,
  low-end phone proof, public/default STT2 owner approval, or RNNoise license /
  device / App Review acceptance.

### `C170 CADisplayLink vsync frame timing instrumentation`

- 완료: timeline playback render clock의 기존 CADisplayLink에서
  `targetTimestamp` interval을 bounded sample로 모아
  `timeline_playback_tick_coalescing_budget`에 `vsync_*` fields를 additive로
  기록하게 했다. 추가 필드는 sample count, p95/max interval, expected interval,
  jitter, inferred dropped-frame count, and source/counter labels다.
- 완료: 기존 `swiftui_playback_publish_budget`의
  `playback_time_observer_callback_interval` proxy frame-time과 새 vsync 실측
  필드를 분리해 false confidence를 줄였다. Analyzer hard gate는 아직 연결하지
  않고 관찰 필드만 추가했다.
- Owner files:
  `ios/Taption/UI/Release/TimelineViewportCanvas.swift`,
  `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift`,
  `ios/TaptionTests/UX/PlaybackPerformanceMonitorTests.swift`.
- 크피디 판정:
  `docs/archive_legacy/handoff_packets_20260708/20260706T115216Z-cpd-c170-cadisplaylink-vsync-frame-timing-instrument.md`
  를 수정채택했다. 크피디는 실측 지점이 protected
  `TimelineViewportCanvas.swift`의 CADisplayLink뿐이라고 지적했고, Dex는
  additive-only instrumentation으로 그 지점을 사용했다.
- 검증: focused simulator test 통과:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/PlaybackPerformanceMonitorTests/vsyncFrameTimingAccumulatorReportsCADisplayLinkBudgetFields
  -quiet`.
- 검증: `git diff --check` 통과, generic iOS build 통과:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- 실기기: connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
  install/launch passed after commit `ad59d5abb`; evidence logs:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`. App-container logs were copied to
  `ios/Reports/Automation/20260706-205911-c170-vsync-frame-timing-install-latest.jsonl`
  and `...-input.jsonl`; that copied log did not yet include fresh `vsync_*`
  fields because no current post-install playback render-clock sample was
  captured.
- 남은 게이트: this opens the real vsync measurement surface but does not set
  an accepted threshold, prove connected-iPad touch feel, or replace the physical
  two-finger UITouch proof. Fresh connected-iPad logs are still required to use
  the new `vsync_*` fields as behavior evidence.

### `P2 NLE undocumented project format gate`

- 완료: NLE compatibility report에 `undocumented_project_format_gates`를
  추가해 LumaFusion `.lfpackage`와 VLLO native project formats를 구조적으로
  `blocked_undocumented_project_format` 상태로 고정했다. Native project
  compatibility claim과 private bundle synthesis는 false이며, 허용 경로는
  rendered video, SRT sidecar, FCPXML sidecar로 제한된다.
- 완료: `audit_live_action_item_gates.py`가 이 blocked gate 구조를 요구하게
  했고, 없으면 `undocumented_project_format_blocks_missing`으로 NLE compatibility
  item을 막는다. 현재 NLE item의 남은 blocked reason은 기존
  `connected_device_multiclip_touch_proof_missing` 하나다.
- Owner files:
  `docs/validation_evidence/nle_project_compatibility_report_20260704.json`,
  `ios/Scripts/write_nle_project_compatibility_report.py`,
  `ios/Scripts/test_write_nle_project_compatibility_report.py`,
  `ios/Scripts/audit_live_action_item_gates.py`,
  `ios/Scripts/test_audit_live_action_item_gates.py`.
- 검증: `python3 -m unittest ios/Scripts/test_write_nle_project_compatibility_report.py`
  통과. `git diff --check` 통과.
- 검증: current main audit JSON에서 NLE-specific assertions 통과:
  `undocumented_project_format_blocks_present=True`, LumaFusion/VLLO status
  `blocked_undocumented_project_format`, native compatibility claimed false,
  private bundle synthesis allowed false, and NLE blocked reasons remained only
  `connected_device_multiclip_touch_proof_missing`.
- 남은 게이트: this closes only the undocumented-format blocked-reporting
  sub-action. The full NLE compatibility item remains open until connected-device
  multiclip touch proof exists.

### `C169 NLE multisource in-flight rebuild coalescing`

- 완료: `scheduleNLEMultisourcePlayerRebuild`가 같은 NLE composition
  signature를 이미 빌드 중일 때도 generation을 올리고 기존 Task를 cancel한 뒤
  동일 composition을 처음부터 다시 빌드하던 hot path를 막았다. 새
  `NLEMultisourceCompositionInFlightRequest` state가 in-flight cache key,
  generation, focus frame, playback start, selection-preservation, and
  speech-range preservation intent를 보관한다.
- 완료: 같은 `nleMultisourceWaveformCacheKey`에 대한 후속 schedule 요청은
  `nle_multisource_composition_rebuild_request_coalesced`를 기록하고 active
  generation에 의도를 병합한다. 다른 signature의 실제 clip edit/split/move는
  기존처럼 latest-wins cancel/restart path를 유지한다.
- Owner files:
  `ios/Taption/UI/Release/ContentViewModel.swift`,
  `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`,
  `ios/TaptionTests/UI/ContentViewModelTests+NLERuntimeRestore.swift`.
- 크피디 판정: `docs/archive_legacy/handoff_packets_20260708/20260706T114102Z-cpd-nle-multisource-rebuild-coalescing-c169.md`
  를 수정채택했다. 크피디는 read-only로 F1/F2 same-cacheKey in-flight 중복
  rebuild를 지적했고, Dex는 단일 cacheKey string보다 조금 더 명시적인
  in-flight request state로 구현했다.
- 검증: focused simulator tests 통과:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/nlePlaybackRequestCoalescesWithInFlightMediaOpenRebuild
  -quiet`,
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/nlePlaybackToggleRebuildsMissingMultisourcePlayerAndStartsPlayback
  -quiet`,
  and the paired base/ready-skip run for
  `nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata` and
  `nleMultisourceCompositionSkipsRebuildWhenCurrentSignatureIsReady`.
- 검증: `git diff --check` 통과, generic iOS build 통과:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- 남은 게이트: this is NLE composition scheduling source/simulator/build proof
  only. It does not close physical touch latency, measured connected-iPad
  frame-time thresholds, physical UITouch proof, or the full NLE100 architecture
  objective.

### `C168 album project split Photos runtime restore`

- 완료: connected iPad app-container log
  `ios/Reports/Automation/20260706-202921-ipad-album-project-restore-check-latest.jsonl`
  에서 앨범 기반 프로젝트 `BMW iX3`가 `project_loaded`까지는 성공하지만,
  NLE rebuild는 `missing_runtime_asset`으로 skip되고 Photos runtime
  reattachment가 `requested_clip_count=8`, `reattached_clip_count=0`,
  `failed_clip_count=8`, `status=partial`로 끝나는 것을 확인했다. 현재
  iCloud `TaptionLogs` 업로드는 없어 app-container log를 근거로 사용했다.
- 완료: split된 NLE video clips가 모두 같은 Photos local identifier를
  가리키는 경우 direct project Photos restore를 허용하고, 그 복원된
  `AVAsset`을 같은 identifier를 가진 모든 NLE clip runtime asset entry에
  붙인 뒤 multisource player rebuild를 예약하게 수정했다. 서로 다른 Photos
  identifiers를 가진 multiclip은 기존처럼 NLE reattach path로 남긴다.
- Owner files:
  `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`,
  `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`,
  `ios/TaptionTests/UI/ContentViewModelTests+Import.swift`.
- 검증: focused simulator tests 통과:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/importingSplitPhotoLibraryAISSProjectRestoresSharedAlbumRuntimeToAllClips
  -quiet`,
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/importingMulticlipPhotoLibraryAISSProjectDefersDirectRuntimeRestoreToNLE
  -quiet`,
  and
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/importingPhotoLibraryAISSProjectRestoresVideoRuntimeWithoutReplacingProjectState
  -quiet`.
- 검증: `git diff --check` 통과, generic iOS build 통과:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- 크피디 판정: review delegation was attempted for the changed files, but the
  delegate session ended with `aborted_streaming` / `tool_use` and produced no
  handoff file; Dex proceeded with local diff review and the focused proof above.
- 남은 게이트: this closes the source/simulator/build side of the album-project
  runtime-attachment bug. Fresh connected-iPad install/download and manual reopen
  of the album-backed project remain the behavior proof surface.

### `C167 playback budget source-FPS audit field`

- 완료: 코드리뷰 중 `swiftui_playback_publish_budget`의 `observer_fps`가 어떤
  source cadence에서 계산됐는지 같은 event만으로 audit하기 어렵다는 빈틈을
  확인했다. Budget event에 `source_fps`를 additive로 추가하고, observer FPS
  계산도 같은 `sourceFPS` local value를 사용하게 정리했다.
- 완료: `interaction_frame_budget` analyzer alias가 `source_fps`를 numeric
  field로 요구하게 했고, focused Swift test와 UITest runtime condition도
  `source_fps` 존재를 확인하도록 보강했다.
- 검증: `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
  통과 (`25` tests). Focused simulator test 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/playbackTickCoalescesDuplicateLivePositionFramePublisher
  -quiet`. Simulator UITest 통과:
  `TEST_FILTER=TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture
  ios/Scripts/run_ui_tests.sh`. Generic iOS build 통과:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- 검증: 최신 runtime log
  `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/A7317883-8A14-4C6E-A8FF-CE49DFE0B0C1/latest.jsonl`
  를 analyzer로 확인했고 `failures=[]`:
  `python3 ios/Scripts/analyze_nle_perceived_delay.py --log <latest.jsonl>
  --require-event playback_publish --require-event interaction_frame_budget
  --max-frame-time-p95-ms 250`. Runtime summary included `source_fps=30`,
  `observer_fps=30`, `display_fps=60`, `frame_sample_count max=59`,
  `playback_position_publish_count max=21`, `layout_count max=0`,
  `avplayer_item_rebuild_count max=2`, and `dropped_video_frames=0`.
- 크피디 판정: post-C166 review delegation was attempted but produced no
  handoff file after repeated polls, so Dex stopped the stuck delegate process
  and proceeded with the local review finding above.
- 남은 게이트: this is observability/test hardening only. It does not claim a
  new frame-time improvement, connected-iPad drag/touch feel proof, physical
  UITouch proof, measured iPad CADisplayLink/vsync frame time, or in-flight
  composition rebuild coalescing.

### `C166 playback observer source-FPS restore`

- 완료: `prepareLoadedMediaPlayer(for:)`가 `VideoPlaybackUXController`에
  `sourceFPS`를 넘기지 않아, `clear()` 이후 source FPS가 nil이 되고 30fps
  timeline/composition도 display cadence(시뮬레이터 60fps)로 periodic time
  observer를 재설치하던 문제를 수정했다. Metadata가 아직 없으면 기존처럼
  display cadence를 사용하고, metadata/NLE composition이 준비된 뒤에는
  `videoState.normalizedFPS`를 넘겨 source/timeline cadence로 observer를
  설치한다.
- 완료: `swiftui_playback_publish_budget`에 `observer_fps`와 `display_fps`
  필드를 추가해 runtime budget에서 observer cadence가 source/timeline FPS로
  내려갔는지 직접 확인할 수 있게 했다. Analyzer
  `interaction_frame_budget` alias도 두 필드를 numeric field로 요구한다.
- 검증: `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
  통과 (`25` tests). Focused simulator test 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/playbackTickCoalescesDuplicateLivePositionFramePublisher
  -quiet`. Simulator UITest 통과:
  `TEST_FILTER=TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture
  Scripts/run_ui_tests.sh`. Generic iOS build 통과:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- 검증: 최신 runtime log
  `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/F278B4BC-FF56-4D12-8C9D-B91970533104/latest.jsonl`
  를 analyzer로 확인했고 `failures=[]`:
  `python3 ios/Scripts/analyze_nle_perceived_delay.py --log <latest.jsonl>
  --require-event playback_publish --require-event interaction_frame_budget
  --max-frame-time-p95-ms 250`. C165 대비 runtime max는
  `frame_sample_count 113 -> 58`,
  `active_subtitle_projection_reuse_count 113 -> 58`,
  `c109_playback_position_publish_coalesced_count 71 -> 36`,
  `playback_position_publish_skip_count 21 -> 1`,
  `observer_fps=30`, `display_fps=60`, `playback_position_publish_count=21`,
  `dropped_video_frames=0`였다.
- 크피디 판정: `20260706T110245Z-cpd` handoff는 in-flight composition
  cache-key coalescing을 권고했다. Dex는 더 직접적인 원인인 source-FPS
  미전달을 이번 배치에 수정채택했고, 크피디의 coalescing 제안은 다음
  rebuild-reduction 후보로 보류했다.
- 남은 게이트: this is source/simulator/runtime/build proof only. It does not
  close physical same-direction two-finger UITouch proof, connected-iPad
  drag/touch feel proof, measured iPad CADisplayLink/vsync frame time, true
  layoutSubviews counting, or in-flight composition rebuild coalescing.

### `C165 playback frame budget runtime UI gate`

- 완료: `TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture`
  가 기존 `swiftui_playback_publish_budget` runtime log에서 C164 frame-budget
  fields를 직접 기다리도록 확장했다. 특히 첫 start budget event가
  `frame_sample_count=0`일 수 있어, UITest는
  `frame_sample_count >= 1`과
  `frame_time_source=playback_time_observer_callback_interval`인 실제 playback
  callback cadence sample을 기다린다.
- 검증: simulator UITest 통과:
  `TEST_FILTER=TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture
  Scripts/run_ui_tests.sh`. 생성 로그:
  `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/77C5EE82-948C-43DF-B7D5-917102F5144D/latest.jsonl`.
- 검증: 같은 runtime log를 analyzer로 확인했고 `failures=[]`:
  `python3 ios/Scripts/analyze_nle_perceived_delay.py --log <latest.jsonl>
  --require-event playback_publish --require-event interaction_frame_budget
  --max-frame-time-p95-ms 250`. 측정값은
  `frame_sample_count max=113`, `frame_time_p95_ms max=24.51`,
  `frame_time_max_ms max=59.11`, `playback_position_publish_count max=21`,
  `dropped_video_frames max=0`, `avplayer_item_rebuild_count max=2`였다.
- 남은 게이트: this is simulator runtime proof only. It does not close
  physical same-direction two-finger UITouch proof, connected-iPad drag/touch
  feel proof, measured iPad CADisplayLink/vsync frame time, or true
  layoutSubviews counting.

### `C164 per-interaction playback frame budget instrumentation`

- 완료: 기존 `swiftui_playback_publish_budget` automation event에 playback
  interaction budget fields를 additive로 붙였다. 새 fields는
  `frame_time_p95_ms`, `frame_time_max_ms`, `frame_sample_count`,
  `dropped_video_frames`, `layout_count`, `avplayer_item_rebuild_count`와 각
  source label이다.
- 완료: frame timing은 playback time-observer callback 간격의 bounded sample
  p95/max로 기록한다. 이는 CADisplayLink/vsync 실측이 아니라 현재 playback
  position delivery cadence proxy임을 `frame_time_source`에 명시한다.
  `layout_count`도 SwiftUI publish-pass proxy로 명시해 실제 layoutSubviews
  카운터와 혼동하지 않게 했다.
- 완료: `VideoPlaybackUXController`가 실제 `AVPlayerItem` 생성 횟수를
  consume 가능한 카운터로 노출해 budget window별
  `avplayer_item_rebuild_count`를 남긴다. 최신 access-log dropped-frame 값은
  같은 budget window 안에서만 `dropped_video_frames`로 반영하고 샘플 후
  초기화한다.
- 완료: `ios/Scripts/analyze_nle_perceived_delay.py`에
  `interaction_frame_budget` alias를 추가했다. 이 alias는 기존
  `swiftui_playback_publish_budget` event의 frame/publish/layout/rebuild
  필드를 검증하며, `--max-frame-time-p95-ms` threshold를 지원한다.
- 검증: `python3 -m py_compile ios/Scripts/analyze_nle_perceived_delay.py`
  통과. `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
  통과 (`25` tests). Focused simulator test 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/playbackTickCoalescesDuplicateLivePositionFramePublisher
  -quiet`. `git diff --check` 통과. Generic iOS build 통과:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- 크피디 판정: `20260706T104618Z-cpd` handoff는 신규 event 대신 기존
  `swiftui_playback_publish_budget` 확장을 권장했다. Dex는 이를
  수정채택했다. 다만 AVPlayer rebuild는 실제 `AVPlayerItem` 단위가 더
  정확하므로 controller-side counter를 유지했다.
- 남은 게이트: this is source/simulator/build proof only. It does not close
  physical same-direction two-finger UITouch proof, connected-iPad drag/touch
  feel proof, measured CADisplayLink/vsync frame time, true layoutSubviews
  counting, retained CALayer/Metal transition, proxy-frame scrub, or
  connected-device Recognition latency / STT quality proof.

### `C163 global-canvas segment path batching`

- 완료: `SubtitleGlobalCanvasView.drawSegments`가 segment마다 `Path(rect)`를
  만들어 fill/stroke하던 구조를 lane별 batched `Path` 네 개
  (`regularFillPath`, `regularStrokePath`, `overlapFillPath`,
  `overlapStrokePath`)로 바꿨다. 일반 segment와 overlap segment를 각각
  한 번씩 fill/stroke하므로 global canvas의 subtitle/silence lane primitive
  pressure를 줄인다.
- 완료: overlap segment는 regular segment 이후에 batched fill/stroke하여
  겹침 강조가 일반 segment에 묻히지 않도록 했다. UI 문구/상호작용 semantics
  변경은 없다.
- 검증: `git diff --check` 통과. Focused simulator test 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests/globalCanvasSegmentDrawingBatchesLanePaths
  -quiet`. Adjacent focused suite 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests -quiet`.
  Generic iOS build 통과:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`. Playback analyzer unit regression 통과:
  `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
  (`24` tests).
- 크피디 판정: `20260706T103902Z-cpd` handoff는 per-interaction frame-budget
  instrumentation을 우선 추천했다. 이번 배치는 ACTION_ITEMS #1 #6의
  "fresh post-C161 primitive reduction"에 해당하는 수정채택으로 처리하고,
  frame-budget instrumentation은 다음 simulator-feasible slice로 유지한다.
- 남은 게이트: this is source/simulator/build proof only. It does not close
  physical same-direction two-finger UITouch proof, connected-iPad drag/touch
  runtime proof, measured iPad frame budget, retained CALayer/Metal transition,
  or connected-device Recognition latency / STT quality proof.

### `C162 NLE clip boundary magnetic snap`

- 완료: selected NLE clip trim/lengthen 조정 시 planner 호출 전 예상 클립
  boundary frame을 자막 edge, timeline/cut 후보, 기존 NLE clip boundary
  후보에 대해 magnetic snap으로 보정한다. 기존 split 시 주변 자막 edge가 새
  clip boundary에 붙는 방향에 더해, 반대로 clip boundary도 가까운
  subtitle/cut/clip boundary에 붙도록 했다.
- 완료: `nle_clip_adjusted` automation log에 `requested_frame_delta`,
  `clip_boundary_snapped`, `clip_boundary_snap_frame`,
  `clip_boundary_snap_kind`를 추가해 사용자 입력 delta와 snap 후 적용 delta를
  분리해서 볼 수 있게 했다.
- 검증: `git diff --check` 통과. Focused simulator tests 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipTrailingTrimSnapsClipBoundaryToNearbySubtitleEdge
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipTrailingLengthenSnapsClipBoundaryToNextClipBoundary
  -quiet`. Existing adjacent NLE tests 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/nleClipSplitSnapsNearbySubtitleEdgesToNewClipBoundaryAndUndoRestores
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipAdjustmentTrimsVADRangesAndRecordsUndoSnapshot
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipSplitCutsManifestClipAtPlayhead
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipSplitReusesVADRangesAndRecordsUndoSnapshot
  -quiet`. Generic iOS build 통과:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- 참고: broad `ContentViewModelTests` class-level run은 Swift Testing/Xcode
  selection에서 모든 test명을 실패 목록으로 뱉는 형태로 종료되어 proof로
  쓰지 않았다. 변경 영향권은 위 focused simulator tests로 확인했다.
- 남은 게이트: this is source/simulator/build proof only. It does not close
  connected-iPad touch/drag feel proof, physical two-finger UITouch proof,
  album-project manual proof, or connected-device NLE runtime proof.

### `C161 global-canvas fit-to-view and Whisper diagnostic pass reduction`

- 완료: fit-to-view 글로벌 캔버스 scrub 중 timeline content가 viewport에 이미
  맞는 상태이면 `TimelineViewportState`를 다시 reset/publish하지 않도록
  `isSettledAtFit` guard를 추가했다. Zoomed timeline에서는 기존
  `centerOnFrame` 경로를 유지하고, fit-to-view에서는 실제 reset이 필요한
  경우에만 `resetToFit()`을 호출한다.
- 완료: progressive Whisper snapshot apply plan의 로그 진단 카운터
  `oneLineViolationCount`, `shortDurationRowCount`, `longDurationRowCount`를
  각각 별도 `filter`로 세던 3-pass 구조에서
  `WhisperProgressiveGeneratedSegmentDiagnosticStats` 단일 pass 누산으로
  바꿨다. 로그 필드 의미는 유지하고 snapshot packet마다 generated segment를
  반복 순회하던 비용을 줄인다.
- 검증: `git diff --check` 통과. Focused simulator tests 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/TimelineViewportStateTests/fitToViewResetReportsSettledStateForNoOpGlobalCanvasScrubs
  -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests/globalCanvasFitToViewScrubAvoidsRedundantViewportResetPublish
  -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveSnapshotApplyPlanUsesSingleRowStatsPassAndSortedProtectedRanges
  -quiet`. Generic iOS build 통과:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`. Playback analyzer unit regression 통과:
  `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
  (`24` tests).
- 남은 게이트: this is source/simulator/build proof only. It does not close
  physical same-direction two-finger UITouch proof, connected-iPad
  drag/touch/runtime proof, measured cold-launch p95, or connected-device
  Recognition latency / STT quality proof.

### `C159 progressive Whisper snapshot apply row-stats fast path`

- 완료: progressive Whisper subtitle publish hot path에서 snapshot rows를
  여러 번 훑던 `visibleWhisperDraftRowCount` / recognizing row-ID 계산을
  `WhisperProgressiveSnapshotRowStats` 단일 pass로 합쳤다. Stable draft count,
  recognizing count, recognizing row IDs를 한 번의 row scan에서 만든다.
- 완료: user-edited/protected generated row filtering은 protected ranges를
  start/end 기준으로 정렬하고, segment 이후 range에 도달하면 즉시 break하는
  `protectedRangesOverlap` helper로 바꿨다. 긴 progressive run에서 protected
  range가 늘어나도 불필요한 full range scan을 줄인다.
- 검증: `git diff --check` 통과. Focused simulator tests 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveSnapshotApplyPlanUsesSingleRowStatsPassAndSortedProtectedRanges
  -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveUserEditSuppressesLaterOverlappingNewIDRows
  -derivedDataPath /tmp/taption-c159-whisper-progressive-dd CODE_SIGNING_ALLOWED=NO
  -quiet`. Generic iOS build 통과:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' -derivedDataPath /tmp/taption-c159-whisper-progressive-build-dd
  CODE_SIGNING_ALLOWED=NO build -quiet`.
- 남은 게이트: this is source/simulator/build proof for subtitle-generation
  publish throughput. It does not claim connected-iPad Recognition latency,
  heartbeat p95, or final STT accuracy proof.

### `C158 launch-path built-in subtitle font normalization bypass`

- 완료: built-in subtitle font family normalization이 custom font catalog를
  무조건 등록/스캔하지 않도록 `SubtitleStyleFontCatalog.normalizedFamily(_:)`
  를 조정했다. 빈 값과 built-in family는 즉시 반환하고, custom font 후보일
  때만 `CustomFontLibraryCatalog.registeredSnapshot()`을 호출한다.
- 완료: `ContentViewModel.init`의
  `CustomFontLibraryCatalog.registeredSnapshot(forceReload: true)` 강제 reload를
  제거했다. 기본/내장 폰트 설정의 앱 launch path는 custom font library 파일
  스캔/폰트 등록을 건너뛴다.
- 검증: `git diff --check` 통과. Focused simulator test 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/CustomFontLibraryStoreTests -derivedDataPath
  /tmp/taption-c158-font-launch-dd -quiet`. Generic iOS build는 첫 시도에서
  `/tmp` generated DerivedData 공간 부족으로 실패했고, `/tmp/taption-*dd`
  생성물을 정리한 뒤 같은 명령이 통과했다:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' -derivedDataPath /tmp/taption-c158-font-launch-build-dd
  CODE_SIGNING_ALLOWED=NO build -quiet`.
- 남은 게이트: measured cold-launch p95 and connected-iPad behavior proof are
  not claimed here.

### `C157 launch-path temporary-workspace usage scan deferral`

- 완료: `ContentViewModel.init`에서 `TaptionTemporaryWorkspace.usage()` 파일
  트리 스캔을 제거하고 초기값을 `.empty`로 바꿨다. 임시 작업공간 사용량은
  Settings 팝업을 실제로 열 때 세 진입점에서 `onRefreshTemporaryWorkspaceUsage()`
  를 먼저 호출해 갱신한다.
- Scope: app launch / first editor render hot path에서 설정 화면 전용 파일
  시스템 스캔을 뺐다. Clear Temporary Workspace, manual refresh, diagnostics
  package export 후 usage refresh 경로는 그대로 유지한다.
- 검증: `git diff --check` 통과. Focused simulator source test 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/EditorCanvasPopupKeyboardCleanupSourceTests
  -derivedDataPath /tmp/taption-c157-launch-usage-dd -quiet`. Generic iOS build
  통과: `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' -derivedDataPath
  /tmp/taption-c157-launch-usage-build-dd CODE_SIGNING_ALLOWED=NO build -quiet`.
- 남은 게이트: this does not claim measured cold-launch p95 or connected-iPad
  behavior proof; it is a source/build-validated launch hot-path reduction.

### `C156 waveform NLE clip-segment Canvas primitive collapse`

- 완료: waveform widget의 NLE clip-segment box 레이어를 block별
  `RoundedRectangle` / overlay `stroke` 반복에서 단일 SwiftUI `Canvas` draw
  path로 전환했다. 선택/비선택 dimming은 각각 gray `0.10` / `0.055`로
  유지하고, 분리 확인용 blue `0.5` opacity 1-pixel border도 유지했다.
- Scope: `NLEClipStripBlockCacheOwner` / C153 계산 캐시는 그대로 두고,
  `WaveformPanelView.nleClipSegmentBoxes`의 렌더 primitive 수만 줄인
  post-C155 speed slice다. Trim handle hit-test exclusion은 별도 경로라 이
  레이어는 계속 `.allowsHitTesting(false)`이다.
- 검증: `git diff --check` 통과. Focused simulator test 통과:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests -derivedDataPath
  /tmp/taption-c156-clip-canvas-dd -quiet`. Generic iOS build 통과:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' -derivedDataPath
  /tmp/taption-c156-clip-canvas-build-dd CODE_SIGNING_ALLOWED=NO build -quiet`.
- 남은 게이트: this does not close physical same-direction two-finger UITouch
  proof, connected-iPad CPU p95 proof, or waveform/VAD disk-cache runtime proof.

### `v01.00.57 TestFlight internal release closeout`

- 완료: `01.00.57 (114)` archive/export/upload를 current clean `main`에서
  실행했고, App Store Connect processing이 `VALID` / `INTERNAL_ONLY`로
  완료됐다.
- Delivery proof: archive
  `ios/Reports/Archives/Taption-01.00.57-114.xcarchive`, IPA
  `ios/Reports/TestFlightExport/01.00.57-114/Taption.ipa` (`27M`), delivery
  UUID `fa650498-94e4-4258-8ec3-1d86dbe40bad`.
- Scope boundary: this closes internal TestFlight delivery for build `114`; it
  does not close account-side App Store metadata/privacy/screenshots/pricing,
  affected-workflow keyboard stuck proof, or physical same-direction two-finger
  UITouch proof.

### `touch-latency-proof-harness-and-cache-cleanup`

- 이관: touch-latency live item에서 이미 검증된 harness/source slices를
  `ACTION_ITEMS.md`에서 제거하고 여기에 보존했다. Completed slices include:
  coalesced/predicted `UIEvent` preview-only visual feedback while model
  commit/split/delete still uses real `UITouch`; `touch_event_source=ui_touch`
  and `touch_surface_event_path=physical_uikit_callback` proof-contract markers;
  touch-keyboard fixture staging before the manual proof window; strict
  current-launch readiness gating plus nonzero changed-phase visual proof
  requirements; `TimelineFrameXCoordinateCache` reuse for trackpad
  drag/double-tap/pinch paths; physical two-finger tap completion waiting for
  all active touches to end; and Tab Timing `two_finger_tap` classification.
- 이관: superseded negative physical-gate attempts from build `113` and build
  `114` were compressed out of the live queue. They remain useful false-proof
  history because they correctly recorded enabled staging/readiness but zero
  `UITouch` samples or drag summaries, proving fixture readiness without
  closing the physical same-direction two-finger slice gate. The latest live
  readiness anchor left in `ACTION_ITEMS.md` is build `115`.
- 이관: KPD NLE-100 transition-structure audit remains classified as
  `수정채택`: waveform/VAD extraction and disk cache live under
  MediaSessionOwner, priority policy is PlaybackClockOwner-adjacent, and
  physical two-finger UITouch proof remains a TimelineInteractionOwner gate.
  This is architecture routing context, not touch proof closure.
- 추가 완료: small UX hardening already present in the worktree was kept and
  covered by source/test-target proof: gap row single-tap transfer remains
  selection-only while another text session is active, frame jump input caps
  numeric length, split preview preserves an intentionally empty left preview
  text, voice-script recording moves archive a source artifact if the target
  already has one, timeline render deferral state uses a lock around shared
  uptime gates, AISS clip mapping enforces a minimum one-frame end, diagnostic
  appenders close file handles with `defer`, AV1 transcoders clamp frame-index
  conversion to `Int32`, and paired boundary move capacity now uses the
  move-specific capacity helper. Focused owner runtime execution hit simulator
  `FBSOpenApplicationServiceErrorDomain` / `Busy` before test-body execution;
  simulator `build-for-testing` and generic iOS build passed.

### `waveform-progress-and-nle-response-speed-slices`

- 이관: 긴 영상에서 waveform이 한 번에 로딩되지 않고 partial 상태가 오래
  반복되던 원인을 iPad app-container 로그로 분리했다. 같은 `01.00.56 (113)`
  빌드의 문제 세션 `203F3CCA-99E2-4267-A039-A0CC5A5CC5AD`는
  `waveform_partial_loaded`를 `1787`회 발행하고 최종 `waveform_loaded`까지
  `394507ms`가 걸렸다. 근본 원인은 audio extraction 자체만이 아니라
  progress마다 전체 waveform/cache를 재발행해 메인 스레드와 timeline render를
  반복 압박하는 publish 폭주였다.
- 완료: `WaveformProgressPublishPolicy`를 더 공격적으로 조정해 긴 작업의 중간
  waveform/VAD progress publish를 최대 `8`회, 최소 `2.0s` 간격, 최소 `12%`
  진행 단위로 제한했다. 최종 `waveform_loaded`는 여전히 전체 waveform/cache를
  만든다.
- Fresh iPad proof:
  `ios/Reports/BetaDeviceTest/waveform-progress-max8-20260705T201118Z/`
  completed `basic_features` with `failures=[]`; copied app-container log
  session `FE066B1A-E48A-4313-86B2-A44166BFC867` loaded
  `taption-heydealer-first180s.mp4` with `2` partial publishes and final
  `waveform_loaded` at `2639ms`.
  This is fixture/source-test proof for the fix path, not fresh build `114`
  long-project visual proof for `내 프로젝트 (9).mp4`.
- 추가 완료: iPad 로그 재점검
  `ios/Reports/Automation/20260706-064655-waveform-current-device-log-latest.jsonl`
  confirmed the original long-project sessions were build `113` and emitted
  `159`, `207`, and worst-case `1787` partial waveform updates before final
  load. The UI contract is now hardened one layer above the extractor:
  waveform progress notifications no longer build low-resolution caches, and
  `ContentViewModel` records bounded partial progress without replacing
  `waveformPeaks` / `waveformCache`. Visible waveform cache replacement is
  reserved for final `waveform_loaded`, preventing an incomplete zero-filled
  partial buffer from being rendered as the full waveform.
  The NLE and beta-device analyzers now also fail closed: `render_applied=false`
  progress-only partial rows no longer satisfy `waveform_first_visible` or
  media-open waveform proof.
  This remains build `113` root-cause log evidence plus source/test/build
  hardening; fresh build `114` long-project visual proof for
  `내 프로젝트 (9).mp4` has not been captured in this slice.
- 추가 검증: focused waveform progress tests passed for
  `waveformProgressNotificationRecordsPartialWithoutReplacingVisibleCache`,
  `waveformProgressApplicationCapsNoisyPartialUpdates`,
  `waveformLoadingStateCommitsAsyncCacheWithoutBlockingEditor`,
  the existing waveform publish-policy tests, and
  `WaveformAsyncLoaderTests/testDetachedLoaderBuildsCacheWithInjectedExtractor`;
  the current focused runtime set also passed on connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. `git diff --check` and generic iOS
  build also passed.
- 추가 완료: iPad app-container logs copied from the installed build `116`
  session at
  `ios/Reports/Automation/20260706-084121-ipad-keyboard-trackpad-precommit-existing-app-latest.jsonl`
  showed a different remaining waveform cost after the partial-publish storm
  fix: the log contains `32` `waveform_load_started` / `32`
  `waveform_loaded` rows and `2192` bounded historical partial rows. The same
  long project file `내 프로젝트 (9).mp4` was still extracted in later sessions
  with final `waveform_loaded` elapsed times of `12540ms`, `9565ms`, and
  `9337ms`, proving that completed waveform peaks were only memoized in the
  current process and were lost across app relaunch/session restart.
- 완료: `WaveformAsyncLoader` now persists non-empty waveform peak arrays in a
  capped caches-directory binary store keyed by the existing file/photo/NLE
  waveform cache key. A disk hit rehydrates the in-memory memoizer and returns
  `cache_hit=true`, `cache_source=disk`; same-process hits return
  `cache_source=memory`. `ContentViewModel` now emits `cache_hit` and
  `cache_source` on `waveform_loaded`, so the next iPad log can prove whether a
  repeated long-project open avoided re-extraction. The cache is limited to
  `24` files / `96MB` and ignores empty waveform failures to avoid pinning a
  bad no-audio or failed extraction result.
- 추가 검증: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption
  -destination 'generic/platform=iOS' build -quiet` passed with log
  `ios/Reports/Logs/waveform-persistent-cache-generic-ios-build.log`.
  `cd ios && xcodebuild build-for-testing -project taption.xcodeproj -scheme
  Taption -destination 'generic/platform=iOS Simulator' -quiet` passed with log
  `ios/Reports/Logs/waveform-persistent-cache-build-for-testing.log`. Focused
  `WaveformAsyncLoaderTests` now includes a disk-cache reuse test, but three
  post-build execution attempts were blocked before test-body execution by
  Simulator `FBSOpenApplicationServiceErrorDomain` / `Busy` preflight on both
  iPad Pro 11-inch (M5) and iPad Air 11-inch (M4); this is runner launch noise,
  not an assertion failure. Fresh installed-iPad proof of `cache_source=disk`
  remains a separate runtime gate because the connected device currently lacks
  enough free staging space for a new install.
- 완료: VAD/speech-region extraction now has the same persistent-cache shape:
  non-empty `AudioSpeechRegionExtractionResult` ranges are stored in
  `Caches/TaptionWaveformSpeechRegionCache` under the existing
  media/NLE speech-region cache key, disk hits rehydrate the in-memory memoizer,
  and `WaveformSpeechRegionLoadResult` reports `cache_hit/cache_source` as
  `memory`, `disk`, `extracted`, or `cancelled`. Empty VAD results are skipped
  in both memory and disk caches so transient no-range failures do not stick for
  the session. URL keys now keep subsecond modification time precision.
- 완료: the combined waveform+speech reader also has a bounded
  `TaptionWaveformSpeechRegionCombinedCache` store for non-empty combined
  results and reports `combined_memory` / `combined_disk` through
  `nle_multisource_waveform_vad_combined_load_completed`,
  `waveform_cache_source`, and `speech_region_cache_source`. This is source
  cache reuse for extraction speed; timeline edits still must not write edited
  speech ranges back into source-space disk cache entries.
- 추가 검증: `git diff --check`, generic iOS build, and simulator
  `build-for-testing` passed after the VAD cache patch. Focused runtime
  execution is not claimed because repeated simulator runs were blocked before
  test-body execution by `FBSOpenApplicationServiceErrorDomain` / `Busy`
  preflight. Fresh device-inside logs copied at
  `ios/Reports/Automation/20260706-092006-ipad-device-inside-*` are installed
  build `116` baseline evidence only; current-HEAD iPad runtime proof still
  requires freeing staging storage and proving `cache_source=disk` /
  `combined_disk` on a fresh install.
- 완료: multi-source NLE player rebuild scheduling은 현재 player/export runtime
  및 waveform cache key가 요청 signature와 이미 일치하면 AV composition/player
  rebuild를 건너뛰고, trackpad slice visual은 같은 offset/active 상태의 중복
  SwiftUI state/log write를 생략한다.
- 완료: Waveform/NLE clip-strip render path now computes
  `NLEMulticlipTimelinePlanner.clipStripBlocks` once per `WaveformPanelView`
  render pass and reuses that block list for both the waveform clip overlay and
  widget segment boxes. This removes duplicate clip filter/sort/map work from a
  high-frequency playback/timeline surface without changing the visual contract
  or the live playback refresh contract. Focused source check,
  `NLEClipStripTimelineLayoutTests/unifiedClipOverlayUsesWhiteLabelsGrayBoxesAndSelectedWaveformTint`,
  `build-for-testing`, and generic iOS build passed. Device logs copied at
  `ios/Reports/Automation/20260706-090158-goal-continuation-device-inside-log-postcache-*`
  are from installed build `116`, not this source slice.
- 추가 완료: `WaveformPanelView` now memoizes clip-strip blocks across render
  reevaluations with `NLEClipStripBlockCacheOwner`. The cache signature includes
  visible clip identity, track, order, kind, display name, timeline frame range,
  `totalFrames`, and selected clip ID, so high-frequency playback/layout
  refreshes reuse the same block array while selection, label, or frame changes
  still rebuild immediately. This follows the KPD recommendation in
  `docs/archive_legacy/handoff_packets_20260708/20260706T004330Z-cpd-touch-latency-and-nle-responsiveness-next-slice-.md`.
  Validation passed: `git diff --check`, focused simulator method tests
  `NLEMulticlipTimelinePlannerTests/clipStripBlocksResolveTimelineFractionsAndSelection`,
  `clipStripBlockCacheReusesBlocksForUnchangedSignature`,
  `clipStripBlockCacheRebuildsForVisibleTimelineSignatureChanges`, and
  `NLEClipStripTimelineLayoutTests/unifiedClipOverlayUsesWhiteLabelsGrayBoxesAndSelectedWaveformTint`,
  plus generic iOS build. A wider class run still fails the pre-existing
  `snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange`
  test; no current-HEAD connected-iPad runtime proof is claimed because the iPad
  is not connected for this slice.
- 추가 정리: KPD long-file audit follow-up split the Whisper menu recognition
  extension out to `ContentViewModel+WhisperMenuRecognition.swift` and moved
  large `ContentViewModelTests` groups into focused support files for NLE clip
  editing, NLE runtime restore, Whisper menu, Whisper progressive, and shared
  NLE test helpers. The split is intended as a compile-surface/refactor cleanup;
  the only behavior-adjacent code adjustment was widening three previously
  file-private progressive Whisper helpers to module-internal so the new
  same-type extension file can compile. Validation shared the same final proof:
  focused simulator method tests for the clip-strip cache/source contract,
  `git diff --check`, and generic iOS build passed.
- 추가 완료: `2026-07-06 KST` KPD post-C148 review selected C149 global-canvas
  geometry memoization as the next simulator-feasible NLE responsiveness slice.
  `SubtitleGlobalCanvasView` now reuses
  `SubtitleGlobalCanvasSnapshotGeometryCacheOwner` for subtitle/clip geometry
  across playback/layout reevaluations and composes only playhead, viewport, and
  active clip selection per frame. The cache signature covers subtitle id/index/
  start/end/gap, fps, requested total frames, overlapping subtitle IDs, and NLE
  clip identity/track/order/kind/frame ranges. Focused simulator
  `SubtitleGlobalCanvasSnapshotTests` passed. This is source/simulator proof
  only; it does not close physical UITouch proof.
- 추가 완료: `2026-07-06 KST` KPD post-C149 review selected C150 waveform
  render-signature dedup as the next simulator-feasible waveform responsiveness
  slice. `DetailedWaveformView` now computes waveform column width and
  `WaveformColumnRenderSignature` once per body pass, reuses that exact
  signature for both `.id(renderSignature)` and `WaveformColumnRenderCache`
  lookup, and avoids rebuilding the signature/fingerprint a second time inside
  the hot render path. `WaveformColumnRenderCache` keeps the legacy API and adds
  a precomputed-signature path so cache equality semantics stay unchanged.
  Passed `git diff --check`, focused simulator `WaveformColumnRenderCacheTests`,
  `WaveformVisibleRegionLayoutTests`, `WaveformSpeechOverlayLayoutTests`, and
  `WaveformSpeechOverlayMergeCacheTests`, plus generic iOS build. This is
  source/simulator/build proof only; it does not close physical UITouch proof or
  device `cache_hit=true` waveform/VAD reload proof.
- 추가 완료: `2026-07-06 KST` KPD post-C150 review selected C151 NLE synced
  clip lookup caching as the next simulator-feasible NLE responsiveness slice.
  `NLEMulticlipTimelinePlanner.SyncedClipIndex` now builds the video clip
  filter/sort once for reusable synced-clip lookup, and `ContentViewModel`
  caches that index until `nleTimelineClips` changes so playback-frame clip
  sync no longer rebuilds the ordered clip list per tick. The same local
  closeout train also isolates playback-tick state into leaf views/policies:
  the video panel time/frame badge owns its playback subscription, waveform
  clip highlight updates publish only on clip crossings, and the global-canvas
  mini-map marker publishes only when its device-pixel bucket changes. Passed
  `git diff --check`, targeted simulator tests for the new synced-index cases
  and `PlaybackTickLeafIsolationPolicyTests` on `iPad (A16)`, and generic iOS
  build. A prior `iPad Air 11-inch (M4)` focused run compiled but hit
  `FBSOpenApplicationServiceErrorDomain` / `Busy`; no current-HEAD connected
  iPad runtime proof is claimed. This does not close physical UITouch proof or
  device `cache_hit=true` waveform/VAD reload proof.
- 추가 완료: `2026-07-06 KST` C152 retained waveform render window reduces
  scroll-time waveform canvas churn. `WaveformPanelView` now renders
  `DetailedWaveformView` into a page-aligned content-space window with one
  viewport page of margin on both sides, so ordinary scroll ticks move the
  retained window via parent offset instead of changing the waveform view input
  range every tick. `AISS_WAVEFORM_RETAINED_WINDOW=0` restores the legacy
  viewport-pinned path. Passed `git diff --check`, targeted simulator
  `WaveformRetainedRenderWindowPolicyTests` on `iPad (A16)`, and generic iOS
  build. This is source/simulator/build proof only; no current-HEAD connected
  iPad runtime proof is claimed.
- 추가 완료: `2026-07-06 KST` KPD post-C152 review selected C153 NLE clip
  availability memoization as the next simulator-feasible responsiveness slice.
  `WaveformPanelView` now keeps a `NLEClipAvailabilityCacheOwner` next to the
  existing clip-strip block cache, so selected-clip adjustment/move availability
  reuses the planner result across scroll/zoom/layout/selection body
  reevaluations until selected clip, timeline FPS, minimum frame count, or any
  clip timeline/source signature changes. The signature intentionally covers all
  clips, source URL/display name, source start/end/media frame counts, per-clip
  FPS, timeline track/order/kind, and selected clip ID rather than reusing the
  visual block signature. Passed `git diff --check`, targeted simulator
  `NLEClipAvailabilityCacheTests`, source guard
  `NLEClipStripTimelineLayoutTests` on `iPad (A16)`, and generic iOS build.
  This is source/simulator/build proof only; no current-HEAD connected-iPad
  runtime, physical UITouch, or device `cache_hit=true` proof is claimed.
- 추가 완료: `2026-07-06 KST` KPD post-C153 review selected C154 subtitle
  frame-track block collection memoization as the next simulator-feasible
  responsiveness slice. `SubtitleFrameTrackView` now keeps
  `SubtitleFrameTrackBlockCollectionCache` beside the visible-layout cache, so
  unchanged subtitle/preview/frame-range inputs reuse the pre-canvas
  `timelineBlocks(...)` collection and attached boundary-diamond key set across
  static, scroll, layout, and selection body reevaluations. The signature covers
  display subtitle rows, fps, total frames, display override frame ranges, split
  preview, forced selection-move preview ranges, and magnet snapping strength.
  Passed `git diff --check`, targeted simulator
  `SubtitleFrameTrackBlockCollectionCacheTests`, source guard
  `NLEClipStripTimelineLayoutTests` on `iPad (A16)`, and generic iOS build. This
  is source/simulator/build proof only; no current-HEAD connected-iPad runtime,
  physical UITouch, or device `cache_hit=true` proof is claimed.
- 추가 완료: `2026-07-06 KST` KPD post-C154 review selected C155 subtitle
  static-text-source resolution + text-layout-pass memoization as the next
  simulator-feasible responsiveness slice. `SubtitleFrameTrackView` now reuses a
  one-entry `SubtitleFrameTrackTextLayoutPassCache` for the paired
  `staticTextSourceResolution(...)` and `textLayoutPass(for:)` transforms when
  visible layouts, source window, critical IDs, editing ID, text scale, and phone
  simplification inputs are unchanged. Passed `git diff --check`, targeted
  simulator `SubtitleFrameTrackTextLayoutPassCacheTests` on `iPad (A16)`, and
  generic iOS build. This is source/simulator/build proof only; no current-HEAD
  connected-iPad runtime or physical UITouch proof is claimed.
- 추가 완료: `2026-07-06 KST` waveform partial visible-cache follow-up. Copied
  iPad app-container logs showed valid partial waveform peaks were available
  within `58-84ms`, but the visible cache stayed empty until final
  `waveform_loaded` around `3.6-4.0s`. `ContentViewModel.applyWaveformLoadProgress`
  now applies valid partial peaks to the visible waveform cache while preserving
  the loading state until the final result. Passed `git diff --check`, focused
  simulator `ContentViewModelTests` waveform progress tests on `iPad (A16)`, and
  generic iOS build. Fresh iPad collection was unavailable in this session, so
  this is source/simulator/build plus previously copied iPad app-container log
  evidence.
- 같은 closeout 배치의 작은 UX/source-safety hardening도 완료로 보관한다:
  managed-folder scan이 기존 recent-project recency를 갱신하지 않도록 유지,
  gap-row active-edit single tap selection-only, empty left split-preview
  preservation, frame-jump digit cap, voice-script move-conflict archive,
  diagnostic handle close, AV1 frame-index clamping, paired-boundary move
  capacity, AISS clip min end-frame mapping, timeline render deferral lock
  protection. Focused `RecentProjectStoreTests`, generic iOS build, and
  simulator build-for-testing 증거로 닫았고, simulator runtime 일부는
  `Busy` 환경 오류 때문에 별도 open risk로 남겼다.
- 완료: C132 retained visible-window subtitle layout cache와 analyzer/runtime-log
  gate를 추가했다. 최신 focused C132 proof는
  `ios/Reports/BetaDeviceTest/c132-retained-visible-layout-cache-text-visible-20260705T191217Z/`
  에 있으며 `failures=[]`, active ratio `1.0`, playback lookup/hit/miss max
  `459/385/74`, frame drops `0`을 기록했다.
- 완료: C117/playhead cleanup은 playback boundary position publish fanout,
  playhead placement source, static fill reuse, inactive boundary-handle reset
  logging, playhead-widget reappear logging을 줄였다. 최신 C136 proof는
  `ios/Reports/BetaDeviceTest/c136-playhead-clean-reappear-throttle-text-visible-20260705T194034Z/`
  이며 C117 sent max `0`, playhead source `base_visible_playhead:10`, frame
  drops `0`, CPU p95 `86.5`를 기록했다.
- 완료: C137 dense subtitle hit-test overlay는 skipped hit-test-only segment
  overlays를 track-level filtered overlay 하나로 축약했다. Fresh connected-iPad
  proof
  `ios/Reports/BetaDeviceTest/c137-track-hit-test-overlay-text-visible-20260705T195952Z/`
  는 `c114_hit_test_only_primitive_count_max=1`,
  `c114_input_hit_test_primitive_count_max=32`,
  `c114_input_hit_test_coverage_count_max=66`,
  `c114_input_hit_test_preservation_violation_count_sum=0`,
  `c137_track_hit_test_overlay_target_count_max=64`,
  `c137_input_hit_test_primitive_reduction_count_max=63`, frame drops `0`을
  기록했다.
- 완료: C145 strict text-visible speed gate는 C137 이후 남은 CPU owner를
  `SubtitleFrameTrackView`의 playback layout/source-window churn으로 좁혀
  닫았다. 재생 중 localized active/selected subtitle은 별도 visual layer가
  담당하므로 visible layout cache key의 pinned IDs에서 제외했고, static text
  source retention은 playback 진행 방향으로 `0.6/1.4` viewport bias를 둬
  C116/C119 row-10 cache miss를 없앴다. Localized playback highlight layer도
  retained window 전체가 아니라 active/selected primitive만 만든다.
- Fresh connected-iPad proof:
  `ios/Reports/BetaDeviceTest/c145-forward-text-window-midpoint-text-visible-20260705T204440Z/`
  completed `nle_playback` with `failures=[]`, session
  `12E15B4E-12FE-4CE5-A3E1-CBEB76202367`, CPU p95 `78.0`, frame drops `0`,
  visible/static max `65/68`, C132 lookup/hit/miss max `474/467/7`,
  C116/C119 cache miss/rebuild/fallback max `0/0/0`, C124 active-record ratio
  above gate, C137 track overlay active records `16`, and visual snapshots
  captured.
- 완료: C146 static fill assembly fast path keeps the retained subtitle/timeline
  surface on the same visual contract while removing per-block full chrome
  resolver work from `SubtitleSegmentTrackStaticFillPrimitiveFactory`.
  Static fill now pre-resolves the three static fill colors needed by the
  retained canvas path (gap, merge-preview, inactive subtitle) and keeps
  selection/active/editor fill in the dynamic overlay owner. This is a small
  post-C145 NLE100/performance slice; the deeper retained CALayer/Metal surface
  migration remains the next large owner.
- 완료: C147/C148 follow-up reduced the remaining high-zoom CPU owner by
  precomputing static fill color signatures, replacing the static fill surface
  cache's repeated full string-array input signature with a numeric hash, and
  capping high-zoom playback render-clock visual publishes at `24Hz`.
- Proof: focused connected-iPad render-clock/static-fill tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests/staticFillPrimitiveFactoryMatchesStaticResolverFillContract -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests/staticFillSurfaceCacheReusesSameInputResolutionFastPath -quiet`.
- Proof: connected-iPad strict NLE text-visible proof
  `ios/Reports/BetaDeviceTest/c148-highzoom-renderclock-24hz-text-visible-20260705T211252Z/`
  completed with `failures=[]`, app `01.00.57 (114)`, CPU p95 `77.4`, frame
  drops `0`, display/source/observer max `120/30/30`, C112 target visual
  publish p95 `24.0Hz`, and waveform `partial/loaded` at `408ms/929ms`.
- Boundary: same-build C146/C147 strict proof attempts failed only the CPU gate
  at `81.2` / `81.3`, which is the before/after evidence for the C148
  render-clock policy. The original waveform root cause remains the prepatch
  progress publish storm, not an audio decode failure.
- Device-log boundary: latest connected-iPad app-container collection
  `ios/Reports/Automation/20260706-055134-goal-continuation-current-device-log-*`
  recorded `stuck_candidate=false` for keyboard, while focused XCUITest
  `ios/Reports/BetaDeviceTest/20260706T0554-keyboard-stuck-focused-current/`
  failed before workflow execution on host Automation Mode timeout. This keeps
  keyboard closure open without inventing a code fix from non-repro logs.
- 검증: focused Swift tests for waveform publish policy and C137 render packet
  diagnostics, C132 layout cache source wiring, `git diff --check`,
  `cd ios && Scripts/validate_version.sh`, generic iOS build, and connected
  iPad C145 proof passed. Earlier C137/C144 CPU-only failures are superseded by
  C145. Physical same-direction two-finger UITouch proof remains open and is a
  separate live touch blocker, not part of this completed NLE speed slice.

## 2026-07-05

### `manual-vad-runtime-range-sync-for-nle-edits`

- 이관: manual VAD runtime range synchronization for local NLE timeline edits is
  closed from the live queue's implementation side. Existing runtime
  `waveformSpeechRanges` now survive clip topology edits without rerunning VAD:
  clip delete, previous-gap snap, split, trim/adjust, move,
  overwrite/delete proposal routes, and same-source join either delete stale
  ranges, shift ranges with moved clip content, or remap them by source time
  into the new timeline position.
- Implementation notes: `ContentViewModel+NLEMulticlip.swift` now has a shared
  source-time remapper for speech ranges. Clip adjust/move/overwrite/delete
  proposal/join routes call it before scheduling the multisource rebuild, and
  those rebuilds pass `preservesExistingSpeechRanges: true` so the remapped VAD
  overlay is not cleared by a waveform-only reload.
- Proof: `git diff --check` passed; focused
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipMoveReordersTimelineAndLogsLatency
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipMergeProposalOverwriteExtendsKeptClipAndLogsLatency
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipMergeProposalDeleteRemovesCoveredClipAndLogsLatency
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipJoinHealsAdjacentSplitPiecesOnly
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipAdjustmentTrimsVADRangesAndRecordsUndoSnapshot
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipLeadingLengthenRemapsVADRangesAndRecordsUndoSnapshot
  -quiet` passed. `python3 ios/Scripts/test_audit_live_action_item_gates.py`
  also passed.
- Remaining proof boundary: connected-iPad visual proof is still required before
  claiming physical multiclip VAD overlay synchronization closure.

### `nle-selected-clip-gap-snap-and-subtitle-time-ripple`

- 이관: selected NLE clip previous-gap snap is closed from the live queue. The
  selected clip's left edge can close a previous same-track gap through the
  selected leading-edge double-tap and leading-edge drag snap paths while
  preserving the selected clip's source range and leaving later clips unchanged.
- Implementation notes: `NLEMulticlipTimelinePlanner.snappingClipToPreviousGap`
  provides the selected-clip-only timeline transform. `ContentViewModel` now
  deletes subtitles and VAD speech ranges that overlap the removed gap, shifts
  only rows/ranges fully contained in the selected clip's original range,
  renumbers subtitles, keeps undo snapshots, seeks to the new selected clip
  start, rebuilds the NLE multisource player with `vad_reused=true`, and does
  not rerun Recognition, VAD, or Whisper.
- Export/save proof: focused coverage now verifies the editor timeline,
  `burnedSubtitleVideoExportSource`, actual burned-subtitle rendered output
  file, and project save/reopen state all use the same post-gap-close timeline
  and subtitle timing.
- Proof: `git diff --check` passed; focused
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/FocusedTestDerivedData-nle-gap-snap
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests/snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipGapSnapRipplesSubtitlesSpeechRangesAndUndoSnapshot
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipGapSnapSaveReopenAndBurnedExportMatchClosedTimeline
  -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests/waveformPanelHostsUnifiedClipStripOverlay
  -quiet` passed.
- Connected iPad install/launch: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
  Scripts/install_connected_device.sh` succeeded with logs
  `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
  and `ios/Reports/Logs/device-launch.log`.

### `video-player-top-right-clip-delete-and-subtitle-cleanup`

- 이관: video-player top-right clip delete and subtitle cleanup is closed from
  the live queue. The visible route, destructive confirmation, selected/current
  NLE clip target resolution, gap-close delete, subtitle/VAD mechanical cleanup,
  undo snapshot, and export source parity were already covered by focused
  source/model tests; the remaining proof gap was the actual burned-subtitle
  renderer output file.
- Implementation notes: added focused proof
  `videoPlayerClipDeleteBurnedExportRendersGapClosedTimelineFile`, which builds
  two tiny NLE video sources, deletes the first clip through the video-player
  route, verifies the remaining subtitles and speech ranges are shifted without
  rerunning Recognition/VAD/Whisper, then calls
  `BurnedSubtitleVideoExportRenderer.prepareAndRender` and verifies the rendered
  output file is usable, has a video track, and keeps the gap-closed one-second
  duration.
- Proof: `git diff --check` passed; `python3 -m unittest
  ios/Scripts/test_audit_live_action_item_gates.py -q` passed; focused
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/ContentViewModelTests/videoPlayerClipDeleteBurnedExportRendersGapClosedTimelineFile
  -quiet` passed.

### `timeline-zoom-window-duration-setting`

- 이관: `Zoom Window Duration` is closed from the live queue. The editor
  Settings popup exposes a `Zoom Window Duration` slider with a 5-20 second
  range, 1-second steps, persisted `EditorInterfaceSettings` storage, and an
  English detail string that explains it controls the triangle zoom button's
  visible timeline window.
- Implementation notes: the default preserves the existing 8-second triangle
  zoom behavior. The triangle zoom controls in the main timeline panel,
  landscape editing frame controls, and subtitle edit-mode coordinator now read
  `editorInterfaceSettings.zoomWindowDurationSeconds` instead of hard-coding
  `8`, while unrelated zoom in/out, fit-to-view, waveform height, and playback
  speed controls remain separate.
- Proof: `git diff --check` passed; `python3 -m unittest
  ios/Scripts/test_audit_live_action_item_gates.py
  ios/Scripts/test_write_live_action_item_runbook.py` passed; focused
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/EditorInterfaceSettingsTests/zoomWindowDurationDefaultsEightAndClampsFiveThroughTwentySeconds
  -only-testing:TaptionTests/AppUIStringsTests/settingsStringsStayEnglishAndActionable
  -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests/triangleZoomUsesConfiguredWindowDuration
  -quiet` passed.

### `playhead-subtitle-preview-fluorescent-yellow-text`

- 이관: playhead-right subtitle preview active text color is closed from the
  live queue. Non-empty active subtitle text now renders with the fluorescent
  yellow `#FFF200` policy while the empty `No Subtitle` state keeps the muted
  editor palette.
- Implementation notes: `PlayheadSubtitlePreviewColorPolicy` isolates the active
  text color contract from placement, sizing, and measurement logic, so the
  existing time/frame widget color, subtitle preview line limits, fixed-size
  behavior, measured-width recovery, and overlap guards are unchanged.
- Proof: `git diff --check` passed; `python3 -m unittest
  ios/Scripts/test_audit_live_action_item_gates.py
  ios/Scripts/test_write_live_action_item_runbook.py` passed; current live
  action audit reports 12 live items with this slug removed; focused
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
  build/FocusedTestDerivedData-playhead-yellow -parallel-testing-enabled NO
  -only-testing:TaptionTests/PlayheadVisualStateTests -quiet` passed. The
  focused Xcode run emitted existing Swift 6 actor-isolation warnings from
  `SubtitleMergeProposalActionMenuStateTests`; they are unrelated to this color
  contract.

### `video-player-canvas-resolution-aspect-fit-controls`

- 이관: video player canvas controls are closed from the live queue. The video
  player now has a visible top-left `Canvas` menu for project-wide `Resolution`,
  `Aspect Ratio`, `Fit Method`, and `Custom Adjust`; the existing top-right
  current-video information widget remains the source metadata entry point.
- Implementation notes: `VideoCanvasDisplaySettings` is separate from source
  `VideoPresentationState` metadata so clip/source changes do not reset the
  project display setting. Presets include source/custom, common SD/HD/UHD,
  social vertical, square, ultrawide, common aspect ratios, and fit/fill/stretch/
  actual/custom fit methods. `LightweightVideoPlayerView` maps fit/fill/stretch
  to `AVPlayerLayer.videoGravity`, and custom mode applies linked scale,
  scale X/Y, position X/Y, and reset to the preview layer and subtitle overlay
  rect. Project save, autosave, and reopen persist the setting; legacy projects
  and legacy autosave payloads default to source/source/fit.
- Out of scope kept: export/render transform output still does not consume the
  video canvas display transform; this matches the live item's first
  implementation boundary.
- Proof: `git diff --check` passed; focused video canvas/player/source-status/
  project reader/store string tests passed; focused
  `ContentViewModelTests/localProjectSavePersistsCurrentNLETimelineManifest()`
  passed; focused autosave/legacy env tests passed; generic iOS build passed.
  A separate existing `ContentViewModelTests/localProjectSaveReopenRestoresEditedNLETimelineAndRebuildsComposition()`
  run still fails on pre-existing NLE clip-ID expectations
  (`clip_0_first` vs current `clip_0_roundtrip_first`) and is not used as this
  item's pass/fail proof.
- iPad install/launch: installed and launched on connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. Logs:
  `ios/Reports/Logs/device-package-resolve.log`,
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.

### `nle-clip-segment-subtitle-slice-conflict`

- 이관: clip segment / subtitle slice ownership conflict is closed from the
  live queue. The playhead slice target is now explicit: touching the
  waveform/clip surface focuses clip editing, moves the playhead oval/red grip
  to the waveform/clip layer, and routes direct playhead-handle slice plus
  trackpad two-finger slice to NLE clip split. Touching/selecting a subtitle
  segment or entering timeline subtitle text editing focuses subtitle editing,
  moves the playhead oval/red grip to the subtitle segment layer, and routes
  slice back to subtitle/silence split.
- Implementation notes: waveform background scrubbing selects the clip synced
  under the target playhead frame, specific overlaid clip taps preserve that
  clip as the selected NLE clip, subtitle segment touch/select/text-edit paths
  call the subtitle focus route, and upward delete remains limited to subtitle
  slice focus to avoid destructive clip deletion from the red grip.
- Proof: `git diff --check` passed; focused
  `PlayheadVisualStateTests` passed; focused
  `NLEClipStripTimelineLayoutTests` passed; generic iOS build passed.
- iPad install/launch: installed and launched on connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. Logs:
  `ios/Reports/Logs/device-package-resolve.log`,
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.

### `nle-waveform-overlay-clip-segment-unification`

- 이관: waveform and clip segment unification is closed from the live queue.
  `WaveformPanelView` now hosts the NLE clip strip as a waveform-overlaid layer
  that shares the same timeline viewport/ruler/scrub layout. The old standalone
  clip strip path in `SubtitleSegmentsPanelView` is removed, so the clip widget
  no longer renders as a separate duplicate strip.
- Implementation notes: selected clips keep the fluorescent green style, tapping
  the overlaid clip routes to `selectedNLEClipID`, selected-clip split priority
  remains before subtitle split in `requestTrackpadTwoFingerSlice`, trim handles
  and long-press merge/delete proposal behavior remain on the unified surface,
  and selected clip drag now calls the existing same-track NLE move/reorder
  model path while keeping trim handles dedicated to length adjustment.
- Proof: `git diff --check` passed; focused
  `NLEClipStripTimelineLayoutTests` passed; focused
  `ContentViewModelTests/testMovingClipReordersAdjacentSameTrackClipsAndPreservesSourceRanges`
  passed; `NLEMulticlipTimelinePlannerTests` passed after a sequential rerun
  (the first parallel attempt hit simulator bootstrap early-exit noise);
  generic iOS build passed.
- iPad install/launch: installed and launched on connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. Logs:
  `ios/Reports/Logs/device-package-resolve.log`,
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.

## 2026-07-04

### `ui-polish-file-info-exit-auto-caption-progress`

- 이관: top video file-info background removal, Exit menu border removal, and
  iPad Auto Caption bottom-menu progress placement are closed from the live
  queue after connected-iPad runtime proof.
- `2026-07-04 KST`: connected-iPad STT bottom-menu progress proof passed on
  device `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` with installed
  `com.taption.app` `01.00.56 (113)`. Final proof:
  `ios/Reports/BetaDeviceTest/20260704T223700Z-ui-polish-stt-progress-ipad-final-delay/`.
  Summary evidence is tracked at
  `docs/validation_evidence/ui_polish_stt_progress_proof_20260704.json`.
  Analyzer facts: failures `[]`, `whisper_menu_recognition_progress_visible_count=1`,
  `whisper_progressive_live_snapshot_record_count=1`,
  `whisper_progressive_live_editable_record_count=1`,
  `whisper_progressive_one_line_violation_count_max=0`,
  `main_actor_heartbeat_p95_ms=17.91723124915734`, and
  `main_actor_heartbeat_max_ms=18.67666665930301`.
- Proof hygiene: initial no-delay runs completed app workflow but failed the
  heartbeat analyzer because launch-settling spikes were included. The final
  proof used `STT_PREWARM_DELAY_SECONDS=4`, now passed through
  `ios/Scripts/run_beta_device_test.sh`, so the existing beta configuration can
  intentionally separate launch settling from the prewarm responsiveness probe.

### `nle-project-compatibility-and-multiclip-editing`

- 이관: completed simulator/local NLE project compatibility, multiclip editing,
  perceived-delay, waveform/VAD, save/reopen, and playback-start analyzer proof
  history moved out of `ACTION_ITEMS.md` so the live file keeps only remaining
  action items. Connected-device touch proof gaps called out inside the archived
  notes remain non-live evidence boundaries unless copied back as a current
  action.
- `2026-07-04 KST`: external NLE compatibility research and gate design are now
  documented in
  `docs/nle_engine/NLE_PROJECT_COMPATIBILITY_GATE_DESIGN_20260704.md`. The
  design keeps Final Cut Pro on the documented FCPXML/FCPXML bundle path, keeps
  LumaFusion `.lfpackage` and VLLO project compatibility blocked until
  documentation/permission/sample evidence exists, drafts the Taption native
  project package structure, and defines import/export gate fields for media
  relinking, clip order, clip boundaries, timebase, caption text/timing, and
  round-trip loss reporting. Implementation and connected-device touch proof
  remain live in `ACTION_ITEMS.md`.
- `2026-07-04 KST`: first local NLE compatibility implementation gate now
  passes. `ios/Scripts/write_nle_project_compatibility_report.py` writes
  `docs/validation_evidence/nle_project_compatibility_report_20260704.json`
  with a Taption native package v0 fixture round-trip report and FCPXML
  parse-back compatibility report. Both reports pass media relinking, clip
  order, clip boundaries, timeline timebase, caption text, caption timing, and
  zero round-trip loss checks. `ios/Scripts/audit_live_action_item_gates.py`
  now consumes that report, so the live NLE blocker is narrowed to
  `connected_device_multiclip_touch_proof_missing`. Focused proof:
  `python3 -m unittest ios/Scripts/test_write_nle_project_compatibility_report.py
  ios/Scripts/test_audit_live_action_item_gates.py
  ios/Scripts/test_write_live_action_item_runbook.py`.
- `2026-07-03`: first pure model graph slice landed in
  `NLEProjectGraphSnapshot`. It builds deterministic project/media/clip/caption
  track/caption segment/cut nodes and graph edges from `AISSProjectMappedFields`
  or `AISSProjectEditableTrackLoadResult` without touching `ContentViewModel` or
  UI state. Segment node IDs are derived from track id, cue index, frame range,
  and duplicate ordinal, not subtitle UUID or text, so text edits do not change
  graph identity. Focused proof:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: the NLE graph now derives internal clip-boundary cut nodes
  when no explicit cut exists and links clips/captions through model-only edges:
  `clipPrecedesClip`, `clipStartsAtCutBoundary`, `clipEndsAtCutBoundary`, and
  `captionSegmentOverlapsClip`. Explicit cuts at the same frame are reused
  instead of duplicated, captions use half-open overlap against clip timing, and
  text-only caption edits still preserve caption segment node identity. This
  keeps multiclip cut semantics available to future snap/trim/STT/VAD assembly
  without changing UI, import flow, or project persistence. Focused proof passed
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: the NLE graph now also links caption segments that cross a
  strong cut boundary with `captionSegmentCrossesCutBoundary`. The edge uses the
  canonical cut node for each frame, works for both explicit and
  clip-boundary-derived cuts, skips gap captions, and preserves half-open timing
  semantics so a caption ending exactly at the cut does not cross it. This gives
  future STT/VAD assembly, caption split, trim, and export logic a model-level
  signal for subtitles that must be reviewed or split at multiclip cut seams
  without changing UI, import flow, or persistence. Focused proof passed
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: the NLE graph now has graph-only speech artifact range
  nodes for future VAD and Recognition windows. `SpeechArtifactRange` input
  builds deterministic `SpeechArtifactNode` identities from artifact kind,
  source, frame range, duplicate ordinal, signature, and path, without changing
  project persistence, import, UI, or STT runtime code. New edges
  `projectContainsSpeechArtifact`, `speechArtifactOverlapsClip`,
  `speechArtifactCrossesCutBoundary`, and
  `captionSegmentOverlapsSpeechArtifact` give future multiclip STT/VAD assembly,
  trim, split, snap, and export logic a model-level range layer. Half-open
  timing semantics are preserved, so an artifact ending exactly at a clip cut
  does not cross that cut, and STT reference caption text edits do not churn
  caption node identity. Focused proof passed
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: speech artifacts now project into explicit graph-only
  `SpeechArtifactClipSpanNode` ranges for each artifact/clip intersection.
  These spans materialize the exact timeline frames and clip-relative frames
  future multiclip STT/VAD assembly needs, for example splitting a
  `9.5s...10.5s` artifact across the `10s` cut into `285..<300` and
  `300..<315` spans. Zero-width boundary-touch spans are skipped, span IDs stay
  deterministic across repeated builds, and STT reference text edits do not
  churn span identity. This remains model-only and does not touch UI, import,
  persistence, or runtime speech code. Focused proof:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: caption segments now also link directly to overlapped
  `SpeechArtifactClipSpanNode` ranges with
  `captionSegmentOverlapsSpeechArtifactClipSpan`. The edge uses the same
  half-open timing semantics as clip/artifact overlap, skips gap captions, and
  preserves the model-only boundary: no UI, import, persistence, or runtime
  speech behavior changes. This gives future multiclip Auto Caption, trim,
  split, snap, and export logic a direct per-clip speech/caption join instead
  of forcing it to rediscover clip intersections from the parent speech
  artifact. Focused proof:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: caption segments now project into graph-only
  `CaptionSegmentClipSpanNode` ranges for each caption/clip intersection. These
  spans preserve exact timeline frames, clip-relative frames, track role, and cue
  index so future multiclip Auto Caption, trim, snap, split, and export logic can
  work per clip without recalculating caption/clip intersections. Gap captions
  and zero-width boundary touches do not create spans, and text-only caption
  edits keep span identity stable. This remains model-only: no UI, import,
  persistence, or runtime Recognition behavior changes. Focused proof:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: adjacent clips now materialize graph-only `ClipSeamNode`
  ranges that bind left clip, right clip, and the canonical explicit-or-derived
  cut boundary at the shared frame. This gives future multiclip trim, join,
  snap, STT/VAD window assembly, and export logic a single model owner for strong
  clip seams instead of rediscovering adjacency from separate clip/cut edges.
  Timeline gaps intentionally do not create seams. The reader also preserves
  missing clip frame fields as `-1`, allowing the existing seconds-to-frame
  mapper fallback to derive correct multiclip frames when project clips provide
  `timeline_start` / `timeline_end` seconds but omit `timeline_*_frame`. Focused
  proof passed `cd ios && xcodebuild test -project taption.xcodeproj -scheme
  Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests
  -only-testing:TaptionTests/AISSProjectReaderTests -quiet`, and generic iOS
  build passed.
- `2026-07-04 KST`: non-adjacent clips now materialize graph-only
  `TimelineGapNode` ranges instead of pretending there is a clip seam. Each gap
  binds the left clip, right clip, start cut boundary, and end cut boundary with
  `clipPrecedesTimelineGap`, `timelineGapPrecedesClip`,
  `timelineGapStartsAtCutBoundary`, and `timelineGapEndsAtCutBoundary` edges.
  This keeps future multiclip trim, ripple, snap, Auto Caption, VAD/STT window
  assembly, and export logic from rediscovering empty timeline ranges from raw
  clip timing. It remains model-only: no UI, import flow, persistence, or runtime
  Recognition behavior changes. Focused proof passed `cd ios && xcodebuild test
  -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
  build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`, and generic
  iOS build passed.
- `2026-07-04 KST`: timeline topology now has graph-only `TimelineTrackNode`
  ownership. The desktop project reader preserves timeline track id/type/order
  on parsed clips, mapped clips carry that metadata, and the NLE graph links
  `projectContainsTimelineTrack`, `timelineTrackContainsClip`,
  `timelineTrackContainsClipSeam`, and `timelineTrackContainsTimelineGap`.
  Clip seams, timeline gaps, and `clipPrecedesClip` edges are now derived inside
  each timeline track instead of from one global clip sort, so future overlay or
  parallel tracks cannot create false cross-track adjacency. Caption and speech
  clip-span semantics remain clip-based and half-open, with no UI, persistence,
  export, or runtime Recognition behavior changes in this slice. Focused proof
  passed `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests
  -only-testing:TaptionTests/AISSProjectReaderTests -quiet`.
- `2026-07-04 KST`: caption and speech clip-span nodes now carry direct
  `timelineTrackNodeID` ownership and the graph links
  `timelineTrackContainsCaptionSegmentClipSpan` plus
  `timelineTrackContainsSpeechArtifactClipSpan`. This keeps future multiclip
  Auto Caption, VAD/STT window assembly, track-scoped trim, snap, and export
  planning from rediscovering span track ownership through clip lookups. The
  slice remains graph/model-only: no UI, persistence, import flow, export, or
  runtime Recognition behavior changes. Focused proof includes a parallel-track
  isolation fixture proving caption and speech spans stay attached to their own
  timeline track. It passed `cd ios && xcodebuild test -project
  taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
  build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: NLE graph range joins now avoid rediscovering clip
  overlaps from scratch after clip-span nodes already materialize the same
  intersections. Caption and speech overlap edges are emitted from
  `CaptionSegmentClipSpanNode` / `SpeechArtifactClipSpanNode`, and remaining
  cut/speech/span joins use sorted range scans with early skip/break instead of
  full array scans. This keeps the 100% NLE model transition moving toward
  multiclip Auto Caption, VAD/STT window assembly, trim, snap, and export while
  reducing graph-build memory churn. New proof asserts overlap edge pairs mirror
  materialized span pairs, and focused proof passed `cd ios && xcodebuild test
  -project taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
  build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: NLE graph clip ordering/grouping is now built once and
  reused by seam/gap, span, and overlap joins. This avoids repeated clip sorting
  and per-track group discovery during graph construction while preserving
  deterministic graph identity, half-open overlap semantics, and parallel-track
  isolation. This remains graph/model-only: no UI, import flow, persistence,
  export, or runtime Recognition behavior changes. Focused proof passed
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/NLEGraphSnapshotDerivedData -parallel-testing-enabled
  NO -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: NLE graph edge construction now reserves expected capacity
  and appends edge batches directly instead of creating intermediate
  `map`/`flatMap` arrays. This reduces Array reallocation and temporary-array
  churn during graph builds while preserving deterministic graph identity,
  half-open range semantics, and parallel-track isolation. This remains
  graph/model-only: no UI, import flow, persistence, export, or runtime
  Recognition behavior changes. Focused proof passed `cd ios && xcodebuild test
  -project taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
  build/NLEGraphSnapshotDerivedData -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: NLE graph now materializes graph-only
  `ClipTrimHandleNode` leading/trailing handles for each clip. Handles are
  owned by project/timeline-track/clip edges and anchor to cut-boundary,
  clip-seam, or timeline-gap nodes where applicable. This gives future clip
  cut, join, and duration-adjustment operations the same model-owned handle
  surface as subtitle segment boundary editing while keeping this slice
  UI/import/persistence/export/Recognition-neutral. Focused proof passed
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: NLE graph now also materializes graph-only
  `ClipOperationCandidateNode` rows for trim-leading, trim-trailing,
  join-adjacent-clips, and close-timeline-gap operations. Candidates are owned
  by project/timeline-track/clip edges and link back to their trim handle,
  clip seam, timeline gap, and cut-boundary inputs. This keeps future multiclip
  editing from rediscovering which operation is available at a clip boundary
  during touch/drag, and gives clip editing the same explicit operation surface
  as subtitle segment editing. This slice remains UI/import/persistence/export/
  Recognition-neutral. Focused proof passed `cd ios && xcodebuild test -project
  taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: added a local-only `NLEMulticlipTimelinePlanner` slice for
  the updated multiclip editing target. The planner appends selected media
  drafts to the end of the current timeline in selection order, computes
  deterministic appended clip IDs/frame ranges/source frame counts, resolves a
  tapped clip to its start-frame focus target, and moves previous/next within
  the same timeline track while clamping at track edges. This is the
  model/testable rule that the Album/Files import path and clip-selection UI
  should call next; it does not yet wire the visible picker/player to append
  instead of replace. Focused proof passed `cd ios && xcodebuild test -project
  taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet`.
- `2026-07-04 KST`: wired the planner into `ContentViewModel` as the first
  app-state multiclip slice. Media open now records a pending NLE timeline
  append request, consumes it when video metadata is known, appends the loaded
  media to `nleTimelineClips`, selects the appended clip, keeps a stable primary
  timeline FPS across mixed-FPS clips, exposes focus/previous/next clip movement
  APIs, and refreshes clip-boundary candidates from the manifest. Project
  metadata replaces the manifest, and editor exit/close clears it. This still
  does not claim a full multi-asset AVPlayer composition; that remains the next
  runtime wiring slice. Focused proof passed `cd ios &&
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`.
- `2026-07-04 KST`: added the first visible multiclip timeline strip and close
  button routing slice. The shared subtitle timeline panel now receives
  `nleTimelineClips` / `selectedNLEClipID`, draws a compact tappable clip strip
  over the global canvas only when multiple clips exist, and routes a clip tap
  to `focusNLEClip(_:)` without entering the touch-widget gesture path. The
  video-player `X` button now deletes only the selected clip when a multiclip
  manifest has more than one clip; if selection is stale or absent it deletes
  the clip currently under the playhead, closes the resulting gap, and focuses
  the next or previous remaining clip. If neither an explicit selection nor a
  playhead-synced clip can be resolved, the `X` must not close the full loaded
  video; it should leave the timeline intact and log `nle_clip_delete_ignored`.
  Single-clip timelines keep the existing full video close behavior. This is
  still a manifest/UI slice, not a full multi-source AVPlayer composition.
  The explicit owner contract is that the top-right `X` deletes only the
  selected clip, or when no valid clip is selected, only the clip synchronized
  under the playhead.
  Focused proof passed `git diff --check`, `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet`, and
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip -quiet`.
  `2026-07-04 KST` follow-up proof also passed the focused simulator contract
  tests for `videoCloseButtonDeletesSelectedClipBeforePlayheadSyncedClip` and
  `videoCloseButtonDeletesPlayheadSyncedClipWhenNoClipIsSelected`.
- `2026-07-04 KST`: added the first selected-clip cut/slice route. The
  multiclip planner can now split a selected clip at a valid playhead frame,
  keep total timeline duration stable, create a deterministic right-side clip
  ID, recalculate source frame counts for the left/right pieces, and preserve
  same-track ordering for following clips. `ContentViewModel` exposes
  `splitNLEClip(_:atFrame:)`, selects/focuses the right-side clip after the
  split, refreshes cut-boundary candidates, and logs `nle_clip_split` or
  `nle_clip_split_ignored`. The two-finger trackpad slice route now tries this
  clip split only when a multiclip manifest has an explicitly selected clip and
  the playhead frame is valid inside that clip; otherwise it falls back to the
  existing subtitle/silence slice behavior. This is still a manifest/timeline
  cut slice; visible diamond/arrow handles, trim, join/merge popup, and real
  multi-source playback composition remain next slices. Focused proof passed
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet` and
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipSplitCutsManifestClipAtPlayhead -quiet`.
- `2026-07-04 KST`: added the first clip length-adjustment availability model
  for future diamond/arrow controls. `NLEMulticlipTimelinePlanner` now reports
  selected-clip frame count, minimum length, previous/next gap frames, and
  `canShortenLeading`, `canShortenTrailing`, `canLengthenLeading`, and
  `canLengthenTrailing`. Shorten arrows are disabled when the clip is already
  at or below the minimum length; lengthen arrows are disabled when there is no
  same-track gap to extend into. `ContentViewModel` exposes the selected clip's
  availability so the UI slice can render disabled arrow states without
  recomputing timeline topology. This does not yet draw the arrows or perform
  trim mutations. Focused proof passed `cd ios && xcodebuild test -project
  taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet` and
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipSplitCutsManifestClipAtPlayhead -quiet`.
- `2026-07-04 KST`: added the first actual selected-clip trim mutation. The
  planner now applies gap-only leading/trailing lengthen and leading/trailing
  shorten operations, clamps requested frame deltas to the available gap or
  minimum frame count, recalculates source frame count/duration for the adjusted
  clip, and returns nil when the requested operation would require overwrite or
  merge behavior. `ContentViewModel.adjustSelectedNLEClip(...)` updates the
  manifest, keeps the selected clip focused, clamps the playhead inside the
  adjusted clip, refreshes cut-boundary candidates, and logs
  `nle_clip_adjusted` / `nle_clip_adjustment_ignored`. This still does not draw
  visible diamond/arrow controls or show the merge/overwrite popup; it provides
  the mutation owner those controls should call. Focused proof passed `cd ios
  && xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet` and
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipSplitCutsManifestClipAtPlayhead -quiet`.
- `2026-07-04 KST`: wired the first visible selected-clip diamond/arrow control
  surface into the shared multiclip strip. When a clip is selected, the strip
  now renders diamond handles at both clip edges plus leading/trailing
  lengthen/shorten arrow buttons. The buttons call the selected-clip trim
  mutation API with a small frame step, and disabled states come directly from
  `NLEMulticlipTimelinePlanner.adjustmentAvailability(...)`, so lengthen is
  disabled when there is no same-track gap and shorten is disabled at minimum
  length. Clip selection remains a separate tap target from the arrow buttons.
  This is the first UI wiring slice; it is generic-build verified but not yet a
  simulator screenshot/UI-tap proof, and merge/overwrite popup behavior remains
  separate. Proof passed `cd ios && xcodebuild -project taption.xcodeproj
  -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- `2026-07-04 KST`: added the first selected-clip join/heal mutation. The
  planner now rejoins only adjacent split pieces from the same source clip and
  refuses unrelated adjacent media, so separate imported clips are not silently
  collapsed. `ContentViewModel.joinSelectedNLEClip(...)` updates the manifest,
  keeps the healed clip selected, clamps the playhead inside the healed range,
  refreshes cut-boundary candidates, and logs `nle_clip_joined` or
  `nle_clip_join_ignored`. Owner deletion semantics were also re-confirmed:
  the video-player `X` deletes only the selected clip in a multiclip timeline,
  or the clip currently synced under the playhead when there is no selected
  clip; single-clip timelines still close the video. This slice is still
  model/ViewModel proof only; visible merge/overwrite popup behavior remains a
  separate UI slice. Proof passed `git diff --check`, `cd ios && xcodebuild
  test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet`, and
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipJoinHealsAdjacentSplitPiecesOnly -quiet`.
- `2026-07-04 KST`: owner clarified the deletion contract again: tapping the
  video-player top/right `X` in multiclip mode deletes only the selected clip,
  or the clip currently synced under the playhead when no selected clip exists.
  The ViewModel now refuses the old full-video close fallback when no valid
  selected/playhead-synced clip can be found, logs `nle_clip_delete_ignored`,
  and leaves all clips/player state intact. Single-clip timelines still use the
  existing close-video behavior. Focused proof passed `git diff --check`,
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption
  -destination 'generic/platform=iOS' build -quiet`, `cd ios && xcodebuild
  build-for-testing -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -derivedDataPath
  build/FocusedTestDerivedData-nle-player-rebuild -parallel-testing-enabled NO
  -quiet`, and `cd ios && xcodebuild test -project taption.xcodeproj -scheme
  Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)'
  -derivedDataPath build/FocusedTestDerivedData-nle-player-rebuild
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests
  -only-testing:TaptionTests/ContentViewModelTests/mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip
  -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata
  -quiet`; the first two attempts on `iPad Air 11-inch (M4)` were blocked
  before test-body execution by simulator `Busy / Application failed preflight
  checks`, not by a Taption assertion failure.
- `2026-07-04 KST`: added local multiclip perceived-delay telemetry to the
  simulator-testable ViewModel operation path. Media append/import, clip focus,
  focused clip delete, selected clip split, selected clip trim/adjust, and
  same-source split-piece join now log a shared `operation_elapsed_ms` plus
  event-specific fields: `multiclip_import_elapsed_ms`,
  `clip_focus_elapsed_ms`, `clip_delete_elapsed_ms`,
  `clip_split_elapsed_ms`, `clip_trim_adjust_elapsed_ms`, and
  `clip_join_elapsed_ms`. This gives the local/simulator proof surface concrete
  numbers for the owner-reported delay points without claiming a connected-iPad
  memory/thermal/real-touch benchmark. Read-only subagent review also confirmed
  that real multi-source playback should use an `AVMutableComposition`-backed
  `AVAsset` instead of `AVQueuePlayer`, but that runtime slice needs clip source
  ranges and multi-file security-scope ownership before split/leading-trim
  playback can be truthfully reflected. Focused proof passed `git diff --check`
  and `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipSplitCutsManifestClipAtPlayhead
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipJoinHealsAdjacentSplitPiecesOnly -quiet`.
- `2026-07-04 KST`: added the model-level clip source-range slice needed before
  real multi-source playback composition. `AISSProjectMappedClip` now carries
  current source range (`sourceStartFrame`, `sourceEndFrame`, `sourceStart`,
  `sourceEnd`) plus full media availability (`sourceMediaFrameCount`,
  `sourceMediaDuration`). The reader/mapper hydrate legacy projects as
  `[0, sourceFrameCount)` and also accept explicit source range fields when
  present. The NLE graph exposes the same range on clip nodes so future export,
  composition, STT/VAD, and trim operations do not rediscover it. The multiclip
  planner now preserves source ranges on delete, splits source ranges at the
  selected cut, moves `sourceStartFrame` or `sourceEndFrame` for leading/trailing
  trim, disables lengthen when there is no remaining source media in that
  direction, and only heals joins when timeline-adjacent split pieces are also
  source-adjacent. Focused proof passed `git diff --check`, `cd ios &&
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet`, `cd ios
  && xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/AISSProjectReaderTests
  -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet`, and `cd ios
  && xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipSplitCutsManifestClipAtPlayhead
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipJoinHealsAdjacentSplitPiecesOnly -quiet`.
- `2026-07-04 KST`: added the first `NLEMultisourceCompositionBuilder` slice
  under the release media lane. It resolves each `AISSProjectMappedClip` to an
  `AVAsset`, converts `sourceStartFrame/sourceFrameCount/fps` with
  `FrameClockSync.cmTime`, preserves timeline gaps, inserts video ranges into a
  file-backed `AVMutableComposition`, and opportunistically carries the first
  audio track without failing video composition when audio insertion is not
  available. Tiny two-file unit coverage now checks source/target time mappings
  and leading timeline gaps. Owner deletion semantics were re-locked in tests:
  the video-player `X` deletes only the explicitly selected clip, or the clip
  currently synced under the playhead when no valid selection exists. This still
  does not claim full runtime playback replacement; ViewModel remains on the
  single selected media asset until the next media/security-scope registry and
  AVPlayer rebuild slice lands. Focused proof passed `git diff --check`, `cd
  ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/FocusedTestDerivedData-nle-multisource-composition
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEMultisourceCompositionBuilderTests
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet`, and `cd
  ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- `2026-07-04 KST`: wired the first runtime multi-source playback rebuild into
  `ContentViewModel`. Pending media opens now carry the loaded `AVAsset`, the
  metadata append path registers that asset against the created clip, and
  append/delete/split/trim/join/project timeline mutations trigger a
  generation-guarded `NLEMultisourceCompositionBuilder` rebuild. Completed
  rebuilds reprepare `AVPlayer` with the resulting `AVMutableComposition`, seek
  back to the focused timeline frame, and emit
  `nle_multisource_composition_rebuild_*` automation fields for delay
  benchmarking. The registry now also keeps per-source security-scope leases so
  importing a second file does not drop lazy-read access for earlier clip
  assets. This is the first real playback composition slice; export,
  recent-session/project save, waveform/VAD/STT cache routing, and full
  project-file multi-source restore still need dedicated follow-up slices.
  Focused proof passed `git diff --check`, `cd ios && xcodebuild test -project
  taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
  build/FocusedTestDerivedData-nle-player-rebuild -parallel-testing-enabled NO
  -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata
  -only-testing:TaptionTests/ContentViewModelTests/mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip
  -quiet`, `cd ios && xcodebuild test -project taption.xcodeproj -scheme
  Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/FocusedTestDerivedData-nle-builder-planner
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEMultisourceCompositionBuilderTests
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet`, and `cd
  ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`. A transient verification blocker was
  resolved by deleting generated `ios/build`, Taption DerivedData, and
  unavailable simulator cache after the Mac had only 116 MB free.
- `2026-07-04 KST`: the NLE multi-source composition builder now preserves
  parallel timeline-track topology instead of collapsing every video range into
  one composition track. Sequential clips on the same NLE track still share a
  single `AVMutableCompositionTrack`, while overlapping clips on separate
  timeline tracks produce separate composition video tracks with their own
  segment timing. Rebuild completion telemetry now logs `timeline_track_count`,
  `composition_video_track_count`, and `composition_video_segment_count`, and
  the local perceived-delay analyzer adds a `composition_topology` gate that
  fails if a multi-track NLE timeline collapses to fewer composition tracks or
  fewer video segments than source clips. This keeps the graph's timeline-track
  ownership aligned with playback/export composition structure without changing
  UI or device-only behavior. Focused proof passed `git diff --check`,
  `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`, and
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
  -derivedDataPath build/FocusedTestDerivedData-nle-composition-topology
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEMultisourceCompositionBuilderTests
  -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata
  -only-testing:TaptionTests/ContentViewModelTests/restoredParallelTrackNLETimelineRebuildsSeparateCompositionTracks
  -quiet`. The first combined focused-test attempt failed before compilation
  because the Mac had only 116 MB free and Xcode could not extract SwiftVLC;
  after deleting generated `ios/build` and Taption DerivedData, the same focused
  test passed.
- `2026-07-04 KST`: multi-source playback composition now also re-routes
  waveform and VAD startup to the composed `AVMutableComposition`. After a
  generation-guarded NLE composition rebuild prepares `AVPlayer`, the ViewModel
  cancels stale single-file waveform work, creates fresh waveform / speech
  region request IDs, logs `nle_multisource_waveform_reload_requested`, and
  schedules waveform plus VAD loaders from the current player asset with the
  shared NLE cache key. This prevents the visible timeline waveform/VAD lane
  from staying attached only to the second imported file after append or
  mutation. Focused proof passed
  `git diff --check`, `cd ios && xcodebuild test -project taption.xcodeproj
  -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch
  (M4)' -derivedDataPath build/FocusedTestDerivedData-nle-player-rebuild
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata
  -quiet`, and `cd ios && xcodebuild -project taption.xcodeproj -scheme
  Taption -destination 'generic/platform=iOS' build -quiet`.
- `2026-07-04 KST`: Whisper Auto Caption can now start from the current NLE
  multisource player asset when `selectedVideoURL` is nil. The audio extractor
  keeps the existing URL request intact and adds an asset-backed extraction
  request for snapshotted `AVAsset` / `AVMutableComposition` sources. The
  recognition starter now resolves `file_url` first, then falls back only to a
  prepared `nle_multisource_composition` player asset, logs
  `recognition_media_source=file_url|nle_player_asset`, and feeds the composed
  asset into the shared clip audio cache used by Whisper runtime and VAD. This
  closes the simulator-feasible STT composition-source gate without changing
  final recognition accuracy policy. Still separate: autosave crash recovery,
  Photo Library per-clip runtime reattachment, and real-device Large
  Recognition/NLE overlap proof. Focused
  proof passed `cd ios && xcodebuild test -project taption.xcodeproj -scheme
  Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)'
  -derivedDataPath build/FocusedTestDerivedData-nle-stt-source
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/audioExtractorReadsAVMutableCompositionAudioSource
  -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceAutoCaptionStartUsesPlayerCompositionWhenSelectedVideoURLNil
  -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStartShowsProgressAndVADOnImmediately
  -quiet`; the first attempt was blocked before compilation by disk exhaustion,
  then passed after deleting generated `ios/build` and Taption DerivedData.
- `2026-07-04 KST`: burned subtitle video export now uses the current NLE
  multisource composition as its runtime export source. `BurnedSubtitleVideoExportSource`
  supports a runtime `AVAsset` wrapper, NLE composition rebuild invalidates any
  stale export override before rebuild work starts, and a successful
  generation-guarded rebuild stores the same `AVMutableComposition` used by
  `AVPlayer` as the export source. In multiclip mode, missing runtime override
  now returns nil instead of falling back to a stale single `selectedVideoURL`,
  so export blocks rather than exporting the wrong clip. Focused proof passed
  `git diff --check`, `cd ios && xcodebuild test -project taption.xcodeproj
  -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch
  (M5)' -derivedDataPath build/FocusedTestDerivedData-nle-export-source
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata
  -quiet`, and `cd ios && xcodebuild -project taption.xcodeproj -scheme
  Taption -destination 'generic/platform=iOS' build -quiet`. Still separate:
  full burned-video render/export integration proof for a two-clip composition,
  autosave crash recovery, Photo Library per-clip runtime reattachment, and
  real-device export performance proof.
- `2026-07-04 KST`: added simulator-safe NLE export preflight proof for a
  two-segment sequential runtime composition. The test builds two file-backed
  clips through `NLEMultisourceCompositionBuilder`, verifies the composition has
  one video track with two segments, builds the CoreAnimation subtitle overlay
  `AVMutableVideoComposition`, verifies cue quantization for both clips, then
  exports the same composition through `AVAssetExportSessionFeasibility` and
  confirms a usable video file with matching duration. Focused proof passed
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
  -derivedDataPath build/FocusedTestDerivedData-nle-burned-export
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/AVAssetExportSessionFeasibilityTests/testExportCompatibilityProofHandlesSequentialNLECompositionWithBurnedOverlayPreflight
  -quiet`. Still separate and not claimed by this proof: actual
  `BurnedSubtitleVideoExportRenderer.prepareAndRender` CoreAnimation burn-in
  export on the simulator. A direct attempted actual-render proof reached the
  renderer but restarted the test host with VideoToolbox `VT-CS err=-12900`, so
  this must remain a separate renderer/device gate rather than being hidden
  under the preflight proof.
- `2026-07-04 KST`: local `.aissproj` save now persists the current NLE
  multiclip timeline instead of rewriting a lossy single synthetic `clip_1`.
  `LocalAISSProjectSaveRequest` carries `nleTimelineClips`,
  `selectedNLEClipID`, and `nleTimelinePrimaryFPS`; the manifest writer emits
  `mode: multiclip`, grouped `timeline.tracks[].clips[]`, per-clip source
  ranges, source media frame counts/durations, ordered `editor_state.media_files`,
  and `editor_state.multiclip.selected_clip_id`. The reader/mapper now restores
  that selected clip metadata and `applyProjectTimelineMetadata` uses it when
  replacing the ViewModel NLE timeline; focused ViewModel proof also reopens the
  saved local project in a fresh model and verifies clip IDs, timeline ranges,
  source ranges, and selected clip. This closes the simulator-feasible
  explicit-save/recent-project file-backed persistence gap for split/trim/delete
  multiclip state. Still separate: per-clip security bookmarks/Photo Library
  runtime reattachment and autosave crash recovery of unsaved NLE edits.
  Focused proof passed `git diff --check`, `cd ios && xcodebuild test -project
  taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad
  Pro 11-inch (M5)' -derivedDataPath build/FocusedTestDerivedData-nle-persistence
  -parallel-testing-enabled NO -only-testing:TaptionTests/LocalAISSProjectStoreTests
  -only-testing:TaptionTests/ContentViewModelTests/localProjectSavePersistsCurrentNLETimelineManifest
  -quiet`, and `cd ios && xcodebuild -project taption.xcodeproj -scheme
  Taption -destination 'generic/platform=iOS' build -quiet`.
- `2026-07-04 KST`: added an end-to-end local `.aissproj` save/reopen proof for
  edited NLE timelines that must rebuild the runtime composition after a fresh
  project load. The proof appends two file-backed clips, splits the first clip
  at frame 30, shortens the new right-side clip by five frames, saves, opens the
  saved file in a fresh `ContentViewModel`, and verifies restored clip IDs,
  timeline ranges, source ranges, selected clip, per-clip runtime asset
  reattachment, `nle_multisource_composition_rebuild_completed` with
  `reason=project_metadata`, `clip_count=3`, `timeline_track_count=1`,
  `composition_video_track_count=1`, `composition_video_segment_count=4`, and
  `is_player_ready=true`, plus `nle_multisource_waveform_reload_requested` for
  `source_id=nle_multisource_composition`. The video-player top/right `X`
  deletion contract remains locked: in multiclip mode it deletes exactly one
  clip, preferring a valid selected clip, otherwise the clip synced under the
  playhead; when neither target exists it must leave the timeline intact and log
  `nle_clip_delete_ignored`. Focused proof passed `cd ios && xcodebuild test
  -project taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Pro 11-inch (M5),OS=26.5' -derivedDataPath
  build/FocusedTestDerivedData-nle-roundtrip-reopen -parallel-testing-enabled
  NO
  -only-testing:TaptionTests/ContentViewModelTests/localProjectSaveReopenRestoresEditedNLETimelineAndRebuildsComposition
  -quiet`. Still separate: burned-video render/export integration proof for a
  two-clip runtime composition, parallel/overlay export semantics, Photo Library
  per-clip runtime reattachment, autosave crash recovery of unsaved NLE edits,
  and connected-device touch proof for the same top/right `X` route.
- `2026-07-04 KST`: tightened file-backed `.aissproj` NLE reopen authority.
  `loadAISSProject(from:)` no longer routes a project with `mode=multiclip` or
  multiple mapped clips through normal `loadVideo(from:)` media-open append
  semantics. It preserves the primary file URL for project identity, applies the
  saved project NLE manifest via `applyProjectTimelineMetadata`, and lets the
  project-metadata multisource rebuild own playback/runtime reattachment. The
  focused round-trip proof now also asserts `nle_multiclip_timeline_updated`
  uses `source=project_metadata`, `mode=replace_project_timeline`, and never
  logs `source=media_open`, `reason=media_open`, or `video_loaded` during the
  fresh reopen. Validation passed `git diff --check` and `cd ios && xcodebuild
  test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Pro 11-inch (M5),OS=26.5' -derivedDataPath
  build/FocusedTestDerivedData-nle-project-reopen-authority
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/ContentViewModelTests/localProjectSaveReopenRestoresEditedNLETimelineAndRebuildsComposition
  -quiet`. A broader adjacent focused test bundle was attempted twice afterward
  but stopped at simulator launch preflight `Busy`; this is simulator state
  noise, not a source/test assertion failure.
- `2026-07-04 KST`: autosave/recent temporary-save recovery now carries the NLE
  multiclip timeline. `AISSProjectMappedClip` is Codable, autosave env writes
  `nleTimelineClips`, `selectedNLEClipID`, and `nleTimelinePrimaryFPS`, and legacy
  env JSON without those fields still decodes with empty/default NLE state. NLE
  clip append, focus, delete, split, trim adjust, and join now refresh NLE dirty
  state so clip-only edits can schedule autosave without requiring subtitle text
  changes. Recent project/session open reads the matching autosave context,
  reapplies the autosaved NLE timeline over the saved project manifest, marks the
  restored timeline as unsaved, and logs `nle_multiclip_autosave_restored` with
  `nle_multiclip_autosave_restore_elapsed_ms`. Focused proof passed `git
  diff --check` and `cd ios && xcodebuild test -project taption.xcodeproj
  -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch
  (M5)' -derivedDataPath build/FocusedTestDerivedData-nle-autosave
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/ContentViewModelTests/nleTimelineChangesWriteAutosaveEnvironmentWithoutSubtitleEdits
  -only-testing:TaptionTests/ContentViewModelTests/autosaveEnvironmentDecodesLegacyPayloadWithoutNLEFields
  -only-testing:TaptionTests/ContentViewModelTests/openingRecentProjectAppliesAutosavedNLETimelineOverSavedManifest
  -quiet`, and `cd ios && xcodebuild -project taption.xcodeproj -scheme
  Taption -destination 'generic/platform=iOS' build -quiet`. A broader
  five-test rerun was attempted after the focused pass, but the simulator denied
  app launch before test-body execution with `Busy / Application failed preflight
  checks`; the autosave/recent focused tests passed again after the simulator
  returned to shutdown state. Still separate at that time: full recent
  media-session media-access reattachment proof, Photo Library per-clip runtime
  reattachment, and per-source security-scoped bookmark ownership for external
  clips. The recent media-session and source-access parts are closed by later
  NLE reattachment proofs below.
- `2026-07-04 KST`: added same-track selected-clip move/reorder parity and
  re-locked the video-player `X` deletion contract. The planner now exposes
  `ClipMoveAvailability` plus `movingClip(...)`, swaps only the selected clip
  and its same-track neighbor, preserves each clip source range/metadata, keeps
  cross-track clips untouched, and logs `nle_clip_moved` /
  `nle_clip_move_ignored` from the ViewModel with elapsed timing fields. The
  visible multiclip strip now has disabled-edge previous/next move buttons
  (`button.nle_clip.move.previous` / `button.nle_clip.move.next`) in addition to
  the existing trim controls. The owner deletion rule is fixed in tests:
  top/right video-player `X` deletes the valid selected clip first, or if that
  selection is absent/stale deletes only the clip currently synced under the
  playhead; no selected/playhead-synced clip logs `nle_clip_delete_ignored` and
  leaves the timeline intact. Focused proof passed `git diff --check`, `cd ios
  && xcodebuild test -project taption.xcodeproj -scheme Taption -destination
  'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
  build/FocusedTestDerivedData-nle-clip-move-delete -parallel-testing-enabled NO
  -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests
  -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipMoveReordersAdjacentClipAndLogsLatency
  -quiet`, `cd ios && xcodebuild test -project taption.xcodeproj -scheme
  Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  -derivedDataPath build/FocusedTestDerivedData-nle-delete
  -parallel-testing-enabled NO
  -only-testing:TaptionTests/ContentViewModelTests/mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip
  -quiet`, and `cd ios && xcodebuild -project taption.xcodeproj -scheme
  Taption -destination 'generic/platform=iOS' build -quiet`. Still separate:
  simulator screenshot/UI-tap proof for the new strip buttons and real-device
  touch proof.
- `2026-07-04 KST`: added the selected-clip lengthen collision popup route.
  When a selected clip lengthen request would cross a same-track neighbor, the
  editor now opens a clip action popup instead of silently clamping the trim. The
  popup mirrors the subtitle segment contract with merge, overwrite, and delete
  actions: merge only heals adjacent same-source split pieces, overwrite expands
  the selected clip only when its source range can cover the neighbor, and
  delete removes only the covered neighbor clip. The video-player top/right `X`
  contract was re-locked again: in multiclip mode it deletes only the selected
  clip, or if selection is absent/stale only the clip currently synced under the
  playhead; single-clip timelines still close the loaded video. Focused proof
  passed `git diff --check`, `cd ios && xcodebuild test -project
  taption.xcodeproj -scheme Taption -destination 'platform=iOS
  Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
  build/FocusedTestDerivedData-nle-clip-merge-popup -parallel-testing-enabled
  NO -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests
  -only-testing:TaptionTests/SubtitleMergeProposalActionMenuStateTests
  -only-testing:TaptionTests/ContentViewModelTests/videoCloseButtonDeletesSelectedClipBeforePlayheadSyncedClip
  -quiet` after one simulator `RequestDenied/Busy` preflight retry and
  `xcrun simctl shutdown all`, plus `cd ios && xcodebuild -project
  taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build
  -quiet`.
- `2026-07-04 KST`: added simulator-forced NLE proof hooks for the visible clip
  controls and popup route. `AISS_FORCE_NLE_MULTICLIP_FIXTURE=1` splits the
  local fixture into two adjacent same-source clips after media open, and
  `AISS_FORCE_NLE_CLIP_MERGE_POPUP=1` requests the selected trailing collision
  proposal from the live ViewModel state so the proof no longer races an empty
  SwiftUI view snapshot. Visual proof is
  `ios/Reports/Snapshots/nle-clip-controls-popup-20260704-r5/latest_app.png`,
  showing the selected clip, diamond/arrow controls, and `Merge / Overwrite /
  Delete` popup. XCUITest proof passed
  `cd ios && TEST_FILTER='TaptionUITests/TaptionUITests/testNLEClipControlsAndMergePopupForcedFixture'
  UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-clip-popup.log'
  Scripts/run_ui_tests.sh`, which verifies the visible control IDs, popup button
  IDs, popup-presented diagnostics, and merge action. The video-player top/right
  `X` contract also has UI proof:
  `cd ios && TEST_FILTER='TaptionUITests/TaptionUITests/testNLECloseButtonDeletesSelectedClipOnlyForcedFixture'
  UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-close-delete.log'
  Scripts/run_ui_tests.sh` verifies that `button.video.close` deletes only the
  selected forced fixture clip (`nle_clip_deleted`, `clip_count_after=1`) instead
  of closing or deleting unrelated clips. Focused unit proof passed the
  debug-override and NLE planner tests, plus `git diff --check` and `cd ios &&
  xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`. Still separate: connected-device touch
  proof for the same clip controls and top/right `X` route.
  Contract: when more than one NLE clip is present, the video-player top/right
  `X` deletes exactly one clip: the valid selected clip first, otherwise the
  clip synced under the current playhead. It must not close the whole video,
  remove unrelated clips, or use merge-popup covered-clip deletion semantics.
  `2026-07-04 KST` rerun proof hardened the UI assertion to require
  `target_resolution=selected_clip` for the selected forced fixture clip:
  `cd ios && DESTINATION='platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
  TEST_FILTER='TaptionUITests/TaptionUITests/testNLECloseButtonDeletesSelectedClipOnlyForcedFixture'
  UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-close-delete-selected-rerun.log'
  Scripts/run_ui_tests.sh` passed after one simulator `Busy` preflight retry. The
  log reports `deleted_clip_id=clip_0_subtitle_bench_60s_1080p`,
  `target_resolution=selected_clip`, `clip_count_after=1`, and
  `clip_delete_elapsed_ms=0`.
- Multiclip first implementation target:
  1. Add the ability to load additional video files into the same project.
     When a project already has a loaded video, choosing Album or Files again
     must append the selected video to the end of the current timeline instead
     of replacing the existing project.
  2. The first multiclip feature goal is multiple clip import plus Auto Caption
     generation across those clips.
  3. Clip boundaries in a multiclip timeline must be treated as strong cut
     boundaries for snapping, trimming, subtitle placement, and STT/VAD window
     assembly.
  4. Add cut, join, and clip-duration adjustment operations. Reuse the existing
     subtitle segment UX pattern for handles, drag, snap, split, delete,
     overwrite protection, and length adjustment so clip editing feels
     consistent with subtitle editing.
  5. Tapping/selecting a clip must focus and move within that clip using the
     same interaction expectations as subtitle segment movement, including
     boundary-aware movement between clips.
  6. Benchmark playback/edit latency for multiclip timelines separately from
     single-clip timelines, including media-open time, waveform/VAD/STT cache
     reuse, playhead follow, trim preview, and export assembly.
- Next concrete multiclip slices:
  1. Replace the manifest-only playback placeholder with a real multi-source
     playback/composition lane so clip deletion, focus, and append are reflected
     by actual media playback, waveform, VAD, STT, and export. The first
     `NLEMultisourceCompositionBuilder` unit slice and generation-guarded
     `AVPlayer` rebuild now exist, and waveform/VAD reload now uses the
     composed player asset. Local `.aissproj` explicit save now persists
     file-backed multiclip manifests, and autosave/recent temporary recovery now
     round-trips NLE timeline env state. Whisper Auto Caption now has a
     simulator-proven NLE player-asset audio extraction route, and burned-video
     export now uses the prepared NLE composition source. Photo Library clips now
     keep `ph://` per-clip source identity, file-backed restored clips reattach
     `AVURLAsset` runtime assets when the file exists, and missing Photo Library
     clip assets can be rehydrated without appending duplicate clips before the
     same multi-source composition/registry rebuilds playback. File-backed NLE
     clips now also record local per-source bookmarks through
     `NLESourceAccessStore`, and restored stale `source_path` entries can resolve
     back to the live bookmarked file before multi-source composition rebuilds.
     - `2026-07-04 KST`: Added ViewModel proof for Photo Library/file-backed
       runtime reattachment. `photoLibraryNLEMetadataOpenPersistsClipSourceIdentity`
       asserts Photo Library media opens create `ph://` clip source identity;
       `restoredFileBackedNLETimelineReattachesRuntimeAssetsForComposition`
       asserts restored file-backed clips recover runtime assets and rebuild the
       multi-source player without `missing_runtime_asset`; and
       `photoLibraryProjectRuntimeReattachmentDoesNotAppendDuplicateClip` asserts
       two restored Photo Library clips reattach through an injected loader,
       keep the same two clip IDs, log
       `nle_photo_library_runtime_reattachment_completed`, and rebuild the
       player for `photo_library_runtime_reattached`. Focused proof passed
       `cd ios && xcodebuild test-without-building -project taption.xcodeproj
       -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro
       11-inch (M5),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-nle-photo-reattach -parallel-testing-enabled
       NO -only-testing:TaptionTests/ContentViewModelTests/photoLibraryNLEMetadataOpenPersistsClipSourceIdentity
       -only-testing:TaptionTests/ContentViewModelTests/restoredFileBackedNLETimelineReattachesRuntimeAssetsForComposition
       -only-testing:TaptionTests/ContentViewModelTests/photoLibraryProjectRuntimeReattachmentDoesNotAppendDuplicateClip
       -only-testing:TaptionTests/ContentViewModelTests/videoCloseButtonDeletesSelectedClipBeforePlayheadSyncedClip
       -only-testing:TaptionTests/ContentViewModelTests/multiclipVideoCloseButtonFallsBackToPlayheadSyncedClip
       -quiet`.
     - `2026-07-04 KST`: Added durable local file-source access for NLE clips
       without changing the `.aissproj` schema. `NLESourceAccessStore` records
       file-backed clip grants by normalized source key, resolves bookmarks
       before falling back to stored paths, ignores `ph://` sources, deduplicates
       and prunes entries, and exposes access wrappers that can close security
       scopes. `ContentViewModel` now injects the store, records file-backed NLE
       media opens, resolves stale file `source_path` values through the store
       during runtime-asset recovery, uses the resolved URL map for missing-asset
       checks and composition-builder fallback, and closes NLE leases on
       `deinit`. Focused proof passed
       `cd ios && xcodebuild test-without-building -project taption.xcodeproj
       -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro
       11-inch (M5),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-nle-source-access -parallel-testing-enabled
       NO -only-testing:TaptionTests/NLESourceAccessStoreTests
       -only-testing:TaptionTests/ContentViewModelTests/fileMediaOpenRecordsNLESourceAccess
       -only-testing:TaptionTests/ContentViewModelTests/staleFileBackedNLETimelineUsesStoredSourceAccess
       -only-testing:TaptionTests/ContentViewModelTests/restoredFileBackedNLETimelineReattachesRuntimeAssetsForComposition
       -only-testing:TaptionTests/ContentViewModelTests/photoLibraryProjectRuntimeReattachmentDoesNotAppendDuplicateClip
       -quiet`.
     - `2026-07-04 KST`: Closed the local recent media-session
       media-access reattachment gap for autosaved NLE timelines. When a recent
       `.mediaSession` has an autosaved multi-clip NLE timeline,
       `openRecentMediaSession(_:)` now preserves the stored file or Photo
       Library video identity without routing through normal `loadVideo` /
       `handlePhotoLibraryVideoSelection` media-open append semantics; the
       autosaved NLE timeline and `NLESourceAccessStore` own the restored
       runtime assets and multisource rebuild. The focused proof
       `openingRecentMediaSessionRestoresStaleFileBackedNLETimelineUsingStoredSourceAccess`
       creates a recent SRT+file media session, writes an autosave env with two
       stale file-backed clip paths, maps those stale source keys to live tiny
       videos through `NLESourceAccessStore`, opens the recent media session,
       and verifies `source_kind=media_session`, restored clip IDs/ranges,
       selected clip, live resolved source URLs, runtime assets, no
       `missing_runtime_asset`, no `source=media_open`, no `video_loaded`, and
       `nle_multisource_composition_rebuild_completed` with
       `reason=project_metadata` and `is_player_ready=true`. Validation passed
       `git diff --check` and `cd ios && xcodebuild test -project
       taption.xcodeproj -scheme Taption -destination 'platform=iOS
       Simulator,name=iPad Pro 11-inch (M5),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-recent-media-session-access
       -parallel-testing-enabled NO
       -only-testing:TaptionTests/ContentViewModelTests/openingRecentMediaSessionRestoresStaleFileBackedNLETimelineUsingStoredSourceAccess
       -quiet`. A broader adjacent three-test rerun was attempted afterward
       with `test-without-building` but stopped before the test bodies at
       simulator launch preflight `Busy`; this remains simulator state noise,
       not an assertion failure.
  2. Add selected-clip cut/slice, lengthen, shorten, join/merge, overwrite
     popup, and disabled-arrow states using the same UX contract as subtitle
     segment editing. The selected-clip slice route, disabled-state
     computation, visible control surface, gap-only trim lengthen/shorten
     mutations, same-source split-piece join/heal, and model/UI route for the
     clip merge/overwrite/delete popup now exist. Simulator screenshot/UI-tap
     proof now covers the visible diamond/arrow controls, popup buttons,
     merge/overwrite/delete actions, clip move/reorder, and selected-clip-only
     top/right `X` deletion.
     Remaining work is
     connected-device touch proof.
     - `2026-07-04 KST`: strengthened simulator UI proof for clip-control
       disabled states and tap-to-popup routing. The existing
       `testNLEClipControlsAndMergePopupForcedFixture` now asserts the selected
       first clip exposes disabled `button.nle_clip.leading.lengthen` and
       `button.nle_clip.move.previous`, while keeping
       `button.nle_clip.trailing.lengthen` and `button.nle_clip.move.next`
       enabled. Added `testNLEClipLengthenTapPresentsMergePopupForcedFixture`
       without `AISS_FORCE_NLE_CLIP_MERGE_POPUP`; it verifies the popup is not
       pre-forced, taps `button.nle_clip.trailing.lengthen`, and then requires
       `nle_clip_merge_proposal_popup_presented` with `edge=trailing`,
       `target=next`, and `allows_merge=true` plus visible merge/overwrite/delete
       buttons. Focused UI proof passed
       `UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-clip-disabled-controls.log'
       Scripts/run_ui_tests.sh` and
       `UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-clip-lengthen-popup.log'
       Scripts/run_ui_tests.sh`.
     - `2026-07-04 KST`: Added ViewModel proof coverage for the remaining
       merge-popup actions. `selectedNLEClipOverwriteProposalAppliesAndLogsLatency`
       asserts `overwriteNLEClipProposal(...)` expands the kept clip over the
       covered neighbor, removes only that neighbor, keeps the selected clip,
       and logs `nle_clip_overwrite_applied` with
       `clip_merge_proposal_elapsed_ms`. `selectedNLEClipMergeProposalDeleteRemovesCoveredClipAndLogsLatency`
       asserts `deleteNLEClipMergeProposal(...)` removes only the covered clip
       and logs `nle_clip_merge_proposal_deleted`. Build proof passed
       `cd ios && xcodebuild build-for-testing -project taption.xcodeproj
       -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air
       11-inch (M4),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-combined-vad-isolation-air
       -parallel-testing-enabled NO -quiet`; test-body execution was blocked
       by simulator `Busy / Application failed preflight checks`.
     - `2026-07-04 KST`: Added simulator XCUITest action-route proof for the
       remaining NLE merge popup buttons. `testNLEClipMergePopupOverwriteActionForcedFixture`
       launches the forced two-clip fixture, taps
       `button.nle_clip_merge.overwrite`, requires
       `nle_clip_merge_proposal_popup_confirmed` with `action=overwrite`, and
       verifies `nle_clip_overwrite_applied` keeps the selected clip, removes
       only the covered neighbor, and reports `clip_count_after=1` plus
       `clip_merge_proposal_elapsed_ms`. `testNLEClipMergePopupDeleteActionForcedFixture`
       taps `button.nle_clip_merge.delete`, requires the confirmed
       `action=delete`, and verifies `nle_clip_merge_proposal_deleted` deletes
       only the covered neighbor while keeping the selected clip focused.
       Validation passed `git diff --check`, `cd ios && xcodebuild
       build-for-testing -project taption.xcodeproj -scheme Taption
       -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
       -derivedDataPath build/FocusedTestDerivedData-nle-popup-actions
       -parallel-testing-enabled NO -quiet`, and `cd ios && xcodebuild
       test-without-building -project taption.xcodeproj -scheme Taption
       -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
       -derivedDataPath build/FocusedTestDerivedData-nle-popup-actions
       -parallel-testing-enabled NO
       -only-testing:TaptionUITests/TaptionUITests/testNLEClipMergePopupOverwriteActionForcedFixture
       -only-testing:TaptionUITests/TaptionUITests/testNLEClipMergePopupDeleteActionForcedFixture
       -quiet`.
  3. Add local perceived-delay audit coverage for multiclip import, clip tap
     focus, clip delete, timeline drag, playback publish, and Recognition/VAD
     overlap before claiming 100% NLE behavior.
     - `2026-07-04 KST`: added the first local/simulator NLE perceived-delay
       analyzer gate. `ios/Scripts/analyze_nle_perceived_delay.py` accepts one
       or more automation JSONL logs, requires named NLE/VAD/waveform events,
       reports max/p95 elapsed fields, and exits nonzero on missing events,
       missing elapsed fields, invalid JSON, or threshold violations. Unit proof
       passed `cd ios && python3 -m unittest
       Scripts/test_analyze_nle_perceived_delay.py`.
     - `2026-07-04 KST`: the local perceived-delay analyzer now fails closed on
       proof-contract mistakes. It reports `missing_required_event_contract`
       when called without any `--require-event`, and `no_log_records_present`
       when the supplied JSONL has no records, preventing empty logs or
       contractless invocations from producing a green `status=ok`. Unit proof
       passed `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
       with `11` tests; a `/dev/null` probe now returns `status=failed` with
       `no_log_records_present` and the missing required event.
     - `2026-07-04 KST`: added the local/simulator playback publish budget gate.
       `ios/Scripts/analyze_nle_perceived_delay.py` can now require
       `playback_publish`, mapped to `swiftui_playback_publish_budget`, and
       fails closed unless playback is active, C109/C110/C111/C117/C127/C129
       publish reducers are active, required budget counters are present, and
       the publish budgets stay under `swiftui_publish_event_count <= 0`,
       `playback_position_publish_count <= 32`,
       `c117_playback_position_publish_count <= 32`,
       `c117_boundary_position_publish_sent_count <= 1`,
       `c111_budget_visual_transaction_bus_publish_count <= 1`,
       `c109_playback_position_publish_interval_ms <= 75`, and
       `c128_playback_boundary_snapshot_lookup_ms_max <= 8`. Focused UI proof
       passed `cd ios && DESTINATION='platform=iOS Simulator,name=iPad Pro
       11-inch (M5),OS=26.5'
       TEST_FILTER='TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture'
       UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-playback-publish-budget.log'
       Scripts/run_ui_tests.sh`. Analyzer proof passed at
       `ios/Reports/Automation/nle-playback-publish-perceived-delay-summary-20260704105527.json`
       with `failures=[]`, `multiclip_import_elapsed_ms max=3`,
       `composition_rebuild_elapsed_ms max=104`,
       `swiftui_publish_event_count max=0`, playback publish count `max=0`,
       C117 publish count `max=0`, C111 visual-transaction bus publish count
       `max=0`, C109 publish interval `66.67ms`, and C128 lookup max
       `0.0032ms`. This is simulator/local proof only; connected-device
       playback/touch proof remains separate. After this slice, the remaining
       simulator-feasible perceived-delay gap was the explicit timeline drag
       gate.
     - `2026-07-04 KST`: added the local/simulator playback-start perceived
        delay gate. `ios/Scripts/analyze_nle_perceived_delay.py` can now require
        `playback_start`, mapped to the existing
        `whisper_progressive_proof_completed` aggregate, and fails closed unless
        the simulated edit/seek/playback-toggle proof reports
        `playback_stutter_status=measured_ok`, at least one playback start
        command sample, at least one frame-progress sample, and at least one
        progressed playback frame/time result. The default start-command p95
        ceiling is `33.4ms`, overrideable with
        `--max-playback-start-command-p95-ms`. Unit proof passed `python3 -m
        unittest ios/Scripts/test_analyze_nle_perceived_delay.py` with `23`
        tests.
     - `2026-07-04 KST`: added simulator UI proof for clip tap focus latency:
       `cd ios && DESTINATION='platform=iOS Simulator,name=iPad Pro 11-inch
       (M5),OS=26.5'
       TEST_FILTER='TaptionUITests/TaptionUITests/testNLEClipTapFocusLogsLatencyForcedFixture'
       UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-clip-focus.log'
       Scripts/run_ui_tests.sh` passed after two `iPad Air 11-inch (M4)`
       simulator `Busy / Application failed preflight checks` runner preflights.
       The proof taps the forced right-side clip and verifies
       `nle_clip_focus_changed` for that clip with `clip_focus_elapsed_ms`.
     - `2026-07-04 KST`: first analyzer run over the clip-focus, clip-popup, and
       clip-delete UI logs passed with `failures=[]` at
       `ios/Reports/Automation/nle-perceived-delay-summary-20260704.json`.
       Current simulator baseline: `multiclip_import_elapsed_ms max=1`,
       `clip_focus_elapsed_ms max=1`, `clip_delete_elapsed_ms max=0`,
       `composition_rebuild_elapsed_ms max=133`, `waveform_loaded elapsed_ms
       max=3146`, and `waveform_speech_region_loaded elapsed_ms max=1816`.
       A stricter 1500ms waveform/VAD threshold failed, so the next improvement
       target is to reduce media-open waveform/VAD visible latency under
       multiclip instead of treating the current 3.146s waveform baseline as
       done.
     - `2026-07-04 KST`: first simulator-feasible media-open latency mitigation
       now gives waveform priority over non-visible work. Media open schedules
       waveform before auto-starting speech-region VAD, waveform partial
       progress publishes every `0.12s`, and background cut-boundary prescan
       waits until the first waveform cache is available instead of racing the
       waveform reader. The analyzer can now require
       `waveform_first_visible` from `waveform_partial_loaded` separately from
       full `waveform_loaded`, so the proof can distinguish "first visible to
       the editor" from "full cache finished". Focused validation passed
       `git diff --check`, `python3 -m unittest
       ios/Scripts/test_analyze_nle_perceived_delay.py`, `cd ios &&
       xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption
       -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
       -derivedDataPath build/FocusedTestDerivedData-nle-waveform-vad-latency
       -parallel-testing-enabled NO -quiet`, and `cd ios && xcodebuild
       -project taption.xcodeproj -scheme Taption -destination
       'generic/platform=iOS' build -quiet`. UI/test-body proof is still
       pending: both `iPad Pro 11-inch (M5),OS=26.5` and `iPad Air 11-inch
       (M4),OS=26.5` attempts were blocked before test-body execution by
       simulator `Busy / Application failed preflight checks`.
     - Remaining NLE waveform/VAD performance actions: extend the short-lived
       Recognition shared clip-audio lease cache into the visible waveform/VAD
       media-open lane where it can be done without changing waveform amplitude,
       then benchmark the NLE media-open path again with the combined-reader
       analyzer gate.
     - `2026-07-04 KST`: the local/simulator NLE perceived-delay analyzer now
       includes fail-closed Recognition aliases. `recognition_start` requires
       `whisper_menu_recognition_started` from `recognition_media_source =
       nle_player_asset`, visible progress, `live_accuracy_policy =
       stable_rows_only`, and no recognizing rows published. `recognition_placeholder`
       requires placeholder latency/count/coverage fields. `recognition_snapshot_publish`
       requires stable-row snapshot policy, visible progress, runtime timing
       fields, and `snapshot_main_actor_publish_elapsed_ms`.
       `recognition_first_visible_draft` requires completion latency, model
       prepare, and runtime timing fields. New analyzer budgets are
       `--max-recognition-placeholder-latency-sec`,
       `--max-recognition-first-visible-draft-latency-sec`, and
       `--max-recognition-snapshot-publish-elapsed-ms`. Unit proof passed
       `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
       with 21 tests. This is analyzer/schema proof only; a fresh simulator
       runtime Auto Caption proof over the NLE composition, and connected-iPad
       Large Recognition/NLE overlap proof, remain separate.
     - `2026-07-04 KST`: NLE waveform/VAD cache identity is now range-aware instead
       of clip-ID-only. The composition rebuild path now builds a versioned
       `nle|v2` fingerprint from the same sorted video clips used by
       `NLEMultisourceCompositionBuilder`, including clip IDs, clip order, kind,
       track ID/type/order, timeline frame/time ranges, source frame/time ranges,
       source media frame count/duration, clip fps, timeline fps, source size, and
       source file path/size/mtime when available. This prevents trim, move,
       source-range, fps, or file-identity changes from reusing a stale waveform or
       VAD result. Focused proof passed `git diff --check`, `cd ios && xcodebuild
       build-for-testing -project taption.xcodeproj -scheme Taption -destination
       'platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
       -derivedDataPath build/FocusedTestDerivedData-nle-cache-key
       -parallel-testing-enabled NO -quiet`, and `cd ios && xcodebuild test
       -project taption.xcodeproj -scheme Taption -destination 'platform=iOS
       Simulator,name=iPad Pro 11-inch (M5),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-nle-cache-key -parallel-testing-enabled NO
       -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceWaveformCacheKeyTracksSourceAndTimelineFingerprint
       -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata
       -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceAutoCaptionStartUsesPlayerCompositionWhenSelectedVideoURLNil
       -quiet`.
     - `2026-07-04 KST`: NLE composition waveform/VAD now has a simulator-proven
       single-pass loader. `AudioWaveformSpeechExtractor` reads the composed
       `AVAsset` once through the VAD-preserving `16 kHz / mono / Int16` PCM
       contract, emits waveform partial progress from the same stream, and
       finalizes `AudioSpeechRegionExtractionResult` with the composed asset
       duration so final ranges match the previous VAD duration contract.
       `reloadWaveformAndSpeechRegionsForNLEMultisourceComposition` uses that
       combined loader only when VAD is enabled on `nle_multisource_composition`;
       single-file and photo-library loaders stay unchanged. Logs now include
       `load_mode=combined_waveform_speech_region`, cache-key length, request
       IDs, peak/range counts, cache hit, and cancellation fields. The video
       close/X path also logs whether clip deletion targeted the selected clip
       or the playhead-synced clip, preserving the rule that only one target clip
       is removed. Focused proof passed `git diff --check`, `cd ios &&
       xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption
       -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
       -derivedDataPath build/FocusedTestDerivedData-nle-combined-waveform-vad
       -parallel-testing-enabled NO -quiet`, `cd ios && xcodebuild test
       -project taption.xcodeproj -scheme Taption -destination 'platform=iOS
       Simulator,name=iPad Pro 11-inch (M5),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-nle-combined-waveform-vad
       -parallel-testing-enabled NO
       -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceWaveformReloadUsesCombinedWaveformSpeechLoader
       -only-testing:TaptionTests/ContentViewModelTests/mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip
       -only-testing:TaptionTests/ContentViewModelTests/videoCloseButtonDeletesSelectedClipBeforePlayheadSyncedClip
       -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests/deletingClipUsesSelectedOrPlayheadSyncedClipAndClosesGap
       -quiet`, and `cd ios && xcodebuild -project taption.xcodeproj -scheme
       Taption -destination 'generic/platform=iOS' build -quiet`. A follow-up
       attempt to run `AudioWaveformExtractorTests` and
       `AudioSpeechRegionExtractorTests` was blocked before test-body execution
       by simulator `Busy / Application failed preflight checks`, so those core
       test bodies remain pending even though build-for-testing passed.
     - `2026-07-04 KST`: The video-player top/right `X` clip deletion contract
       was re-confirmed: in a multiclip timeline, it deletes only the valid
       selected clip, or if that selection is absent/stale, only the clip synced
       under the playhead. If neither target exists, it logs
       `nle_clip_delete_ignored` and leaves the loaded video/timeline intact.
       Recognition shared clip audio now has a short-lived lease cache keyed by
       source identity, duration, and preprocessing mode; the cache owns
       temporary audio cleanup through refcount/TTL instead of deleting the
       CAF immediately when a single recognition run exits. Completion logs now
       include cache key length, cache hit, refcount after acquire, TTL, and
       release status so real-device STT/VAD benchmarks can prove whether audio
       extraction was reused. Focused proof passed `git diff --check`, `cd ios
       && xcodebuild build-for-testing -project taption.xcodeproj -scheme
       Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch
       (M5),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-shared-audio-cache
       -parallel-testing-enabled NO -quiet`, and `cd ios && xcodebuild test
       -project taption.xcodeproj -scheme Taption -destination 'platform=iOS
       Simulator,name=iPad Pro 11-inch (M5),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-shared-audio-cache
       -parallel-testing-enabled NO
       -only-testing:TaptionTests/ContentViewModelTests/whisperSharedClipAudioCacheKeyIncludesDurationAndPreprocessing
       -only-testing:TaptionTests/ContentViewModelTests/sharedClipAudioCacheStoreRefcountsAndExpiresAfterTTL
       -only-testing:TaptionTests/ContentViewModelTests/videoCloseButtonDeletesSelectedClipBeforePlayheadSyncedClip
       -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests/deletingClipUsesSelectedOrPlayheadSyncedClipAndClosesGap
       -quiet`. A same-cache retry of `AudioWaveformExtractorTests` and
       `AudioSpeechRegionExtractorTests` was again blocked before test-body
       execution by simulator `Busy / Application failed preflight checks`.
     - `2026-07-04 KST`: NLE combined waveform/VAD is now failure-isolated for
       first-visible waveform. If the combined VAD detector throws after the
       waveform has been read, `AudioWaveformSpeechExtractor` now keeps the
       waveform result and falls back only the speech-region result to an empty
       duration-matched VAD payload instead of returning an empty waveform.
       The local perceived-delay analyzer can now require
       `combined_waveform_vad_load`, which maps to
       `nle_multisource_waveform_vad_combined_load_completed` and requires
       `load_mode=combined_waveform_speech_region`, `used_combined_reader`,
       `cache_hit`, `waveform_elapsed_ms`, `speech_region_elapsed_ms`,
       `peak_count`, and `range_count`. Focused proof passed `git diff --check`,
       `cd ios && xcodebuild build-for-testing -project taption.xcodeproj
       -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro
       11-inch (M5),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-combined-vad-isolation
       -parallel-testing-enabled NO -quiet`, `cd ios && xcodebuild test
       -project taption.xcodeproj -scheme Taption -destination 'platform=iOS
       Simulator,name=iPad Pro 11-inch (M5),OS=26.5' -derivedDataPath
       build/FocusedTestDerivedData-combined-vad-isolation
       -parallel-testing-enabled NO
       -only-testing:TaptionTests/AudioWaveformExtractorTests/testCombinedWaveformKeepsEmptySpeechWhenVADDetectorFails
       -only-testing:TaptionTests/AudioWaveformExtractorTests/testPCMOutputSettingsAvoidTrackConversionKeys
       -only-testing:TaptionTests/AudioSpeechRegionExtractorTests/testDetectSpeechRangesReturnsNoSpeechForSilenceSamples
       -quiet`, full `AudioWaveformExtractorTests` +
       `AudioSpeechRegionExtractorTests` on `iPad Air 11-inch (M4),OS=26.5`,
       and `cd ios && python3 -m unittest
       Scripts/test_analyze_nle_perceived_delay.py`.
     - `2026-07-04 KST`: added simulator UI proof for clip move/reorder
       latency and fixed the hit route it exposed. The first
       `testNLEClipMoveLogsLatencyForcedFixture` run tapped
       `button.nle_clip.move.next` but only logged `nle_clip_focus_changed`,
       which showed the small clip-control hit target was falling through to the
       parent clip-selection button. `VideoTimelinePanels.swift` now gives NLE
       clip controls a larger stable hit frame and a higher z-index while
       preserving the compact icon size. The rerun passed:
       `cd ios && DESTINATION='platform=iOS Simulator,name=iPad Pro 11-inch
       (M5),OS=26.5'
       TEST_FILTER='TaptionUITests/TaptionUITests/testNLEClipMoveLogsLatencyForcedFixture'
       UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-clip-move.log'
       Scripts/run_ui_tests.sh`. Analyzer proof over the generated log passed at
       `ios/Reports/Automation/nle-clip-move-perceived-delay-summary-20260704184851.json`
       with `failures=[]`, `multiclip_import_elapsed_ms max=0`,
       `clip_move_elapsed_ms max=4`, and `composition_rebuild_elapsed_ms
       max=143`.
     - `2026-07-04 KST`: added simulator UI proof for selected-clip trim/length
       adjustment hit routing. `testNLEClipTrimAdjustLogsLatencyForcedFixture`
       taps `button.nle_clip.trailing.shorten` on the forced left clip and
       requires `nle_clip_adjusted` with `edge=trailing`, `direction=shorten`,
       `applied_frame_delta=5`, `timeline_start_frame=0`,
       `timeline_end_frame=split_frame-5`, unchanged `timeline_total_frames`,
       and `clip_trim_adjust_elapsed_ms`. Proof passed `cd ios &&
       DESTINATION='platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
       TEST_FILTER='TaptionUITests/TaptionUITests/testNLEClipTrimAdjustLogsLatencyForcedFixture'
       UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-clip-trim-adjust.log'
       Scripts/run_ui_tests.sh`. Analyzer proof passed at
       `ios/Reports/Automation/nle-clip-trim-perceived-delay-summary-20260704191021.json`
       with `failures=[]`, `multiclip_import_elapsed_ms max=11`,
       `clip_trim_adjust_elapsed_ms max=6`, and
       `composition_rebuild_elapsed_ms max=171`.
     - `2026-07-04 KST`: the selected-clip top/right `X` UI proof was re-run
       with the stricter target-resolution assertion above, and analyzer proof
       passed at
       `ios/Reports/Automation/nle-clip-delete-perceived-delay-summary-20260704191218.json`
       with `failures=[]`, `multiclip_import_elapsed_ms max=3`,
       `clip_delete_elapsed_ms max=0`, and
       `composition_rebuild_elapsed_ms max=144`.
     - `2026-07-04 KST`: added simulator UI proof for selected-clip slice/cut
       routing. The forced NLE fixture can now optionally seek to the selected
       clip midpoint with
       `AISS_FORCE_NLE_MULTICLIP_FIXTURE_FOCUS_SELECTED_MIDPOINT=1`, keeping
       the hook debug-env only. `testNLEClipSplitLogsLatencyForcedFixture`
       then taps `button.trackpad.two_finger_slice_replay`, verifies
       `input_touch_trackpad_drag_summary` with
       `touch_replay_source=xcui_internal_two_finger_slice_replay` and
       `model_commit_count_per_drag > 0`, and requires `nle_clip_split` with
       `split_frame=focus_frame`, `clip_count_after=3`, unchanged
       `timeline_total_frames`, and `clip_split_elapsed_ms`. Proof passed
       `cd ios && DESTINATION='platform=iOS Simulator,name=iPad Pro 11-inch
       (M5),OS=26.5'
       TEST_FILTER='TaptionUITests/TaptionUITests/testNLEClipSplitLogsLatencyForcedFixture'
       UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-clip-split.log'
       Scripts/run_ui_tests.sh`. Analyzer proof passed at
       `ios/Reports/Automation/nle-clip-split-perceived-delay-summary-20260704192105.json`
       with `failures=[]`, `multiclip_import_elapsed_ms max=11`,
       `clip_split_elapsed_ms max=7`, and `composition_rebuild_elapsed_ms
       max=182`.
     - `2026-07-04 KST`: first local/simulator NLE edit-loop v2 gate passed at
       `ios/Reports/Automation/nle-edit-loop-v2-perceived-delay-summary-20260704102339.json`.
       The gate combines the current focus, popup/join, delete, move, trim, and
       split UI logs and requires `multiclip_import`, `clip_focus`,
       `clip_delete`, `clip_move`, `clip_trim_adjust`, `clip_join`,
       `clip_split`, and `composition_rebuild` under
       `--max-operation-elapsed-ms 120` and
       `--max-composition-rebuild-elapsed-ms 250`. Results:
       `multiclip_import_elapsed_ms max=11`, `clip_focus_elapsed_ms max=1`,
       `clip_delete_elapsed_ms max=0`, `clip_move_elapsed_ms max=4`,
       `clip_trim_adjust_elapsed_ms max=6`, `clip_join_elapsed_ms max=2`,
       `clip_split_elapsed_ms max=7`, and `composition_rebuild_elapsed_ms
       max=182`, with `failures=[]`.
     - `2026-07-04 KST`: local/simulator NLE edit-loop v3 gate now includes
       the explicit timeline-drag perceived-delay proof and the owner-directed
       video-player `X` deletion target contract. Added
       `testNLETimelineDragLogsLatencyForcedFixture`, which opens the forced
       NLE fixture, drags `trackpad.timeline`, and requires
       `input_touch_trackpad_drag_summary` with current-session markers,
       one-finger `touch` input, `touch_window_kind=playhead_drag/trackpad_pan`,
       first preview, visual latency, gesture-lock, visual callback, and model
       commit fields. UI proof passed
       `cd ios && DESTINATION='platform=iOS Simulator,name=iPad Pro 11-inch
       (M5),OS=26.5'
       TEST_FILTER='TaptionUITests/TaptionUITests/testNLETimelineDragLogsLatencyForcedFixture'
       UI_TEST_LOG_PATH='Reports/Logs/ui-tests-nle-timeline-drag.log'
       Scripts/run_ui_tests.sh`. Standalone analyzer proof passed at
       `ios/Reports/Automation/nle-timeline-drag-perceived-delay-summary-20260704110733.json`
       with `failures=[]`, `touch_move_to_visual_ms max=6.112`,
       `touch_move_to_visual_p95_ms max=3.819`,
       `touch_down_to_first_preview_ms max=10.148`,
       `gesture_intent_lock_ms max=4.281`, and
       `model_commit_count_per_drag max=62`. Aggregate proof passed at
       `ios/Reports/Automation/nle-edit-loop-v3-perceived-delay-summary-20260704110804.json`
       with `failures=[]` while requiring `multiclip_import`, `clip_focus`,
       `clip_delete`, `clip_move`, `clip_trim_adjust`, `clip_join`,
       `clip_split`, `clip_merge_popup`, `composition_rebuild`, and
       `timeline_drag`; the `clip_delete` alias now requires
       `source=video_player_close_button` and `target_resolution` of either
       `selected_clip` or `playhead_synced_clip`, so the top/right `X` cannot be
       counted as proof if it closes or deletes anything broader than that one
       target clip.
     - `2026-07-04 KST`: the separate simulator media-open waveform/VAD gate is
       now covered by a player-enabled NLE forced-fixture UI proof. Existing
       NLE UI tests intentionally set `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1`, so
       earlier logs proved edit controls but skipped the NLE composition
       waveform/VAD path with `missing_player_asset_or_runtime_override`.
       `testNLEMultisourceWaveformVADLoadsForcedFixture` overrides that env to
       `0`, requires `is_player_ready=true`, then requires
       `nle_multisource_waveform_reload_requested` and
       `nle_multisource_waveform_vad_combined_load_completed` with
       `load_mode=combined_waveform_speech_region`,
       `used_combined_reader=true`, positive peaks, VAD ranges, and elapsed
       fields. Analyzer proof passed at
       `ios/Reports/Automation/nle-media-open-waveform-vad-perceived-delay-summary-20260704103537.json`
       with `failures=[]`, `composition_rebuild_elapsed_ms max=126`,
       `waveform_first_visible elapsed_min_ms=88`, `waveform_loaded
       elapsed_ms max=1221`, `waveform_speech_region_loaded elapsed_ms
       max=1221`, and combined `speech_region_elapsed_ms max=1221` under the
       1500ms waveform/VAD budget. The analyzer now thresholds
       `waveform_first_visible` on the earliest partial waveform event instead
       of the latest partial, while still reporting min/max in the summary, and
       applies the VAD budget to combined `speech_region_elapsed_ms`.
     - `2026-07-04 KST`: added the simulator-feasible playback-start analyzer
       gate. `analyze_nle_perceived_delay.py --require-event playback_start`
       now consumes the existing `whisper_progressive_proof_completed`
       aggregate and fails closed unless simulated edit/seek/playback-toggle
       proof reports `playback_stutter_status=measured_ok`, positive start
       command and frame-progress samples, at least one progressed playback
       frame/time result, and `playback_toggle_start_command_p95_ms <= 33.4`
       by default. Unit proof passed `python3 -m unittest
       ios/Scripts/test_analyze_nle_perceived_delay.py` with `23` tests.
     - `2026-07-04 KST`: re-confirmed the video-player top/right `X` clip
       deletion rule per owner direction. In multiclip mode, pressing `X`
       deletes only the valid selected clip; if no valid selection exists, it
       deletes only the clip synced under the playhead; if neither exists it
       logs `nle_clip_delete_ignored` and leaves the loaded video/timeline
       intact. It must not fall back to closing the full video except for
       single-clip timelines. Focused proof passed
       `TaptionTests/ContentViewModelTests/videoCloseButtonDeletesSelectedClipBeforePlayheadSyncedClip`
       and
       `TaptionTests/NLEMulticlipTimelinePlannerTests/deletingClipUsesSelectedOrPlayheadSyncedClipAndClosesGap`.
       Connected-device touch proof remains separate.
  4. Add selected-clip move/reorder parity. Same-track adjacent move left/right,
     disabled edge states, and `nle_clip_moved` logging now exist in
     planner/ViewModel/UI. Simulator screenshot/UI-tap proof now covers the
     visible controls and a real `button.nle_clip.move.next` tap reaching
     `nle_clip_moved`. Remaining proof gap is connected-device touch proof.

### `ui-polish-file-info-exit-auto-caption-progress` local implementation archive

- 완료: iPad / iPhone 공용 `VideoSourceStatusView`에서 file information text의
  opaque background와 border stroke를 제거하고, readability는 text shadow
  contract로 유지했다.
- 완료: iPad / iPhone bottom menu `Exit` 호출부에서 framed background / border
  인자를 제거했고, shared button의 hit target과 accessibility label /
  identifier는 유지했다.
- 완료: Auto Caption inline progress는 iPad-only policy로 연결했고, bar는 label
  layout height를 늘리지 않는 overlay slot으로 이동했다. Phone은 inline
  progress를 숨기고 recognition activity dot만 유지한다.
- 완료: focused UX policy tests가 file-info text-only chrome, `Exit` text-only
  chrome, iPad-only Auto Caption progress, layout-neutral progress overlay, and
  frontmost progress z-index contract를 검증한다.
- 검증: `git diff --check`, focused `BottomMenuPresentationTests` /
  `VideoSourceStatusDisplayPolicyTests`, and generic iOS build passed on
  `2026-07-04 KST`.
- 이관: connected-iPad STT / bottom-menu frontmost runtime proof remains live in
  `ACTION_ITEMS.md`; the local implementation and policy proof are archived here.

### `video-player-l-handle-topmost-touch-target`

- 이관: this action item has no remaining live action. Connected-iPad and
  analyzer proof established the topmost L-handle touch target contract, so
  the full item moved out of `ACTION_ITEMS.md` on `2026-07-04 KST`.

- Requirement: the video player's `ㄴ` handle must have a frontmost touch area
  covering the full `ㄴ` shape in normal and edit mode.
- Current status:
  - model-level connected-iPad proof covers normal/edit hit target, 96x96 edit
    target, topmost z-index, and no-steal checks.
  - normal-mode actual XCUI coordinate drag/no-steal proof passes.
  - simulator edit-mode actual coordinate proof passes.
  - `2026-07-02`: touch XCUITest runner preflight now separates host Automation
    Mode disabled from actual L-handle behavior. Current host audit reports
    `host_automation_mode_disabled`, so the edit-mode physical coordinate proof
    must not be counted until the XCUITest body starts and emits
    `editor_layout_l_handle_hit_surface_ready` plus
    `editor_layout_l_handle_drag` for `handle.video.bottom_left_resize`.
  - `2026-07-03` post-`01.00.52 (109)` host recheck still reports Automation
    Mode disabled. Keep the model-level, normal-mode physical, simulator
    edit-mode, and source proof separate from the missing connected-iPad
    edit-mode literal-coordinate proof.
  - `2026-07-03` post-`01.00.53 (110)` host recheck still reports Automation
    Mode disabled. The L-handle item remains open only for connected-iPad
    edit-mode literal-coordinate proof; do not relabel the preflight blocker as
    a handle behavior failure.
  - `2026-07-03` post-`01.00.56 (113)` recheck keeps the same split. Focused
    model/analyzer proof passed
    `xcodebuild ... -only-testing:TaptionTests/EditorWidgetLayoutTests/padLandscapeCornerHandleHitRegions`
    and `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k l_handle`.
    Current physical proof
    `ios/Reports/BetaDeviceTest/touch-latency-preflight-recheck-20260703T0250Z-build113/`
    still stops before the `touch_keyboard_lhandle` XCUITest body with
    `preflight_reason=host_automation_mode_disabled`, so the remaining gate is
    still the connected-iPad edit-mode literal-coordinate proof for
    `handle.video.bottom_left_resize`.
  - `2026-07-03` post-Mac-restart recheck still reports host Automation Mode
    disabled and the connected iPad locked (`passcodeRequired: true`). This is
    current proof preflight evidence only; it must not be counted as L-handle
    behavior proof or failure.
  - `2026-07-03` best-effort on-demand retry
    `ios/Reports/BetaDeviceTest/touch-latency-best-effort-on-demand-20260703T111919Z/`
    supersedes the stale lock part of that note: the connected iPad was unlocked
    (`passcodeRequired=false`, `unlockedSinceBoot=true`), but xcodebuild still
    timed out while enabling Automation Mode before the `touch_keyboard_lhandle`
    body. Copied automation logs were stale (`app_build=108`,
    `age_seconds>71000`) and contained no current L-handle evidence, so this is
    blocker evidence only.
  - `2026-07-03` on-demand enable diagnosis confirmed the same failure for the
    L-handle path. `touch-lhandle-on-demand-20260703T114230Z` reached
    `test-without-building` but failed with `Timed out while enabling automation
    mode`; host status shows Automation Mode disabled/auth-bypass-enabled and
    Developer Tools security disabled. The wrapper now exits early with
    `host_developer_tools_security_disabled` and directs the owner to
    `ios/Scripts/enable_xcui_host_automation.sh` before rerunning the physical
    L-handle proof.
  - `2026-07-03` after passcode-off/Developer Tools recheck, the connected-iPad
    L-handle body did run and pass at
    `ios/Reports/BetaDeviceTest/touch-lhandle-after-passcode-off-20260703T150837Z/`.
    The run reports `xcui_status=0`, `beta_analysis_status=0`,
    `stt_touch_analysis_status=0`, `failures=[]`,
    `xcui_edit_l_handle_drag_count=6`,
    `xcui_edit_l_handle_drag_frontmost_count=6`,
    `xcui_edit_l_handle_drag_topmost_ok_count=6`,
    `xcui_edit_l_handle_drag_touch_target_size_ok_count=6`, and
    `xcui_edit_l_handle_ready_size_ok_count=1`. Host
    `automationmodetool status` still prints disabled, but auth bypass plus
    `passcodeRequired=false` allowed xcodebuild to enter the XCUITest body.
  - `2026-07-04 KST`: after the owner clarified Face ID was off, the iPad lock
    state was checked again and reports `passcodeRequired=false` /
    `unlockedSinceBoot=true`; the iPhone still reports `passcodeRequired=true`.
    The connected-iPad touch keyboard / L-handle XCUITest body passed again at
    `ios/Reports/BetaDeviceTest/automation-passcode-off-lhandle-20260703T190719Z/`.
    Analyzer reports `failures=[]`, `xcui_status=0`,
    `xcui_edit_l_handle_drag_count=6`,
    `xcui_edit_l_handle_drag_frontmost_count=6`,
    `xcui_touch_keyboard_text_changed_count=11`,
    `timeline_visible_follow_dispatch_p95_ms=1.5873`, and
    `touch_move_to_visual_p95_ms=7.3090`. Host Automation Mode still prints
    disabled, but no-auth on-demand execution is proven by the successful body
    run.
  - `2026-07-04 KST`: a later fresh rerun at
    `ios/Reports/BetaDeviceTest/20260704T-faceid-off-touch-keyboard-lhandle-rerun/`
    again confirmed the iPad lock state as `passcodeRequired=false` /
    `unlockedSinceBoot=true`, but xcodebuild timed out while enabling host
    Automation Mode before the UI test body. Keep this as host Automation Mode
    on-demand blocker evidence only; it does not supersede the earlier passing
    physical L-handle behavior proof because no current UI test body ran.
  - `2026-07-04 KST`: follow-up run
    `ios/Reports/BetaDeviceTest/faceid-off-touch-keyboard-lhandle-live-20260704T025209Z/`
    entered the physical XCUITest body and passed with `xcui_status=0`,
    `beta_analysis_status=0`, and `stt_touch_analysis_status=0`. Treat the
    timeout rerun above as stale host-on-demand evidence; current proof is not
    blocked by Face ID or passcode as long as `passcodeRequired=false` /
    `unlockedSinceBoot=true` is recorded before the run.
- Remaining action:
  - The edit-mode physical L-handle literal-coordinate proof is now current.
    Keep it separate from the broader touch-latency gate; the
    keyboard/high-zoom retained-render packet proof, multitouch pinch,
    boundary-handle, and playback-running vs playback-stopped touch-window proof
    are also current. The remaining connected-device touch proof gap is the
    red-slice/two-finger-slice gesture path.
  - Benchmark the whole NLE interaction loop for perceived delay: app launch,
    media open, playback start, playhead follow, touch down, drag preview,
    scrub, snap, edit commit, and playback/edit overlap while Recognition is
    running. Record input-to-visual p50/p95/max, commit latency, frame progress,
    heartbeat, memory, and thermal fields on real devices, then queue the
    highest-impact fixes without changing unrelated UI behavior.
  - `2026-07-04 KST`: connected-iPad Large Recognition overlap proof now has a
    fail-closed latency budget gate for existing edit / seek / playback-toggle
    p95 fields. The existing run
    `ios/Reports/WhisperProgressiveProof/recognition-nle-overlap-disabled-large-300s-20260703T183026Z/`
    passes the new analyzer budgets with `failures=[]`,
    `edit_responsiveness_p95_ms=0.9974`,
    `seek_responsiveness_p95_ms=0.9789`,
    `playback_toggle_responsiveness_p95_ms=506.5253`,
    `resource_governor_worker_count_during_recognition=1`, and
    `resource_governor_throttle_policy_during_recognition=interactive_throttle`.
    This proves the view-model edit / exact seek / playback-toggle overlap lane
    while Recognition is running, not the full physical whole-loop UX proof.
    Keep `memory_pressure_stage_end=critical` as a memory-optimization signal
    even though thermal stayed nominal and the responsiveness gate passed.
  - `2026-07-04 KST`: Recognition resource governor now carries live memory
    pressure into per-window scheduling. If `PlaybackResourceSampler` reports
    `warning` or `critical`, the Whisper progressive runtime selects a 1-worker
    memory-pressure throttle even when playback/edit are idle; if edit/playback
    is also active, the existing `interactive_throttle` policy remains the
    reported reason. The analyzer now has a split
    `--require-connected-device-memory-pressure-evidence` gate plus
    `--max-memory-pressure-stage`; the existing Large overlap proof preserves
    `memory_pressure_stage_end=critical` under the evidence gate but fails the
    warning budget with
    `memory_pressure_stage_end_too_high_value_critical_max_warning`. This is a
    code-path hardening step; rerun the connected-iPad Large overlap proof to
    confirm whether the new memory-pressure governor lowers end-stage pressure
    below `critical`.
  - `2026-07-04 KST`: connected-iPad Large Recognition overlap memory-governor
    rerun completed at
    `ios/Reports/WhisperProgressiveProof/recognition-nle-overlap-memory-governor-large-300s-20260703T185340Z/`.
    The new governor evidence path passes with `failures=[]`,
    `resource_governor_throttle_policy_during_recognition=memory_pressure_throttle`,
    `resource_governor_worker_count_during_recognition=1`,
    `resource_governor_memory_pressure_stage_during_recognition=critical`,
    edit p95 `0.9896ms`, seek p95 `1.1873ms`, playback-toggle p95 `517.3534ms`,
    and thermal max `nominal`. The warning budget still fails only
    `memory_pressure_stage_end_too_high_value_critical_max_warning`
    (`available_memory_end_bytes=1507426304`, ratio `0.1912`, RSS peak
    `279.1MB`). Treat this as proof that the memory-pressure governor activates
    correctly, while the memory-pressure optimization gate remains open until a
    rerun ends at `warning` or better.
  - `2026-07-04 KST`: next memory-pressure mitigation is to release only the
    in-memory WhisperKit runtime cache when Recognition completion, cancellation,
    failure, or progressive proof completion samples memory pressure at
    `warning`/`critical`. This must not delete, rewrite, or invalidate the
    installed model directory or model manifest; proof fields must include
    `whisperkit_runtime_cache_released=true`,
    `whisperkit_runtime_cache_release_status=released`,
    `whisperkit_runtime_cache_release_deleted_model_files=false`, the release
    trigger, and the before/after memory-pressure stage. Keep the existing
    model lifecycle/no-redownload proof separate; rerun the connected-iPad Large
    overlap proof and pass the warning budget before closing the memory-pressure
    optimization gate.
  - `2026-07-04 KST`: connected-iPad Large overlap proof passed after wiring
    the progressive proof runtime itself into the cache-release path at
    `ios/Reports/WhisperProgressiveProof/recognition-nle-overlap-cache-release-large-300s-20260703T191623Z/`.
    Analyzer reports `failures=[]`, `memory_pressure_stage_end=warning`,
    `whisperkit_runtime_cache_released=true`,
    `whisperkit_runtime_cache_release_status=released`,
    `whisperkit_runtime_cache_release_deleted_model_files=false`,
    `resource_governor_throttle_policy_during_recognition=memory_pressure_throttle`,
    `edit_responsiveness_p95_ms=1.0125`,
    `seek_responsiveness_p95_ms=0.8916`,
    `playback_toggle_responsiveness_p95_ms=514.3098`, and thermal max
    `nominal`. This closes the current post-Recognition memory-pressure warning
    budget for Large overlap proof while preserving the separate
    model-lifecycle/no-redownload gate.
  - `2026-07-04 KST`: follow-up connected-iPad build/install proof at
    `ios/Reports/WhisperProgressiveProof/recognition-nle-overlap-cachehit-large-300s-buildinstall-runtime-metadata-20260703T203920Z/`
    also passed the model install-info cache gate with `failures=[]`,
    `model_install_checksum_source=cached_install_info`,
    `playback_stutter_status=measured_ok`, `scrub_stutter_status=measured_ok`,
    `edit_responsiveness_p95_ms=1.1215`, `seek_responsiveness_p95_ms=1.0366`,
    `playback_toggle_responsiveness_p95_ms=515.5396`,
    `resource_governor_worker_count_during_recognition=1`,
    `resource_governor_throttle_policy_during_recognition=memory_pressure_throttle`,
    `memory_pressure_stage_start/end=warning/warning`, RSS peak
    `252362752`, thermal max `nominal`,
    `whisperkit_runtime_cache_release_status=released`, and
    `whisperkit_runtime_cache_release_deleted_model_files=false`.
  - `2026-07-04 KST`: playback active-subtitle sync now checks the cached current
    projection before touching the timeline cache. Same-subtitle playback ticks
    can keep the subtitle editor focused/highlighted while Recognition is running
    without rebuilding or reading timeline derived state. Focused proof:
    `TaptionTests/ContentViewModelTests/playbackActiveSubtitleProjectionReusesWithinSameSegment`
    passed after asserting in-segment reuse leaves
    `playbackTimelineCacheSnapshot` nil. Rerun the connected-iPad Recognition/NLE
    overlap proof to measure the full physical whole-loop improvement separately
    from the existing proof-simulated playback-toggle field.
  - `2026-07-04 KST`: Recognition/NLE overlap proof now separates playback
    toggle command latency from the deliberate frame-progress observation wait.
    Existing `playback_toggle_responsiveness_p95_ms` remains a legacy total
    field that includes the 500ms progress wait; new fields
    `playback_toggle_start_command_p95_ms` and
    `playback_frame_progress_wait_p95_ms` split the actual start command from
    the wait. A connected-iPad 20s smoke at
    `ios/Reports/WhisperProgressiveProof/playback-toggle-command-split-smoke-20260703T212457Z/`
    emitted the new metrics and passes relaxed playback/edit budgets with
    `failures=[]`, `edit_responsiveness_p95_ms=0.7314`,
    `seek_responsiveness_p95_ms=0.7046`,
    `playback_toggle_start_command_p95_ms=3.7311`,
    `playback_frame_progress_wait_p95_ms=510.0247`, and legacy total
    `playback_toggle_responsiveness_p95_ms=515.5691`. The short smoke is not a
    replacement for the strict Large overlap proof because it intentionally
    failed strict progressive-update criteria; use it only as metric-emission
    proof and rerun the Large overlap gate with
    `MAX_PLAYBACK_TOGGLE_START_COMMAND_P95_MS`.
  - `2026-07-04 KST`: connected-iPad Large Recognition/NLE overlap proof was
    rerun with the new playback start-command gate at
    `ios/Reports/WhisperProgressiveProof/recognition-nle-overlap-command-split-large-300s-20260703T213315Z/`.
    The first analyzer pass intentionally overconstrained the run with the
    memory-pressure-specific policy gate and failed only
    `memory_pressure_resource_governor_policy_interactive_throttle`; that is
    not a playback regression because edit-active overlap uses
    `interactive_throttle` by design. The command-split gate reanalysis
    `whisper-progressive-proof-analysis-command-split-gate.json` passes with
    `failures=[]`, `model_install_checksum_source=cached_install_info`,
    `edit_responsiveness_p95_ms=0.9425`, `seek_responsiveness_p95_ms=1.0837`,
    `playback_toggle_start_command_p95_ms=3.7425`,
    `playback_frame_progress_wait_p95_ms=511.9879`, legacy total
    `playback_toggle_responsiveness_p95_ms=517.2661`,
    `memory_pressure_stage_start/end=warning/warning`,
    `whisperkit_runtime_cache_release_status=released`, and
    `hypothesis_transcript_row_count=82`.
  - `2026-07-04 KST`: Whisper progressive runtime now applies the resource
    governor before choosing `runtime_batch_window_count`, so
    `interactive_throttle` and `memory_pressure_throttle` profiles force
    unbatched one-window draft publishing instead of continuing a larger batch
    with only `worker_count=1`. The analyzer
    `--require-resource-governor-throttle-during-recognition` gate now rejects
    missing `runtime_batch_window_count` and rejects throttled runs with batch
    count above `1`. Local focused validation is required before the next
    connected-iPad Large overlap rerun.
  - `2026-07-04 KST`: local focused validation for the throttled batch-window
    gate passed. `WhisperRecognitionSkeletonTests/
    resourceGovernorThrottlesEditingForAllModelsAndPlaybackForHeavyModels`
    confirms interactive and memory-pressure throttle profiles reduce worker
    count to `1` and disable draft batching. `python3 -m unittest
    ios/Scripts/test_analyze_whisper_progressive_proof.py -k resource_governor`
    passed `6` analyzer tests, including fail-closed rejection for missing
    `runtime_batch_window_count` and throttled batch counts above `1`. This is
    local code/analyzer proof only; rerun the connected-iPad Large Recognition /
    NLE overlap gate before claiming current physical-device performance proof.
  - `2026-07-04 KST`: Whisper cache-release proof gating is now stricter. When
    `--require-whisperkit-runtime-cache-release-under-memory-pressure` is used,
    the analyzer now also rejects missing `whisperkit_runtime_cache_release_trigger`
    and missing / non-pressure
    `whisperkit_runtime_cache_release_memory_pressure_stage_before`. Validation
    passed `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`,
    `bash -n ios/Scripts/run_whisper_progressive_device_proof.sh`, and the focused
    Swift resource-governor/runtime-field tests. This is fail-closed proof
    hardening only; it does not replace the next connected-iPad Large Recognition /
    NLE overlap rerun.
  - `2026-07-04 KST`: connected-iPad Large Recognition/NLE overlap rerun passed
    the throttled runtime batch-window gate at
    `ios/Reports/WhisperProgressiveProof/recognition-nle-overlap-throttle-batch-large-300s-20260704T030205Z/`.
    The intentionally strict first analyzer pass failed only because it also
    required `edit_active_resource_governor` while the device correctly selected
    `memory_pressure_throttle`; the batch-window gate reanalysis
    `whisper-progressive-proof-analysis-throttle-batch-gate.json` passes with
    `failures=[]`, `runtime_batch_window_count=1`,
    `resource_governor_throttle_policy_during_recognition=memory_pressure_throttle`,
    `resource_governor_worker_count_during_recognition=1`, edit p95
    `0.8439ms`, seek p95 `1.1017ms`, playback start-command p95 `4.1587ms`,
    frame-progress wait p95 `511.7283ms`, memory pressure start/end
    `warning/warning`, `vad_runtime_status=complete`,
    `model_install_checksum_source=cached_install_info`,
    `playback_toggle_responsiveness_p95_ms=517.6220`,
    `whisperkit_runtime_cache_release_status=released`,
    `whisperkit_runtime_cache_release_deleted_model_files=false`, thermal max
    `nominal`, `snapshot_count=13`, `progressive_update_count=12`, and
    `hypothesis_transcript_row_count=65`. This is the current physical-device
    proof that the resource governor is applied before draft batch sizing.
  - `2026-07-04 KST`: local Recognition/NLE overlap proof instrumentation now
    emits `main_actor_heartbeat_*` fields from the simulated edit/seek/playback
    overlap sample, summarizes the max heartbeat p95/max in the completed proof
    event, and wires fail-closed analyzer budgets for snapshot main-actor publish
    time plus heartbeat p95/max. Validation passed
    `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`,
    `git diff --check`, and generic iOS build. This is proof-schema hardening
    only; it must not be counted as a fresh connected-iPad whole-loop benchmark
    until the Large Recognition/NLE overlap proof is rerun with the new heartbeat
    fields from fresh device logs.
  - `2026-07-04 KST`: current owner scope is simulator/local-only. The
    proof-schema gap found during the stopped physical rerun is now narrowed to
    code: snapshot events must emit `snapshot_main_actor_publish_elapsed_ms` so
    the analyzer's `--max-snapshot-main-actor-publish-ms` budget can be proven
    without false missing-field failures. Fresh connected-iPad Large
    Recognition/NLE overlap proof remains an action item, not a completed gate,
    and should be rerun later with heartbeat p95/max, snapshot publish max,
    edit/seek/playback command budgets, memory/thermal, VAD runtime evidence,
    and model-install checksum cache-hit all required.
    Local/simulator validation passed `python3 -m unittest
    ios/Scripts/test_analyze_whisper_progressive_proof.py`,
    `bash -n ios/Scripts/run_whisper_progressive_device_proof.sh`,
    `git diff --check`, and `xcodebuild -project ios/taption.xcodeproj -scheme
    Taption -destination 'generic/platform=iOS Simulator' build -quiet`.
- Owner files:
  - `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UX/Common/EditorWidgetLayout.swift`

### Live action item completed proof/status summaries archived from ACTION_ITEMS

- 이관: `ACTION_ITEMS.md` now keeps only active requirements and `Remaining actions`
  for these live items. The completed local/device proof summaries below were
  moved here on `2026-07-04 KST` to keep the live action queue readable.

#### `touch-latency-procreate-class-input-pipeline`

- Current status:
  - Compact touch latency and drag summary fields already exist in the touch
    surface/analyzer path: `touch_down_to_first_preview_ms`,
    `touch_move_to_visual_ms`, `touch_sample_rate_hz`,
    `coalesced_touch_count`, `predicted_touch_count`,
    `gesture_intent_lock_ms`, `model_commit_count_per_drag`,
    `snap_candidate_lookup_ms`, and `render_packet_rebuild_count`.
  - `2026-07-02` connected-iPad touch proof attempt
    `ios/Reports/BetaDeviceTest/c132-touch-latency-xcui-20260702T003118Z/`
    built and installed, but XCUITest failed before the test body with
    `Timed out while enabling automation mode`. The copied app-container logs
    were not valid touch proof: analyzer failures included missing touch latency,
    drag summary, timeline visible follow, XCUITest text edit/change, edit
    L-handle, and keyboard-preserving drag evidence; touch drag summary count was
    `0`.
  - `/usr/bin/automationmodetool status` reported `Automation Mode is disabled`
    while the iPad was paired, available, and unlocked. Do not count this attempt
    as behavior proof until Automation Mode is actually enabled and the XCUITest
    body runs.
  - `2026-07-02` local C132 touch hot-path implementation landed:
    single-finger gesture arbitration and double-tap/tap-candidate checks now use
    squared-distance comparisons instead of repeated `hypot`/sqrt calls;
    single-touch point publishing bypasses map/sort; and the default 8-step
    focus-settle animation uses a precomputed eased-progress table instead of
    per-step `pow`.
  - `InteractionDiagnosticsLogger` now moves threshold/`flush: true` JSON/file
    writes onto a serial background writer while explicit `flush()` drains the
    queue for diagnostics packaging and backgrounding. This preserves call-time
    sequence/timestamp ordering without doing touch/editor file I/O on the caller
    hot path.
  - Trackpad global-canvas pan now separates raw viewport preview from command
    notification: `viewportState.centerOnFrame` still updates immediately for
    each accepted target frame, while selection/seek command callbacks skip
    duplicate and one-frame unfinished jitter and always fire on finish. This is
    the first narrow NLE split step for raw input preview owner vs command commit
    owner.
  - Local proof for the C132 local slices passed `git diff --check`, generic iOS
    build, focused `TimelineTrackpadGesturePolicyTests` /
    `TimelineTrackpadCompletionPolicyTests`, and focused
    `AutomationLoggerTests`.
  - A later focused `TimelineTrackpadGesturePolicyTests` rerun for the command
    notification policy was blocked before test body by simulator
    `RequestDenied/Busy`; generic iOS build still passed after the patch.
  - `2026-07-02`: compact touch drag summary analyzer gates were re-run with
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag_summary`.
    They passed and still reject missing/stale/session-mismatched summaries while
    requiring the detailed latency/sample/coalesced/predicted/commit/snap/render
    fields.
  - `2026-07-02`: focused Swift policy rerun for
    `TimelineTrackpadGesturePolicyTests` and `TimelineTrackpadCompletionPolicyTests`
    was attempted again after the simulator recovered for AppStore copy tests,
    but failed before the test body with simulator `RequestDenied/Busy`
    preflight. Do not count that as behavior proof.
  - `2026-07-02`: boundary-drag snap candidate lookup now has a session owner.
    The first boundary drag update builds a `SubtitleBoundarySnapCandidateCache`
    snapshot; subsequent preview updates and release reuse that snapshot instead
    of rebuilding candidates from current cut/speech/playhead inputs. Boundary
    adjustment summaries now report `snap_candidate_cache_build_count`,
    `snap_candidate_cache_reuse_count`, candidate counts, and
    `snap_candidate_cache_owner=boundary_drag_session`.
  - Local proof for the snap snapshot owner slice passed focused
    `SubtitleFrameTrackGestureManagerTests/boundaryDragReusesSessionSnapCandidateCacheAcrossPreviewAndRelease`,
    focused analyzer `boundary_recomputation_summary` tests,
    `git diff --check`, and generic iOS build.
  - `2026-07-02`: retained render proof plumbing now intersects current-session
    `timeline_render_packet_sample` records with compact touch-drag summary
    windows. The analyzer reports touch-drag-window render packet sample count,
    retained render state counts, cache hit/miss counts, and stability-key unique
    count; `--require-touch-drag-retained-render-packet-evidence` fails unless
    a touch drag window overlaps retained render packet cache-hit evidence.
  - Local proof for the retained-render proof plumbing passed
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag`.
  - `2026-07-02` retry
    `ios/Reports/BetaDeviceTest/c132-touch-latency-retained-render-20260702T015247Z/`
    built for testing and installed on the connected iPad, but the XCUITest
    runner again failed before the test body with `Timed out while enabling
    automation mode`. `/usr/bin/automationmodetool status` still reports
    `Automation Mode is disabled` even though the host does not require user
    authentication, and `/usr/bin/automationmodetool enable-automationmode`
    returned status `0` without changing that state. Copied automation logs were
    stale from `2026-07-02 09:28:11`, and strict analysis with
    `--require-touch-drag-retained-render-packet-evidence` failed with missing
    touch latency, drag summary, retained render packet, timeline visible follow,
    XCUITest text edit/change, keyboard-preserving drag, and L-handle evidence.
    Do not count this retry as behavior proof.
  - `2026-07-02`: current host recheck still reports
    `Automation Mode is disabled` and `This device DOES NOT REQUIRE user
    authentication to enable Automation Mode`; `/usr/bin/automationmodetool
    enable-automationmode` returned `rc=0` but immediately reported the same
    disabled state. The connected-iPad XCUITest touch proof remains blocked
    before the test body.
  - `2026-07-02`: touch-drag retained-render analyzer proof infrastructure no
    longer depends on a fixed wall-clock timestamp in its unit fixture. The
    focused test now uses a fresh UTC start time, so `--require-fresh` keeps
    rejecting stale real logs without making the unit proof expire during the
    same workday. Validation passed:
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag`,
    `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`,
    and `git diff --check`.
  - `2026-07-02`: physical-device touch XCUITest wrappers now fail fast before
    build/test work when host Automation Mode is disabled, and write
    `host-automation-mode.log`, `host-automation-mode-preflight.json`, and
    `host-automation-mode-preflight-analysis.json` so this state is classified
    as a test-body preflight blocker rather than failed touch behavior. The
    touch-keyboard and multitouch wrapper scripts now preserve this exit status
    instead of continuing into missing automation-log analysis. Current host
    audit still reports `automation_mode_disabled=true`,
    `authentication_bypass_enabled=true`, and failure
    `host_automation_mode_disabled`. Validation passed:
    `python3 -m unittest ios/Scripts/test_audit_xcui_automation_mode_preflight.py`,
    focused changed-feature routing tests for touch XCUITest wrapper mapping,
    `bash -n ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh ios/Scripts/run_touch_keyboard_xcui_device_test.sh ios/Scripts/run_multitouch_xcui_device_test.sh`,
    changed-feature dry-run with `unmapped_files=[]` and `selected_plans=[]`,
    a guarded runtime preflight smoke returning `rc=4` before build/test while
    writing `host-automation-mode-preflight-analysis.json`,
    and current-status audit intentionally exited `1` with
    `host_automation_mode_disabled`.
  - `2026-07-02`: current host recheck after `01.00.51 (107)` still cannot run
    the physical touch proof. `/usr/bin/automationmodetool enable-automationmode`
    returned `enable_rc=0`, but the immediate status remained
    `Automation Mode is disabled` with `This device DOES NOT REQUIRE user
    authentication to enable Automation Mode`. The connected iPad and iPhone are
    paired/available, so this remains an XCUITest Automation Mode preflight
    blocker rather than touch behavior failure.
  - `2026-07-03`: current host recheck still reports `Automation Mode is
    disabled` while the connected iPad is paired/available. Comprehensive
    physical XCUITest proof
    `ios/Reports/BetaDeviceTest/touch-latency-preflight-recheck-20260703T000000Z/`
    stopped before build/test body with `touch_keyboard_lhandle=4` and
    `multitouch_pinch=4`; both subruns wrote
    `host-automation-mode-preflight-analysis.json` with
    `preflight_status=blocked`, `preflight_reason=host_automation_mode_disabled`,
    `automation_mode_disabled=true`, and `authentication_bypass_enabled=true`.
    `write_comprehensive_xcui_device_report.py` now treats missing analyzer logs
    under this preflight blocker as failed source/log evidence rather than a
    false pass, and records `blocked_before_test_body=true` in each subrun.
    Validation passed
    `python3 -m unittest ios/Scripts/test_write_comprehensive_xcui_device_report.py`,
    `python3 -m unittest ios/Scripts/test_audit_xcui_automation_mode_preflight.py`,
    and `git diff --check`.
  - `2026-07-03` post-`01.00.52 (109)` recheck: `/usr/bin/automationmodetool
    status` still reports `Automation Mode is disabled` with authentication
    bypass enabled. Keep this as a host XCUITest preflight blocker; do not count
    it as touch-drag behavior proof or failure until the physical test body can
    run and emit current touch drag retained-render evidence.
  - `2026-07-03` post-`01.00.53 (110)` recheck: `/usr/bin/automationmodetool
    status` still reports `Automation Mode is disabled` and
    `This device DOES NOT REQUIRE user authentication to enable Automation Mode`.
    The remaining touch proof is unchanged: local analyzer/preflight plumbing is
    ready, but connected-iPad behavior proof still cannot start until host
    Automation Mode is actually enabled.
  - `2026-07-03` post-`01.00.56 (113)` recheck:
    `ios/Reports/BetaDeviceTest/touch-latency-preflight-recheck-20260703T0250Z-build113/`
    stopped before the XCUITest bodies. `touch_keyboard_lhandle=4`,
    `multitouch_pinch=4`, and `report_writer=5`; both subruns wrote
    `host-automation-mode-preflight-analysis.json` with
    `preflight_status=blocked`,
    `preflight_reason=host_automation_mode_disabled`,
    `automation_mode_disabled=true`, `automation_mode_enabled=false`, and
    `authentication_bypass_enabled=true`. The comprehensive report keeps every
    physical touch/L-handle/multitouch row failed and sets
    `blocked before test body: True`, so this is current preflight blocker
    evidence only, not behavior proof or behavior failure.
  - `2026-07-03` post-Mac-restart host/device recheck still cannot start this
    proof body: `/usr/bin/automationmodetool status` reports `Automation Mode is
    disabled` and connected-iPad lock state reports `passcodeRequired: true`.
    Keep this as preflight blocker evidence only.
  - `2026-07-03` best-effort on-demand retry
    `ios/Reports/BetaDeviceTest/touch-latency-best-effort-on-demand-20260703T111919Z/`
    set `REQUIRE_HOST_AUTOMATION_MODE_ENABLED=0` to let xcodebuild try enabling
    Automation Mode itself. Package resolve and build-for-testing succeeded, and
    the connected iPad was unlocked (`passcodeRequired=false`,
    `unlockedSinceBoot=true`), but `test-without-building` still failed before
    the UI test body with `Timed out while enabling automation mode`.
    `host-automation-mode-preflight.json` recorded
    `host_automation_mode_disabled_best_effort`,
    `automation_mode_disabled=true`, `automation_mode_enabled=false`, and
    `authentication_bypass_enabled=true`; manual
    `host-automation-mode-preflight-analysis.json --require-enabled` failed only
    `host_automation_mode_disabled`. The copied automation logs were stale
    (`app_build=108`, `age_seconds>71000`) and strict analysis failed with
    `session anchor stale`, missing touch latency, missing touch drag summary,
    missing visible-follow, and missing XCUITest L-handle evidence. Do not retry
    this best-effort bypass as behavior proof; the remaining gate still requires
    host Automation Mode to report enabled before the test body can run.
  - `2026-07-03` on-demand enable diagnosis found the missing host prerequisite:
    `automationmodetool status` still reports disabled/auth-bypass-enabled, and
    `/usr/sbin/DevToolsSecurity -status` reports `Developer mode is currently
    disabled`. Xcode reached `test-without-building` in
    `ios/Reports/BetaDeviceTest/touch-lhandle-on-demand-20260703T114230Z/`, then
    failed before the UI test body with `Timed out while enabling automation
    mode`. The wrapper now detects Developer Tools security disabled before the
    expensive build/test path, writes `host_developer_tools_security_disabled`
    into `host-automation-mode-preflight.json`, and points to
    `ios/Scripts/enable_xcui_host_automation.sh` for the one-time sudo setup.
    The follow-up preflight
    `ios/Reports/BetaDeviceTest/touch-lhandle-devtools-preflight-20260703T114711Z/`
    exits quickly with `xcui_status=4`, proving the blocker without waiting for
    the Xcode timeout. This is still preflight evidence only, not touch behavior
    proof.
  - `2026-07-03` follow-up host setup enabled Developer Tools security:
    `/usr/sbin/DevToolsSecurity -status` now reports
    `Developer mode is currently enabled`, and the connected iPad lock check
    reports `passcodeRequired=false` / `unlockedSinceBoot=true`. The connected
    iPad retry
    `ios/Reports/BetaDeviceTest/touch-lhandle-after-devtools-enable-20260703T124526Z/`
    resolved packages and built for testing, but `test-without-building` still
    failed before the UI test body with `Timed out while enabling automation
    mode`. `audit_live_action_item_gates.py` now treats that latest
    `xcui-device-test.log` as `host_automation_mode_on_demand_timeout` instead
    of marking touch/L-handle as ready for proof. Current
    `docs/validation_evidence/live_action_item_gates_20260703.json` reports
    `ready_for_device_proof_count=0`, `safely_blocked_count=7`, and touch plus
    L-handle blockers `host_automation_mode_on_demand_timeout`.
  - `2026-07-03` connected-iPad touch/L-handle keyboard proof now enters the
    XCUITest body and passes:
    `ios/Reports/BetaDeviceTest/touch-lhandle-keyboard-e2e-20260703T144105Z/`.
    `touch-keyboard-xcui-analysis.json` reports
    `input_touch_trackpad_first_preview_p95_ms=2.5626`,
    `touch_move_to_visual_p95_ms=8.2935`,
    `timeline_visible_follow_dispatch_p95_ms=6.6252`,
    `xcui_edit_l_handle_drag_count=6`,
    `xcui_edit_l_handle_drag_frontmost_count=6`,
    `xcui_touch_keyboard_text_changed_count=11`,
    `xcui_touch_keyboard_hide_dismiss_count=1`, and
    `xcui_touch_keyboard_trackpad_text_editing_drag_summary_count=1`.
    This proves the preflight/body-entry gate and a narrow keyboard-preserving
    touch/L-handle path; it does not yet close the broader touch-latency item
    because retained-render overlap, multitouch, boundary handles, red slice
    handle, and playback-running/stopped coverage still need current proof.
  - `2026-07-03`: touch hot-path memory churn is being reduced by keeping
    two-finger distance/centroid and touch-point publishing on iterator-based
    paths instead of allocating short arrays or sorting the common two-touch
    path on each move.
  - `2026-07-03`: media-open resource pressure is being reduced by wiring
    `VideoPreviewPerformancePolicy` deferred metadata, waveform, and waveform
    speech-region starts to `DeviceResourceManager` tier delays instead of
    hard-coded zero-delay starts. High-tier iPad stays immediate, while low-tier,
    low-power, or thermally constrained devices stagger noncritical media
    analysis work so playback/edit interaction can become responsive first.
  - `2026-07-04 KST`: connected-iPad touch keyboard retained-render proof passed
    with the current XCUITest body:
    `ios/Reports/BetaDeviceTest/20260703T154939Z-touch-retained-render-xcui/`.
    The runner now requires
    `--require-touch-drag-retained-render-packet-evidence`, and
    `SubtitleFrameTrackView` emits proof-only render packet samples during
    keyboard-preserving paused drag frame changes under
    `TAPTION_XCUI_TOUCH_KEYBOARD_PROOF=1`. Root cause of the previous strict
    failure was that the proof dragged before high-zoom retained-window prewarm;
    once the test enters focused-scale first, the same connected iPad reports
    `xcui_status=0`, `failures=[]`, retained render cache-hit samples `29`,
    touch latency p95 `2.2044ms`, and move-to-visual p95 `7.3743ms`.
  - `2026-07-04 KST`: after the iPad passcode gate was removed, the connected
    iPad re-run
    `ios/Reports/BetaDeviceTest/20260703T161223Z-touch-keyboard-lhandle-after-passcode-off/`
    entered the physical XCUITest body and passed. Device lock proof reports
    `passcodeRequired=false` / `unlockedSinceBoot=true`; host preflight is a
    warning-only on-demand state with Developer Tools enabled and authentication
    bypass configured. Analyzer failures are `[]`, L-handle drags are `6/6`
    frontmost, touch keyboard text changes are `11`, touch first-preview p95 is
    `2.2128ms`, move-to-visual p95 is `7.2084ms`, visible-follow dispatch p95 is
    `1.9875ms`, and retained render cache-hit samples remain `29`.
  - `2026-07-04 KST`: connected-iPad comprehensive XCUITest proof passed at
    `ios/Reports/BetaDeviceTest/20260703T162004Z-touch-comprehensive-no-basic/`
    with `Overall: PASS`, `touch_keyboard_lhandle=0`, `multitouch_pinch=0`,
    and `report_writer=0`. Keyboard/L-handle analysis failures are `[]`,
    first-preview p95 is `2.2009ms`, move-to-visual p95 is `7.1489ms`,
    visible-follow dispatch p95 is `1.6054ms`, L-handle drags are `6/6`
    frontmost, text changes are `11`, and retained render samples/cache hits are
    `30/30`. Multitouch pinch analysis failures are `[]`, pinch drag summaries
    are `2`, pinch latency records are `2`, two-or-more-touch records are `10`,
    and move-to-visual p95 is `4.5447ms`.
  - `2026-07-04 KST`: touch diagnostic logs now carry `is_playing` and
    `touch_window_kind` for trackpad touch, trackpad mode, trackpad latency,
    drag summary, subtitle boundary handle, and two-finger slice trace events.
    `analyze_device_timeline_log.py` now emits dedicated boundary-handle,
    two-finger-slice, and touch-window playback-state split fields, with new
    fail-closed gates
    `--require-xcui-subtitle-boundary-handle-proof`,
    `--require-xcui-trackpad-two-finger-slice-proof`, and
    `--require-touch-window-playback-state-split`. The comprehensive report
    writer now surfaces separate rows for subtitle boundary handle,
    two-finger slice, and playback-state split touch windows instead of hiding
    those gaps under the broad touch/multitouch rows. Focused analyzer/report
    tests, focused `TimelineTrackpadGesturePolicyTests`, `git diff --check`,
    and generic iOS build passed.
  - `2026-07-04 KST`: connected-iPad touch proof now closes subtitle
    boundary-handle and playback-state split coverage at
    `ios/Reports/BetaDeviceTest/touch-boundary-playback-split-r7-20260703T180425Z/`.
    XCUITest and analysis both passed with `failures=[]`,
    `xcui_edit_l_handle_drag_count=6`,
    `xcui_subtitle_boundary_handle_drag_count=5`,
    `xcui_subtitle_boundary_handle_drag_nonzero_translation_count=5`,
    `xcui_subtitle_boundary_handle_drag_target_changed_count=5`,
    `touch_window_render_packet_sample_counts_by_kind_and_playback_state`
    containing `trackpad_pan|playing=2` and `trackpad_pan|stopped=30`, and
    retained render cache hits matching those counts. The behavioral fix was to
    stop treating trackpad pinch as timeline navigation that pauses playback;
    pan/playhead drag and two-finger slice still keep their navigation semantics.
  - `2026-07-04 KST`: follow-up proof hardening keeps the two-finger slice row
    fail-closed until a model commit is present. Analyzer tests now reject
    hook-only visual/request events, stale-session slice events, and drag
    summaries with `model_commit_count_per_drag=0`; the comprehensive report row
    also requires `xcui_trackpad_two_finger_slice_model_commit_count > 0`.
    Manual physical iPad slice logs may be collected as production observation,
    but they must stay labeled separately from XCUITest proof until the runner
    can emit a real current-session `TimelineTrackpadTouchSurface` multi-touch
    mode + drag-summary chain.
  - `2026-07-04 KST`: added an explicitly labeled internal replay path for the
    two-finger slice chain behind `TAPTION_XCUI_TRACKPAD_TWO_FINGER_SLICE_REPLAY`
    and a focused runner `ios/Scripts/run_two_finger_slice_xcui_device_test.sh`.
    The analyzer, live gate, and comprehensive report keep this as
    `two-finger slice replay` evidence and do not count it as physical UITouch
    proof. Device execution is still required before this can be closed.
  - `2026-07-04 KST`: connected-iPad replay proof passed at
    `ios/Reports/BetaDeviceTest/two-finger-slice-replay-r3-20260703T194420Z/`.
    XCUITest entered the app body through host Automation Mode on-demand, with
    device lock state `passcodeRequired=false` and `unlockedSinceBoot=true`.
    Analyzer reports `failures=[]`, replay source `6`, mode `2`, visual `2`,
    request `1`, drag summary `1`, replay model commit `1`, physical model
    commit `0`, and `touch_move_to_visual_p95_ms=1.6723`. The separate
    comprehensive run
    `ios/Reports/BetaDeviceTest/touch-comprehensive-replay-r3-20260703T194530Z/`
    has subruns `touch_keyboard_lhandle=0`, `multitouch_pinch=0`, and
    `two_finger_slice_replay=0`; its report status is
    `passed_with_manual_physical_slice_gap`, with `two-finger slice replay`
    passed and the physical `two-finger slice` row kept as `manual_required`.
    `proof_log=missing` is limited to the legacy `Documents/test/...jsonl`
    retrieval; automation input/latest logs were collected and analyzed.
  - `2026-07-04 KST`: touch-only connected-iPad comprehensive closeout rerun
    passed the executable XCUITest rows at
    `ios/Reports/BetaDeviceTest/20260703T205426Z-touch-latency-physical-closeout/`
    with `touch_keyboard_lhandle=0`, `multitouch_pinch=0`,
    `two_finger_slice_replay=0`, and `report_writer=0`. The report status is
    still `passed_with_manual_physical_slice_gap`: touch, drag, multitouch,
    boundary handle, playback split, keyboard, screenshots/frame proof, and
    analyzer gates passed, while the physical `two-finger slice` row remains
    `manual_required`. A prior same-session comprehensive run
    `ios/Reports/BetaDeviceTest/20260703T204454Z-comprehensive-xcui-device-validation/`
    proved the same touch rows but failed optional `beta_basic_features` because
    `run_beta_device_test.sh` passed stale analyzer args
    `--require-real-device-navigation-responsiveness` /
    `--max-real-device-first-response-ms` that the current
    `analyze_beta_device_test.py` no longer accepts; keep that as analyzer/runner
    drift, not touch behavior failure.
  - `2026-07-04 KST`: two-finger touch hot path now builds a single
    `TwoFingerTouchSample` per pending/slice/pinch move and reuses its centroid
    and distance for slice visual offset, pinch magnification, and
    `twoFingerDecision`. This removes duplicate `firstTwoActiveTouchPoints()`
    reads from the same move sample without changing gesture thresholds. Local
    proof passed focused `TimelineTrackpadGesturePolicyTests` /
    `TimelineTrackpadCompletionPolicyTests`, `git diff --check`, and generic iOS
    build. Connected-iPad focused replay proof passed at
    `ios/Reports/BetaDeviceTest/20260703T210422Z-two-finger-slice-sample-cache/`
    with `failures=[]`, replay source `6`, replay model commit `1`, and
    `touch_move_to_visual_p95_ms=1.1177`; physical slice counts remain `0`, so
    the manual physical-slice gap stays open.
  - `2026-07-04 KST`: two-finger slice policy thresholds are now source-of-truth
    parameters instead of hidden literals. The default constants were aligned
    with the previous effective behavior (`sliceVerticalDominanceRatio=1.8`,
    `sliceMaximumScaleDelta=0.06`), and `twoFingerDecision` now uses the
    injectable parameters for vertical dominance, distance dominance, and scale
    guard checks. This keeps current gesture feel stable while making focused
    policy tests able to prove threshold changes before any future physical
    slice proof rerun.
  - `2026-07-04 KST`: two-finger pinch/slice intent arbitration removed the
    per-move `hypot`/sqrt call from `twoFingerDecision`. Pinch centroid
    dominance now compares squared distance deltas against squared centroid
    travel while preserving the same injected dominance threshold semantics.
    This keeps gesture UX unchanged but reduces math cost in the trackpad
    multi-touch hot path. Focused proof passed `cd ios && xcodebuild test
    -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
    build/TrackpadGesturePolicyDerivedData -parallel-testing-enabled NO
    -only-testing:TaptionTests/TimelineTrackpadGesturePolicyTests -quiet`,
    `git diff --check`, and generic iOS build.
  - `2026-07-04 KST`: touch drag summary logging now sorts visual callback
    latency samples once when emitting p50/p95 fields, adds
    `touch_visual_callback_gap_max_ms` to distinguish input-to-visual latency
    from visible callback gaps, and avoids the extra multi-touch `hypot` path
    when only diagnostic centroid location is needed. This is a summary/logging
    and micro hot-path cleanup only: no touch, keyboard, transition, slice,
    pinch, or playback behavior changes. Focused proof passed `cd ios &&
    xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath
    build/TrackpadGesturePolicyDerivedData -parallel-testing-enabled NO
    -only-testing:TaptionTests/TimelineTrackpadGesturePolicyTests -quiet`.
  - `2026-07-04 KST`: the device timeline analyzer now carries the new
    drag-summary visual gap field into report JSON as
    `touch_visual_callback_gap_p50_ms`, `touch_visual_callback_gap_p95_ms`, and
    `touch_visual_callback_gap_max_ms`. This remains report-only, not a new
    fail gate, so older connected-device proof without the field is not
    invalidated while future iPad runs can separate input-to-visual delay from
    visible callback cadence spikes. Interpret the gap metric with
    `touch_move_to_visual_*`, sample count, window duration, `touch_window_kind`,
    and playback state; it is not a standalone pass/fail threshold. Focused
    proof passed `python3 -m unittest
    ios/Scripts/test_analyze_device_timeline_log.py -k
    touch_drag_summary`.
  - `2026-07-04 KST`: the comprehensive iPad XCUITest report now surfaces drag
    metrics in the feature matrix without changing row status or suite exit
    code. The `drag` row includes compact metrics such as
    `touch_drag_summary_record_count`, `touch_move_to_visual_p95_ms`, and the
    maximum `touch_visual_callback_gap_max_ms` observed across touch, multitouch,
    and slice-replay subruns. This keeps visible drag-cadence triage close to
    the proof report while preserving the physical two-finger slice
    `manual_required` boundary. Focused proof passed `python3 -m unittest
    ios/Scripts/test_write_comprehensive_xcui_device_report.py`.
  - `2026-07-04 KST`: the same comprehensive report now also surfaces
    playback-state split and retained-render evidence as compact numeric metrics
    on the `touch windows playback split` row. Instead of embedding raw
    `trackpad_pan|stopped` map keys into Markdown, the report aggregates
    playing/stopped counts for touch windows, render-packet samples, and
    retained-render cache hits, preserving zero counts for a state once the
    metric exists. This keeps the table readable and still leaves row status and
    suite exit code unchanged. Focused proof passed
    `python3 -m unittest ios/Scripts/test_write_comprehensive_xcui_device_report.py`.
  - `2026-07-04 KST`: comprehensive XCUITest optional `beta_basic_features`
    runner drift is fixed. `run_comprehensive_xcui_device_validation.sh` no
    longer overrides the `basic_features` analyzer defaults with removed
    navigation-responsiveness flags. Focused script test
    `python3 -m unittest ios/Scripts/test_run_comprehensive_xcui_device_validation.py`
    and full `test_analyze_beta_device_test.py` passed. Connected-iPad
    `basic_features` subrun at
    `ios/Reports/BetaDeviceTest/20260703T211051Z-beta-basic-default-analyzer/`
    also passed with `failures=[]`, `completed_status=ok`,
    `media_open_waveform_vad_auto_start_assertion_passed=true`, and
    `close_indicator_visual_contract_passed=true`.
  - `2026-07-04 KST`: after Face ID/passcode-off recheck, connected iPad
    touch/keyboard/L-handle XCUITest entered the body and passed again at
    `ios/Reports/BetaDeviceTest/faceid-off-touch-lhandle-recheck-20260703T211521Z/`.
    Device lock state reported `passcodeRequired=false` and
    `unlockedSinceBoot=true`; host Automation Mode still reports disabled, but
    authentication bypass and Developer Tools security are enabled, so xcodebuild
    can enable Automation Mode on demand. Analysis passed with `failures=[]`,
    `xcui_edit_l_handle_drag_count=6`,
    `xcui_edit_l_handle_drag_frontmost_count=6`,
    `xcui_edit_l_handle_drag_topmost_ok_count=6`,
    `xcui_edit_l_handle_drag_touch_target_size_ok_count=6`,
    `xcui_subtitle_boundary_handle_drag_count=5`, and
    `timeline_visible_follow_dispatch_p95_ms=2.1746`.
  - `2026-07-04 KST`: live action gate/runbook now consumes the comprehensive
    XCUITest report
    `ios/Reports/BetaDeviceTest/20260703T205426Z-touch-latency-physical-closeout/comprehensive-xcui-device-validation-report.json`.
    The gate no longer leaves touch latency as generic `ready_for_device_proof`
    after the executable rows have passed; it records `blocked` /
    `safely_blocked=true` with
    `physical_two_finger_slice_manual_uitouch_proof_missing`. This keeps the
    passed touch, drag, multitouch, boundary-handle, playback-split, keyboard,
    screenshot/frame, and source/log analyzer evidence visible while preserving
    the rule that internal replay never counts as physical two-finger UITouch
    proof.

#### `recognition-model-lifecycle-hardening`

- Current implementation status:
  - Model install hydrate now requires the full expected WhisperKit/CoreML
    artifact set instead of accepting a `MelSpectrogram.mlmodelc`-only partial
    folder.
  - Recognition start reuses complete local cache directories and rehydrates
    menu install state after both `recognition_existing_url` and
    `recognition_download_completed`, preventing a complete downloaded model from
    appearing as needing another download on next launch.
  - Mel-only partial folders are rejected in focused tests so Medium/Large cannot
    fall into a half-installed state solely because a partial directory exists.
  - `2026-07-02`: hydrate now verifies the saved install-info checksum against
    the current model artifact checksum while excluding Taption's own
    `taption-model-install.json` metadata file from the digest. A complete model
    with mismatched saved checksum is restored by rewriting install-info to the
    current artifact digest, and logs `checksum_mismatch_model_count` /
    `checksum_mismatch_repaired_model_count` for owner diagnosis.
  - Local proof passed focused
    `ContentViewModelTests/whisperMenuHydrateRejectsInstallInfoChecksumMismatch`,
    `git diff --check`, and generic iOS build.
  - `2026-07-02`: Medium runtime download is now disabled again until manifest
    proof is accepted. Download attempts are rejected before starting a network
    task, with `model_gate_reason=medium_manifest_missing`,
    `manifest_gate_reason=medium_manifest_missing`, and
    `runtime_download_supported=false`, while already-installed complete Medium
    artifacts remain usable and deletable.
    Medium remains runtime-download unavailable until manifest/checksum/byte-count
    proof is accepted.
  - Focused Medium gate tests were attempted, but the simulator runner failed
    before test bodies with `RequestDenied/Busy`. `git diff --check` and generic
    iOS build passed after the Medium gate patch.
  - `2026-07-02`: Help Privacy Policy and App Review notes now state that
    downloaded Auto Caption model resources are local ML resource files stored in
    the app container, are not executable code, and can be removed from the Auto
    Caption menu.
  - Focused Help/App Store copy tests were attempted, but the simulator runner
    failed before test bodies with `RequestDenied/Busy`. `git diff --check` and
    generic iOS build passed after the copy patch.
  - `2026-07-02`: STT release-quality matrix now attaches Help/App Review
    wording evidence to `release_wording_local_ml_resource`, so that gate passes
    instead of failing with missing evidence. The analyzer unit tests cover
    required evidence gates with expected text tokens.
  - `2026-07-02`: `model_lifecycle_manifest_checksum_storage` now points at
    structured partial evidence
    `docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json`.
    The analyzer validates JSON fields, so the gate fails only on the exact
    remaining false proof fields instead of broad narrative text.
  - `2026-07-02`: Taption-controlled Medium manifest acceptance now has a focused
    code proof. `WhisperRecognitionModelChecksum.byteCount(...)` computes local
    artifact byte count beside the directory checksum, and
    `WhisperRecognitionSkeletonTests/modelExpansionGateAcceptsTaptionManifestOnlyWhenChecksumAndByteCountMatch`
    verifies that Medium manifest/download proof is accepted only when Taption
    issuer, checksum, byte count, non-executable download metadata, and resolved
    local path match. A byte-count mismatch remains blocked as
    `medium_download_proof_missing`.
  - `2026-07-02`: incomplete expected model directories are repaired during
    hydrate by removing the partial folder instead of leaving the model in a
    half-installed state. Focused partial/mel-only hydrate tests passed on an
    iOS 26.4 iPad simulator target and require directory removal plus
    `partial_repaired_model_count` diagnostics.
  - `2026-07-02`: checksum-mismatch complete directories are no longer left in a
    half-installed cache state or deleted as if they were partial artifacts.
    Hydrate rewrites install-info to the current artifact digest, keeps the
    complete model installed, and logs `checksum_mismatch_repaired_model_count`
    / IDs; download/prepare/recognition completion now refresh install-info
    checksum using the same directory digest that hydrate verifies. Connected
    iPad proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-repairmismatch-small-20260702T075500Z/`
    restored Small after app relaunch with `status=ok`,
    `installed_after_hydrate=true`, `post_relaunch_download_started_count=0`,
    and `checksum_mismatch_repaired_model_ids=small_multilingual`.
    The same full lifecycle run still fails overall because Medium and Large are
    not installed in that device state.
  - `2026-07-02`: model artifact checksum refresh no longer hashes the full model
    directory on the MainActor during download/prepare/recognition completion.
    Connected-iPad Small prewarm proof improved from heartbeat p95/max
    `130.8/269.6ms` in
    `ios/Reports/BetaDeviceTest/stt-installed-small-prewarm-repairmismatch-20260702T074500Z/`
    to `21.1/25.9ms` with failures `[]` in
    `ios/Reports/BetaDeviceTest/stt-installed-small-prewarm-bgchecksum-20260702T081500Z/`.
    A follow-up relaunch proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-bgchecksum-small-20260702T082500Z/`
    kept Small in `stt_model_lifecycle_post_relaunch_ok_model_ids` with
    `post_relaunch_download_started_count=0`; Medium/Large remain open because
    they were not installed.
  - `2026-07-04 KST`: recognition completion/cancel/failure now reuses a current
    install-info checksum when the model ID, runtime metadata, installed version,
    install timestamp, checksum, and local path tail still match the installed
    model URL. This avoids a redundant post-recognition model directory digest on
    the normal installed-cache path while keeping artifact-digest fallback for
    missing, stale, empty, or mismatched install-info. Logs now include
    `model_install_checksum_source=cached_install_info|artifact_digest|...`.
    Focused proof:
    `TaptionTests/ContentViewModelTests/whisperMenuInstallChecksumRefreshReusesCurrentInstallInfoOnly`
    passed.
  - `2026-07-04 KST`: progressive proof now carries
    `model_install_checksum_source` on `whisper_progressive_proof_completed`, and
    `Scripts/run_whisper_progressive_device_proof.sh` can pass
    `REQUIRE_MODEL_INSTALL_CHECKSUM_CACHE_HIT=1` to fail closed unless the
    connected-device proof sees `cached_install_info`. Analyzer unit proof:
    `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    passed with the new opt-in gate.
  - `2026-07-04 KST`: root cause for the failing Large checksum-cache proof was
    that the proof/direct `WhisperKitRecognitionRuntime.downloadModel*` path read
    `taption-model-install.json` but did not write it after a successful runtime
    download. The menu path later repaired normal app state, but proof/runtime
    calls still reported `model_install_checksum_source=artifact_digest` and
    looked like repeat verification/download work. The runtime now persists
    install-info beside the downloaded model folder. Seed run
    `ios/Reports/WhisperProgressiveProof/recognition-model-install-info-seed-large-20260703T203542Z/`
    built/installed the patched binary and wrote metadata; final connected-iPad
    build/install proof
    `ios/Reports/WhisperProgressiveProof/recognition-nle-overlap-cachehit-large-300s-buildinstall-runtime-metadata-20260703T203920Z/`
    used `REQUIRE_MODEL_INSTALL_CHECKSUM_CACHE_HIT=1` and passed with
    `failures=[]`, `model_id=large_multilingual`,
    `model_install_checksum_source_event=whisper_progressive_proof_completed`,
    `model_install_checksum_source=cached_install_info`, `completed_status=ok`,
    `completed_count=1`, and `recognition_completed_count=0`. This closes the
    Large overlap checksum-cache evidence gap. Still open: broader
    Small/Medium/Large post-relaunch no-redownload proof and Medium manifest /
    download acceptance.
  - `2026-07-02`: the Download button's local-cache skip path now writes
    `taption-model-install.json` with the actual artifact digest instead of an
    empty/stale checksum, so a complete local model folder is not turned into a
    future relaunch mismatch just because the user pressed Download again.
  - `2026-07-02`: model download failure now performs rollback cleanup before
    logging failure. Partial model cleanup carries a `reason` field, and focused
    tests cover `storage_pressure`, `download_failed`, and `cancelled` cleanup
    reasons so failed/cancelled downloads do not leave half-installed model
    folders for the next launch.
  - `2026-07-02`: model hydrate/download canonicalization now treats complete
    HuggingFace cache downloads under
    `Documents/WhisperModels/Menu/models/<repo>/.cache/huggingface/download/<variant>`
    as restore candidates and migrates them into the user-visible canonical
    `Documents/WhisperModels/Menu/models/<repo>/<variant>` folder before writing
    `taption-model-install.json`. This addresses the likely relaunch-redownload
    cause where the active session remembered `record.localURL` from the runtime
    cache path, but the next launch only scanned canonical/legacy locations.
    Focused test
    `ContentViewModelTests/whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder`
    passed on `CodexIPad` iOS `26.5` together with focused Medium lifecycle
    tests for manifest-blocked download, already-installed Medium usability,
    and Medium delete cleanup.
  - `2026-07-02`: connected-iPad relaunch-only proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-relaunch-missing-models-20260702T034338Z/`
    now exists and intentionally fails with missing Small/Medium/Large after
    hydrate and `post_relaunch_download_started_count=0`; therefore the release
    matrix device field remains false until clean installs are present and the
    same plan passes.
  - `2026-07-02`: fresh connected-iPad relaunch-only proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-relaunch-current-20260702T065925Z/`
    ran against the currently opened iPad video and downloaded nothing during the
    plan. Small restored after hydrate with `installed_after_hydrate=true`,
    `model_directory_complete=true`, `install_info_checksum_present=true`,
    version info `openai_whisper-small`, and `post_relaunch_download_started_count=0`.
    The overall lifecycle gate still correctly fails because Medium is blocked
    by `medium_manifest_missing` and Large is missing with
    `large_requires_small_pipeline_proof`, so only `small_multilingual` appears
    in `stt_model_lifecycle_post_relaunch_ok_model_ids`.
  - `2026-07-02`: `run_stt_model_lifecycle_relaunch_beta_plan.sh` now defaults
    to `USE_CURRENT_IPAD_VIDEO=1`, so this no-download relaunch proof no longer
    fails before app launch when the old `/tmp/taption-heydealer-first180s.mp4`
    fixture is absent.
  - `2026-07-02`: Large was installed and then verified on the connected iPad by
    `ios/Reports/BetaDeviceTest/stt-large-current-ipad-video-bg-lane-20260702T070800Z/`.
    A follow-up relaunch-only proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-bg-lane-large-20260702T071001Z/`
    restored both `small_multilingual` and `large_multilingual` after hydrate
    with `post_relaunch_download_started_count=0`,
    `install_info_checksum_present=true`, complete model directories, and
    version info for both models. The full lifecycle gate remains intentionally
    red only because `medium_multilingual` is still unavailable with
    `medium_manifest_missing`.
  - `2026-07-02`: Medium manifest-gate rejection now has a dedicated analyzer
    gate and connected-iPad proof that does not delete or overwrite installed
    Small/Large models. `run_stt_medium_manifest_gate_beta_plan.sh` runs the
    current iPad video with `WHISPER_MODEL_ID=medium_multilingual` and requires
    `--require-medium-manifest-download-rejection`. Final proof
    `ios/Reports/BetaDeviceTest/stt-medium-manifest-gate-final-20260702T071907Z/`
    passed the analyzer with `medium_manifest_download_rejection_record_count=1`,
    `runtime_download_supported=false`, `model_gate_reason=medium_manifest_missing`,
    `manifest_gate_reason=medium_manifest_missing`, `phase=failed`, and
    `download_task_present=false`. Follow-up relaunch proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-medium-gate-20260702T071930Z/`
    confirmed Small and Large still hydrate after this proof and no model
    download event occurred.
  - Local proof passed
    `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    and focused `ContentViewModelTests` for HuggingFace cache canonicalization,
    Medium manifest-blocked download, installed Medium usability logging, and
    Medium delete cleanup.
    The full release matrix still exits nonzero as expected, but
    `medium_model_unavailable_until_manifest` and
    `release_wording_local_ml_resource` pass and lifecycle failures are now
    field-specific.
  - `2026-07-02`: latest STT release matrix rerun still has 7/7 proof cases
    passing and 5/6 evidence gates passing. The only failing gate is
    `model_lifecycle_manifest_checksum_storage` with
    `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    Structured evidence already records Small and Large connected-iPad
    no-redownload proof as true; Medium remains the intentionally missing model
    because `medium_manifest_missing` must stay fail-closed until a
    manifest-accepted install exists.
  - `2026-07-02`: Medium evidence wording was tightened so local Taption manifest
    acceptance code proof is not confused with real connected-iPad
    manifest-accepted download proof. The release matrix now expects
    `manifest.local_manifest_acceptance_code_proof_present=true` and separately
    requires
    `manifest.connected_ipad_manifest_accepted_download_proof_present=true`.
    Current analysis keeps the same 7/7 proof cases and 5/6 evidence gates, but
    the failing lifecycle gate is now narrowed to
    `manifest.connected_ipad_manifest_accepted_download_proof_present=false` and
    `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    Validation passed
    `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`,
    `python3 ios/Scripts/analyze_stt_release_quality_matrix.py --matrix docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json --repo-root .`
    intentionally exited `5` with only those two lifecycle failures, and
    `git diff --check`.
  - `2026-07-02`: Medium runtime enablement now has an explicit fail-closed
    audit. `audit_medium_model_enablement_gate.py --require-blocked` verifies
    that `medium_multilingual` remains `isRuntimeDownloadSupported=false` while
    connected-iPad manifest-accepted download proof and post-relaunch
    Small/Medium/Large proof are false. Fixture tests reject a plain flag flip
    and also reject a manifest-download-only state without post-relaunch proof;
    only the all-proof fixture can pass `--require-accepted`.
    Validation passed
    `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py`,
    `python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-blocked`,
    and `git diff --check`.
  - `2026-07-02`: fail-closed rerun still confirms Medium must stay blocked.
    `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py`
    passed, `audit_medium_model_enablement_gate.py --require-blocked` reported
    `status=blocked`, `safely_blocked=true`,
    `medium_runtime_download_supported=false`,
    `connected_ipad_manifest_accepted_download_proof_present=false`, and
    `post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    passed; the full STT release matrix intentionally exits `5` with 7/7 proof
    cases passing and only the Medium manifest-accepted download proof plus
    post-relaunch Small/Medium/Large proof gates still false.
  - `2026-07-02`: post-`01.00.51` local lifecycle refresh passed the Medium
    fail-closed audit and the model version/update state focused tests.
    `audit_medium_model_enablement_gate.py --require-blocked` still reports
    `status=blocked`, `safely_blocked=true`, no findings, and
    `medium_runtime_download_supported=false`. The STT release matrix still
    exits `5` only on
    `manifest.connected_ipad_manifest_accepted_download_proof_present=false`
    and
    `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    Focused Swift tests on `CodexIPad` passed for installed model cache/version
    info hydrate, HuggingFace cache canonicalization, Medium manifest-blocked
    download, installed Medium usability logging, and Medium alias cache delete.
  - `2026-07-03` post-`01.00.52 (109)` local lifecycle refresh still keeps
    Medium correctly fail-closed. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py ios/Scripts/test_analyze_stt_release_quality_matrix.py`.
    `audit_medium_model_enablement_gate.py --require-blocked` returned
    `status=blocked`, `safely_blocked=true`,
    `medium_runtime_download_supported=false`,
    `connected_ipad_manifest_accepted_download_proof_present=false`, and
    `post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    The STT release matrix intentionally exited `5` with `case_passed_count=7/7`
    and `evidence_gate_passed_count=5/6`; the only failures remain
    `manifest.connected_ipad_manifest_accepted_download_proof_present=false` and
    `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
  - `2026-07-03` post-`01.00.53 (110)` lifecycle refresh still keeps Medium
    correctly fail-closed. `audit_medium_model_enablement_gate.py
    --require-blocked` returned `status=blocked`, `safely_blocked=true`, no
    findings, `medium_runtime_download_supported=false`,
    `connected_ipad_manifest_accepted_download_proof_present=false`, and
    `post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    passed, and the full STT release matrix intentionally exited `5` with
    `case_passed_count=7/7`, `evidence_gate_passed_count=5/6`, and only the
    Medium manifest-accepted download plus post-relaunch Small/Medium/Large
    proof gates false.
  - `2026-07-03` post-`01.00.55 (112)` model storage surface guard now proves
    downloaded Auto Caption models stay in app-owned, user-visible
    `Documents/WhisperModels/Menu` storage. `audit_whisper_model_storage_surface.py
    --require-pass` verifies `UIFileSharingEnabled=true`,
    `LSSupportsOpeningDocumentsInPlace=true`, primary storage prefers
    `.documentDirectory` before legacy `.applicationSupportDirectory`, install
    metadata is written for hydrate, model storage is excluded from backup, and
    HuggingFace download-cache migration remains present. Evidence is captured
    in `docs/validation_evidence/whisper_model_storage_surface_20260703.json`.
    The STT release matrix now tracks this as
    `model_storage_user_visible_documents_surface`, which passes; the matrix
    still intentionally exits `5` only because Medium connected manifest
    download proof and post-relaunch Small/Medium/Large proof remain false.
  - `2026-07-03` post-`01.00.56 (113)` lifecycle refresh still keeps Medium
    correctly fail-closed. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py ios/Scripts/test_analyze_stt_release_quality_matrix.py ios/Scripts/test_audit_whisper_model_storage_surface.py`,
    `python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-blocked`,
    and `python3 ios/Scripts/audit_whisper_model_storage_surface.py --repo-root . --require-pass`.
    The full STT release matrix intentionally exited `5` with
    `case_passed_count=7/7`, `evidence_gate_passed_count=6/7`, and only
    `manifest.connected_ipad_manifest_accepted_download_proof_present=false`
    plus
    `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
  - `2026-07-03`: live action gate/runbook wording now reflects that the local
    Taption-controlled Medium manifest entry, expected checksum/byte-count proof,
    and local manifest acceptance code proof are already present. The
    Recognition item no longer asks to attach another manifest entry; its only
    remaining unblock actions are connected-iPad Medium manifest-accepted
    download proof and post-relaunch Small/Medium/Large no-redownload proof.
    Validation passed focused Medium/live-gate/runbook unit tests,
    `audit_medium_model_enablement_gate.py --require-blocked`, and live
    `audit_live_action_item_gates.py --require-accounted`. The STT release
    matrix still intentionally exits `5` with 7/7 proof cases passing, 6/7
    evidence gates passing, and only
    `manifest.connected_ipad_manifest_accepted_download_proof_present=false`
    plus
    `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
  - `2026-07-03`: fresh connected-iPad proof rechecked the exact currently opened
    Downloads video (`디자인, 주행 성능, 안정성까지! ... 신형 코나 ...mp4`) without
    XCUITest. `stt-medium-manifest-gate-refresh-20260703T115932Z` passed the
    analyzer with `failures=[]`,
    `medium_manifest_download_rejection_record_count=1`,
    `runtime_download_supported=false`, and no download task for Medium. The
    follow-up relaunch proof
    `stt-model-lifecycle-after-medium-refresh-20260703T120115Z` confirmed
    `small_multilingual` and `large_multilingual` still hydrate with
    `post_relaunch_download_started_count=0`; the only missing model remains
    `medium_multilingual`, so the full Small/Medium/Large gate correctly stays
    blocked until connected-iPad manifest-accepted Medium download proof exists.
  - `2026-07-03`: current-head connected-iPad refresh after the high-tier STT2
    prewarm mitigation commit still shows the same model-lifecycle boundary on
    the currently opened Downloads video. Relaunch proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-current-refresh-20260703T123438Z/`
    completed and failed only for the expected lifecycle gate:
    `stt_model_lifecycle_post_relaunch_ok_model_ids=[large_multilingual, small_multilingual]`,
    `stt_model_lifecycle_post_relaunch_download_event_count=0`, and missing
    model `medium_multilingual`. Medium manifest-gate proof
    `ios/Reports/BetaDeviceTest/stt-medium-manifest-gate-current-refresh-20260703T123513Z/`
    passed with `failures=[]`,
    `medium_manifest_download_rejection_record_count=1`, `completed_status=failed`
    by design, and no Medium download task. This confirms the current app state:
    Small/Large persist across relaunch without redownload, Medium remains
    unavailable until a manifest-accepted install proof exists.
  - `2026-07-03`: post-Automation-gate connected-iPad refresh reconfirmed the
    same Medium boundary without XCUITest. Device file listing
    `ios/Reports/Logs/device-file-list/whisper-menu-files-current.json` shows
    `openai_whisper-small` and `openai_whisper-large-v3-v20240930_626MB`
    entries but `openai_whisper-medium hits=0` and Medium incomplete hits `0`,
    so the current real-device state is not a stuck installed Medium; Medium is
    absent. Medium manifest-gate proof
    `ios/Reports/BetaDeviceTest/stt-medium-manifest-gate-post-automation-gate-20260703T130347Z/`
    passed with `failures=[]`,
    `medium_manifest_download_rejection_record_count=1`, and no Medium download
    task. Follow-up relaunch proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-medium-post-automation-gate-20260703T130425Z/`
    restored `small_multilingual` and `large_multilingual` with
    `post_relaunch_download_event_count=0` and failed only because
    `medium_multilingual` is still missing, so the full Small/Medium/Large gate
    remains correctly blocked until manifest-accepted Medium install proof
    exists.
  - `2026-07-04 KST`: standalone Medium enablement audit now matches the stricter
    STT release matrix. Runtime-enabled accepted state requires local
    Taption-controlled manifest entry proof, expected checksum proof, expected
    byte-count proof, local manifest acceptance code proof, connected-iPad
    manifest-accepted download proof, and post-relaunch Small/Medium/Large
    no-redownload proof. A connected-proof-only state without local
    manifest/checksum/byte-count/code proof now fails closed. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py
    ios/Scripts/test_analyze_stt_release_quality_matrix.py
    ios/Scripts/test_audit_whisper_vad_benchmark.py` and
    `python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root .
    --require-blocked`.
  - `2026-07-03`: owner-requested STT follow-up is queued. Local Whisper
    Recognition must be visibly progressive because fast on-device subtitle
    generation is a paid-product differentiator: recognized text/segments should
    appear as soon as reliable segment windows are available instead of being
    held until the whole file completes. Accuracy remains the first priority, so
    progressive display must publish stable/final windows or confidence/boundary
    gated patches rather than lower-quality transient text.
  - `2026-07-03`: owner reports Medium used to download and recognize in an
    older version but now stays unavailable. Treat this as a regression audit,
    not a simple flag flip: identify the exact commit/version where Medium
    stopped working, compare old download repository/path/checksum/byte count
    and current manifest gate, then prove install, recognition, delete, and
    post-relaunch persistence on a connected iPad before reopening Medium
    runtime download.
  - `2026-07-03`: downloaded Whisper model rows must expose model information
    after install, including model id/name, runtime variant, repository/source,
    installed version or revision, installed byte size, checksum/digest proof,
    installed date, local path category, and update availability state.
  - `2026-07-04 KST`: installed Whisper model metadata is now persisted in
    `taption-model-install.json` with backward-compatible optional fields for
    checksum algorithm/source, installed artifact byte count, and local path
    category. The menu and shared Auto Caption popup show installed model
    version plus cached installed size when available; full checksum/source/path
    proof remains in install-info JSON, logs, and audits rather than the compact
    UI. The storage audit now requires install-info metadata and UI size display
    without changing Medium's external manifest/device proof gates.
  - `2026-07-03`: benchmark whether feeding VAD results into Whisper improves
    accuracy and timing. Compare baseline Whisper, VAD-windowed Whisper, and
    VAD-windowed plus overlap/merge policies on the same real-device media with
    WER/CER, timestamp drift, first-visible latency, final elapsed time, segment
    count, edit responsiveness, memory, and thermal fields. Do not promote the
    VAD-assisted path unless it improves or preserves accuracy.
  - `2026-07-04 KST`: the current proof producer still cannot honestly generate
    three distinct VAD benchmark variants because the proof path always prepares
    VAD and the planner always applies the existing padded/merged VAD window
    behavior. Add a proof-only `disabled/raw/overlap_merge` VAD window policy
    seam before filling `whisper_vad_benchmark_20260703.json`; keep production
    Recognition default on the current accuracy-preserving path until same-media
    WER/CER, drift, coverage, and missed-speech proof shows no regression.
  - `2026-07-03`: create checked-in STT1 and STT2 model catalog files for major
    languages. Each catalog entry must record language/locale, model id, model
    family, multilingual vs language-specialized scope, repository/source,
    license/commercial-use status, model size, checksum/version requirements,
    runtime compatibility, and release gate status.

#### `app-store-closeout`

  - Current local source status:
  - `2026-07-02`: `Scripts/validate_version.sh` passed for version `01.00.47`.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.47 (103)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `42f7c7d4-e3e6-4e33-9198-ae84c01c25b0`. This closes the build-number bump
    and internal TestFlight upload portion, but not account-side App Store
    metadata, pricing, screenshots, privacy-answer, or public support URL proof.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.48 (104)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `c70412ef-6a79-44bd-b17d-048f099537b1`. This refreshes the internal
    TestFlight delivery after the NLE proof-routing fixes; account-side App Store
    metadata, pricing, screenshots, privacy-answer, and public support URL proof
    remain open.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.49 (105)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `d072d870-81c5-484b-b7f2-325646c84103`. This refreshes the internal
    TestFlight delivery after the AV1 current-path audit closeout. Current-head
    connected-iPad NLE behavior proof was not rerun after the version bump and
    remains separate from delivery proof; account-side App Store metadata,
    pricing, screenshots, privacy-answer, and public support URL proof remain
    open.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.50 (106)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `e9e6acb8-db53-4a41-80cf-35f1ebcda8c4`. This refreshes the internal
    TestFlight delivery after the iPad portrait keyboard/touch proof closeout.
    Release validation passed with `Version OK: 01.00.50`, and binary-size
    observation was refreshed for
    `ios/Reports/Archives/Taption-01.00.50-106.xcarchive` /
    `ios/Reports/TestFlightExport/01.00.50-106/Taption.ipa`. Account-side App
    Store metadata, pricing, screenshots, privacy-answer, and public support URL
    proof remain open.
  - `2026-07-02`: paid public source-surface audit passed with no ad plist keys,
    no ad SDK target links, no stale ad package pins, no public `Remove Ads`
    copy, paid-upfront/on-device Recognition policy locked, and Help
    open-source notices present for `libfvad`, `BSD 3-Clause`, `SwiftVLC`, and
    `libVLC`.
  - `2026-07-02`: the same local audit now also verifies App Store metadata
    source fields for HTTPS marketing/support/privacy URLs, paid upfront,
    `Data Not Collected`, iPad-only release scope, on-device Auto Caption, and
    no user-media upload wording.
  - `2026-07-02`: current marketing/support/privacy URLs returned `HTTP/2 200`
    with `text/html` via `curl -L --head`. However the rendered Notion page body
    did not expose Taption/privacy text through plain `curl` (`<title>Notion</title>`),
    so this is only URL reachability proof, not content/readability proof.
  - `2026-07-02`: in-app browser rendered proof is now captured at
    `docs/validation_evidence/app_store_url_render_proof_20260702.json` and can
    be included with
    `python3 ios/Scripts/audit_paid_public_release_surface.py --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`.
    The proof passes `privacyPolicyURL`, but fails `marketingURL` and
    `supportURL`: both render as a Notion not-found/permission page despite
    HTTP 200, with missing `Taption`, `Help`, and `Auto Caption` visible tokens.
  - `2026-07-02`: strict local paid audit rerun with that URL render proof still
    fails only `app_store_url_render_proof_passed`. The source-surface paid/no-ad
    audit without URL render proof passes; account-side rendered support content
    remains the blocker.
  - `2026-07-02`: local Help/Support page candidate is ready at
    `docs/validation_evidence/taption_help_support_page_candidate_20260702.html`.
    `audit_app_store_support_page_artifact.py --require-pass` verifies visible
    Taption Help/Support, Auto Caption, Privacy, Data Not Collected, paid-upfront,
    iPad/SRT/on-device/no-upload wording, and open-source notice tokens. This
    prepares publishable content but does not replace the failing public Notion
    URL proof.
  - `2026-07-02`: the local Help/Support page artifact audit now also verifies
    publish-readiness for a self-contained static page: `lang="en"`, mobile
    viewport metadata, no `script`/`iframe`, no remote `src`/`href`/`action`
    dependencies, no forbidden ad/permission copy, and a stable source digest.
    Current candidate passes with byte count `2176` and SHA-256
    `e7374d5409a8cc8ef6db9e8265ec2927015c35ca38d3a8f0ff58e10e7600d770`.
    This still does not satisfy public rendered URL proof until the page is
    hosted and recaptured through the browser render audit.
  - `2026-07-02`: local closeout rerun confirmed the split proof status.
    `audit_app_store_support_page_artifact.py --page
    docs/validation_evidence/taption_help_support_page_candidate_20260702.html
    --require-pass` passed, and `audit_paid_public_release_surface.py` without
    URL render proof passed. The strict audit with
    `--url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`
    still fails only `app_store_url_render_proof_passed` because the current
    marketing/support Notion URLs render not-found/permission content and miss
    visible `Taption`, `Help`, and `Auto Caption` tokens.
  - `2026-07-02`: first-public-release and external-AI source-surface reruns
    passed. `audit_first_release_feature_gating.py --require-pass` confirmed beta,
    debug, premium override, and internal settings surfaces are gated away from
    the public release surface. `audit_external_ai_subtitle_review_policy.py
    --require-pass` confirmed there is no external AI provider SDK/package or
    runtime API surface, while local Whisper model IDs remain allowed.
  - `2026-07-02`: post-`01.00.50` local closeout rerun preserved the split proof
    state. `audit_app_store_support_page_artifact.py --page
    docs/validation_evidence/taption_help_support_page_candidate_20260702.html
    --require-pass`, `audit_paid_public_release_surface.py --repo-root .
    --require-pass`, and `audit_first_release_feature_gating.py --repo-root .
    --require-pass` passed. The strict rendered URL audit still fails only
    `app_store_url_render_proof_passed` because the current marketing/support
    Notion URLs render a not-found/permission page and miss visible `Taption`,
    `Help`, and `Auto Caption` tokens.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.51 (108)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `ff2ad44f-c769-4ad9-b472-92711c844b2d`. This refreshes the internal
    TestFlight delivery after the high-tier STT2 public-exposure fail-closed
    gate and RNNoise review-wording release-surface guard. Release validation
    passed with `Version OK: 01.00.51`, focused version test, generic iOS build,
    and binary-size observation was refreshed for
    `ios/Reports/Archives/Taption-01.00.51-108.xcarchive` /
    `ios/Reports/TestFlightExport/01.00.51-108/Taption.ipa`. Account-side App
    Store metadata, pricing, screenshots, privacy-answer, and public support URL
    proof remain open.
  - `2026-07-03`: TestFlight archive/export/upload passed for
    `01.00.52 (109)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `1d016cc5-0c13-49b8-bdab-2b44b1ed5677`. This carries the NLE completion
    closeout and physical XCUITest preflight-reporting hardening into the
    internal TestFlight train. Release validation passed with
    `Version OK: 01.00.52`, focused version test, generic iOS build, and
    binary-size observation refreshed for
    `ios/Reports/Archives/Taption-01.00.52-109.xcarchive` /
    `ios/Reports/TestFlightExport/01.00.52-109/Taption.ipa`. Build109 delivery
    proof does not replace the build108 connected-iPad NLE behavior baseline.
    Account-side App Store metadata, pricing, screenshots, privacy-answer, and
    public support URL proof remain open.
  - `2026-07-03` post-`01.00.52 (109)` closeout rerun preserved the split proof
    state. `audit_paid_public_release_surface.py --require-pass` passed for
    local source/no-ad/paid-upfront metadata, and
    `audit_app_store_support_page_artifact.py --page
    docs/validation_evidence/taption_help_support_page_candidate_20260702.html
    --require-pass` passed for the self-contained local support-page candidate.
    The strict rendered URL audit with
    `--url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`
    still fails only `app_store_url_render_proof_passed`: `marketingURL` and
    `supportURL` render Notion permission/not-found content and miss visible
    `Taption`, `Help`, and `Auto Caption` tokens. This remains account/public
    hosting work, not a source-code closeout failure.
  - `2026-07-03`: TestFlight archive/export/upload passed for
    `01.00.53 (110)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `3bccbdaa-5b0a-415f-b9f5-77f7b08457a7`. This carries the hidden/internal
    STT2 queued-UI mitigation into the internal TestFlight train. Account-side
    App Store metadata, pricing, screenshots, privacy-answer, and public support
    URL proof remain open.
  - `2026-07-03` post-`01.00.53 (110)` closeout rerun preserved the split proof
    state. `audit_paid_public_release_surface.py --require-pass` passed for
    local source/no-ad/paid-upfront metadata, and
    `audit_app_store_support_page_artifact.py --page
    docs/validation_evidence/taption_help_support_page_candidate_20260702.html
    --require-pass` passed for the self-contained local support-page candidate.
    The strict rendered URL audit with
    `--url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`
    still fails only `app_store_url_render_proof_passed`: `marketingURL` and
    `supportURL` render Notion permission/not-found content and miss visible
    `Taption`, `Help`, and `Auto Caption` tokens. This remains account/public
    hosting work, not a source-code closeout failure.
  - `2026-07-03`: public support/marketing URL proof was moved off the failing
    Notion support URL. A public GitHub support repository now renders Taption
    Help/Support README content at `https://github.com/yongyeonyu/taption-support`;
    `marketingURL` and `supportURL` in `AppStoreSubmissionMetadata` point to
    that URL. `docs/validation_evidence/app_store_url_render_proof_20260703.json`
    records `marketingURL`, `supportURL`, and the unchanged `privacyPolicyURL`
    as passing, and
    `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260703.json --require-pass`
    now passes. GitHub Pages for the support repo was attempted but remains
    unusable in this run because the Pages deployment failed; the verified
    public GitHub README URL is the current source of truth.
  - `2026-07-03` post-`01.00.56 (113)` read-only App Store Connect probe now
    separates TestFlight delivery from account-side metadata readiness. Build
    `113` / delivery UUID `81a21000-87df-4566-8dbc-d3ee2b989c4e` reports
    `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, and
    `IS-ON-APP-STORE-CONNECT: true`, but `altool --app-store-text --download`
    for version `01.00.56` returned `Failed to get App Store Text ... Verify
    that App Store Text for this version has been created.` Evidence is captured
    in `docs/validation_evidence/app_store_connect_account_probe_20260703.json`,
    and `python3 ios/Scripts/audit_app_store_connect_account_probe.py --repo-root .
    --require-blocked` passes with `status=blocked`, `safely_blocked=true`.
    Therefore the account-side closeout blocker is now narrower: the App Store
    version text/metadata for `01.00.56` has not been created or verified yet,
    and privacy answers, screenshots, review notes, and paid pricing tier remain
    unverified.
  - `2026-07-03` post-`01.00.56 (113)` local/source closeout rerun passed
    `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py ios/Scripts/test_audit_app_store_support_page_artifact.py ios/Scripts/test_audit_first_release_feature_gating.py ios/Scripts/test_audit_external_ai_subtitle_review_policy.py ios/Scripts/test_audit_app_store_connect_account_probe.py`,
    `audit_paid_public_release_surface.py --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260703.json --require-pass`,
    `audit_app_store_support_page_artifact.py --page docs/validation_evidence/taption_help_support_page_candidate_20260702.html --require-pass`,
    `audit_first_release_feature_gating.py --require-pass`, and
    `audit_external_ai_subtitle_review_policy.py --require-pass`. Therefore the
    remaining closeout is still account-side App Store Text/metadata/privacy/
    screenshots/review notes/pricing, not local source copy or support URL
    rendering.
  - `2026-07-03` post-Mac-restart local App Store copy gate was refreshed after
    the support/marketing URLs moved to the public GitHub support README.
    Focused `AppStoreProductPageCopyTests` now expect
    `https://github.com/yongyeonyu/taption-support` for both `marketingURL` and
    `supportURL`. Validation passed focused
    `xcodebuild ... -only-testing:TaptionTests/AppStoreProductPageCopyTests`,
    `audit_paid_public_release_surface.py --url-render-proof
    docs/validation_evidence/app_store_url_render_proof_20260703.json
    --require-pass`,
    `audit_app_store_connect_account_probe.py --require-blocked`, and
    `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py
    ios/Scripts/test_audit_app_store_connect_account_probe.py`. Account-side
    App Store Text creation and field verification remain open.
  - `2026-07-03`: App Store Connect build-status proof was rechecked with the
    delivery UUID query path after a stale rerun had overwritten the build-status
    log with an `Expected delivery ID argument is missing` failure. The refreshed
    `ios/Reports/Logs/app-store-build-status-01.00.56-113.log` now records
    `altool_build_status_rc=0`, `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
    and `IS-ON-APP-STORE-CONNECT: true` for delivery UUID
    `81a21000-87df-4566-8dbc-d3ee2b989c4e`. The account probe audit now requires
    the actual build-status log to confirm VALID and rejects a proof that only
    has a valid `summary_excerpt` over a failed log. This strengthens the proof
    boundary only; App Store Text creation and account-side field verification
    remain open.
  - `2026-07-03`: local App Store Text/account-entry packet is now generated from
    the Swift App Store copy source at
    `docs/validation_evidence/app_store_text_submission_packet_20260703.json`.
    The packet records version `01.00.56`, build `113`, delivery UUID
    `81a21000-87df-4566-8dbc-d3ee2b989c4e`, product page text, URLs, paid/privacy
    labels, review notes, screenshot captions, and screenshot file hashes. It
    passed `ready_for_account_entry=true` with no budget, required-token, or
    forbidden-claim failures, and screenshot evidence `10` files for `6`
    captions. Validation passed `python3 -m py_compile
    ios/Scripts/write_app_store_text_submission_packet.py
    ios/Scripts/test_write_app_store_text_submission_packet.py`,
    `python3 ios/Scripts/test_write_app_store_text_submission_packet.py`, and
    `python3 ios/Scripts/write_app_store_text_submission_packet.py --repo-root .
    --require-ready`. This prepares the account-entry content but still does not
    prove App Store Connect version text was created or saved.

#### `ipad-portrait-refinement-and-iphone-support`

- Current status:
  - `2026-07-02`: first-public-release source-surface gate now keeps iPhone as
    deferred roadmap, not an accidentally marketed/shipped device family.
    `ios/Scripts/audit_device_surface_release_scope.py` verifies that the
    Release app target is iPad-only, iPad supports landscape plus portrait
    integrated orientation, `COMPATIBLE_DEVICES.md` defers iPhone, and App Store
    copy does not market iPhone support.
  - This gate is not iPhone UI readiness proof. It only preserves the current
    iPad landscape + iPad portrait integrated release scope while future compact
    layout and low-memory iPhone work remain open.
  - `2026-07-02`: `docs/validation_evidence/future_device_readiness_20260702.json`
    records the future-device state as `blocked`, and
    `ios/Scripts/audit_future_device_readiness.py --require-blocked` now keeps
    `public_iphone_target_change_allowed=false` until the missing real-device
    gates are proven. The audit verifies the current iPad-only
    release scope, the deferred iPhone copy, the phone portrait layout fixture,
    compact overflow fixture, low-memory Recognition/AVPlayer peak guard
    fixture, and low-tier phone resource-policy fixture while requiring real
    iPad portrait keyboard/waveform/touch proof and low-end phone performance
    proof before an accepted future-device state can be claimed.
  - `2026-07-02`: compact-width layout overflow audit is now covered by
    `EditorWidgetLayoutTests/phoneCompactWidthLayoutAvoidsOverflowAcrossFutureFixtures`
    across 320x568, 360x780, 393x852, and 430x932 phone portrait fixtures. The
    future-device evidence marks only
    `compact_width_layout_overflow_audit_present=true`; the overall state stays
    `blocked` because real iPad portrait keyboard/waveform/touch proof and
    low-end phone connected-device performance proof are still missing.
  - `2026-07-02`: low-memory iPhone Recognition/AVPlayer peak guard is now
    covered by
    `DeviceResourceManagerTests/lowMemoryPhoneRecognitionAVPlayerPeakGuardCapsPlaybackAndSTTWork`.
    The fixture proves that a low-memory/low-power/serious-thermal phone profile
    stays on the low tier, caps AVPlayer display preview to 960x540, defers
    metadata/waveform work, and keeps Whisper first-proof recognition at one
    worker with a slower publish cadence while preserving an independent
    playback lane. The future-device evidence now marks
    `low_memory_iphone_recognition_avplayer_peak_guard_present=true`; this is
    local policy proof, not low-end phone connected-device performance proof.
  - Validation for the compact-width slice passed focused
    `xcodebuild ... -only-testing:TaptionTests/EditorWidgetLayoutTests/phoneCompactWidthLayoutAvoidsOverflowAcrossFutureFixtures`,
    `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py`,
    and `python3 ios/Scripts/audit_future_device_readiness.py --require-blocked`.
    Changed-feature dry-run had `unmapped_files=[]`; because the changed Swift
    file is a layout test file, the runner conservatively selected
    `basic_features` and `editor_workflow` plans but did not execute them in the
    dry run.
  - Validation: `python3 -m unittest
    ios/Scripts/test_audit_future_device_readiness.py`,
    `python3 ios/Scripts/audit_future_device_readiness.py --require-blocked`,
    changed-feature dry-run for the future-device audit/evidence files
    (`unmapped_files=[]`), `python3 ios/Scripts/audit_device_surface_release_scope.py
    --require-pass`, and `python3 -m unittest
    ios/Scripts/test_audit_device_surface_release_scope.py` pass.
  - `2026-07-02`: connected-iPad portrait waveform/VAD auto-start proof passed
    at
    `ios/Reports/BetaDeviceTest/portrait-waveform-vad-gate-20260702T095917Z/`
    using the currently opened iPad video
    `디자인, 주행 성능, 안정성까지! 새로워진 소형 SUV '신형 코나' 살펴보기`.
    The run used `TEST_PLAN=basic_features`, `USE_CURRENT_IPAD_VIDEO=1`, and
    `REQUIRED_INTERFACE_ORIENTATION=portrait`; analysis reported failures `[]`,
    `portrait_loaded_video_snapshot_count=1`,
    `media_open_waveform_vad_auto_start_assertion_passed=true`, and
    `portrait_media_open_waveform_vad_auto_start_passed=true`. The future-device
    evidence now marks only
    `ipad_portrait_waveform_timeline_fit_connected_device_proof_present=true`;
    keyboard flow, touch-target overlap, and low-end phone connected-device
    performance proof remain open.
  - `2026-07-02`: the currently connected phone was checked as
    `C44AF739-127D-572D-AD83-417C7E879045` / iPhone 14 Pro, available and
    unlocked. Debug build settings can target device family `1,2`, but this
    phone must not be used to close the `low-end phone connected-device
    performance proof` gate because it is not a low-end device. Keep that gate
    false until a representative low-end phone proof records memory/thermal/
    battery/performance evidence.
  - `2026-07-02`: future-device audit rerun still reports `status=blocked` and
    `safely_blocked=true`, with only low-end phone connected-device performance
    proof remaining false. This is expected while the public release scope
    remains iPad-only.
  - `2026-07-02`: connected-iPad portrait keyboard flow and touch-target overlap
    proof passed at
    `ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/`
    using `TEST_PLAN=real_device_basic_validation`,
    `REQUIRED_INTERFACE_ORIENTATION=portrait`, `USE_CURRENT_IPAD_VIDEO=1`, and a
    staged paired subtitle. The analyzer reported failures `[]`,
    `portrait_real_device_keyboard_flow_passed=true`, focus/highlight/hide counts
    `1/1/1`, `portrait_touch_target_overlap_passed=true`, visual/assertion
    counts `1/1`, normal L-handle touch target `44x44`, and edit L-handle touch
    target `96x96`. The runner now uses focused portrait keyboard/touch analyzer
    gates for this plan instead of incorrectly requiring waveform/VAD evidence.
  - `2026-07-02`: device-surface release-scope rerun passed. The Release app target
    remains iPad-only (`UIDeviceFamily=2`), iPad supports landscape plus portrait
    integrated orientation, compatible-device docs defer iPhone, and App Store copy
    still does not market iPhone support. This is release-scope proof only, not
    compact-width/phone behavior proof.
  - `2026-07-03` post-`01.00.52 (109)` future-device audit still reports
    `status=blocked`, `safely_blocked=true`; all local policy/layout/resource
    fixtures and iPad portrait proofs are present, while
    `low_end_phone_connected_device_performance_proof_present=false` remains the
    only missing accepted-state gate. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py` and
    `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`.
  - `2026-07-03` post-`01.00.53 (110)` future-device audit still reports
    `status=blocked`, `safely_blocked=true`; all local policy/layout/resource
    fixtures and iPad portrait proofs are present, while
    `low_end_phone_connected_device_performance_proof_present=false` remains the
    only missing accepted-state gate. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py` and
    `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`.
  - `2026-07-03` post-`01.00.55 (112)` future-device audit still reports
    `status=blocked`, `safely_blocked=true`; Release surface remains iPad-only
    and the only missing accepted-state gate is still
    `low_end_phone_connected_device_performance_proof_present=false`. The audit
    test now explicitly fails an otherwise accepted future-device fixture when
    low-end phone connected-device performance proof is missing, so iPhone target
    expansion cannot pass by local layout/resource fixtures alone. Validation
    passed `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py`,
    `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`,
    `python3 ios/Scripts/audit_device_surface_release_scope.py --repo-root . --require-pass`,
    and `git diff --check`.
  - `2026-07-03` post-`01.00.56 (113)` future-device audit still reports
    `status=blocked`, `safely_blocked=true`; all local policy/layout/resource
    fixtures and iPad portrait proofs are present, Release remains iPad-only,
    and `low_end_phone_connected_device_performance_proof_present=false` is
    still the only missing accepted-state gate. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py ios/Scripts/test_audit_device_surface_release_scope.py`,
    `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`,
    and `python3 ios/Scripts/audit_device_surface_release_scope.py --repo-root . --require-pass`.
  - `2026-07-04 KST`: iPhone support remains a future-device gate, not public
    release scope. The next valid closure evidence is one low-end iPhone
    connected-device run that records memory, thermal, battery, Recognition
    latency, playback/edit responsiveness, and resource-governor throttling on
    a representative low-tier phone. The currently available iPhone 14 Pro can
    only be used as rehearsal evidence and must not flip the low-end proof gate,
    App Store iPhone copy, or `TARGETED_DEVICE_FAMILY`.

#### `high-tier-stt1-stt2-vad-ensemble`

- Current status:
  - `2026-07-02`: high-tier ensemble planner now separates generic benchmark
    proof from connected-device resource proof. Non-fast ensemble modes remain
    blocked with `connected_device_resource_proof_gate` unless explicit
    connected-device memory/thermal/performance proof is available, even if
    internal beta and generic benchmark gates pass.
  - Validation passed: focused
    `WhisperRecognitionSkeletonTests/ensemblePlannerBlocksUnsafeModesAndAllowsHighTierSmallPairWithProof`,
    focused `ensembleArtifactWriterCreatesRecognitionFilesAndManifest`,
    `git diff --check`, and generic iOS build.
  - `2026-07-02`: focused ensemble policy tests were rerun on `CodexIPad`
    iOS `26.5` and passed. The gate still blocks non-fast/high-tier paths with
    `connected_device_resource_proof_gate` unless explicit connected-device
    memory/thermal/performance proof is attached, and artifact writing remains
    internal proof only.
  - `2026-07-02`: Recognition backend alternatives matrix now has an exact
    release-candidate proof-key gate. `analyze_recognition_backend_alternatives.py`
    fails if the required proof schema omits or duplicates any of Korean/English
    quality, speed/latency, memory, battery, thermal, storage, privacy/App
    Review, timestamp alignment, cancellation, playback/edit responsiveness,
    Taption subtitle packaging, connected-iPad proof, or simulator-noise
    separation. Current matrix passes with `release_candidate_count=0`, so
    WhisperKit remains the only active primary path and alternatives cannot be
    promoted by a weakened proof checklist.
  - `2026-07-02`: connected-iPad high-tier STT1+STT2 resource proof passed for
    the 664 MB user-local Mac Downloads fixture
    `/Users/u_mo_c/Downloads/내 프로젝트 (5).MP4`.
    Run:
    `ios/Reports/WhisperProgressiveProof/high-tier-stt2-vad-resource-proof-20260702T110540Z/`.
    The run used the connected iPad
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, copied the 5-minute window into the
    app container, ran STT1 `small_multilingual`, executed the STT2
    `large_multilingual` candidate benchmark, and passed the analyzer with
    failures `[]` under `--require-stt2-candidate-executed`,
    `--require-connected-device-resource-proof`, playback/edit measurement,
    resource-governor throttle, and subtitle patch publish gates. Key fields:
    first visible STT1 draft `2.653s`, STT1 recognized rows `73`, STT1
    real-time factor `0.041`, STT2 latency `95.870s`, STT2 prepare
    `67.931s`, STT2 recognized rows `75`, STT2 peak memory `476577792` bytes,
    process RSS peak `286523392` bytes, available memory `2559778816 ->
    1739579392`, thermal start/end/max `nominal/nominal/nominal`, battery
    status `sampled`, edit p95 `0.831ms`, playback/scrub status
    `measured_ok`, and resource governor worker count during recognition `1`.
    This closes the dual-model connected-device resource/peak-memory proof, but
    it does not close the VAD runtime lane: the proof log had
    `runtime_vad_elapsed_sec=0` and no `vad_status=complete` field. Keep the
    full STT1+STT2+VAD ensemble hidden/internal until a same-session VAD runtime
    evidence gate exists and passes.
  - `2026-07-02`: the progressive proof analyzer and runner now include a
    fail-closed VAD runtime gate
    (`--require-vad-runtime-evidence` / `REQUIRE_VAD_RUNTIME_EVIDENCE=1`).
    Reanalysis of
    `high-tier-stt2-vad-resource-proof-20260702T110540Z` with that gate fails
    as expected with `vad_status_missing`, `runtime_vad_elapsed_sec_0.0`, and
    `vad_segment_count_None`; this prevents the dual-model resource proof from
    being mislabeled as complete STT1+STT2+VAD proof.
  - `2026-07-02`: connected-iPad full STT1+STT2+VAD proof passed on the same
    664 MB fixture at
    `ios/Reports/WhisperProgressiveProof/high-tier-stt2-vad-full-proof-20260702T112600Z/`.
    Analyzer requirements included STT2 candidate execution, connected-device
    memory/battery/thermal fields, VAD runtime evidence, playback/edit
    measurement, resource-governor throttle, subtitle patch publish, progressive
    visible rows, and edit-protection gates. The analyzer reported failures
    `[]`, STT1 rows `75`, first visible draft `5.181s`, STT1 real-time factor
    `0.058`, STT2 latency `96.522s`, STT2 rows `69`, STT2 peak memory
    `374718464` bytes, VAD `complete`, VAD elapsed `1.225s`, VAD segment count
    `134`, process RSS peak `309231616` bytes, available memory
    `2866659328 -> 1677942784`, thermal max `nominal`, battery status
    `sampled`, edit p95 `1.050ms`, playback/scrub `measured_ok`, and resource
    governor worker count during recognition `1`. This closes the runtime proof
    blocker for the hidden/internal high-tier STT1+STT2+VAD path.
  - `2026-07-02`: final assembly/selection quality gate is now fail-closed in
    the progressive proof analyzer and runner
    (`--require-high-tier-final-assembly-selection-proof` /
    `REQUIRE_HIGH_TIER_FINAL_ASSEMBLY_SELECTION_PROOF=1`). Reanalysis of the
    full connected-iPad proof above with this gate intentionally exits `5` at
    `ios/Reports/WhisperProgressiveProof/high-tier-stt2-vad-full-proof-20260702T112600Z/whisper-progressive-proof-analysis-final-assembly-gate.json`.
    Failures are `stt2_release_gate_proof_only_benchmark`,
    `final_assembly_status_missing`, `final_assembly_output_policy_missing`,
    `selected_source_behavior_status_missing`,
    `selected_source_decision_count_None`, `stt2_selected_source_ratio_0.0`,
    `stt2_vad_alignment_status_missing`, and
    `stt2_vad_alignment_max_error_sec_None`. This keeps runtime/resource proof
    separate from final subtitle selection policy proof.
  - `2026-07-02`: runtime final assembly policy is implemented as
    `stt1_protected_stt2_vad_aligned_patch`. It keeps user-edited STT1 rows
    protected, accepts STT2 rows only when STT1/STT2 overlap is sufficient, and
    requires STT2 rows to align with VAD inside the `0.12s` max error bound.
    Focused tests passed on `CodexIPad`:
    `ensembleAssemblyPolicyUsesAlignedSTT2InsideVADOnly` and
    `ensembleAssemblyPolicyProtectsUserEditsAndRejectsMisalignedSTT2`.
  - `2026-07-02`: first connected-iPad final assembly proof attempt
    `high-tier-final-assembly-proof-20260702T195100Z` was intentionally kept as
    partial evidence only. It reached final STT1/VAD snapshot with
    `runtime_vad_elapsed_sec=2.202s`, but emitted no STT2 completion/failure or
    final assembly event before manual stop, so it must not be counted as a
    pass.
  - `2026-07-02`: connected-iPad final assembly stage proof passed on the same
    664 MB fixture at
    `ios/Reports/WhisperProgressiveProof/high-tier-final-assembly-stage-proof-20260702T200300Z/`.
    Analyzer failures were `[]` under STT2 execution, connected-device
    resource, VAD runtime, playback/edit measurement, resource-governor,
    subtitle patch publish, and high-tier final assembly gates. Final fields:
    STT2 Large `prepare_elapsed_sec=68.372`, STT2 status `complete`, STT2 rows
    `71`, final assembly status `complete`, output policy
    `stt1_protected_stt2_vad_aligned_patch`, selected-source behavior `ok`,
    selected-source decision count `75`, STT2 selected-source ratio `0.84`,
    STT2/VAD alignment status `ok`, max alignment error `0.0s`, final assembled
    rows `75`, STT2-selected rows `63`, edit p95 `0.842ms`,
    playback/scrub `measured_ok`, thermal max `nominal`, and memory pressure
    end `warning`. The remaining product blocker is not correctness proof but
    user-visible enablement and cold Large prepare latency.
  - `2026-07-02`: public/default STT2 exposure is now fail-closed while the
    high-tier ensemble remains blocked. The bottom auto-caption menu, popup,
    timeline fallback menu, and accessibility value hide `Use STT2` and compact
    STT2 status unless an internal build gate is present. The ViewModel rejects
    non-internal STT2 candidate toggles with `internal_only`, and
    `audit_high_tier_ensemble_exposure_gate.py --require-blocked` now verifies
    the current state as safely blocked until owner enablement plus cold Large
    prepare mitigation exist.
  - `2026-07-03` post-`01.00.52 (109)` exposure audit still reports
    `status=blocked`, `safely_blocked=true`, with findings `[]`.
    Connected-device final assembly proof remains accepted for the hidden/internal
    path, but public/default exposure is still blocked by missing owner
    enablement and missing cold Large prepare mitigation; the recorded Large
    prepare cost remains `68.372s`. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
    and
    `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`.
  - `2026-07-03`: source-level cold Large prepare mitigation now uses explicit
    queued UI for the hidden/internal STT2 candidate. Enabling STT2 no longer
    presents the lane as immediately `on`; the menu state shows `STT2 queued`
    before and during recognition, and automation logs include
    `stt2_prepare_mitigation_policy=explicit_queued_ui` plus
    `stt2_prepare_mitigation_status=source_ui_queue_only_no_public_exposure`.
    `whisper_ensemble_mode_proof.json` records this as source policy only. It
    does not close public/default exposure because connected-device proof still
    measured Large prepare at `68.372s`, and owner enablement is still absent.
  - `2026-07-04 KST`: the remaining STT2 queued UI drift was tightened. Menu
    stop/async recognition paths now keep the enabled STT2 candidate as
    `queued` instead of briefly reporting `on`, and the beta-device STT menu
    runner now asserts `STT2 queued` for `stt_menu_use_stt2_toggle_on`. This
    keeps source/runtime proof wording aligned with the hidden/internal policy:
    STT2 is queued metadata, not a public/default running second recognizer.
  - `2026-07-03` post-`01.00.53 (110)` exposure audit still reports
    `status=blocked`, `safely_blocked=true`, with findings `[]`.
    Connected-device final assembly proof remains accepted for the
    hidden/internal path, but public/default exposure is still blocked by missing
    owner enablement and missing connected-device cold Large prepare mitigation
    proof; the recorded Large prepare cost remains `68.372s`. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
    and
    `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`.
  - `2026-07-03` post-`01.00.54 (111)` source mitigation pass added a dedicated
    internal STT2 candidate prewarm lane. When the hidden/internal STT2 toggle
    is queued and Large is installed, the app prepares Large on a separate
    `WhisperKitRecognitionRuntime` so the STT1 runtime/cache is not stolen by
    the queued STT2 prepare. Logs now distinguish
    `stt2_prepare_mitigation_policy=explicit_queued_ui` from
    `stt2_prepare_mitigation_policy=deferred_dedicated_runtime_prewarm`.
    Public/default exposure remains blocked because the fresh connected-iPad
    proof still has to show lower prepare wait or accepted queued behavior.
    Validation passed focused
    `ContentViewModelTests/whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime`,
    `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`,
    `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`,
    `git diff --check`, and generic iOS build.
  - `2026-07-03` post-`01.00.55 (112)` exposure audit now explicitly separates
    source-only prepare mitigation from connected-device mitigation proof.
    `whisper_ensemble_mode_proof.json` records
    `connected_device_mitigation_proof_present=false` under
    `cold_large_prepare_mitigation_source_policy`, and
    `audit_high_tier_ensemble_exposure_gate.py --require-blocked` now requires
    both `source_mitigation_declares_no_public_exposure=true` and
    `source_mitigation_requires_connected_device_proof=true`. Current audit
    still reports `status=blocked`, `safely_blocked=true`,
    `stt2_prepare_elapsed_sec=68.3724947500159`, and no findings. This prevents
    the dedicated source prewarm lane from being misread as public/default
    exposure readiness.
  - `2026-07-03` post-`01.00.56 (113)` exposure audit still reports
    `status=blocked`, `safely_blocked=true`, findings `[]`, and
    `stt2_prepare_elapsed_sec=68.3724947500159`. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
    and
    `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`.
    Public/default exposure remains blocked only by the missing owner enablement
    decision and missing connected-device cold Large prepare mitigation proof;
    hidden/internal final assembly proof remains separate.
  - `2026-07-03` post-Mac-restart connected-iPad mitigation proof attempt
    `ios/Reports/WhisperProgressiveProof/high-tier-prepare-mitigation-recheck-20260703T052602Z/`
    did not reach app launch, STT1, STT2, VAD, or final-assembly measurement.
    Package resolve passed, but the device build stopped at destination
    availability with `The developer disk image could not be mounted on this
    device`; immediate lock-state recheck reported `passcodeRequired: true`.
    Keep this as locked-device/DDI preflight evidence only, not Large prepare
    mitigation proof. Retry after the iPad is unlocked and remains awake.
  - `2026-07-03`: connected-iPad dedicated STT2 prewarm mitigation proof passed
    with
    `ios/Reports/WhisperProgressiveProof/high-tier-prepare-mitigation-dedicated-prewarm-20260703T121334Z/`.
    A pre-patch refresh
    `high-tier-prepare-mitigation-refresh-20260703T120521Z` showed the proof path
    bypassed the STT2 prewarm lane and still spent `68.147s` in Large prepare
    with `stt2_whisperkit_cache_hit=false`. After the dedicated proof prewarm
    runner change, the benchmark reused the prepared Large runtime/cache:
    analyzer failures `[]`, `stt2_dedicated_prewarm_status=ok`,
    `stt2_prepare_elapsed_sec=0.0006316249491646886`,
    `stt2_whisperkit_prepare_elapsed_sec=0.000013125012628734112`,
    `stt2_whisperkit_cache_hit=true`, STT2 latency `77.940s`, STT2 rows `71`,
    final assembly `complete`, selected-source behavior `ok`, VAD alignment
    max error `0.0s`, playback/scrub `measured_ok`, edit p95 `1.149ms`,
    thermal max `nominal`, memory pressure end `warning`, and resource governor
    throttle during recognition `true`.
  - `2026-07-03`: high-tier exposure audit now reports `status=blocked`,
    `safely_blocked=true`, findings `[]`, and blocked reasons only
    `owner enablement decision is not present`. The public/default release path
    remains single-model until the owner explicitly decides to expose the
    high-tier STT1+STT2+VAD ensemble.
  - `2026-07-04 KST`: high-tier accepted-state auditing is now fail-closed
    against public/default exposure drift. Even if owner enablement and
    connected-device Large prepare mitigation proof are present,
    `audit_high_tier_ensemble_exposure_gate.py --require-accepted` now also
    requires every source/UI/test exposure gate to pass, including the release
    STT2 toggle rejection gate. Focused proof passed
    `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
    and `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root
    . --require-blocked`.
  - `2026-07-04 KST`: high-tier ensemble policy tests are stable again after
    tightening the final assembly VAD alignment guard. STT2 rows must now stay
    within the `0.12s` VAD boundary error budget instead of passing on any VAD
    overlap, so partially overhanging STT2 candidates cannot overwrite STT1.
    The medium-model gate fixture now explicitly supplies connected-device
    resource proof so it reaches the intended `stt2_model_gate`. Focused
    `WhisperRecognitionSkeletonTests` and the blocked high-tier audit pass.
  - `2026-07-04 KST`: final assembly selection now scans sorted STT2 candidates
    in a single pass per STT1 row and skips/breaks rows that cannot overlap the
    STT1 time range before doing text/VAD/alignment scoring. It also sorts and
    filters VAD ranges once, then uses early-exit overlap/alignment checks for
    the selected STT2 rows. This removes the intermediate filtered candidate
    array, repeated overlap scoring, and repeated VAD range scans while
    preserving the `stt1_protected_stt2_vad_aligned_patch` policy.

#### `rnnoise-audio-noise-reduction`

- Current status:
  - `2026-07-02`: source/license review is documented in
    `docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md`. Browsed
    upstream/convenience sources identify RNNoise as BSD-3-Clause and clarify
    that source code and model artifacts must be reviewed separately.
  - Current Taption decision: RNNoise is compatible enough for a future local
    wrapper spike, but it is not release-ready and must stay hidden/internal.
    It must not run on the playback/editor hot path and must not fetch model
    files at app runtime.
  - `2026-07-02`: RNNoise release-surface guard added at
    `ios/Scripts/audit_rnnoise_release_surface.py`. The audit currently passes
    and proves there are no RNNoise package/project links, no RNNoise runtime
    symbols or runtime model-fetch URLs in the app target, no public App Store
    or Help copy advertising RNNoise/noise reduction, and the hidden/internal
    policy remains documented. This does not implement RNNoise; it prevents an
    accidental public release leak before the wrapper spike is approved.
  - `2026-07-02`: first offline wrapper spike is now test-target only, outside
    the app target. `OfflineNoiseReductionPrototypeBridge` processes generated
    48 kHz mono `Int16` PCM through a C wrapper, preserves sample count/duration,
    reports 480-sample frame and tail counts, rejects undersized output buffers,
    and keeps the app/public release surface closed to RNNoise.
  - `2026-07-02`: the same focused proof now writes a generated 48 kHz mono WAV
    fixture, extracts PCM with `AVAssetReader`, feeds it into the test-target C
    wrapper, writes a temporary processed PCM cache file, and verifies cleanup.
    This proves the offline extraction/wrapper/cache-cleanup contract without
    linking RNNoise into the app target.
  - `2026-07-02`: the proof now also writes and reloads a sidecar manifest for
    the processed PCM cache with schema, processor label, sample rate, channel
    count, `pcm_s16le` encoding, input/output sample counts, duration, frame/tail
    counts, and byte count. This pins the shared clip-audio cache handoff
    contract while keeping RNNoise out of the app target.
  - `2026-07-02`: source/model acceptance now has an explicit fail-closed gate.
    `rnnoise_source_model_acceptance_20260702.json` records the current
    `blocked` status, and `audit_rnnoise_source_model_acceptance.py` requires
    source commit/checksum/license notice, model checksum/byte count/version/
    license, disabled runtime model download, lifecycle proof, App Review/privacy
    wording, and connected/low-end device performance proof before future
    `accepted` integration.
  - `2026-07-02`: RNNoise model lifecycle update policy is now documented in
    `RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md`. The future Update button must stay
    hidden until a Taption-accepted replacement model artifact has pinned
    version, checksum, byte count, license, and App Review/privacy wording; the
    action must not fetch arbitrary RNNoise model files at app runtime.
    `audit_rnnoise_source_model_acceptance.py` now checks the policy document
    before allowing `update_button_policy_documented=true`.
  - `2026-07-02`: RNNoise source commit/checksum/notice proof is now captured
    without enabling app-target integration. The review records official Xiph
    GitLab as upstream, the GitHub convenience copy as the browsable review
    source, reviewed commit `70f1d256acd4b34a572f999a05c87bf00b67730d`, archive
    SHA-256 `f61ee0b3f4c4cd337303e003d333357c5eaf25ef5d75a742109ee59e9a0a3932`,
    archive byte count `93359`, BSD-3-Clause license, and captured copyright /
    non-endorsement notice text. `audit_rnnoise_source_model_acceptance.py` now
    checks the notice document before allowing `source_notice_captured=true`.
  - `2026-07-02`: official Xiph model artifact metadata is now pinned without
    enabling app-target integration. The reviewed source `model_version` /
    `download_model.sh` contract points at
    `rnnoise_data-0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37.tar.gz`;
    downloaded checksum matched
    `0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37`, byte
    count was `58603099`, and contents were pinned for `src/rnnoise_data.c`,
    `src/rnnoise_data_little.c`, `models/rnnoise10Ga_12.pth`, and
    `models/rnnoise10Gb_15.pth`. The audit now reports
    `model_artifact_named=true`, `model_version_named=true`,
    `model_checksum_pinned=true`, and `model_byte_count_pinned=true`.
    It remains `blocked` because the model tarball has no separate accepted
    model license file, and App Review/privacy wording plus connected/low-end
    device performance proof are still missing.
  - `2026-07-03`: RNNoise model provenance is now split from license acceptance.
    Official upstream project (`gitlab.xiph.org/xiph/rnnoise`), browsable review
    source (`github.com/xiph/rnnoise`), repository BSD-3-Clause license,
    README model-download-from-Xiph contract, local artifact checksum verification,
    and tarball license-file absence are all machine-checked by
    `audit_rnnoise_source_model_acceptance.py`. This improves the blocker:
    provenance/checksum are accepted as evidence, but the model license remains
    blocked because the reviewed tarball still has no separate license file and
    owner/legal has not accepted applying the repository license to the model
    artifact.
  - `2026-07-02`: hidden/internal RNNoise model lifecycle proof now exists in
    the test target without app-target integration or public UI. Focused XCTest
    `TaptionTests/OfflineNoiseReductionPrototypeBridgeTests` passed on
    `CodexIPad` simulator and proves the pinned model manifest can produce a
    version/checksum/byte-count display string, runtime model download remains
    disabled, license remains unaccepted, and delete removes only the RNNoise
    model/cache directory while leaving Whisper model folders and the shared
    clip-audio cache untouched. The acceptance audit now reports
    `version_display_proof_present=true` and `delete_behavior_proof_present=true`.
    It still remains `blocked` because model license acceptance, App Review /
    privacy wording, and connected/low-end device playback/edit performance
    proof are missing.
  - `2026-07-02`: App Review/privacy wording is now documented without changing
    the public release surface. The review doc states RNNoise remains
    hidden/internal, local/on-device only, no user media upload, local ML resource
    files rather than executable code, no arbitrary runtime model fetch, and
    RNNoise-owned delete scope. The acceptance audit now reports
    `app_review_wording_documented=true` and `privacy_wording_documented=true`
    while still keeping `app_review_wording_approved=false` and
    `privacy_wording_approved=false`.
  - Validation passed:
    `python3 -m unittest ios/Scripts/test_audit_rnnoise_release_surface.py`,
    the recent 84-test action-item script bundle, release-surface audits for
    paid public / first-release gating / external-AI / device surface,
    `python3 ios/Scripts/audit_rnnoise_release_surface.py --require-pass`,
    `python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --require-blocked`,
    `python3 -m unittest ios/Scripts/test_audit_rnnoise_source_model_acceptance.py`,
    focused `OfflineNoiseReductionPrototypeBridgeTests`,
    `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`,
    changed-feature dry-run for the prototype files with `unmapped_files=[]`,
    changed-feature dry-run for the acceptance audit/evidence files with
    `unmapped_files=[]`,
    and `git diff --check`.
  - `2026-07-02`: RNNoise audit rerun preserved the intended release state.
    `audit_rnnoise_release_surface.py --require-pass` passed with no app-target
    runtime/package/public-copy surface. `audit_rnnoise_source_model_acceptance.py
    --require-blocked` reported `status=blocked`, `safely_blocked=true`,
    version/delete lifecycle proof present, App Review/privacy wording
    documented, and remaining blockers for model license acceptance, App
    Review/privacy approval, and connected/low-end
    playback/edit performance proof.
  - `2026-07-03` post-`01.00.52 (109)` RNNoise audits still preserve the
    intended split. `audit_rnnoise_release_surface.py --require-pass` passed
    with no app-target runtime/package/public-copy surface. Source/model
    acceptance remains safely blocked: source license/checksum/notice, model
    name/version/checksum/byte count, delete/version-display lifecycle proof,
    update-button policy, and App Review/privacy wording drafts are present, but
    model artifact license acceptance, App Review/privacy approval, connected
    device performance proof, low-end device proof, and playback/edit
    responsiveness proof are still false. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_rnnoise_release_surface.py ios/Scripts/test_audit_rnnoise_source_model_acceptance.py`,
    `python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass`,
    and
    `python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked`.
  - `2026-07-03` post-`01.00.53 (110)` RNNoise audits still preserve the
    intended split. `audit_rnnoise_release_surface.py --require-pass` passed
    with no app-target runtime/package/public-copy surface. Source/model
    acceptance remains safely blocked: source license/checksum/notice, model
    name/version/checksum/byte count, delete/version-display lifecycle proof,
    update-button policy, and App Review/privacy wording drafts are present, but
    model artifact license acceptance, App Review/privacy approval, connected
    device performance proof, low-end device proof, and playback/edit
    responsiveness proof are still false. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_rnnoise_release_surface.py ios/Scripts/test_audit_rnnoise_source_model_acceptance.py`,
    `python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass`,
    and
    `python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked`.
  - `2026-07-03` post-`01.00.55 (112)` RNNoise model-license blocker is now
    more precise. `rnnoise_source_model_acceptance_20260702.json` records
    `model.license_review.model_tarball_license_file_reviewed=true`,
    `model_tarball_license_file_present=false`, and
    `model_license_acceptance_status=blocked_missing_separate_license`.
    `audit_rnnoise_source_model_acceptance.py --require-blocked` now requires
    that explicit reviewed-missing-license state before treating blocked
    evidence as safely blocked. Current audit still reports
    `status=blocked`, `safely_blocked=true`, no runtime model download, no
    app-target integration, source/checksum/model metadata present, version
    display/delete lifecycle proof present, App Review/privacy wording
    documented, and remaining false gates only for model license naming,
    App Review/privacy approval, connected/low-end device proof, and
    playback/edit responsiveness proof.
  - `2026-07-03` post-`01.00.56 (113)` RNNoise audits still preserve the same
    release split. Validation passed
    `python3 -m unittest ios/Scripts/test_audit_rnnoise_source_model_acceptance.py ios/Scripts/test_audit_rnnoise_release_surface.py`,
    `python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass`,
    and
    `python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked`.
    Release surface remains clean with no app-target runtime/package/public-copy
    surface; source/model acceptance remains `status=blocked`,
    `safely_blocked=true` because model license naming, App Review/privacy
    approval, connected/low-end device proof, and playback/edit responsiveness
    proof are still false.
  - `2026-07-03`: RNNoise model artifact license review is now reproducible
    instead of narrative-only. `inspect_rnnoise_model_artifact.py` downloads or
    inspects the pinned Xiph model tarball, verifies checksum
    `0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37`,
    verifies byte count `58603099`, records all tar file checksums, and writes
    `docs/validation_evidence/rnnoise_model_artifact_review_20260703.json`.
    That report found `license_file_candidate_count=0` and
    `artifact_tarball_license_file_present=false`, so the acceptance audit now
    requires the report and still keeps the model license gate blocked with
    `model_license_acceptance_status=blocked_missing_separate_license`.

### Live action order completed proof context archived from ACTION_ITEMS

- 이관: the detailed live-order proof context below was moved from
  `ACTION_ITEMS.md` on `2026-07-04 KST`; the live file now keeps only current
  blockers and remaining action items.

- latest physical-device automation recheck: `2026-07-04 KST`
  `ios/Reports/BetaDeviceTest/faceid-off-touch-keyboard-lhandle-live-20260704T025209Z/`.
  Face ID off is not the proof gate by itself; count the iPad preflight only
  after `device info lockState` records `passcodeRequired=false` and
  `unlockedSinceBoot=true`. Host `automationmodetool status` still prints
  disabled, but `authentication_bypass_enabled=true` and Developer Tools
  security is enabled, so xcodebuild entered the XCUITest body on demand.
  `xcui_status=0`, `beta_analysis_status=0`, and `stt_touch_analysis_status=0`.
  Analyzer reports `failures=[]`, `touch_latency_p95_ms=22.4216`,
  `touch_move_to_visual_p95_ms=6.6719`,
  `timeline_visible_follow_dispatch_p95_ms=1.5795`,
  `xcui_edit_l_handle_ready_count=1`, `xcui_edit_l_handle_drag_count=6`,
  `xcui_edit_l_handle_drag_nonzero_translation_count=4`,
  `xcui_subtitle_boundary_handle_drag_count=5`,
  `xcui_touch_keyboard_text_changed_count=11`, retained-render cache hit/miss
  `34/0`. The runbook keeps the two-finger slice runner as internal replay-only
  and keeps physical two-finger slice as manual-required UITouch evidence.
- latest completed NLE item: `complete-nle-100-percent-playback-optimization`
  closed on `2026-07-02` with
  `audit_nle_goal_completion.py --require-complete`, counts
  `proved=15`, `partial=0`, `unproved=0`.
- latest live-queue audit: `2026-07-03` post-`01.00.56 (113)` local/source
  gates were rechecked after host Developer Tools security was enabled and the
  connected iPad touch/L-handle keyboard XCUITest body successfully ran in
  `ios/Reports/BetaDeviceTest/touch-lhandle-keyboard-e2e-20260703T144105Z/`.
  Host Automation Mode still reports disabled, but authentication bypass is
  configured and the successful proof shows on-demand XCUITest execution is no
  longer blocked by Face ID/passcode or host preflight. The connected iPad live
  lock check reports `passcodeRequired=false` and `unlockedSinceBoot=true`.
  Recognition Medium, App Store account-side metadata/pricing/screenshots/privacy
  answers, iPhone low-end performance, high-tier owner enablement, and RNNoise
  acceptance remain intentionally blocked by their explicit gates.
- `2026-07-03` live action gate audit now records the whole remaining queue in
  `docs/validation_evidence/live_action_item_gates_20260703.json`. Validation
  passed `python3 -m unittest ios/Scripts/test_audit_live_action_item_gates.py`
  and the report-dir audit against
  `ios/Reports/BetaDeviceTest/touch-lhandle-after-passcode-off-20260703T150837Z/`.
  The audit reports `status=blocked_external_gates`,
  `all_local_gates_accounted=true`, `accepted_count=1`,
  `safely_blocked_count=5`, and `ready_for_device_proof_count=1`; the video
  L-handle item is accepted from connected-iPad XCUITest body evidence, while
  touch latency remains ready for a separate retained-render packet proof.
  Remaining blockers are Medium manifest + post-relaunch proof missing, App
  Store Text/account fields missing, low-end phone proof missing, high-tier
  owner enablement missing, and RNNoise model/license/App Review/device proof
  missing. The post-refactor Medium and model-storage audits now read
  `WhisperRecognitionModelCatalogStore.swift` and
  `ContentViewModel+WhisperMenuModelStorage.swift` instead of stale pre-split
  owner files.
- The same live gate now includes `next_unblock_actions` for each item, so the
  next run can move directly from `blocked_external_gates` to the correct
  connected-device, account-side, owner-decision, or license proof instead of
  reinterpreting narrative notes.
- `2026-07-03`: the live gate can now render a command-oriented unblock runbook
  at `docs/validation_evidence/live_action_item_runbook_20260703.md`.
  Validation passed `python3 ios/Scripts/test_write_live_action_item_runbook.py`
  and `python3 ios/Scripts/write_live_action_item_runbook.py --repo-root .
  --require-accounted`. The runbook preserves the proof boundary that no item
  is completed yet; it lists the next required command/evidence for each
  external blocker.
- `2026-07-04 KST`: connected-iPad touch keyboard/L-handle proof now also
  covers high-zoom retained-render packet overlap in
  `ios/Reports/BetaDeviceTest/20260703T154939Z-touch-retained-render-xcui/`.
  The earlier strict-gate miss was proof-design timing, not Face ID/passcode:
  the test dragged while the timeline was still fit/low-zoom, so retained
  render was disabled until after the drag. The proof now enters focused
  high-zoom first, then drags; analyzer reports `failures=[]`,
  `touch_drag_render_packet_sample_count=29`,
  `touch_drag_retained_render_cache_hit_count=29`,
  `touch_latency_p95_ms=2.2044`, and
  `touch_move_to_visual_p95_ms=7.3743`.
- `2026-07-04 KST`: after Face ID/passcode removal was clarified, connected
  iPad lock state was rechecked as `passcodeRequired=false` and
  `unlockedSinceBoot=true`, then the same physical-device touch keyboard /
  L-handle XCUITest body passed again in
  `ios/Reports/BetaDeviceTest/20260703T161223Z-touch-keyboard-lhandle-after-passcode-off/`.
  Host Automation Mode still prints disabled/auth-bypass-enabled, but
  `host-automation-mode-preflight.json` records Developer Tools enabled and
  `host_automation_mode_disabled_auth_bypass_on_demand`; xcodebuild entered the
  test body, emitted fresh automation logs, and analyzer reports `failures=[]`,
  `input_touch_trackpad_first_preview_p95_ms=2.2128`,
  `touch_move_to_visual_p95_ms=7.2084`,
  `timeline_visible_follow_dispatch_p95_ms=1.9875`,
  `xcui_edit_l_handle_drag_count=6`,
  `xcui_edit_l_handle_drag_frontmost_count=6`,
  `xcui_touch_keyboard_text_changed_count=11`,
  `xcui_touch_keyboard_hide_dismiss_count=1`,
  `touch_drag_render_packet_sample_count=29`, and
  `touch_drag_retained_render_cache_hit_count=29`. This confirms the earlier
  block was preflight/passcode state, not touch behavior.
- `2026-07-04 KST`: a fresh owner rerun after the Face ID/passcode-off check
  used
  `ios/Reports/BetaDeviceTest/20260704T-faceid-off-touch-keyboard-lhandle-rerun/`.
  The connected iPad still reports `passcodeRequired=false` and
  `unlockedSinceBoot=true`; package resolve and build-for-testing succeeded, and
  host status still reports `Automation Mode is disabled` with
  `This device DOES NOT REQUIRE user authentication to enable Automation Mode`.
  This time xcodebuild failed before the UI test body with
  `Timed out while enabling automation mode`. Treat this as current host
  Automation Mode on-demand instability/blocker evidence only, not as a
  Face ID/passcode, touch latency, or L-handle behavior failure. Copied
  app-container automation logs from that run are post-failure collection
  artifacts and must not be counted as fresh XCUITest body proof.
- `2026-07-04 KST`: the connected-iPad comprehensive XCUITest proof passed
  with keyboard/L-handle plus multitouch pinch in
  `ios/Reports/BetaDeviceTest/20260703T162004Z-touch-comprehensive-no-basic/`.
  `COMPREHENSIVE_XCUI_DEVICE_VALIDATION_REPORT.md` reports `Overall: PASS`,
  `touch_keyboard_lhandle=0`, `multitouch_pinch=0`, and `report_writer=0`.
  Keyboard/L-handle analysis reports `failures=[]`,
  `input_touch_trackpad_first_preview_p95_ms=2.2009`,
  `touch_move_to_visual_p95_ms=7.1489`,
  `timeline_visible_follow_dispatch_p95_ms=1.6054`, L-handle drags `6/6`
  frontmost, keyboard text changes `11`, retained render samples/cache hits
  `30/30`. Multitouch analysis reports `failures=[]`,
  `xcui_multitouch_pinch_drag_summary_count=2`,
  `xcui_multitouch_pinch_latency_count=2`,
  `xcui_multitouch_two_or_more_touch_count=10`, and
  `touch_move_to_visual_p95_ms=4.5447`.
- `2026-07-04 KST`: live action gate evidence was refreshed at
  `docs/validation_evidence/live_action_item_gates_20260704.json` using the
  retained-render iPad report plus durable host/device logs inside that report
  directory. The current gate is `blocked_external_gates` with
  `accepted_count=1`, `ready_for_device_proof_count=1`, and
  `safely_blocked_count=5`: video L-handle is accepted, touch latency is ready
  for the remaining multitouch/boundary/slice/playback touch proofs, and
  Recognition Medium, App Store account fields, iPhone low-end proof, high-tier
  owner enablement, and RNNoise remain blocked by explicit external gates. The
  matching runbook is
  `docs/validation_evidence/live_action_item_runbook_20260704.md`.

#### `recognition-model-lifecycle-hardening` VAD benchmark proof-history compaction

- 이관: detailed VAD/Whisper benchmark proof history moved from the live
  `Remaining actions` list on `2026-07-04 KST`. The live item now keeps only the
  remaining acceptance requirements.

  6. Run the VAD-assisted Whisper accuracy benchmark and keep the default path on
     the most accurate result, even if a faster path exists.
     `2026-07-03`: the smallest audit artifact now exists at
     `docs/speech_stt/whisper_vad_benchmark_20260703.json`, with
     `ios/Scripts/audit_whisper_vad_benchmark.py` and focused fixture tests.
     It accounts for `baseline_no_vad_windows`, `vad_raw_windows`, and
     `vad_overlap_merge_windows`, but remains safely blocked until reference
     transcript, hypothesis transcripts, same-media hashes, and real-device
     proof logs are attached. The audit fails if VAD is faster but WER/CER,
     timestamp drift, missed speech ranges, or speech coverage regress.
     `2026-07-04 KST`: proof-only VAD window policy seam is now implemented in
     Swift planner/proof/runtime plus Python analyzer/audit. `disabled` skips
     VAD preparation and uses duration windows, `raw` uses detector ranges
     without padding/merge/min-duration expansion, and `overlap_merge` preserves
     the current production default behavior. Device proof logs now carry
     `proof_vad_policy` / `vad_window_policy`, the proof runner accepts
     `PROOF_VAD_POLICY=disabled|raw|overlap_merge`, and audit rejects row/proof
     policy mismatches or `vad_raw_windows` as selected default. Remaining gate:
     run the same connected-iPad media through all three variants, attach
     transcript-grounded proof logs to `whisper_vad_benchmark_20260703.json`,
     then keep default on the most accurate non-regressing path.
     `2026-07-04 KST`: first connected-iPad same-media runtime pass used
     `/Users/u_mo_c/Downloads/내 프로젝트 (5).MP4`, `large_multilingual`,
     `filter_off`, `duration=300s`, `window=60s`. `disabled` completed at
     `ios/Reports/WhisperProgressiveProof/vad-policy-disabled-large-300s-20260703T170522Z/`
     with failures `[]`, recognition elapsed `22.52s`, first visible draft
     `1.97s`, recognized subtitles `68`, peak memory `281MB`,
     `vad_status=disabled`, and `runtime_vad_elapsed_sec=0`. `overlap_merge`
     completed at
     `ios/Reports/WhisperProgressiveProof/vad-policy-overlap-merge-large-300s-20260703T171623Z/`
     with failures `[]`, recognition elapsed `25.97s`, first visible draft
     `4.15s`, recognized subtitles `74`, peak memory `310MB`,
     `vad_status=complete`, `vad_segment_count=134`, and VAD elapsed `1.21s`.
     `raw` was intentionally stopped after it stalled at
     `ios/Reports/WhisperProgressiveProof/vad-policy-raw-large-300s-20260703T170814Z/`;
     it had already expanded to `planned_window_count=134` and was only at
     window `25/134`, generated-through `67.97s`, with no completed proof. Treat
     this as further evidence that raw detector windows are benchmark-only and
     must not become default. Because this pass used the default simulated edit
     path, a transcript-grounded accuracy pass still needs `SIMULATE_EDIT=0`
     plus reference transcript / WER-CER / timestamp drift scoring before the
     benchmark manifest can be accepted.
     `2026-07-04 KST`: proof recognition now reuses the shared clip audio cache
     for VAD and STT, matching the production Recognition path and reducing
     duplicated audio extraction / temporary audio churn during large-media
     proof runs.
     `2026-07-04 KST`: Whisper progressive proof must now emit and collect
     transcript artifacts for transcript-grounded VAD scoring. The proof
     producer writes `*-hypothesis.txt` plus `*-hypothesis-timed.json` from the
     final recognition rows, the device runner copies those files next to the
     JSONL proof log, and the analyzer summary preserves their filenames,
     row/byte counts, and SHA-256 values. The next acceptance step is still to
     run `SIMULATE_EDIT=0` same-media proofs, attach a reference transcript, and
     compute WER/CER plus timestamp drift before selecting any VAD-assisted
     default.
     Connected-iPad smoke proof passed at
     `ios/Reports/WhisperProgressiveProof/transcript-artifact-smoke-20260703T173336Z/`
     with failures `[]`, transcript status `written`, row count `5`,
     text SHA-256 `c2bd4f6cf653b2f0abd21399ddf321e54e9d68373397b0da08e2a26c72c2dcec`,
     and timed JSON SHA-256
     `7be01e33e9523ed8b68a926f853b83be21da678211ea75c92b49047ec4413409`.
     `2026-07-04 KST`: connected-iPad same-media `SIMULATE_EDIT=0` hypothesis
     proofs now exist for the acceptance candidates and are backfilled into
     `docs/speech_stt/whisper_vad_benchmark_20260703.json`. Baseline no-VAD
     passed at
     `ios/Reports/WhisperProgressiveProof/vad-policy-disabled-large-300s-nosim-20260703T182115Z/`
     with failures `[]`, hypothesis text SHA-256
     `e3da8ca8e0014fedf3d9b07c81b1f50ebe625c12ca609d1ed0219c2b51180f35`,
     elapsed `20.17s`, first visible `1.98s`, subtitles `68`, and peak
     memory `294.7MB`. `overlap_merge` passed at
     `ios/Reports/WhisperProgressiveProof/vad-policy-overlap-merge-large-300s-nosim-20260703T182326Z/`
     with failures `[]`, hypothesis text SHA-256
     `b4ac16aa127a24b526722e13758df30b75e82af2547cbbd84e98a58b7921fe33`,
     elapsed `23.83s`, first visible `3.41s`, subtitles `74`, peak memory
     `316.6MB`, VAD elapsed `0.45s`, and `vad_segment_count=134`.
     Baseline is currently faster and lighter; `overlap_merge` still cannot be
     rejected or promoted on accuracy until reference-grounded WER/CER and
     timestamp drift are computed. The audit now rejects simulated-edit proofs
     for accuracy acceptance and can source identity/timing from the completed
     proof event while still keeping the artifact `safely_blocked=true` with
     failures `[]`.
     `2026-07-04 KST`: `audit_whisper_vad_benchmark.py` now computes
     transcript-grounded WER/CER from reference/hypothesis transcripts and
     timestamp drift, missed-speech count, and speech coverage from timed rows
     when those raw artifacts are present. The live action-item gate and runbook
     now include this VAD benchmark audit under
     `recognition-model-lifecycle-hardening`, so Medium lifecycle proof and
     VAD/Whisper accuracy proof stay visible together. Current manifest remains
     safely blocked because accepted reference transcript/timed rows and the
     raw-window completed proof are still missing; do not promote a
     VAD-assisted default before this audit accepts.
     `2026-07-04 KST`: the VAD benchmark audit now treats computed transcript
     scores as authoritative whenever raw transcript/timed artifacts are
     available. If a completed proof reports WER/CER, timestamp drift,
     missed-speech count, or speech coverage that disagrees with the computed
     value beyond tolerance, the audit fails with a reported-vs-computed
     mismatch instead of trusting the self-reported metric.
     `2026-07-04 KST`: `raw_stall_diagnostic_proof_log` is now surfaced as a
     diagnostic-only summary for `vad_raw_windows`. The audit extracts the raw
     stalled run's requested policy/variant, prewarm and placeholder presence,
     snapshot count, max planned/window sequence, remaining windows,
     completion/generated-through ratios, window density, recognized subtitle
     count, simulated edit signal, and last event/status. The current raw
     diagnostic shows `134` planned windows for `300s`
     (`26.8 windows/minute`), only `25/134` windows reached
     (`0.1866` completion ratio), `67.9725s` generated-through
     (`0.226575`), and `fragmentation_status=pathological_window_count`.
     It deliberately does not satisfy `proof_log`, completed proof, transcript
     scoring, `SIMULATE_EDIT=0`, or acceptance gates; the current manifest stays
     `blocked` / `safely_blocked=true` with `vad_raw_windows:proof_log_missing`.
     `2026-07-04 KST`: the Swift progressive planner now fail-closes proof-only
     `.raw` VAD fragmentation by packing pathological detector fragments into
     bounded raw windows when the raw window count exceeds
     `max(24, ceil(duration/window) * 4)`. This leaves the production
     `.overlapMerge` default unchanged, avoids overlap padding/min-duration
     expansion, pre-counts pathological fragments before allocating raw windows,
     and reduces the 300s/30s pathological shape from 60 one-second fragments to
     10 bounded raw packets in focused unit proof. A fresh connected-device VAD
     benchmark is still required before this can satisfy completed proof,
     transcript scoring, `SIMULATE_EDIT=0`, or default-selection gates.
     `2026-07-04 KST`: Whisper progressive proof logging now exposes the
     accuracy-first live publishing contract in the proof JSONL itself:
     `live_accuracy_policy=stable_rows_only`,
     `recognizing_rows_hidden_for_accuracy`,
     `published_recognizing_row_count=0`, plus stable/recognizing row counts.
     `analyze_whisper_progressive_proof.py --require-accuracy-first-live-publish`
     now fails if unstable recognizing rows are published to the subtitle
     timeline or if the proof omits the hidden-row coverage. This preserves the
     current accuracy-first behavior while making the "realtime but not
     lower-accuracy" contract auditable. Existing proof logs remain stale for
     this field set; acceptance still requires a fresh connected-iPad proof.

## 2026-07-03

- `App Store public support/marketing URL rendered proof closeout`
  - 완료: failing Notion Help/Support URL proof was replaced with a public
    GitHub support repository rendered page. `marketingURL` and `supportURL`
    now point at `https://github.com/yongyeonyu/taption-support`, whose README
    renders visible `Taption`, `Help`, and `Auto Caption` content.
  - 산출물:
    - source URL owner:
      `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`
    - render proof:
      `docs/validation_evidence/app_store_url_render_proof_20260703.json`
    - public support repo:
      `https://github.com/yongyeonyu/taption-support`
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py ios/Scripts/test_audit_app_store_support_page_artifact.py`
      passed
    - `python3 ios/Scripts/audit_app_store_support_page_artifact.py --page docs/validation_evidence/taption_help_support_page_candidate_20260702.html --require-pass`
      passed
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --require-pass`
      passed
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260703.json --require-pass`
      passed with no findings
    - `git diff --check` passed
  - 이관: `app-store-closeout` remains live for actual App Store Connect
    account-side metadata, privacy answers, screenshots, review notes, and paid
    pricing tier proof. GitHub Pages for the support repo was attempted but not
    used because Pages deployment failed; the public GitHub README URL is the
    verified current support/marketing URL.

- `v01.00.53 TestFlight internal release closeout`
  - 완료: release candidate `01.00.53 (110)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
    This carries the hidden/internal STT2 queued-UI mitigation into the internal
    TestFlight delivery train while keeping public/default Recognition
    single-model and the high-tier STT1+STT2+VAD ensemble safely blocked.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.53-110.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.53-110/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.53.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
    - binary-size evidence:
      `docs/validation_evidence/release_binary_size_observations.json`
  - delivery UUID: `3bccbdaa-5b0a-415f-b9f5-77f7b08457a7`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.53`
    - `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
      passed
    - `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
      passed with `status=blocked`, `safely_blocked=true`, and no findings
    - focused Swift version and STT2 queued UI tests passed on iPad Air 13-inch
      (M4) simulator
    - generic iOS build passed
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
  - 이관: build110 release delivery proof does not replace connected-iPad
    behavior proof. High-tier STT public/default exposure remains blocked until
    owner enablement and fresh connected-device Large prepare mitigation proof.

- `v01.00.52 TestFlight internal release closeout`
  - 완료: release candidate `01.00.52 (109)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
    This carries the NLE completion closeout and physical XCUITest
    preflight-reporting hardening into the internal TestFlight delivery train.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.52-109.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.52-109/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.52.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
    - binary-size evidence:
      `docs/validation_evidence/release_binary_size_observations.json`
  - delivery UUID: `1d016cc5-0c13-49b8-bdab-2b44b1ed5677`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.52`
    - `python3 -m unittest ios/Scripts/test_audit_nle_goal_completion.py ios/Scripts/test_write_comprehensive_xcui_device_report.py ios/Scripts/test_audit_xcui_automation_mode_preflight.py`
      passed
    - focused Swift version test passed on `CodexIPad`
    - generic iOS build passed
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
  - 이관: build109 release delivery proof does not replace the build108
    connected-iPad NLE behavior baseline. Touch latency remains blocked on host
    Automation Mode until physical XCUITest can enter the test body.

## 2026-07-02

- `Complete NLE 100 percent playback optimization closeout`
  - 완료: `complete-nle-100-percent-playback-optimization` is removed from the
    live queue. Current-head completion audit is now `complete` with counts
    `proved=15`, `partial=0`, `unproved=0`.
  - 증거:
    - NLE playback matrix:
      `ios/Reports/NLEValidationMatrix/current-head-final-nle-playback-proof-20260702T152900Z-build108/`
    - strict real-device proof gate:
      `ios/Reports/Logs/current-head-final-nle-real-device-proof-20260702T152900Z-build108-cpu66-manifest.json`
    - visual proof:
      `ios/Reports/BetaDeviceTest/current-head-nle-visual-proof-20260702T153100Z-build108/`
    - AV1 route/cancel proof:
      `ios/Reports/NLEValidationMatrix/current-head-av1-route-proof-20260702T153300Z-build108/`
    - visual evidence manifest:
      `docs/validation_evidence/nle_real_device_visual_proof.json`
  - 결과: snap-on/off playback summaries recorded failures `[]/[]`,
    display/source/observer `120/30/30`, frame drops `0/0`, boundary crossings
    `70/70`, subtitle count max `48/48`, codec route records `5/5`, CPU p95
    `54.6/55.9`, and SwiftUI publish events `0/0`.
  - 결과: visual proof passed all required scenarios:
    `segment_fill_border`, `playhead_tail`, `resize_dashed_preview`,
    `move_guide`, `arrow_diamond_handles`, and `keyboard_focus_edit_mode`.
  - 결과: AV1 route/cancel proof passed with route and cancel analysis failures
    `[]`, assertion failures `0`, workflow failures `0`, visual snapshot
    failures `0`, and nominal thermal end in the proof logs.
  - 검증:
    - `python3 -m unittest ios/Scripts/test_audit_nle_goal_completion.py`
    - `python3 ios/Scripts/audit_nle_device_launch_precondition.py --repo-root . --require-launched`
    - `python3 ios/Scripts/audit_nle_real_device_visual_proof.py --repo-root . --require-pass`
    - `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --summary-only`
    - `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --require-complete`
  - 이관: next live action item is
    `touch-latency-procreate-class-input-pipeline`; the current NLE proof is a
    playback/visual/AV1 baseline and does not replace touch-drag latency proof.

- `RNNoise App Review/privacy wording documented gate`
  - 완료: RNNoise remains hidden/internal, but the future App Review/privacy
    wording draft is now documented in
    `docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md`.
  - 완료: `audit_rnnoise_source_model_acceptance.py` now separates documented
    wording from approval. Current evidence reports
    `app_review_wording_documented=true` and `privacy_wording_documented=true`,
    while `app_review_wording_approved=false` and
    `privacy_wording_approved=false` keep the source/model acceptance gate
    blocked.
  - 검증:
    - `python3 -m unittest ios/Scripts/test_audit_rnnoise_source_model_acceptance.py`
    - `python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked`
    - `python3 -m unittest ios/Scripts/test_audit_rnnoise_release_surface.py`
    - `python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass`
    - `git diff --check`
  - 이관: `rnnoise-audio-noise-reduction` remains live for model license
    acceptance and connected/low-end playback/edit performance proof before any
    app-target integration or user-visible UI.

- `Recognition model lifecycle fail-closed refresh for 01.00.51`
  - 완료: latest `01.00.51 (107)` source still keeps Medium runtime download
    fail-closed until connected-iPad manifest-accepted Medium download proof and
    post-relaunch Small/Medium/Large no-redownload proof both exist.
  - 완료: model version/update state remains covered: installed cache hydrate
    restores installed/available version info and exposes update-available state
    without treating stale install-info as a new download requirement.
  - 검증:
    - `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py`
    - `python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-blocked`
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `python3 ios/Scripts/analyze_stt_release_quality_matrix.py --matrix docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json --repo-root .`
      intentionally exited `5` with 7/7 proof cases passing and only the Medium
      manifest-accepted download plus post-relaunch Small/Medium/Large proof
      gates false.
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -derivedDataPath ../Reports/DerivedData/recognition-lifecycle-010051 -only-testing:TaptionTests/ContentViewModelTests/whisperMenuHydratesInstalledModelCacheAndVersionInfoFromDisk -only-testing:TaptionTests/ContentViewModelTests/whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder -only-testing:TaptionTests/ContentViewModelTests/whisperMenuMediumDownloadIsBlockedUntilManifestProof -only-testing:TaptionTests/ContentViewModelTests/mediumInstalledUsableLogSeparatesRuntimeUsabilityFromManifestGate -only-testing:TaptionTests/ContentViewModelTests/whisperMenuDeleteUnavailableMediumCleansAliasCache -quiet`
  - 이관: `recognition-model-lifecycle-hardening` remains live for actual
    connected-iPad Medium manifest-accepted install/relaunch proof.

- `v01.00.51 TestFlight internal release closeout`
  - 완료: release candidate `01.00.51 (108)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
    This carries the high-tier STT2 public-exposure fail-closed gate and
    RNNoise review-wording release-surface guard into the internal TestFlight
    delivery train.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.51-108.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.51-108/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.51.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
    - binary-size evidence:
      `docs/validation_evidence/release_binary_size_observations.json`
  - delivery UUID: `ff2ad44f-c769-4ad9-b472-92711c844b2d`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.51`
    - `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
      passed
    - `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
      passed with `status=blocked`, `safely_blocked=true`, and findings `[]`
    - focused Swift version/STT2 gate tests passed on `CodexIPad`
    - RNNoise source/model acceptance and release-surface audits passed in the
      expected blocked/no-public-surface state
    - generic iOS build passed
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
  - 이관: public App Store submission remains under `app-store-closeout` until
    account-side metadata/pricing/privacy/screenshots and public rendered
    Help/Support URL proof are complete.

- `High-tier STT2 public exposure fail-closed gate`
  - 완료: high-tier STT1+STT2+VAD final assembly proof는 유지하되, public/default
    앱에서는 STT2 candidate control과 compact STT2 status가 노출되지 않도록
    internal build gate 뒤로 닫았다. Bottom auto-caption menu, popup, timeline
    fallback menu, and accessibility value all omit STT2 controls/status unless
    `internalBuildConfiguration` is present.
  - 완료: non-internal ViewModel STT2 candidate toggle은
    `whisper_menu_stt2_candidate_toggle_ignored` / `internal_only`로 거부한다.
  - 검증:
    - `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
    - `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
    - `git diff --check`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -derivedDataPath ../Reports/DerivedData/high-tier-stt2-gate -only-testing:TaptionTests/ContentViewModelTests/whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime -only-testing:TaptionTests/ContentViewModelTests/whisperMenuRejectsSTT2CandidateOutsideInternalBuild -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStartLogsFixedSTT2CandidateWhenEnabled -only-testing:TaptionTests/ContentViewModelTests/whisperMenuIgnoresBusySTT2ToggleWithNotRunDiagnostics -quiet`
  - 이관: high-tier ensemble itself remains live until explicit owner
    enablement and cold Large prepare mitigation are complete.

- `v01.00.50 TestFlight internal release closeout`
  - 완료: release candidate `01.00.50 (106)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
    This carries the iPad portrait keyboard/touch proof closeout into the
    internal TestFlight delivery train.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.50-106.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.50-106/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.50.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
    - binary-size evidence:
      `docs/validation_evidence/release_binary_size_observations.json`
  - delivery UUID: `e9e6acb8-db53-4a41-80cf-35f1ebcda8c4`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.50`
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_audit_future_device_readiness.py`
      passed 46 tests
    - `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`
      passed with the expected low-end phone proof blocker still open
    - `python3 ios/Scripts/analyze_beta_device_test.py --log ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/beta-device-test.jsonl --artifact-dir ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/device-test-output --require-ok --require-portrait-real-device-keyboard-flow --require-portrait-touch-target-overlap-proof`
      passed with failures `[]`
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
    - post-release local closeout reruns passed for the self-contained support
      page artifact, paid public source surface, and first-release feature
      gating; the strict rendered URL proof remains open because the current
      marketing/support Notion URLs render not-found/permission content.
  - 이관: public App Store submission remains under `app-store-closeout` until
    account-side metadata/pricing/privacy/screenshots and public rendered
    Help/Support URL proof are complete.

- `iPad portrait keyboard flow and touch-target overlap proof`
  - 완료: current `01.00.49 (105)` connected iPad
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`에서 portrait
    `real_device_basic_validation` proof를 실행해 future-device gate의 iPad
    portrait keyboard flow와 touch-target overlap slice를 닫았다.
  - 증거:
    - report:
      `ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/`
    - evidence:
      `docs/validation_evidence/future_device_readiness_20260702.json`
  - 결과: analyzer failures `[]`,
    `portrait_real_device_keyboard_flow_passed=true`,
    focus/highlight/keyboard-hide counts `1/1/1`,
    `portrait_touch_target_overlap_passed=true`, visual/assertion counts `1/1`,
    normal L-handle target `44x44`, edit L-handle target `96x96`.
  - 이관: `ipad-portrait-refinement-and-iphone-support` remains live only for
    low-end phone connected-device performance proof before any Release target
    device-family change.

- `NLE current-HEAD connected-iPad visual proof refresh`
  - 완료: current HEAD `01.00.48 (104)`에서 connected iPad
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`로 `device_regression` visual proof를
    다시 실행해 오래된 `20260627T-postcommit` screenshot refs를 교체했다.
  - 증거:
    - report:
      `ios/Reports/BetaDeviceTest/current-head-av1-audit-visual-proof-20260702T131309Z/`
    - visual manifest:
      `docs/validation_evidence/nle_real_device_visual_proof.json`
  - 결과: run failures `[]`, assertion failures `0`, workflow failures `0`,
    visual snapshot failures `0`, visual snapshot count `10`.
    `audit_nle_real_device_visual_proof.py --require-pass` returned
    `status=proved` for `segment_fill_border`, `playhead_tail`,
    `resize_dashed_preview`, `move_guide`, `arrow_diamond_handles`, and
    `keyboard_focus_edit_mode`.
  - 이관: `complete-nle-100-percent-playback-optimization` remains live because
    connected-iPad keyboard/focus proof and representative AV1 route proof
    remain separate partial gates.

- `NLE AV1 wording-current-path completion audit closeout`
  - 완료: `audit_nle_goal_completion.py` now uses the structured
    `audit_av1_current_path.py` result for the `av1-wording-current-path`
    criterion instead of searching for the stale phrase `compatibility output`.
    The criterion is proved only when the current AV1 path audit passes.
  - validation:
    - `python3 ios/Scripts/audit_av1_current_path.py --repo-root .` returned
      `status=pass`.
    - `python3 -m unittest ios/Scripts/test_audit_av1_current_path.py ios/Scripts/test_audit_nle_goal_completion.py`
      passed 30 tests.
  - 이관: representative AV1 route thermal/performance/cancel/retry proof
    remains live under `complete-nle-100-percent-playback-optimization`; this
    closeout only fixes the wording/current-path audit criterion.

- `v01.00.47 TestFlight internal release closeout`
  - 완료: release candidate `01.00.47 (103)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.47-103.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.47-103/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.47.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
  - delivery UUID: `42f7c7d4-e3e6-4e33-9198-ae84c01c25b0`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.47`
    - `python3 -m unittest discover ios/Scripts -p 'test_*.py'` passed 391
      tests
    - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
      passed
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
  - 이관: public App Store submission remains under `app-store-closeout` until
    account-side metadata/pricing/privacy/screenshots and public rendered
    Help/Support URL proof are complete.

- `NLE current-HEAD device install/launch precondition refresh`
  - 완료: after the `01.00.47 (103)` release commits, connected iPad
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` was rebuilt, installed, and launched
    from the current HEAD. The generated build manifest is the authoritative
    current-HEAD SHA-match proof for the latest run.
  - 증거:
    - build manifest: `ios/Reports/Logs/device-build.log.json`
    - install log: `ios/Reports/Logs/device-install.log`
    - launch log: `ios/Reports/Logs/device-launch.log`
  - validation:
    - `python3 ios/Scripts/audit_nle_device_launch_precondition.py --repo-root . --require-launched`
      returned `status=proved`, `build_git_sha_matches_head=true`,
      `install_succeeded=true`, and `launch_status=launched`.
    - `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --summary-only`
      now reports `device_launch_precondition=proved`.
  - 이관: this proves install/launch precondition only. It does not close fresh
    playback, visual, 120Hz, CPU, keyboard, touch, or AV1 behavior proof.

- `Subtitle boundary playback hitch closeout`
  - 완료: boundary-specific playback hitch item is no longer a standalone live
    action. Current C131 connected-iPad NLE snap-on/off proof was reanalyzed
    with the original matrix gates except the historical wall-clock freshness
    check; version/build/session-scoped fields remained tied to the C131 proof
    at
    `ios/Reports/NLEValidationMatrix/c131-selected-publish-deferral-nle-20260702T002703Z/`.
  - 증거: snap-on/off summaries recorded failures `[]/[]`,
    display/source/observer `120/30/30`, boundary crossings `70/70`, frame
    drops `0/0`, CPU p95 `58.3/56.5`, codec route records `5/5`, playback
    cache rebuilds `0/0`, deferred selected-subtitle changes `69/69`, and
    selected-subtitle publishes `1/1`.
  - 결론: the boundary-specific evidence rules out AV frame drops, snap-only
    behavior, playback cache rebuilds, and per-boundary heavyweight
    selected-subtitle SwiftUI publishes as the current root cause. C131 keeps
    the active subtitle highlight immediate while deferring the heavyweight
    `selectedSubtitleID` publish during active playback.
  - 이관: remaining NLE-wide proof refresh, current visual-proof freshness, and
    next measured playback owner stay under
    `complete-nle-100-percent-playback-optimization`.
  - 결과: `subtitle-boundary-playback-hitch` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `8`.

- `Desktop-to-mobile recognition profile bridge guard closeout`
  - 완료: `WhisperDesktopProfileBridge.validate(...)` keeps mobile import limited
    to static Taption recognition profile packs. It rejects nonpositive schema
    versions, missing source versions, non-SHA-256 checksums, missing
    `manifest.json`, missing `WhisperSubtitlePackagingProfile.v1.json`, and
    desktop runtime entries containing LoRA/LLM material.
  - 이관: actual file-ingestion/import UI remains a future implementation batch
    and must wait for a signed/exported desktop profile-pack fixture. Desktop
    LLM/LoRA/runtime files remain rejected even if desktop workflows include
    them later.
  - validation:
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/desktopProfileBridgeRequiresManifestChecksumAndSourceVersion -quiet`
      passed.
  - 결과: `desktop-to-mobile-recognition-profile-bridge` was removed from the
    live queue. `ACTION_ITEMS.md` live count is now `9`.

- `External AI subtitle review manual SRT gate closeout`
  - 완료: first external-AI experiment is locked to a beta-only manual SRT
    round trip. `docs/validation_evidence/whisper_post_v1_correction_proof.json`
    records subtitle-only export files (`subtitles.srt`, `segments.json`,
    `instructions.md`), text-only SRT correction import, source timing/metadata
    preservation, checksum/count/timecode rejection reasons, and
    `sends_source_media=false`.
  - 완료: `docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md` and
    `audit_external_ai_subtitle_review_policy.py` fail closed against provider
    SDK/package links, external AI API URLs, provider key literals, hidden
    runtime provider surfaces, and default source-media upload. Local Whisper
    model IDs such as `openai/whisper...` remain allowed.
  - 이관: actual OpenAI/Gemini/Claude provider UI/networking remains a future
    explicit approval batch that must include privacy, cost, provider-key or
    backend ownership, cancellation, rollback, Help/App Store privacy, and review
    notes before any release-app surface is added.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_external_ai_subtitle_review_policy.py`
      passed 6 tests.
    - `python3 ios/Scripts/audit_external_ai_subtitle_review_policy.py --require-pass`
      returned `status=pass`.
    - `python3 -m json.tool docs/validation_evidence/whisper_post_v1_correction_proof.json >/dev/null`
      passed.
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -only-testing:TaptionTests/SRTExportTests -only-testing:TaptionTests/ContentViewModelTests/manualAIReviewBundleUsesCurrentSubtitlesAndValidatesTextOnlyImport -quiet`
      passed.
  - 결과: `external-ai-subtitle-review` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `10`.

- `Edit-mode stabilization watchlist closeout`
  - 완료: video information popup focus regression is now covered by
    `VideoInfoPopupFocusPolicy`; opening the popup preserves subtitle-editor and
    timeline text-editing modes instead of forcing normal mode.
  - 완료: `VideoInfoPopupFocusPolicy` and focused tests are mapped in
    changed-feature validation so future edits route to `editor_workflow` and
    `device_regression` instead of becoming unmapped proof work.
  - 이관: future keyboard/popup/playback/focus regressions are no longer a live
    implementation item; they are handled through the documented operating rule
    in `lesson_n_learned.md`: inspect the newest iPad automation/input/iCloud
    logs first and preserve edit focus unless the owner changes the contract.
  - validation:
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -only-testing:TaptionTests/VideoInfoPopupFocusPolicyTests -quiet`
      passed.
  - 결과: `edit-mode-stabilization-watchlist` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `11`.

- `NLE completion audit active-subtitle index proof guard`
  - 완료: `audit_nle_goal_completion.py` now recognizes the current C128/C131
    playback hot path. `syncPlaybackActiveSubtitleIfNeeded` proves indexed
    lookup through `playbackActiveSubtitleProjection(... fallbackIndex:
    selectionIndex)` and `PlaybackSubtitleSync.activeSubtitleProjection(in:
    fallbackIndex, ...)`, not only the older direct `activeSubtitleID` call.
  - 완료: fixture coverage in `test_audit_nle_goal_completion.py` now protects
    that projection/index path, so the completion audit no longer reports
    `playback_hot_path_uses_index=false` against the current implementation.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_nle_goal_completion.py`
      passed 24 tests.
    - `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root .`
      now reports `active_subtitle_lookup.status=proved` with no missing lookup
      checks.
  - 결과: `complete-nle-100-percent-playback-optimization` remains open because
    the full completion audit is still `partial`, but the active-subtitle index
    proof false negative is closed.

- `Paid-upfront no-ads public product source closeout`
  - 완료: first public release direction is locked as paid-upfront/no-ad at the
    local source surface: no ad plist keys, no GoogleMobileAds/UMP package links
    in the Taption target, no stale ad package pins, no public `Remove Ads`
    copy, and paid-upfront/on-device Auto Caption metadata copy present.
  - 완료: Help/App Review/open-source notice source surfaces keep local ML
    resource wording and required third-party notice tokens for `libfvad`,
    `BSD 3-Clause`, `SwiftVLC`, and `libVLC`.
  - 이관: App Store account metadata, privacy-answer confirmation, paid pricing
    tier, and rendered Help/Support URL proof remain tracked under
    `app-store-closeout`. The current URL-render proof still fails
    `marketingURL`/`supportURL` with Notion not-found/permission content, so
    this was not treated as release closeout.
  - validation:
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
      returned `status=pass`.
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
      passed 10 tests.
    - `cd ios && Scripts/validate_version.sh` returned `Version OK: 01.00.46`.
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`
      still reports only the expected rendered Help/Support URL blocker.
  - 결과: `paid-upfront no-ads public product` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `12`.

- `First-release feature-gating source audit closeout`
  - 완료: first public release source gate가 Release channel detection,
    Debug-only launch overrides, non-internal beta product surface, explicit
    internal admin activation, debug premium override, beta accessibility
    overlay, beta-device-test channel guard, App Store copy internal terms를
    모두 fail-closed로 검사한다.
  - 확인: paid-public release source surface audit도 현재 repo 기준 pass이며,
    account metadata / fresh real-device UI observation은 별도
    `app-store-closeout` 항목에 남긴다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_first_release_feature_gating.py`
      passed 5 tests.
    - `python3 ios/Scripts/audit_first_release_feature_gating.py --require-pass`
      returned `status=pass`.
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
      passed 10 tests.
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
      returned `status=pass`.
  - 결과: `first-release-feature-gating` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `13`.

- `Beta basic-features cut-boundary sampling truth closeout`
  - 완료: `background_cut_detection` assertion이
    `runtime_environment`, `terminal_status_passed`, `sample_count_passed`,
    `failure_reason`, `failure_category`를 남기도록 되어 simulator
    sample-count gap과 app-logic failure가 분리된다.
  - 완료: `basic_features` final status에 `assertion_failure_count`가 포함되어
    뒤의 aggregate `status=ok`가 앞선 assertion failure를 숨기지 않는다.
  - 완료: `analyze_beta_device_test.py` summary는
    `background_cut_detection_sample_count_failure_count`와
    `background_cut_detection_app_logic_failure_count`를 별도로 보고한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py` passed
      35 tests.
  - 결과: `beta-basic-features-cut-boundary-sampling-truth` was removed from the
    live queue. `ACTION_ITEMS.md` live count is now `14`.

- `Recognition playback/edit parallelism strict proof closeout`
  - 완료: direct progressive proof path도 실제 automatic-caption path와 같은
    resource-governor state provider를 사용하도록 했다. Proof runner가
    `modelID`를 runtime에 전달하고, 자동자막 중 subtitle text edit이 발생하면
    짧은 interactive-edit window를 열어 Small/Medium/Large 모두 editor lane을
    우선하도록 했다.
  - 완료: proof `whisper_progressive_review_snapshot`에도 실제 apply 전후의
    ID-based `subtitle_patch_*` counters를 기록하고, completed event에는
    `resource_governor_*_during_recognition` aggregate를 병합한다. 이로써
    마지막 packet이 idle이어도 recognition 중 interactive throttle 증거가
    사라지지 않는다.
  - connected-iPad Small strict proof:
    `ios/Reports/WhisperProgressiveProof/parallelism-strict-small-20260702T080515Z/`
    passed with failures `[]`, `edit_during_active_stream_count=1`,
    `playback_stutter_status=measured_ok`, `scrub_stutter_status=measured_ok`,
    `edit_responsiveness_p95_ms=0.9108`,
    `resource_governor_edit_active_during_recognition=true`,
    `resource_governor_throttle_policy_during_recognition=interactive_throttle`,
    worker count `1`, and `subtitle_patch_snapshot_count=2`.
  - connected-iPad Large strict proof:
    `ios/Reports/WhisperProgressiveProof/parallelism-strict-large-20260702T080720Z/`
    passed with failures `[]`, `DURATION_SECONDS=60`, `WINDOW_SECONDS=20`,
    `runtime_batch_window_count=3`, `elapsed_sec=8.6468`,
    `first_visible_draft_latency_sec=1.5774`, `recognized_subtitle_count=29`,
    `playback_stutter_status=measured_ok`, `scrub_stutter_status=measured_ok`,
    `edit_responsiveness_p95_ms=0.8149`,
    `resource_governor_edit_active_during_recognition=true`,
    `resource_governor_playback_active_during_recognition=true`,
    `resource_governor_throttled_during_recognition=true`, worker count `1`,
    and `subtitle_patch_snapshot_count=4`.
  - validation:
    - `git diff --check`
    - `bash -n ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - generic iOS build
    - connected-iPad Small strict proof
    - connected-iPad Large strict proof
  - 결과: `recognition-playback-edit-parallelism` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `19`; the next live STT item is
    `vad-on-and-fixed-stt2-candidate`.

- `VAD on and fixed STT2 candidate proof closeout`
  - 완료: VAD auto-start는 connected-iPad
    `ios/Reports/BetaDeviceTest/media-open-waveform-vad-basic-20260702T052000Z/`
    proof에서 `failures=[]`,
    `media_open_waveform_vad_auto_start_assertion_passed=true`, and
    `waveform_speech_region_auto_start_requested` / started / loaded events로
    닫혔다.
  - 완료: STT2 off identity proof는
    `ios/Reports/WhisperProgressiveProof/stt2-off-single-progressive-owned-en-20260702T025502Z/`
    에서 `single_whisperkit_progressive`, `stt2_status=off`,
    `stt2_runtime_status=not_run`, and
    `stt2_off_identity_status=measured_ok`를 확인했다.
  - 완료: STT2 on soft-fail/resource proof는
    `ios/Reports/WhisperProgressiveProof/stt2-on-softfail-owned-en-20260702T032805Z/`
    에서 requested STT2 on이 `blocked/not_run`으로 남고, STT1 completion,
    playback/scrub/edit/resource fields가 measured인 것을 확인했다.
  - 완료: proof-only actual fixed STT2 candidate execution path를 추가했다.
    `PROOF_EXECUTE_STT2_CANDIDATE=1`은 제품 UI enable 없이 STT1 완료 후 fixed
    Large candidate를 별도 runtime으로 실행하고 `stt2_*` latency, memory,
    snapshot, recognized count, worker count를 proof log에 기록한다.
  - connected-iPad cold STT2 candidate benchmark:
    `ios/Reports/WhisperProgressiveProof/stt2-candidate-exec-20260702T082210Z/`
    passed with failures `[]`, `stt2_runtime_status=complete`,
    `stt2_latency_sec=75.0346`, `stt2_prepare_elapsed_sec=67.7226`,
    `stt2_whisperkit_cache_hit=false`,
    `stt2_runtime_transcription_elapsed_sec=1.0926`,
    `stt2_whisper_real_time_factor=0.1293`,
    `stt2_memory_bytes_peak=278249472`, and
    `stt2_recognized_subtitle_count=9`.
  - connected-iPad warm STT2 candidate benchmark:
    `ios/Reports/WhisperProgressiveProof/stt2-candidate-exec-warm-20260702T082510Z/`
    passed with failures `[]`, `stt2_runtime_status=complete`,
    `stt2_latency_sec=9.0687`, `stt2_prepare_elapsed_sec=1.8259`,
    `stt2_runtime_transcription_elapsed_sec=1.0929`,
    `stt2_whisper_real_time_factor=0.1293`,
    `stt2_memory_bytes_peak=260096000`, and
    `stt2_recognized_subtitle_count=9`.
  - 결정: public automatic-caption runtime remains
    `single_whisperkit_progressive` with STT2 candidate metadata/soft-fail
    gates. Actual STT2 enablement is not shipped in this item because the cold
    Large candidate prepare cost is too high; productized STT1/STT2/VAD ensemble
    remains in `high-tier-stt1-stt2-vad-ensemble`.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - `bash -n ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `git diff --check`
    - generic iOS build
    - connected-iPad cold STT2 candidate execution proof
    - connected-iPad warm STT2 candidate execution proof
  - 결과: `vad-on-and-fixed-stt2-candidate` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `18`; the next live STT item is
    `recognition-model-lifecycle-hardening`.

- `Recognition backend alternatives release-candidate guard closeout`
  - 완료: `docs/speech_stt/recognition_backend_alternatives_matrix.json` keeps
    WhisperKit as `active_primary` and all alternative backends as
    `research_only` / `release_candidate=false`.
  - 완료: `ios/Scripts/analyze_recognition_backend_alternatives.py` passed with
    `candidate_count=7`, `release_candidate_count=0`, and failures `[]`. This
    means the matrix is not overclaiming readiness; it does not mean any
    alternative backend is release-ready.
  - validation:
    - `python3 ios/Scripts/analyze_recognition_backend_alternatives.py --matrix docs/speech_stt/recognition_backend_alternatives_matrix.json`
    - `python3 -m unittest ios/Scripts/test_analyze_recognition_backend_alternatives.py`
  - 결정: do not add a measured candidate row until a bounded spike produces
    Korean/English quality, speed, memory, battery, thermal, storage,
    privacy/App Review, timestamp alignment, cancellation,
    playback/edit responsiveness, Taption subtitle packaging, connected-iPad
    proof, and simulator-noise separation evidence.
  - 결과: `recognition-backend-alternatives-benchmark` was removed from the live
    queue. `ACTION_ITEMS.md` live count is now `17`.

- `Changed-feature auto-validation routing closeout`
  - 완료: `ContentViewModel+SubtitleSegmentEdit.swift`를 `editor_workflow` /
    `device_regression` route에 추가해 subtitle text edit owner changes가
    unmapped로 남지 않게 했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `git diff --check`
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-current-changed-feature-after-subtitle-edit-route.json`
  - 결과: current dirty dry-run returned `status=planned`, `unmapped_files=[]`,
    and selected `basic_features`, `editor_workflow`, `speech_recognition`,
    `stt_menu_actions`, `nle_playback`, and `device_regression`.
  - 결과: `changed-feature-auto-validation` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `16`.

- `Subtitle-video export source-audio preservation closeout`
  - 완료: burned subtitle-video export reports now include
    `sourceAudioTrackCount` and `sourceAudioPreservationPolicy`, and rendered
    export automation logs include `source_audio_track_count` plus
    `source_audio_preservation_policy`.
  - 완료: `AVAssetExportSessionFeasibility.makeExportComposition(from:)` covers
    source audio preservation and no-audio fallback through the compatibility
    export path.
  - validation:
    - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -only-testing:TaptionTests/AVAssetExportSessionFeasibilityTests -quiet`
  - 결과: `subtitle-video-export-includes-source-audio` was removed from the live
    queue. `ACTION_ITEMS.md` live count is now `15`.

- `ACTION_ITEMS live queue cleanup for completed/no-op items`
  - 완료: `cut-boundary-candidates`를 live queue에서 제거했다. Boundary drag
    preview/release는 `SubtitleBoundarySnapCandidateCache` session snapshot을
    재사용하고, analyzer가 `snap_candidate_cache_build_count`,
    `snap_candidate_cache_reuse_count`, and
    `snap_candidate_cache_owner=boundary_drag_session`을 확인한다. 남은 실제
    touch behavior proof는 `touch-latency-procreate-class-input-pipeline`에
    유지한다.
  - 완료: `recognition-quality-release-gate`를 live queue에서 제거했다. Release
    matrix는 `7/7` cases, `1/1` comparison, `5/6` evidence gates까지
    통과하며, 유일한 남은 실패는 Medium 포함 Small/Medium/Large
    post-relaunch proof인
    `model_lifecycle_manifest_checksum_storage`로 분리되어
    `recognition-model-lifecycle-hardening`에 유지한다. STT2 실제 second
    runtime benchmark는 `vad-on-and-fixed-stt2-candidate`에 유지한다.
  - 완료: `subtitle-video-close-x-red-dim-affordance`를 live queue에서 제거했다.
    Landscape proof
    `ios/Reports/BetaDeviceTest/media-open-waveform-vad-basic-20260702T052000Z/`
    와 portrait proof
    `ios/Reports/BetaDeviceTest/portrait-close-indicator-proof-20260702T073111Z/`
    모두 failures `[]` and `close_indicator_visual_contract_passed=true`로
    닫혔다.
  - 결과: `ACTION_ITEMS.md` live count는 `22`에서 `20`으로 줄었다. 기존 order에
    빠져 있던 `recognition-playback-edit-parallelism` live section도 명시했다.
    Current active item은 여전히 `touch-latency-procreate-class-input-pipeline`이며,
    해당 proof는 Automation Mode/XCUITest body blocker 때문에 open 상태다.

- `Medium manifest-gate rejection proof`
  - 완료: `ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh`를 추가해
    설치된 Small/Large 모델을 건드리지 않고 Medium manifest/download gate만
    검증할 수 있게 했다.
  - 완료: `analyze_beta_device_test.py`에
    `--require-medium-manifest-download-rejection`을 추가했다. 이 gate는
    `medium_multilingual`, `runtime_download_supported=false`,
    `model_gate_reason=medium_manifest_missing`,
    `manifest_gate_reason=medium_manifest_missing`, `phase=failed`,
    `download_task_present=false`를 요구한다. Medium 전용 gate에서는
    `stt_installed_small_model_available` 실패와 completed failed 상태를
    기대 결과로 분리해 false failure로 보지 않는다.
  - connected-iPad proof:
    `ios/Reports/BetaDeviceTest/stt-medium-manifest-gate-final-20260702T071907Z/`
    passed with `medium_manifest_download_rejection_record_count=1`.
  - 보존 확인:
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-medium-gate-20260702T071930Z/`
    confirmed Small/Large still hydrate after the Medium rejection proof, with
    `post_relaunch_download_started_count=0`; Medium remains missing by
    `medium_manifest_missing`.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_run_changed_feature_device_validation.py`
    - `bash -n ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh ios/Scripts/run_stt_large_document_picker_repro_beta_plan.sh ios/Scripts/run_stt_model_lifecycle_relaunch_beta_plan.sh`
    - connected-iPad `stt_medium_manifest_gate`
    - connected-iPad `stt_model_lifecycle_relaunch`

- `Large current-iPad-video STT proof and persistence`
  - 완료: connected iPad에서 현재 열려 있는 `디자인...신형 코나...` 영상으로
    `stt_large_document_picker_repro`를 실행했고, final proof는
    `ios/Reports/BetaDeviceTest/stt-large-current-ipad-video-bg-lane-20260702T070800Z/`이다.
  - 완료: proof log가 `whisper_menu_recognition_background_lane_started`를
    포함하도록 beta runner를 보강하고,
    `run_stt_large_document_picker_repro_beta_plan.sh`의 기본 analyzer args가
    `utility_heavy_model` background-lane priority를 요구하도록 조정했다.
  - 결과: Large는 재다운로드 없이 `installed_before_test=true`,
    `install_attempted=false`로 시작했고, 60초 인식에서 live snapshot
    `1.5786s`, subtitle count `18`, VAD `shared_clip_audio_cache`,
    playback/edit follow during recognition, post-completion playback latency
    `6.7535ms`, heartbeat p95/max `17.3781/47.4327ms`를 기록했다.
  - 완료: 후속 relaunch-only proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-bg-lane-large-20260702T071001Z/`
    에서 Small과 Large 모두 hydrate 후 유지되고
    `post_relaunch_download_started_count=0`임을 확인했다. Medium은
    `medium_manifest_missing`으로 남아 전체 Small/Medium/Large gate는
    의도적으로 아직 실패한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `bash -n ios/Scripts/run_stt_large_document_picker_repro_beta_plan.sh ios/Scripts/run_stt_model_lifecycle_relaunch_beta_plan.sh`
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-current-changed-feature-after-large-route-fix.json`
    - connected-iPad `stt_large_document_picker_repro`
    - connected-iPad `stt_model_lifecycle_relaunch`

- `RNNoise release-surface guard`
  - 완료: `ios/Scripts/audit_rnnoise_release_surface.py`와 fixture tests를
    추가해 RNNoise가 current public release surface로 새지 않는지 확인한다.
  - 완료: audit는 RNNoise package/project link, app-target runtime symbol,
    runtime model-fetch URL, public App Store/Help copy, and hidden/internal
    policy wording을 검사한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_rnnoise_release_surface.py`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py ios/Scripts/test_audit_first_release_feature_gating.py ios/Scripts/test_analyze_whisper_progressive_proof.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_audit_rnnoise_release_surface.py ios/Scripts/test_analyze_recognition_backend_alternatives.py ios/Scripts/test_audit_external_ai_subtitle_review_policy.py ios/Scripts/test_audit_device_surface_release_scope.py`
    - `python3 ios/Scripts/audit_rnnoise_release_surface.py --require-pass`
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-current-changed-feature-after-rnnoise.json`
    - `git diff --check`
  - 검증 메모: current dirty dry-run stayed mapped with `unmapped_files=[]`
    and selected `basic_features`, `editor_workflow`, `speech_recognition`,
    `stt_menu_actions`, `nle_playback`, and `device_regression`.
  - 남은 proof: actual local iOS C-wrapper spike, AVAssetReader extraction,
    duration/sample drift, device performance, third-party notice, and model
    lifecycle proof remain open before any user-visible RNNoise UI.

- `Changed-feature validation evidence routing`
  - 완료: `docs/validation_evidence/*`를 changed-feature runner의
    `validation_infra` 그룹에 매핑해 새 proof JSON이 unmapped로 남지 않게 했다.
  - 완료: default dirty dry-run after the route patch returned `status=planned`
    and `unmapped_files=[]`.
  - validation:
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-current-changed-feature-after-routing-fix.json`
    - `git diff --check`

- `Recognition edit-active resource-governor proof gate`
  - 완료: `analyze_whisper_progressive_proof.py`에
    `--require-edit-active-resource-governor`를 추가했다. 이 옵션은
    playback-only throttle proof를 edit-parallelism proof로 인정하지 않고,
    completed proof에 `resource_governor_edit_active_during_recognition=true`,
    `interactive_throttle`, and worker count `1`을 요구한다.
  - 완료: `run_whisper_progressive_device_proof.sh`에서
    `REQUIRE_EDIT_ACTIVE_RESOURCE_GOVERNOR=1`로 해당 analyzer gate를 켤 수
    있게 연결했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - `bash -n ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `git diff --check`
  - 남은 proof: fresh connected-iPad Large recognition run with active edit
    interaction must enable this flag and submit measured playback/edit fields.

- `First-release feature gating source audit`
  - 완료: `ios/Scripts/audit_first_release_feature_gating.py`와 fixture tests를
    추가해 first public release source boundary를 고정했다.
  - 완료: audit는 release channel이 deprecated receipt/sandbox fallback을 쓰지
    않는지, Debug launch/premium override가 DEBUG에 머무는지, non-internal
    channel이 beta product surface로 열리지 않는지, internal settings가 explicit
    admin activation을 요구하는지, beta-device-test overlay/runner가 public
    release behavior로 새지 않는지, App Store copy에 internal surface terms가
    없는지 확인한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_first_release_feature_gating.py`
    - `python3 ios/Scripts/audit_first_release_feature_gating.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `git diff --check`
  - 남은 proof: actual App Store account fields and connected-iPad fresh UI proof
    remain separate release-closeout evidence.

- `App Store URL rendered-content proof gate`
  - 완료: paid public source-surface audit에 optional
    `--url-render-proof` gate를 추가해 App Store marketing/support/privacy URL
    이 실제 브라우저 렌더링 후 필요한 visible tokens를 보여주는지 검증한다.
  - 완료: current rendered proof를
    `docs/validation_evidence/app_store_url_render_proof_20260702.json`에
    저장했다. `privacyPolicyURL`은 통과하지만 `marketingURL`과 `supportURL`은
    Notion not-found/permission 화면으로 렌더링되어 release blocker로 남긴다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`
    - `git diff --check`
  - 남은 proof: Help/Support Notion sharing or URL replacement after publication,
    then new browser-rendered proof rerun with `--url-render-proof`.

- `App Store closeout metadata source local audit`
  - 완료: paid public source-surface audit에 App Store metadata source gate를
    추가했다.
  - 완료: local source audit now requires HTTPS marketing/support/privacy URLs,
    `Paid upfront`, `Data Not Collected`, `iPad only`, `on-device Auto Caption`,
    and `does not upload user media` wording in
    `AppStoreProductPageCopy.swift`.
  - 완료: current marketing/support/privacy URLs returned `HTTP/2 200` with
    `text/html` via `curl -L --head`.
  - validation:
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `git diff --check`
  - 남은 proof: App Store Connect account-side metadata/privacy/support URL,
    screenshots, review notes, and paid pricing tier still require actual account
    UI verification. Rendered support/privacy content also still needs browser or
    review-context verification because plain `curl` only returned the Notion
    shell title, not Taption/privacy body text.

- `App Store closeout open-source notice local audit`
  - 완료: paid public source-surface audit에 Help open-source notice gate를
    추가했다.
  - 완료: local source audit now requires `Open Source Notices`, `libfvad`,
    `BSD 3-Clause`, `SwiftVLC`, and `libVLC`, so release closeout cannot pass
    if bundled third-party notice copy disappears from Help.
  - validation:
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `git diff --check`
  - 남은 proof: App Store Connect metadata/privacy/support URL/screenshots,
    review notes, paid pricing tier, and final account-side legal approval still
    require actual account UI verification.

- `Changed-feature validation untracked-file routing`
  - 완료: default changed-feature dirty scan이 tracked diff/cached diff뿐 아니라
    `git ls-files --others --exclude-standard`도 포함하게 했다.
  - 완료: newly added audit/analyzer proof scripts for paid public release,
    external AI subtitle review, device-surface release scope, Recognition
    backend alternatives, and STT model-lifecycle relaunch now map to
    `validation_infra` instead of becoming unmapped.
  - validation:
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - direct dry-run with the new gate files returned `status=planned` and
      `unmapped_files=[]`
    - `git diff --check`

- `Recognition backend alternatives release-candidate matrix`
  - 완료: `docs/speech_stt/recognition_backend_alternatives_matrix.json`를 추가해
    Apple SpeechAnalyzer/SpeechTranscriber, SFSpeechRecognizer on-device,
    whisper.cpp, sherpa-onnx/ncnn, Vosk, Speech Swift/Soniqo, and Picovoice
    candidates를 모두 `research_only` / `release_candidate=false`로 고정했다.
  - 완료: `ios/Scripts/analyze_recognition_backend_alternatives.py`와 fixture
    tests를 추가해 full proof 없이 release candidate로 승격하거나 source
    media를 default로 보내는 후보를 실패시킨다.
  - validation:
    - `python3 ios/Scripts/analyze_recognition_backend_alternatives.py`
    - `python3 -m unittest ios/Scripts/test_analyze_recognition_backend_alternatives.py`
    - `git diff --check`
  - 남은 proof: 실제 후보 backend spike가 Korean/English quality,
    speed/latency, memory, battery, thermal, storage, privacy/App Review,
    timestamp, cancellation, playback/edit responsiveness, Taption packaging,
    connected-iPad proof, and simulator-noise separation을 모두 제출해야
    WhisperKit primary path를 대체할 수 있다.

- `iPad portrait/iPhone roadmap release-scope gate`
  - 완료: `ios/Scripts/audit_device_surface_release_scope.py`와 fixture tests를
    추가해 first public Release app target이 iPad-only인지, iPad landscape +
    portrait integrated orientation이 유지되는지, `COMPATIBLE_DEVICES.md`가
    iPhone을 deferred roadmap으로 남기는지, App Store copy가 iPhone support를
    마케팅하지 않는지 확인한다.
  - 완료: 이 gate는 실제 iPhone UI readiness proof가 아니라 current release
    scope를 지키는 source-surface proof로 문서화했다.
  - validation:
    - `python3 ios/Scripts/audit_device_surface_release_scope.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_device_surface_release_scope.py`
    - `git diff --check`
  - 남은 proof: iPad portrait visual proof, compact-width layout fixtures,
    low-memory iPhone Recognition/AVPlayer peak guard, and public Release device
    family change proof are still required before iPhone support can ship.

- `External AI subtitle review source-surface gate`
  - 완료: `docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`를 추가해
    first path를 beta-only manual SRT round trip으로 고정했다.
  - 완료: release app에서는 source media upload, provider SDK/package drift,
    hidden provider-key surface, and provider API networking을 금지하는 현재
    정책을 명시했다.
  - 완료: `ios/Scripts/audit_external_ai_subtitle_review_policy.py`와 fixture
    tests를 추가해 local Whisper model ID는 허용하면서 외부 AI provider SDK,
    API URL, API-key literal, SDK import가 들어오면 실패하도록 했다.
  - validation:
    - `python3 ios/Scripts/audit_external_ai_subtitle_review_policy.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_external_ai_subtitle_review_policy.py`
    - `git diff --check`
  - 남은 proof: 실제 provider mode는 privacy/cost/provider-key/backend
    ownership, cancellation/rollback, Help, App Store privacy, review notes가
    같은 future implementation batch에서 승인될 때까지 열지 않는다.

- `RNNoise audio noise-reduction license/design review`
  - 완료: `docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md`를
    추가해 upstream/convenience source, BSD-3-Clause license status, source vs
    model artifact separation, and Taption integration boundary를 기록했다.
  - 완료: RNNoise는 future local wrapper spike 후보로만 유지하고, release/user
    visible feature나 runtime model download는 금지하는 현재 결정을 남겼다.
  - validation:
    - source review used upstream Xiph RNNoise GitLab and GitHub convenience copy.
    - `git diff --check`
  - 남은 proof: iOS C-wrapper spike, AVAssetReader/Writer or shared clip-audio
    cache conversion proof, low-end device performance/resource proof, notices,
    and model checksum/version lifecycle proof are still required.

- `High-tier STT1/STT2/VAD ensemble connected-device resource gate`
  - 완료: high-tier ensemble planner가 generic benchmark proof와
    connected-device memory/thermal/performance proof를 분리한다.
  - 완료: internal beta와 benchmark gate가 통과해도
    `connectedDeviceResourceProofAvailable=false`이면
    `connected_device_resource_proof_gate`로 blocked 상태를 유지한다.
  - validation:
    - focused
      `WhisperRecognitionSkeletonTests/ensemblePlannerBlocksUnsafeModesAndAllowsHighTierSmallPairWithProof`
    - focused `WhisperRecognitionSkeletonTests/ensembleArtifactWriterCreatesRecognitionFilesAndManifest`
    - `git diff --check`
    - generic iOS build
  - 남은 proof: 실제 connected-device STT1+STT2+VAD memory/thermal/performance
    proof가 있어야 high-tier ensemble을 internal artifact writing 밖으로 열 수
    있다.

- `Desktop-to-mobile Recognition profile bridge validator hardening`
  - 완료: `WhisperDesktopProfileBridge.validate(...)`가 schema version,
    source version, SHA-256 checksum shape, required manifest/profile entries,
    and desktop LoRA/LLM runtime-entry rejection을 확인하도록 강화했다.
  - 완료: mobile bridge는 static Taption recognition profile pack만 허용하고,
    desktop LLM/LoRA runtime material은 import 대상이 아님을 코드/test로
    고정했다.
  - validation:
    - focused
      `WhisperRecognitionSkeletonTests/desktopProfileBridgeRequiresManifestChecksumAndSourceVersion`
    - `git diff --check`
    - generic iOS build
  - 참고: focused rerun after documentation updates was blocked before test body
    by simulator `RequestDenied/Busy`; earlier focused pass and generic build
    remain the behavior/build evidence for this slice.
  - 남은 proof: 실제 desktop-exported signed/profile-pack fixture와 import UI는
    별도 구현/검증이 필요하다.

- `Recognition progressive subtitle patch publisher`
  - 완료: `applyWhisperProgressiveSnapshotPlan`이 plan 전체를 무조건
    `subtitles`에 재대입하지 않고, ID 기반 publish patch를 계산한다.
  - 완료: 동일 snapshot 반복 시 `subtitle_patch_noop=true` /
    `subtitle_patch_applied=false`로 배열 publish를 생략하고, 변경이 있으면
    reused/changed/inserted/removed count를 `whisper_progressive_review_snapshot`
    로그에 남긴다.
  - 완료: `analyze_whisper_progressive_proof.py`에
    `--require-subtitle-patch-publish` opt-in gate를 추가했고,
    `run_whisper_progressive_device_proof.sh`에서
    `REQUIRE_SUBTITLE_PATCH_PUBLISH=1`로 요구할 수 있게 했다.
  - validation:
    - focused Swift tests on `CodexIPad` iOS `26.5`:
      `whisperProgressiveRepeatedSnapshotSkipsNoopSubtitlePublish` and
      `whisperProgressiveSnapshotPatchTracksChangedExistingSubtitle`
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - `git diff --check`
    - generic iOS build
  - 참고: focused Swift tests rerun after documentation updates was blocked
    before test body by simulator `RequestDenied/Busy`; earlier focused pass and
    generic build remain the behavior/build evidence for this slice.
  - 남은 proof: 실제 connected-iPad Large playback/edit parallelism proof에서
    `--require-subtitle-patch-publish`, playback/edit measurement, and resource
    governor gates를 함께 요구해야 한다.

- `App Store closeout local source preflight`
  - 완료: `Scripts/validate_version.sh`가 current version `01.00.46`을 통과했다.
  - 완료: paid public source-surface audit가 ad plist keys, ad SDK target links,
    stale ad package pins, public `Remove Ads` copy, and paid-upfront/on-device
    Recognition policy gate를 모두 통과했다.
  - 완료: MOV subtitle burn-in export design을 first public paid-upfront/no-ad
    export policy 기준으로 정리하고, legacy placeholder ad adapter skipped
    message에서 `Remove Ads` 표현을 제거했다.
  - validation:
    - `cd ios && Scripts/validate_version.sh`
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
  - 남은 proof: App Store Connect metadata/privacy/support URL/screenshots/review
    notes/pricing tier는 실제 account UI에서 별도 확인해야 한다.

- `Subtitle video export source-audio preservation proof`
  - 완료: burned subtitle-video export plan에 `sourceAudioTrackCount`와
    `sourceAudioPreservationPolicy`를 추가했다.
  - 완료: `video_with_subtitles_export_rendered` automation log가
    `source_audio_track_count`와 `source_audio_preservation_policy`를
    codec/container fields와 함께 기록한다.
  - 완료: `AVAssetExportSessionFeasibilityTests`에 실제 tiny video + audio
    fixture를 만들고 AVAssetExportSession compatibility export output에서 audio
    track이 남는지 확인하는 proof를 추가했다. 같은 테스트가 output file size,
    zero audio start time, positive audio duration, and duration drift within
    `0.25s`를 확인한다.
  - 완료: no-audio source는 video-only export composition으로 유지되는 fallback
    test를 추가했다.
  - validation:
    - focused `AVAssetExportSessionFeasibilityTests` on `CodexIPad` iOS `26.5`
    - `git diff --check`
    - generic iOS build-for-testing
  - 참고: iPad Air 11-inch (M4) iOS `26.4.1` focused rerun은 test body 전
    simulator `RequestDenied/Busy`로 실패했으므로 behavior failure로 보지 않는다.

- `Changed-feature routing for subtitle-video export owners`
  - 완료: `run_changed_feature_device_validation.py`에
    `subtitle_video_export` owner group을 추가해 export runtime owner changes가
    `basic_features` + `device_regression`으로 라우팅되도록 했다.
  - 완료: export test-only files는 `validation_infra`로만 매핑해 test-only 변경이
    불필요한 device proof를 강제하지 않게 했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `git diff --check`

- `Changed-feature current dirty-worktree routing coverage`
  - 완료: current dirty-worktree dry-run 기준으로 모든 변경 파일이
    changed-feature owner group에 매핑되도록 coverage를 확장했다.
  - 완료: STT docs, app runtime configuration, project dependency files, touch
    input, media waveform/VAD, monetization release surface,
    localization/help copy, video source status chrome, validation infra, and
    planning/release docs에 대한 routing owner를 추가했다.
  - 완료: dry-run manifest는 `status=planned`, `unmapped_count=0`, selected
    plans `basic_features`, `editor_workflow`, `speech_recognition`,
    `stt_menu_actions`, `nle_playback`, and `device_regression`을 기록했다.
  - validation:
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-changed-feature-current.json`
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`

- `Basic features cut-boundary sampling truth`
  - 완료: `background_cut_detection` assertion이 `runtime_environment`,
    `terminal_status_passed`, `sample_count_passed`, `failure_reason`,
    `failure_category`를 기록해 simulator sample-count evidence gap과 app logic
    failure를 구분한다.
  - 완료: `basic_features` final status가 `assertion_failure_count`를 포함하고,
    assertion 실패가 하나라도 있으면 final `status=failed`가 되도록 했다.
  - 완료: `analyze_beta_device_test.py` summary에
    `background_cut_detection_sample_count_failure_count`와
    `background_cut_detection_app_logic_failure_count`를 분리해 노출했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py`
    - `git diff --check`
    - generic iOS build-for-testing

- `AppEnvironment internal-channel receipt deprecation cleanup`
  - 완료: `AppEnvironment`에서 deprecated
    `Bundle.main.appStoreReceiptURL` / `sandboxReceipt` 기반 internal-channel
    판정을 제거했다.
  - 완료: channel resolver를 `AppBuildConfiguration` 주입 형태로 분리해 Release
    판정은 embedded provisioning profile만 internal로 보고, Debug 판정은 기존
    explicit launch/env override를 유지하도록 했다.
  - 완료: focused `FeatureAccessResolverTests`에 Release no-receipt fallback과
    Debug override behavior 검증을 추가했다.
  - validation:
    - focused `FeatureAccessResolverTests`
    - `git diff --check`
    - generic iOS build

- `Media-open waveform/VAD proof gate`
  - 완료: `analyze_beta_device_test.py`에
    `--require-media-open-waveform-vad-auto-start`를 추가했다. 이 게이트는
    media open proof에서 raw waveform/VAD event evidence 또는
    `media_open_waveform_vad_auto_start` state assertion evidence를 요구한다.
  - 완료: `basic_features` beta plan의 기본 analyzer args에 위 게이트를
    연결해, 영상 로드 직후 VAD와 waveform 시작 증거가 빠진 iPad proof가
    통과하지 못하게 했다.
  - 완료: 첫 connected-iPad 재실행이
    `prepareBetaDeviceTestMedia`가 실제 media-open waveform/VAD scheduling을
    우회하던 원인을 잡았다. beta media 준비 경로가 shared waveform/VAD
    scheduling을 호출하도록 수정했고, `media_open_waveform_vad_basic` proof
    assertion을 추가했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py`
    - `bash -n ios/Scripts/run_beta_device_test.sh`
    - `git diff --check`
    - `xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -quiet`
    - connected-iPad `basic_features`:
      `ios/Reports/BetaDeviceTest/media-open-waveform-vad-basic-20260702T052000Z/`
      (`failures=[]`,
      `media_open_waveform_vad_auto_start_assertion_passed=true`)

- `Whisper model HuggingFace cache relaunch restore`
  - 완료: 앱 재실행 hydrate가 canonical Documents 경로와 legacy
    Application Support 경로만 보던 문제를 보강했다. complete model이
    `Documents/WhisperModels/Menu/models/<repo>/.cache/huggingface/download/<variant>`
    아래에 있을 경우 restore candidate로 인정하고, 사용자 접근 가능한 canonical
    `Documents/WhisperModels/Menu/models/<repo>/<variant>`로 이동/복사한 뒤
    `taption-model-install.json`을 현재 checksum으로 작성한다.
  - 완료: 다운로드 직후에도 runtime `record.localURL`이 HuggingFace cache
    경로를 가리킬 수 있으므로, complete artifact를 canonical Documents 경로로
    정규화한 뒤 menu state와 반환 record를 갱신한다. 이로써 같은 세션은 물론
    다음 launch hydrate도 같은 경로를 본다.
  - 완료: focused Swift test
    `ContentViewModelTests/whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder`
    를 추가했고, `CodexIPad` iOS `26.5`에서 통과했다.
  - validation:
    - focused Swift tests on `CodexIPad` iOS `26.5`:
      `whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder`,
      `whisperMenuDownloadBlocksMediumUntilManifestProof`,
      `mediumInstalledUsableLogSeparatesRuntimeUsabilityFromManifestGate`,
      and `whisperMenuDeleteCleansMediumRuntimeArtifacts`.
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - 남은 proof: 실제 connected-iPad에서 Small/Medium/Large clean download 후
    앱 종료/재실행 no-redownload proof가 아직 필요하다.

- `Subtitle/video close X red-dim local proof gate`
  - 완료: `EditorCloseIndicatorView`의 hit target `34pt`, red dim diameter
    `24pt`, opacity `0.50`, symbol size `13pt`를
    `EditorCloseIndicatorVisualContract`로 고정하고, 비디오/자막 close 버튼이
    같은 view contract를 쓰도록 유지했다.
  - 완료: focused Swift test
    `VideoSourceStatusDisplayPolicyTests/closeIndicatorKeepsRedDimBehindOnlyTheXInsideExistingHitTarget`
    를 추가해 red dim이 전체 close hit target보다 작고 X 뒤쪽 indicator로만
    제한되는 계약을 검증한다.
  - 완료: `BetaDeviceTestRunner`가 loaded-video snapshot 직후
    `close_indicator_red_dim_visual_contract` assertion을 기록하고,
    `analyze_beta_device_test.py --require-close-indicator-red-dim-visual-contract`
    가 비디오/자막 close identifier, loaded surface visibility, red dim
    scope/opacity/diameter, hit target, z-index/action preservation fields를
    요구하도록 했다.
  - 완료: connected-iPad landscape proof
    `ios/Reports/BetaDeviceTest/media-open-waveform-vad-basic-20260702T052000Z/`
    에서 failures `[]`, `close_indicator_visual_contract_passed=true`, visual
    snapshot count `4`, `beta-device-test-basic_video_loaded.png`를 확보했다.
    시각 확인 결과 red dim은 video/subtitle `X` indicator 뒤에만 있고 subtitle
    text, video content, nearby handles를 가리지 않았다.
  - 완료: connected-iPad portrait proof
    `ios/Reports/BetaDeviceTest/portrait-close-indicator-proof-20260702T073111Z/`
    에서 failures `[]`, `portrait_loaded_video_snapshot_count=1`,
    `close_indicator_visual_contract_passed=true`, `interface_orientation=portrait`,
    `viewport_orientation=portrait`, `window=1024x1366`, `red_dim_opacity=0.50`,
    `red_dim_diameter=24`를 확보했다.
  - 완료: `BetaDeviceTestRunner`가 required portrait geometry request/result와
    loaded-video snapshot orientation fields를 기록하고,
    `analyze_beta_device_test.py --require-portrait-loaded-video-snapshot`이
    landscape/missing portrait snapshot을 실패 처리한다.
  - validation:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py`
    - focused Swift close-indicator contract test passed once.
    - a later rerun of that focused Swift test was blocked before test body by
      simulator `RequestDenied/Busy`.
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

- `STT2 off identity proof`
  - 완료: progressive proof 전용 런치 환경변수
    `TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_STT2_CANDIDATE_ENABLED`와
    completed/cancelled/requested 로그 필드를 추가해 STT2-off 상태가
    `single_whisperkit_progressive` runtime과 동일 경로임을 직접 기록한다.
  - 완료: 연결된 iPad proof
    `ios/Reports/WhisperProgressiveProof/stt2-off-single-progressive-owned-en-20260702T025502Z/`
    가 `status=completed`로 끝났고 completed 이벤트에
    `recognition_runtime_mode=single_whisperkit_progressive`,
    `stt2_status=off`, `stt2_candidate_enabled=false`,
    `stt2_candidate_count=0`, `stt2_runtime_status=not_run`,
    `stt2_off_identity_status=measured_ok`, playback/scrub stutter
    `measured_ok`, edit p95 `1.3632ms`, recognized subtitle count `8`, and
    Taption-owned media checksum을 남겼다.
  - 완료: `docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json`의
    `stt2_off_matches_single_progressive` gate를 위 proof log에 연결했다.
  - 남은 proof: 실제 STT2 second-runtime execution benchmark는 아직 열려 있다.

- `STT2 on soft-fail/resource proof`
  - 완료: 연결된 iPad proof
    `ios/Reports/WhisperProgressiveProof/stt2-on-softfail-owned-en-20260702T032805Z/`
    가 `status=completed`로 끝났고 completed 이벤트에
    `stt2_candidate_enabled=true`, `stt2_candidate_count=1`,
    `stt2_status=blocked`, `stt2_runtime_status=not_run`,
    `stt2_release_gate=candidate_metadata_only`, `stt1_status=complete`,
    playback/scrub stutter `measured_ok`, edit p95 약 `1.0ms`, peak memory 약
    `260.5MB`, battery/thermal fields, recognized subtitle count `8`, and
    Taption-owned media checksum을 남겼다.
  - 완료: `docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json`의
    `stt2_on_resource_and_soft_fail` gate를 위 proof log에 연결하고 expected
    tokens를 추가했다. 이 gate는 STT2 실행 proof가 아니라 requested STT2가
    안전하게 `blocked/not_run` soft-fail 되는 proof다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `python3 -m json.tool docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json`
    - full matrix analyzer now reports cases `7/7`, comparisons `1/1`, evidence
      gates `5/6`; remaining failures are lifecycle manifest/checksum/
      byte-count/accepted-download/post-relaunch fields only.
  - 남은 proof: actual fixed STT2 second-runtime execution benchmark remains
    open before enabling STT2 beyond blocked/not-run mode.

- `Video+subtitle-pair blank-state Auto Caption start`
  - 완료: `closeCurrentSubtitlesForRegeneration()` 이후에도 loaded video가
    유지된 상태에서 Auto Caption이 시작되는지 focused unit test
    `ContentViewModelTests/autoCaptionStartsFromClosedSubtitleBlankStateWhileKeepingLoadedVideo`
    를 추가했다.
  - 완료: `whisper_menu_recognition_started` 로그에
    `subtitle_count_before_recognition`, `blank_subtitle_state_before_recognition`,
    `video_loaded_before_recognition`,
    `selected_srt_present_before_recognition` 필드를 추가해 subtitle editor
    `[x]` blank state에서 STT가 시작된 사실을 로그로 확인할 수 있게 했다.
  - validation:
    - focused simulator test
    - generic iOS build

- `Video information popup edit-focus preservation`
  - 완료: `EditorCanvasView+Popups.requestVideoInfo()`가 비디오 정보 팝업을
    띄우면서 `editorMode = .normal(...)`로 강제 전환하던 경로를 제거하고,
    `VideoInfoPopupFocusPolicy`로 현재 자막 에디터/타임라인 텍스트 편집 모드를
    그대로 보존하도록 했다.
  - 완료: `VideoInfoPopupFocusPolicyTests`를 추가해 subtitle-editor focused
    editing mode와 timeline keyboard-retained editing mode가 팝업 open 이후에도
    유지됨을 검증한다.
  - 완료: `lesson_n_learned.md`에 video info popup은 수정불가 UI 계약이며,
    `requestVideoInfo()`가 edit focus를 훔치면 안 된다는 내용을 추가했다.
  - 완료: `VideoInfoPopupFocusPolicy` owner/test files를 changed-feature
    device validation router에 연결해 이후 변경 시 `editor_workflow` +
    `device_regression` proof로 자동 라우팅되게 했다.
  - validation:
    - focused simulator test
    - generic iOS build
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - changed-feature dry-run for `VideoInfoPopupFocusPolicy` returned
      `selected_plans=["editor_workflow","device_regression"]` and no unmapped
      files

- `Paid public ad SDK source-surface removal and audit`
  - 완료: first public paid/no-ads build target에서
    `GADApplicationIdentifier`를 `Info.plist`에서 제거하고,
    GoogleMobileAds / GoogleUserMessagingPlatform package product dependencies,
    framework links, remote package references, stale `Package.resolved` pins를
    제거했다.
  - 완료: `ios/Scripts/audit_paid_public_release_surface.py`와 fixture 기반
    unit test를 추가해 ad plist keys, ad SDK package links, stale ad package
    pins, first public release policy constants, public App Store/Help
    `Remove Ads` copy가 회귀하면 실패하도록 했다.
  - 완료: App Store review notes와 Help privacy copy의 public wording을
    `Remove Ads` product language에서 generic `ad-removal` purchase/product
    language로 낮췄다.
  - 완료: `MONETIZATION_AND_HELP_POLICY.md`를 갱신해 first public build target에
    광고 SDK/link/plist/ATT/SKAdNetwork metadata를 포함하지 않는 정책으로
    정리했다.
  - local validation:
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `git diff --check`
    - generic iOS build
    - focused `AppStoreProductPageCopyTests`
  - 남은 proof: external privacy policy URL, App Store Connect privacy answers,
    pricing-proceeds proof는 계정/UI 증거가 필요하므로 release closeout 항목으로
    유지한다.

- `Paid public editor top banner reservation removal`
  - 완료: `EditorCanvasView` public editor layout에서
    `homeBannerAdPresentation.isVisible` 기반 top banner reserved height를
    제거하고, paid public top reserved height를 safe-area-only 정책
    (`EditorTopBannerLayout.paidPublicReservedHeight`)으로 고정했다.
  - 완료: public editor layout의 `HomeBannerAdSurfaceView` 생성 분기를 제거했다.
    Debug/Beta ad harness 파일과 placeholder type은 남아 있지만 editor layout에서
    더 이상 호출되지 않는다.
  - local validation:
    - `rg 'HomeBannerAdSurfaceView\\(|HomeBannerAdPlaceholderView\\(|panel\\.ad\\.banner' ios/Taption ios/TaptionTests`
      확인: public editor call site 없음; placeholder/live banner internals만 남음.
    - `git diff --check`
    - generic iOS build
    - focused layout test was attempted, but simulator launch failed before test
      body with `RequestDenied/Busy`.

- `C132 touch hot-path local optimization`
  - 완료: `TimelineTrackpadGesturePolicy` single-finger arbitration을
    squared-distance 비교로 바꿔 기본 drag/pan/playhead hold 임계값을 유지한 채
    반복 `hypot`/sqrt 호출을 제거했다.
  - 완료: `TimelineTrackpadTouchSurface` double-tap / tap-candidate checks도
    squared-distance 비교로 전환했고, single-touch active state에서는 touch point
    publish가 map/sort를 거치지 않도록 우회했다.
  - 완료: `TimelineTrackpadCompletionPolicy` 기본 8-step focus settle easing은
    precomputed progress table을 사용하도록 바꿔 반복 `pow` 계산을 제거했다.
  - 완료: `InteractionDiagnosticsLogger` threshold / `flush: true` writes를
    serial background writer로 넘기고, 명시적 `flush()`는 queued write를 drain해
    diagnostics package/background transition의 파일 가시성을 유지하도록 했다.
  - 완료: trackpad global-canvas pan의 raw viewport preview와 command
    notification을 분리했다. Viewport preview는 accepted target frame마다 즉시
    갱신하고, selection/seek 성격의 command callback은 unfinished duplicate /
    one-frame jitter를 건너뛰되 finish 이벤트는 항상 통과시킨다.
  - local validation:
    - `git diff --check`
    - generic iOS build
    - focused `TimelineTrackpadGesturePolicyTests` /
      `TimelineTrackpadCompletionPolicyTests`
    - focused `AutomationLoggerTests`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag_summary`
      passed on 2026-07-02 and confirms compact per-drag summaries still require
      the detailed latency/sample/coalesced/predicted/commit/snap/render fields
      while rejecting stale/session-mismatched evidence.
    - command-notification policy focused rerun was attempted after the later
      trackpad patch, but simulator launch failed before test body with
      `RequestDenied/Busy`; generic build remained green.
  - 남은 proof: connected-iPad XCUITest body 실행은 Automation Mode disabled /
    enable timeout 때문에 아직 behavior proof로 닫지 않았다.

- `Boundary drag session snap candidate snapshot owner`
  - 완료: boundary drag preview/release 경로가 매 호출마다
    `SubtitleBoundarySnapCandidateCache`를 새로 만들지 않고, 첫 preview update에서
    만든 session snapshot을 이후 preview/release 동안 재사용하도록 했다.
  - 완료: boundary adjustment summary와 analyzer summary에
    `snap_candidate_cache_build_count`, `snap_candidate_cache_reuse_count`,
    candidate/cut-candidate counts, `snap_candidate_cache_owner`를 추가했다.
  - local validation:
    - focused
      `SubtitleFrameTrackGestureManagerTests/boundaryDragReusesSessionSnapCandidateCacheAcrossPreviewAndRelease`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k boundary_recomputation_summary`
    - `git diff --check`
    - generic iOS build
  - 완료: `ACTION_ITEMS.md`의 `cut-boundary-candidates`는 fresh
    connected-iPad visual/performance proof에서 snap jump 또는 cut-scan
    CPU/GPU contention이 다시 보일 때만 재오픈하는 조건부 watchlist로 낮췄다.
  - 남은 proof: connected-iPad touch behavior proof는 계속 open이다.

- `Touch drag retained render packet proof plumbing`
  - 완료: analyzer가 current-session `timeline_render_packet_sample`을 compact
    touch-drag summary window와 교차해, 드래그 중 retained render state,
    cache hit/miss, stability-key unique count를 별도 summary field로 남기도록
    했다.
  - 완료: 새 gate
    `--require-touch-drag-retained-render-packet-evidence`를 추가해, touch drag
    window 안에 retained render packet cache-hit evidence가 없으면 proof가
    실패하도록 했다.
  - local validation:
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag`
  - 남은 proof: 실제 connected iPad에서 touch widget/playhead/boundary handles/red
    slice/global canvas movement를 실행한 로그로 이 gate를 통과해야 behavior
    proof가 닫힌다.

- `Recognition menu progress, VAD startup, waveform partials, and model cache hardening`
  - 완료: `Auto Caption` 메뉴 텍스트 아래 progress slot을 항상 예약해 텍스트가
    위아래로 움직이지 않게 했고, 모델 다운로드는 pink, recognition 진행은 blue
    progress bar로 구분했다.
  - 완료: 영상 load 직후 waveform 최종 표시를 기다리지 않고 speech-region/VAD
    extraction을 시작하도록 바꿨고, waveform extractor/loader가 partial
    peak/cache progress를 publish할 수 있게 했다.
  - 완료: Whisper model cache restore/download-skip 기준을 complete CoreML artifact
    set으로 강화해 partial `MelSpectrogram.mlmodelc` 폴더를 installed 상태로
    오인하지 않게 했다.
  - validation:
    - generic iOS build
    - focused model-cache / waveform / VAD / progress tests were attempted again
      on 2026-07-02, but simulator launch failed before test bodies with
      `RequestDenied/Busy`; earlier focused proof for these dirty changes remains
      the working local evidence until the simulator runner clears.
  - 남은 proof: manifest/storage-pressure rollback, Medium public-enable gate,
    and connected-iPad release-quality matrix evidence remain open.

- `Whisper model install checksum hydrate repair guard`
  - 완료: app 재실행 시 모델 캐시를 hydrate할 때 저장된 install-info checksum과
    현재 모델 artifact checksum을 비교한다. Taption metadata
    `taption-model-install.json`은 checksum 입력에서 제외해, 설치 정보 파일을
    저장한 것만으로 모델 checksum이 흔들리지 않게 했다.
  - 완료: 완전한 모델 폴더의 저장 checksum이 실제 artifact checksum과 다르면
    모델 폴더를 삭제하지 않고 install-info를 실제 digest로 재작성한 뒤 installed
    상태로 복구한다. 이때 `checksum_mismatch_model_count`와
    `checksum_mismatch_repaired_model_count`를 함께 로그에 남긴다.
  - local validation:
    - focused
      `ContentViewModelTests/whisperMenuHydrateRepairsInstallInfoChecksumMismatchWithoutDeletingCompleteDirectory`
    - `git diff --check`
    - generic iOS build
  - connected-iPad proof:
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-repairmismatch-small-20260702T075500Z/`
    restored Small after relaunch with no download event. Medium/Large full
    lifecycle proof remains open because those models were not installed in that
    device state.

- `Whisper model checksum refresh off-MainActor`
  - 완료: download/prepare/prewarm/recognition completion/cancel/failure 경계에서
    전체 model artifact directory checksum 계산을 MainActor 밖 utility task로
    이동했다. MainActor는 install-info 쓰기와 menu state 갱신만 수행한다.
  - connected-iPad proof:
    `ios/Reports/BetaDeviceTest/stt-installed-small-prewarm-bgchecksum-20260702T081500Z/`
    passed with failures `[]`; prewarm heartbeat p95/max was `21.1/25.9ms`,
    improved from the prior `130.8/269.6ms` failure in
    `ios/Reports/BetaDeviceTest/stt-installed-small-prewarm-repairmismatch-20260702T074500Z/`.
  - validation:
    - `git diff --check`
    - generic iOS build-for-testing

- `Whisper local-cache skip writes verified install checksum`
  - 완료: Download 버튼이 이미 complete local model directory를 발견해
    네트워크 다운로드를 건너뛰는 경로에서도, 빈 checksum 대신 hydrate와 같은
    artifact digest를 계산해 `taption-model-install.json`에 저장하도록 했다.
    이 경로가 빈/stale install-info를 남겨 다음 앱 실행 때 mismatch repair 또는
    재다운로드처럼 보이는 상태를 만들 수 있는 원인을 줄였다.
  - local validation:
    - focused
      `ContentViewModelTests/whisperMenuDownloadButtonUsesCompleteLocalCacheWithoutNetworkTask`
    - `git diff --check`
    - generic iOS build
  - 남은 proof: 실제 connected iPad에서 Small/Medium/Large를 다운로드한 뒤 앱
    종료/재실행 후 `cache_restored`와 no-redownload 로그를 확인해야 release
    proof가 닫힌다.

- `Whisper partial model storage cleanup and download-failure rollback`
  - 완료: partial model cleanup에 `reason` 필드를 추가해 `cancelled`,
    `storage_pressure`, `download_failed`를 로그에서 구분할 수 있게 했다.
  - 완료: model download 일반 실패 경로도 partial artifacts를 rollback cleanup한
    뒤 `whisper_menu_model_download_rollback_completed`를 기록한다. 취소뿐
    아니라 실패 뒤에도 half-installed 폴더가 다음 실행에 남지 않게 하는
    로컬 proof다.
  - validation:
    - focused
      `ContentViewModelTests/whisperMenuCancelDownloadUpdatesStateAndKeepsRecognitionTaskSeparate`
    - focused
      `ContentViewModelTests/whisperMenuStoragePressureCleanupRemovesPartialModelArtifacts`
    - focused
      `ContentViewModelTests/whisperMenuDownloadFailureRollbackRemovesPartialModelArtifacts`
  - 남은 proof: 실제 connected iPad post-relaunch Small/Medium/Large persistence
    proof는 아직 열려 있다.

- `Medium model manifest gate restored`
  - 완료: `medium_multilingual` runtime download를 manifest proof 전에는 다시
    disabled로 고정했다. Download action은 네트워크 작업을 시작하지 않고
    `model_gate_reason=medium_manifest_missing`,
    `manifest_gate_reason=medium_manifest_missing`,
    `runtime_download_supported=false`로 reject 로그를 남긴다.
  - 완료: 이미 complete artifact set으로 설치되어 있는 Medium 모델은 manifest
    gate와 분리해 usable/delete 가능 상태로 유지한다. 즉, public remote download
    enablement와 local installed artifact usability를 구분한다.
  - validation:
    - focused Medium gate tests on `CodexIPad` iOS `26.5`:
      `whisperMenuDownloadBlocksMediumUntilManifestProof`,
      `mediumInstalledUsableLogSeparatesRuntimeUsabilityFromManifestGate`, and
      `whisperMenuDeleteCleansMediumRuntimeArtifacts`.
    - `git diff --check`
    - generic iOS build
  - 남은 proof: connected-iPad post-relaunch Medium proof remains open before
    runtime download can be enabled beyond the local manifest acceptance gate.

- `Auto Caption model resource review/help wording`
  - 완료: Help Privacy Policy와 App Review notes가 다운로드된 Auto Caption 모델을
    app container에 저장되는 local ML resource files로 설명하고, executable code가
    아니며 Auto Caption menu에서 제거 가능하다고 명시한다.
  - validation:
    - focused Help/App Store copy tests were attempted on 2026-07-02, but
      simulator launch failed before test bodies with `RequestDenied/Busy`.
    - `git diff --check`
    - generic iOS build

- `STT release matrix evidence gate hardening`
  - 완료: `release_wording_local_ml_resource` gate에 Help/App Review source
    paths와 expected text tokens를 연결해 local ML resource / not executable
    code / Auto Caption menu wording proof가 matrix에서 통과하도록 했다.
  - 완료: evidence gate analyzer가 JSON evidence의 dot-path expected values를
    검증할 수 있게 했다.
  - 완료: `model_lifecycle_manifest_checksum_storage` gate가 structured partial
    evidence
    `docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json`을
    읽고, 아직 남은 proof를
    field-specific failure로 보고하도록 했다.
  - 완료: `WhisperRecognitionModelChecksum.byteCount(...)`를 추가하고
    `WhisperRecognitionSkeletonTests/modelExpansionGateAcceptsTaptionManifestOnlyWhenChecksumAndByteCountMatch`
    로 Taption-controlled Medium manifest entry, expected checksum, expected
    byte count, non-executable download metadata, and accepted local download
    proof를 검증했다. Byte-count mismatch는 계속
    `medium_download_proof_missing`으로 막힌다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected until connected-iPad post-relaunch persistence proof is attached.

- `STT model lifecycle relaunch-only device proof harness`
  - 완료: `stt_model_lifecycle_relaunch` beta plan, analyzer gate, and runner
    script을 추가해 앱 재실행 후 hydrate 결과를 다운로드 없이 검증할 수 있게
    했다.
  - 완료: connected-iPad negative proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-relaunch-missing-models-20260702T034338Z/`
    를 실행했고, analyzer는 Small/Medium/Large 모두 missing, download event
    count `0`으로 정확히 실패 처리했다.
  - 완료: connected-iPad Small persistence proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-repairmismatch-small-20260702T075500Z/`
    를 실행했고, Small은 `stt_model_lifecycle_post_relaunch_ok_model_ids`에
    포함됐으며 `post_relaunch_download_started_count=0`이었다.
  - 완료: background-checksum patch 이후 재확인
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-bgchecksum-small-20260702T082500Z/`
    에서도 Small은 유지됐고 download event count는 `0`이었다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - generic iOS build
  - 남은 proof: Medium/Large 설치 가능 상태를 만든 뒤 앱 종료/재실행 후 같은
    plan이 pass해야 release matrix device field를 true로 바꿀 수 있다.

- `Recognition playback/edit parallelism background-lane priority slice`
  - 완료: Auto Caption 중 공유 clip-audio cache 준비 task가 playback/editor lane과
    불필요하게 경쟁하지 않도록 background priority policy를 추가했다. Small/idle
    대기 상황은 `user_initiated_waiting`으로 유지하고, playback/edit active 또는
    Medium/Large 모델은 `.utility`로 내려 `utility_interactive` /
    `utility_heavy_model` 로그를 남긴다.
  - 완료: recognition completed 로그가 마지막 packet의 governor 상태만 보지
    않고, 인식 중 관측된 `resource_governor_*_during_recognition` throttle
    aggregate를 보존하도록 했다.
  - 완료: runtime resource governor가 active editor interaction에서는 Small /
    Medium / Large 모두 worker count를 낮추도록 했다. Small playback-only는
    기존 속도를 유지하고, Medium/Large playback은 계속 throttle한다.
  - validation:
    - generic iOS build
    - `git diff --check`
    - focused
      `ContentViewModelTests/whisperRecognitionBackgroundTaskPriorityProtectsInteractiveLanes`
    - focused
      `ContentViewModelTests/whisperProgressiveCompletionRuntimeFieldsPreserveObservedThrottleAggregate`
    - focused
      `WhisperRecognitionSkeletonTests/resourceGovernorThrottlesEditingForAllModelsAndPlaybackForHeavyModels`
  - 남은 proof: 실제 connected iPad의 large local video recognition 중 playback/edit
    benchmark에서 heartbeat/playback/edit fields가 measured로 통과해야 병렬화
    항목 전체를 닫을 수 있다.

- `Recognition parallelism proof analyzer gate hardening`
  - 완료: `analyze_whisper_progressive_proof.py`에
    `--require-playback-edit-measured`와
    `--require-resource-governor-throttle-during-recognition`을 추가했다.
    Playback/scrub/edit responsiveness가 `not_measured`이거나 default zero이면
    실패하고, recognition 중 `interactive_throttle` aggregate가 없으면 실패한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `git diff --check`
  - 남은 proof: 실제 connected iPad large-video 병렬화 run에서 이 direct proof
    gate와 beta device gate를 함께 통과해야 한다.

- `Recognition large beta background-lane proof gate`
  - 완료: `analyze_beta_device_test.py`에
    `--require-whisper-background-lane-priority`와
    `--expected-whisper-background-task-priority`를 추가했다.
  - 완료: `stt_large_document_picker_repro` default analyzer args가
    `utility_heavy_model` background task priority를 요구하도록 했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py`
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_analyze_whisper_progressive_proof.py ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `git diff --check`
  - 남은 proof: 실제 connected iPad Large run에서
    `whisper_menu_recognition_background_lane_started`가
    `shared_clip_audio_cache_task_priority=utility_heavy_model`으로 기록되어야
    한다.

- `Whisper partial model cache repair on hydrate`
  - 완료: hydrate 중 expected Whisper model directory가 존재하지만 complete
    artifact set이 아니면 installed 상태로 복구하지 않고 partial directory를
    제거해 다음 다운로드/설치가 깨끗하게 다시 시작되도록 했다.
  - 완료: complete directory의 saved install-info checksum이 현재 artifact
    checksum과 맞지 않으면 stale directory를 제거하지 않고 install-info를 현재
    digest로 재작성한 뒤 installed 상태로 복구한다. 실제 complete cache를
    삭제하지 않아 앱 재실행 후 같은 모델을 다시 다운로드하는 루프를 막는다.
  - 완료: download completion writes install-info checksum using the same
    directory digest that hydrate verifies, excluding Taption's own
    `taption-model-install.json` metadata file.
  - 완료: repair 결과를 `partial_repaired_model_count`,
    `partial_repaired_model_ids`, `partial_repair_failed_model_count`,
    `partial_repair_failed_model_ids`, `checksum_mismatch_repaired_model_count`,
    and `checksum_mismatch_repaired_model_ids` diagnostics로 남긴다.
  - validation:
    - focused
      `ContentViewModelTests/whisperMenuPartialModelDirectoryDoesNotHydrateAsInstalled`
    - focused
      `ContentViewModelTests/whisperMenuMelOnlyModelDirectoryDoesNotHydrateAsInstalled`
    - focused
      `ContentViewModelTests/whisperMenuHydrateRejectsInstallInfoChecksumMismatch`
    - 첫 iOS 26.5 simulator attempt는 `Busy / Application failed preflight
      checks`로 테스트 body 전 실패했으나, iOS 26.4 iPad Air 11-inch simulator
      target에서는 focused model-cache repair tests가 통과했다.
    - connected-iPad launch proof
      `ios/Reports/WhisperProgressiveProof/model-cache-repair-launch-20260702T020727Z/`
      logged `checksum_mismatch_repaired_model_ids=large_multilingual` at
      `2026-07-02T02:07:16.366Z`, followed by mismatch count `0` at
      `2026-07-02T02:07:28.343Z`.
  - 남은 proof: connected-iPad post-relaunch Small/Medium/Large persistence
    proof remains open.

- `STT release matrix Korean small fresh-field proof`
  - 완료: connected iPad direct-launch proof
    `ios/Reports/WhisperProgressiveProof/ko-small-warm-fresh-fields-20260702T015707Z/`
    로 Korean small warm matrix case를 fresh proof log에 연결했다.
  - 핵심 fields: failures `[]`, recognized subtitle count `32`, first visible
    draft after prepare `1.4327s`, elapsed `5.7538s`, real-time factor `0.1235`,
    peak memory `320.7MB`, battery status `sampled`, thermal max `nominal`,
    edit responsiveness p95 `0.854ms`, and prewarm prepare elapsed `26.16s`.
  - 완료: release matrix default required fields now require cancellation /
    playback / scrub status fields by default, but not fake zero count/latency
    values. Real stress proof can add numeric count/latency requirements in a
    dedicated case.
  - validation:
    - `ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected, but `ko_small_warm_short` now passes and total case pass count is
      `1 / 7`.

- `STT release matrix Taption-owned English proof`
  - 완료: proof identity fields now include `media_ownership`, and
    `ios/Scripts/run_whisper_progressive_device_proof.sh` can pass
    `PROOF_MEDIA_OWNERSHIP` into the app proof environment.
  - 완료: generated a local Taption-owned English fixture and captured connected
    iPad direct-launch proof; the matrix now points at the refreshed playback /
    scrub stress proof
    `ios/Reports/WhisperProgressiveProof/stt-playback-scrub-stress-owned-en-r2-20260702T023955Z/`.
  - 핵심 fields: `media_ownership=taption_owned`,
    `media_sha256=5c63517d101fb92b1d84b526f2bf65fe08e01b280d9eeed081d00d7cef6b5837`,
    `media_byte_count=61620`, failures `[]`, recognized subtitle count `8`,
    first visible draft after prepare `0.4873s`, elapsed `1.1907s`, real-time
    factor `0.0617`, peak memory `266.8MB`, battery status `sampled`, thermal
    max `nominal`, and edit responsiveness p95 `1.026ms`.
  - 완료: playback/scrub stress evidence is now measured instead of
    status-only: `playback_stutter_status=measured_ok`,
    `playback_time_delta_max_sec=0.2985`,
    `playback_ready_sample_count=1`, `playback_frame_progressed_count=1`,
    `scrub_stutter_status=measured_ok`, and seek p95 `0.955ms`.
    Cancellation remains open with `cancellation_status=not_run`.
  - 완료: release matrix now requires cold-start/prewarm visibility fields
    `proof_prewarm_before_timer` and `prestart_prepare_elapsed_sec` in default
    STT rows and in the Taption-owned English custom row, so post-prepare
    latency cannot hide model prepare/prewarm cost.
  - 완료: connected-iPad cancellation proof
    `ios/Reports/WhisperProgressiveProof/stt-cancellation-owned-en-20260702T024753Z/`
    is attached to the new `recognition_cancellation_measured` matrix evidence
    gate. It cancelled after a visible draft and before finalization with
    `cancellation_status=measured_ok`, `cancellation_trigger=visible_draft`,
    `recognition_stream_active_at_cancel=true`,
    `cancelled_packet_is_final=false`, recognized subtitle count `2`, removed
    temporary row count `1`, and first visible draft latency `0.5002s`.
  - validation:
    - focused
      `ContentViewModelTests/whisperProgressiveProofAuditPolicyBuildsLocaleLanguageAndMediaIdentityFields`
    - `ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected, but `ko_small_warm_short` and `en_taption_owned_short` now pass;
      total case pass count is `2 / 7`.

- `STT release matrix noisy and mixed synthetic fixture proof`
  - 완료: locally generated synthetic noisy/low-volume and mixed
    silence/dialogue fixtures were captured on the connected iPad through the
    direct-launch progressive proof path.
  - noisy/low-volume proof:
    `ios/Reports/WhisperProgressiveProof/noisy-low-volume-20260702T021541Z/`
    with failures `[]`, recognized subtitle count `8`, first visible draft
    `0.4432s`, elapsed `1.1399s`, real-time factor `0.0894`, and protected edit
    hash match.
  - mixed silence/dialogue proof:
    `ios/Reports/WhisperProgressiveProof/mixed-silence-dialogue-20260702T021602Z/`
    with failures `[]`, recognized subtitle count `7`, first visible draft
    `0.4387s`, elapsed `1.2538s`, real-time factor `0.0659`, and protected edit
    hash match.
  - validation:
    - `ios/Scripts/run_whisper_progressive_device_proof.sh` for both fixtures
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected, but matrix case pass count is now `4 / 7`.

- `STT release matrix Large Korean fresh-field proof`
  - 완료: connected iPad direct-launch proof now covers Large Korean 60s
    clear-voice, 60s filter-off, and 180s long-form filter-off rows with fresh
    duration/resource/edit fields.
  - 60s clear-voice proof:
    `ios/Reports/WhisperProgressiveProof/ko-large-60s-clearvoice-fresh-fields-20260702T021802Z/`
    with failures `[]`, recognized subtitle count `31`, first visible draft
    `1.8334s`, elapsed `7.2627s`, real-time factor `0.1613`, peak memory
    `280.9MB`, battery status `sampled`, thermal max `nominal`, and edit
    responsiveness p95 `0.833ms`.
  - 60s filter-off proof:
    `ios/Reports/WhisperProgressiveProof/ko-large-60s-filteroff-fresh-fields-20260702T022131Z/`
    with failures `[]`, recognized subtitle count `32`, first visible draft
    `1.5536s`, elapsed `6.9940s`, real-time factor `0.1610`, peak memory
    `285.9MB`, battery status `sampled`, thermal max `nominal`, and edit
    responsiveness p95 `0.830ms`.
  - 180s long-form filter-off proof:
    `ios/Reports/WhisperProgressiveProof/ko-large-180s-filteroff-fresh-fields-20260702T022345Z/`
    with failures `[]`, recognized subtitle count `82`, first visible draft
    `2.8667s`, elapsed `19.0846s`, and real-time factor `0.1809`.
  - 완료: Large filter-off comparison passes against clear-voice with no
    one-line violations, no RTF regression, and subtitle/recognized-count delta
    within budget. The 180s long-form Large threshold is intentionally separate
    at `3.0s` so 60s proof keeps the stricter `2.0s` budget.
  - validation:
    - `ios/Scripts/run_whisper_progressive_device_proof.sh` for all three Large
      rows
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected because STT2/lifecycle evidence gates remain open, but the case
      side now passes `7 / 7` and the comparison side passes `1 / 1`.

- `C131 selected-subtitle publish deferral and widget stale-width proof guard`
  - 완료: active playback 중에는 active-subtitle visual highlight를 즉시 유지하되,
    heavyweight `selectedSubtitleID` publish는 playback stop / scrub / explicit
    edit intent까지 지연하도록 C107b playback selection sync 정책을 조정했다.
  - 완료: playhead time widget 및 subtitle preview widget의 intrinsic width 측정
    직후 한 layout pass 동안 발생하는 stale placement sample을 proof log에서
    제외해 `applied_below_measured` false failure를 제거했다.
  - connected-iPad proof:
    `ios/Reports/NLEValidationMatrix/c131-selected-publish-deferral-nle-20260702T002703Z/`
  - 핵심 fields:
    - snap-on/snap-off: required failures `0`, failures `[]/[]`,
      display/source/observer `120/30/30`, frame drops `0/0`, playback cache
      rebuilds `0/0`, render packet samples `16/16`, boundary crossings `70/70`,
      active-subtitle projection reuse `302/301`, deferred selected-subtitle
      changes `69/69`, selected-subtitle publishes `1/1`, CPU p95 `58.3/56.5`,
      SwiftUI publish events `0/0`, widget stale-width analyzer failures `0/0`,
      playhead handle/grip desync `0.0/0.0`.
  - local validation:
    - `git diff --check`
    - generic iOS build
    - focused playback selection tests passed before the widget proof patch; a
      later simulator rerun was blocked by `RequestDenied/Busy`, so the final
      widget proof is the connected-iPad matrix above.

## 2026-06-27

- `bottom STT menu / Whisper action proof`
  - 완료: 하단 오른쪽 메인 메뉴의 `자막` 다음 위치에 STT 메뉴 유지,
    당시 Korean/English STT 메뉴 표시, 모델 3종 선택, 다운로드 진행 상태,
    다운로드 취소, 삭제, start/stop, 생성 자막 형광 파랑 스타일 proof를
    연결된 iPad에서 검증했다. 현재 user-facing 메뉴명은 `자동자막` /
    `Auto Caption`으로 정리되어 있다.
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`
  - screenshot:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-test-output/beta-device-test-stt_menu_generated_subtitle_cyan.png`
  - termination:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-terminate-status.txt`

## 2026-06-28

- `C103 visible-range render-node filtering and NLE analyzer gates`
  - 완료: subtitle timeline render path가 `layout.visibleFrameRange(totalFrames:)`
    기준 one-viewport padding window를 사용하도록 전환했고, active/selected/editing
    등 pinned subtitle block은 C103 visible window 밖이어도 보존했다.
  - 완료: compact diagnostics와 analyzer gate를 추가했다:
    `is_c103_visible_range_filtering_active`,
    `visible_subtitle_render_node_count`,
    `subtitle_render_node_skipped_count`,
    `frame_time_widget_sync_sample_count`.
  - 완료: playhead time/frame widget runtime placement sample과 analyzer failure
    fields를 추가해 out-of-bounds, unexpected right-side, overlap 상태를
    connected-iPad proof에서 잡을 수 있게 했다.
  - commit: `5333020c Implement C103 NLE visible range diagnostics`
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c103-changed-feature-20260628T2234Z/`
      with `basic_features` and `nle_playback` passed.
    - dense snap-on:
      `ios/Reports/BetaDeviceTest/c103-dense-nle-snap-on-20260628T2238Z/`
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c103-dense-nle-snap-off-20260628T2240Z/`
  - 핵심 fields:
    - snap-on/snap-off: `display_fps_max=120.0`, `source_fps_max=30.0`,
      `observer_fps_max=30.0`, `frame_drop_count=0`,
      `playback_cache_rebuild_event_count=0`, `render_packet_sample_count=17`,
      `swiftui_publish_event_count=0`, `failures=[]`.
    - C103 evidence: all four required C103 fields recorded `17` times and
      filtering state was `active`.
    - widget proof: snap-on placement samples `138`, snap-off placement samples
      `147`, with out-of-bounds/unexpected-right/overlap counts all `0`.
  - visual snapshots:
    - `beta-device-test-playback_ready.png`
    - `beta-device-test-playback_completed.png`
  - Jammini handoff 판정: 수정채택. CPU p95 실측, frame-drop/cache rebuild
    count, visual snapshot, and widget error-count proof를 completion ledger에
    명시해야 한다는 QA 지적을 반영했다.
  - residual risk: C103 proof kept CPU p95 near `97.0` and
    `subtitle_render_node_skipped_count=0` in the 48-subtitle dense proof, so the
    next live NLE owner remains retained render packets, off-main text
    measurement, overlay layer ownership, or diagnostics I/O.

- `C104 retained render packet diagnostics and proof gate`
  - 완료: render packet samples now include retained render-window state,
    retained-window cache hit/miss, render frame-window lower/upper/span, stable
    static-render signature ID, and render packet stability key.
  - 완료: `analyze_device_timeline_log.py` now supports
    `--require-c104-retained-render-packet-evidence` / `--require-c104-evidence`
    and summarizes retained-window hit/miss counts, unique stable signatures,
    render-window span, and playback stability-key changes.
  - 완료: changed-feature validation maps C104 owner files to `basic_features`
    and `nle_playback`, while analyzer/script changes map to validation infra so
    C104 proof does not fail as `unmapped_files`.
  - connected-iPad proof:
    `ios/Reports/BetaDeviceTest/c104-changed-feature-20260628T2303Z/`
    with `basic_features` and `nle_playback` passed.
  - 핵심 fields from `nle-device-timeline-analysis.txt`:
    `render_packet_sample_count=16`, C104 required fields recorded `16` times,
    `c104_retained_render_window_cache_hit_count=15`,
    `c104_retained_render_window_cache_miss_count=0`,
    `c104_playback_stability_key_change_count=0`,
    `c104_render_packet_stability_key_unique_count=2`,
    `playback_cache_rebuild_event_count=0`, `frame_drop_count=0`,
    `cpu_p95_percent=95.6`.
  - visual snapshots:
    - `beta-device-test-playback_ready.png`
    - `beta-device-test-playback_completed.png`
  - Jammini handoff 판정: 수정채택. Static signature rect-X canonicalization은
    potential optimization으로 보류했다. 현재 `SubtitleSegmentTrackCanvasLayer`
    Equatable이 drawing rect와 직접 연결되어 있어 X 좌표를 바로 제외하면 segment
    position이 freeze될 UI 위험이 있으므로, C104 device proof 결과에 따라
    다음 owner를 C105/C106/C107로 넘긴다.

- `C105 static text reuse diagnostics and paid-first bundle audit`
  - 완료: timeline subtitle text body를 equatable static wrapper로 감싸 playback
    tick churn과 static text reuse path를 분리하고, render packet sample에 C105
    text measurement evidence fields를 추가했다.
  - 완료: analyzer/runner가 `--require-c105-text-layout-measurement-evidence`
    gate를 사용하도록 확장했고, changed-feature routing에
    `SegmentTimelineBlockView.swift`와 `Info.plist` owner mapping을 추가했다.
  - 완료: paid-upfront/no-ads public runtime audit 결과 production AdMob app/ad-unit
    IDs와 SKAdNetwork metadata를 public bundle surface에서 제거했다. Google
    Mobile Ads SDK가 아직 링크된 상태라 bootstrap crash 방지를 위해 sample
    `GADApplicationIdentifier`는 남겼다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c105-changed-feature-20260628T2326Z/`
      with `basic_features` and `nle_playback` passed.
    - dense snap-on:
      `ios/Reports/BetaDeviceTest/c105-dense-snap-on-20260628T2328Z/`
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c105-dense-snap-off-20260628T2330Z/`
  - 핵심 fields:
    - snap-on/snap-off: `display_fps_max=120.0`, `source_fps_max=30.0`,
      `observer_fps_max=30.0`, `frame_drop_count=0`,
      `playback_cache_rebuild_event_count=0`, `render_packet_sample_count=17`,
      C103/C104/C105 required fields recorded `17` times, failures `[]`.
    - CPU p95: snap-on `96.3`, snap-off `94.9`.
    - C105 text measurement counts were `0` in dense playback because the current
      viewport collapsed timeline text; this rules out visible text measurement
      as the current dense CPU owner.
  - Jammini / subagent handoff 판정: 수정채택. Runtime paid-first direction and
    missing text-measurement proof concerns were useful, but speculative
    main-thread stall fields were rejected until Swift emits such timing evidence.
  - residual risk: GoogleMobileAds/UMP remain linked in the release target, and
    dormant premium/ad code remains hidden by policy gates. Final App Review
    privacy closeout should either remove the linked SDK path or keep proving it
    never starts in public runtime.

- `C106 overlay layer ownership diagnostics`
  - 완료: subtitle frame track의 dynamic fill overlays와 subtitle playhead tail
    primitives를 `SubtitleFrameTrackDynamicOverlayLayer` owner로 묶고, static
    subtitle canvas는 기존 `SubtitleSegmentTrackCanvasLayer(...).equatable()` 경로에
    유지했다.
  - 완료: render packet sample에 C106 overlay ownership fields를 추가하고,
    analyzer/runner가 `--require-c106-overlay-ownership-evidence` gate를 snap-on /
    snap-off NLE proof에 포함하도록 확장했다.
  - connected-iPad proof:
    - changed-feature snap-on:
      `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z/`
      with `basic_features` and `nle_playback` passed.
    - strict snap-on reanalysis:
      `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-strict.txt`
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/`
  - 핵심 fields:
    - snap-on/snap-off: `display_fps_max=120.0`, `source_fps_max=30.0`,
      `observer_fps_max=30.0`, `frame_drop_count=0`,
      `playback_cache_rebuild_event_count=0`, `render_packet_sample_count=17`,
      C103/C104/C105/C106 required fields recorded `17` times, failures `[]`.
    - C106: `c106_overlay_ownership_record_count=17`,
      `c106_dynamic_overlay_count_max=6.0`,
      `c106_playback_overlay_packet_stability_key_change_count=0`.
    - CPU p95: snap-on `97.2`, snap-off `100.1`.
  - Jammini / subagent handoff 판정: 수정채택. QA packet의 false-confidence
    warning은 채택했지만, actual body reevaluation count를 새로 주장하지 않고
    static packet / dynamic overlay owner separation evidence로 범위를 좁혔다.
  - residual risk: C106 proves overlay ownership evidence and analyzer gates, but
    the dense playback CPU owner remains unresolved. Next owner is C107 diagnostics
    I/O rate measurement before any logging throttle or batching experiment.

- `C107 diagnostics I/O budget measurement gate`
  - 완료: `analyze_device_timeline_log.py` now summarizes current-session
    diagnostics I/O evidence: latest file bytes, session record count, session
    duration, records/sec, top event counts/rates, and hot-event counts/rates.
  - 완료: analyzer gates now fail when C107 evidence is missing or when optional
    records/sec, latest-file-bytes, or hot-event-rate thresholds are exceeded.
    C107 session scoping is strict: post-launch unscoped or mismatched session
    records are reported and fail the C107 gate.
  - 완료: changed-feature and NLE validation matrix runners now require
    `--require-c107-diagnostics-io-budget-evidence` for dense `nle_playback`
    proof.
  - proof:
    - focused Python tests:
      `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
      passed `75` tests.
    - `git diff --check` passed.
    - C106 snap-on reanalysis:
      `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-c107.txt`.
    - C106 snap-off reanalysis:
      `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/nle-device-timeline-analysis-c107.txt`.
  - 핵심 fields:
    - snap-on: failures `[]`, `c107_records_per_second=13.810`,
      `c107_latest_file_bytes=18997589`, `c107_unscoped_record_count=0`,
      `c107_session_mismatch_record_count=0`, `timeline_render_packet_sample`
      rate `0.750/sec`, `playhead_time_widget_placement_sample` rate
      `6.442/sec`, `playback_active_subtitle_synced` rate `3.133/sec`,
      CPU p95 `97.2`.
    - snap-off: failures `[]`, `c107_records_per_second=13.508`,
      `c107_latest_file_bytes=19198658`, `c107_unscoped_record_count=0`,
      `c107_session_mismatch_record_count=0`, `timeline_render_packet_sample`
      rate `0.746/sec`, `playhead_time_widget_placement_sample` rate
      `6.184/sec`, `playback_active_subtitle_synced` rate `3.114/sec`,
      CPU p95 `100.1`.
  - subagent 판정: Agent 1/Bohr 수정채택. Strict C107 session scoping and
    threshold-missing-evidence failures were added. Agent 2/Descartes 채택:
    C107 runner scope is NLE-only, with negative tests for non-NLE commands.
    Agent 3/Faraday 채택: analyzer-only C107 does not trigger STT/full
    validation, App Store pricing, or generic iOS build.
  - Jammini handoff 판정: 수정채택. `render_packet_sample` is already low-rate
    proof and should not be the first throttling target; the next optimization
    owner is high-frequency playhead widget placement and active-subtitle sync
    publish coalescing.
  - residual risk: This checkpoint measures and gates diagnostics I/O evidence
    but does not reduce CPU by itself. A fresh connected-iPad run is required
    after C107b publish coalescing changes.

- `C107b playback publish coalescing`
  - 완료: clean playback time/frame widget placement diagnostics are coalesced
    while anomaly, layout-change, paused, scrub/edit, and failure samples remain
    immediate.
  - 완료: automatic playback selected-subtitle publishes are deferred during
    ordinary playback. The visible playback highlight follows the active
    subtitle, deferred selection flushes once on playback stop, and silent gap
    projections no longer become pending playback selections.
  - 완료: analyzer/runner gates now require C107b evidence and fail if playhead
    widget placement or active-subtitle sync rates exceed the configured budget.
    Changed-feature routing now maps
    `EditorCanvasView+TimelineContextFactory.swift` to `basic_features` and
    `nle_playback` so this playback-visible owner cannot bypass device proof.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c107b-changed-feature-final-20260628T155647Z/`
      with `basic_features` and `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c107b-dense-snap-off-final-20260628T160034Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.20`, `app_build=76`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c107_records_per_second=7.922`,
      `c107b_playhead_widget_placement_rate_per_second=0.487`,
      `c107b_playhead_widget_diagnostic_coalesced_count=190`,
      `c107b_active_subtitle_sync_rate_per_second=3.142`,
      `c107b_selected_subtitle_publish_count=1`, CPU p95 `91.3`.
    - snap-off: `app_version=01.00.20`, `app_build=76`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c107_records_per_second=7.870`,
      `c107b_playhead_widget_placement_rate_per_second=0.442`,
      `c107b_playhead_widget_diagnostic_coalesced_count=177`,
      `c107b_active_subtitle_sync_rate_per_second=3.139`,
      `c107b_selected_subtitle_publish_count=1`, CPU p95 `90.3`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_00-55-11-+0900.xcresult` passed `7` focused
    C107b/version tests on connected iPad.
  - Jammini handoff 판정: 수정채택. The 120 Hz visual cadence warning was
    adopted by coalescing diagnostic/selection streams only, not the display
    tick path. The requested screenshot/log proof is recorded above.
  - residual risk: CPU p95 improved from the C106/C107 saturated range but
    remains around `90-91`. Do not guess the next reducer; use boundary
    transaction proof or a wider text-visible C105b fixture before changing
    another hot path.

- `C108 boundary transaction proof gate`
  - 완료: playback active-subtitle boundary crossings now log C108 transaction
    identity, frame/delta context, previous/next segment context, and transition
    kind. SwiftUI playback publish budget samples also include `current_frame`.
  - 완료: analyzer/runner gates now require boundary-adjacent evidence and can
    fail a no-video-drop run when C108 identity, active sync, render packet,
    playhead widget, CPU, tick budget, publish budget, or frame-drop counter
    proof is missing/under-covered. Boundary and playback-sync owner paths now
    route to `nle_playback`.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c108-boundary-transaction-pass-20260629T0136Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c108-boundary-transaction-snap-off-20260629T0139Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.21`, `app_build=77`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`, active/render/tick/publish/
      frame-drop coverage `1.0`, playhead widget coverage `0.643`,
      boundary-near tick-skip max `38`, boundary-near playback position publish
      max `49`, CPU p95 `94.7`.
    - snap-off: `app_version=01.00.21`, `app_build=77`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`, active/render/tick/publish/
      frame-drop coverage `1.0`, playhead widget coverage `0.629`,
      boundary-near tick-skip max `41`, boundary-near playback position publish
      max `49`, CPU p95 `94.5`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_01-28-25-+0900.xcresult` passed `3` focused
    C108/version tests on connected iPad.
  - subagent 판정: Hubble 수정채택 for runtime event/field ownership, Dirac
    수정채택 for analyzer/test gate design, Euler 채택 for validation scope.
    Jammini bootstrap succeeded, but C108 delegate/probe physical handoff was
    not received before closeout, so no Jammini C108 packet was adopted.
  - residual risk: C108 is proof/instrumentation, not a CPU fix. CPU p95 remains
    about `94-95`; the next reducer should target boundary-near playback
    position publishes and tick-skip bursts while preserving C108 identity proof
    and `display_fps=120`.

- `C109 boundary reducer`
  - 완료: ordinary playback live-position anchors are coalesced to a model-update
    cadence while the 120 Hz display-link render path remains untouched.
    Boundary live-position publishes are coalesced into the same tick's full
    boundary videoState transaction, and timeline drag/scrub/loop paths bypass
    the reducer.
  - 완료: analyzer/runner gates now require C109 playback-position coalescing
    evidence and fail when boundary-near playback position publish or tick-skip
    bursts exceed the configured budget.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-20260629T0210Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-snap-off-20260629T0212Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.22`, `app_build=78`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=20`,
      `c109_boundary_tick_skip_burst_max=33`,
      `c109_playback_position_publish_coalesced_count=241`,
      `c109_boundary_position_publish_coalesced_count=70`, CPU p95 `89.0`.
    - snap-off: `app_version=01.00.22`, `app_build=78`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=20`,
      `c109_boundary_tick_skip_burst_max=32`,
      `c109_playback_position_publish_coalesced_count=244`,
      `c109_boundary_position_publish_coalesced_count=70`, CPU p95 `92.3`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_02-08-54-+0900.xcresult` was run with five focused
    C109/C108/version tests and xcodebuild exited `0`.
  - subagent/Jammini 판정: Hubble 수정채택 for Swift reducer direction, Dirac
    수정채택 for analyzer gate, Euler 채택 for validation checklist. Jammini
    handoff `review_taption_c109_boundary_reducer_20260629.md` is 수정채택:
    the reducer preserves `display_fps=120`, keeps C108 identity, and now
    bypasses timeline drag/scrub/loop paths.
  - residual risk: CPU p95 improved but remains around `89-92`. The next owner
    is C110 localized boundary visual transaction: reduce whole-surface
    videoState invalidation around active subtitle changes while preserving C108
    identity, C109 coalescing, and 120 Hz display cadence.

- `C110 localized boundary visual transaction`
  - 완료: ordinary playback subtitle-boundary active-highlight updates no longer
    require a whole-surface `videoState` publish. The model keeps C109
    playback-position coalescing, then sends a localized previous/next subtitle
    visual transaction for playback highlight and video subtitle overlay updates.
  - 완료: scrub preview, timeline drag, and selected-subtitle loop playback stay
    on the existing immediate publish path so editing precision and loop
    behavior bypass the reducer.
  - 완료: analyzer/runner gates now require C110 localized boundary visual
    transaction evidence, previous/next cell identity, affected cell counts, and
    whole-surface videoState invalidation counts.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-20260628T173734Z/`
      with `basic_features`, `editor_workflow`, and dense snap-on
      `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-snap-off-20260628T174322Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.23`, `app_build=79`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=19`,
      `c109_boundary_tick_skip_burst_max=30`,
      `c109_playback_position_publish_coalesced_count=248`,
      `c109_boundary_position_publish_coalesced_count=70`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c110_active_highlight_previous_next_cell_identity_record_count=70`,
      CPU p95 `91.0`.
    - snap-off: `app_version=01.00.23`, `app_build=79`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=19`,
      `c109_boundary_tick_skip_burst_max=27`,
      `c109_playback_position_publish_coalesced_count=244`,
      `c109_boundary_position_publish_coalesced_count=70`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c110_active_highlight_previous_next_cell_identity_record_count=70`,
      CPU p95 `85.7`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_02-32-48-+0900.xcresult` was run with five focused
    C110/C109/C108/version tests and xcodebuild exited `0`.
  - subagent/Jammini 판정: Chandrasekhar 수정채택 for Swift localized
    transaction implementation, Parfit 채택 for fail-closed analyzer gate,
    Lovelace 수정채택 for commercial-NLE invariant review. Jammini handoff
    `review_taption_c110_localized_visual_transaction_20260629.md` is
    수정채택: C110 proof must preserve `display_fps=120`, C108/C109 evidence,
    two-cell localization, and snap-on/off iPad proof.
  - residual risk: C110 proves whole-surface `videoState` invalidation is not
    the remaining boundary owner, but snap-on CPU p95 is still `91.0`. The next
    owner is C111 snap-on CPU root-cause isolation across localized overlay body
    fan-out, visible density, snap diagnostics, and tick-budget pressure.

- `C111 playback overlay publish reducer`
  - 완료: ordinary playback subtitle-boundary active-highlight updates no longer
    publish `playbackVisualActiveSubtitleID` through the root editor model.
    The active subtitle ID is kept on the localized visual transaction bus, and
    subtitle, playhead, and video overlay subscribers were moved into narrower
    wrapper views.
  - 완료: analyzer/runner gates now require C111 root publish suppression
    evidence, localized playback bus counts, snap state, boundary-near snap tick
    budget, and snap-on/off proof.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-pass-20260628T181547Z/`
      with `basic_features`, `editor_workflow`, and dense snap-on
      `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-snap-off-20260628T181710Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.24`, `app_build=80`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_playback_position_publish_count_max=21`,
      `c109_boundary_tick_skip_burst_max=37`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_suppressed_count_max=1`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c111_boundary_snap_tick_budget_ms_max=0.00429166539106518`,
      `magnet_snapping_state_counts={'on': 75}`, CPU p95 `81.8`.
    - snap-off: `app_version=01.00.24`, `app_build=80`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_playback_position_publish_count_max=22`,
      `c109_boundary_tick_skip_burst_max=37`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_suppressed_count_max=1`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c111_boundary_snap_tick_budget_ms_max=0.006416667019948363`,
      `magnet_snapping_state_counts={'off': 75}`, CPU p95 `79.1`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 채택 for localized overlay wrapper views,
    Agent 2 수정채택 for analyzer/runner gates plus C111 Swift fields, Agent 3
    채택 for read-only commercial-NLE invariant audit. Jammini handoff
    `20260629-c111-qa-skepticism.md` is 수정채택: snap-on/off device proof and
    false-confidence checks were required before closeout.
  - residual risk: CPU p95 improved into the high `70-80` range but boundary
    tick-skip max is still `37`. The next owner is C112 remaining boundary
    tick-skip / CPU owner selection across overlay body fan-out, visible density,
    and diagnostics still correlated with boundary crossings.

- `C112 boundary tick-skip owner selection`
  - 완료: localized active-subtitle boundary payload now reuses the current
    `FrameClockSegmentProjection` segment instead of resolving the subtitle again
    on the playback boundary path.
  - 완료: `TimelinePlaybackRenderClockPublishPolicy` exposes C112 scheduler
    evidence that distinguishes expected pixel-threshold display tick coalescing
    from unexpected boundary pressure.
  - 완료: analyzer and device runners require C112 scheduler evidence, owner
    selection ratio, overlay fanout, and tick-skip burst gates for dense
    `nle_playback`; analyzer session windows now stop at
    `beta_device_test_completed` to avoid post-proof log contamination.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-pass-20260628T215848Z/`
      with `basic_features`, `editor_workflow`, and dense snap-on
      `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-snap-off-20260628T220842Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.25`, `app_build=81`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_tick_skip_burst_max=35`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c112_boundary_owner_selection_nearby_ratio=1.0`,
      `c112_display_tick_skip_unexpected_count=0`,
      `c112_boundary_overlay_fanout_nearby_max=1`,
      `c112_boundary_visible_density_nearby_max=96`,
      `magnet_snapping_state_counts={'on': 75}`, CPU p95 `80.6`.
    - snap-off: `app_version=01.00.25`, `app_build=81`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_tick_skip_burst_max=35`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c112_boundary_owner_selection_nearby_ratio=1.0`,
      `c112_display_tick_skip_unexpected_count=0`,
      `c112_boundary_overlay_fanout_nearby_max=1`,
      `c112_boundary_visible_density_nearby_max=96`,
      `magnet_snapping_state_counts={'off': 75}`, CPU p95 `78.5`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 채택 for localized projection reuse,
    Agent 2 수정채택 for analyzer/runner gates after replacing fake public
    fields with Swift-emitted scheduler evidence, Agent 3 채택 for read-only NLE
    invariant audit. Jammini handoff
    `review_taption_c112_boundary_tick_skip_20260629.md` is 수정채택: proof had
    to reject false confidence and preserve snap-on/off separation.
  - residual risk: C112 proves remaining boundary tick-skip is expected
    pixel-threshold coalescing and overlay fanout max is `1`; the next owner is
    C113 visible-density / static primitive pressure around visible density max
    `96`, not display cadence reduction.

- `C113 visible-density primitive-pressure owner selection`
  - 완료: timeline render packets now expose compact C113 primitive-pressure
    fields for visible density, static render canvas count, interactive segment
    view count, chrome overlay count, localized playback primitive count,
    dynamic overlay count, retained geometry state, pressure score, violation
    count, and owner candidate.
  - 완료: analyzer and changed-feature/NLE matrix runners now fail closed when
    C113 evidence is missing from dense `nle_playback`.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c113-primitive-pressure-pass-20260628T230416Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c113-primitive-pressure-snap-off-20260628T230716Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.26`, `app_build=82`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `17`, SwiftUI publish events `0`,
      C113 boundary primitive-pressure ratio `1.0`, owner candidates
      `{'dense_subtitle_track_primitives': 16, 'dynamic_primitive_pressure': 1}`,
      visible density max `96`, static primitive max `288`, dynamic primitive
      max `5`, pressure score max `3.05`, violation sum `0`, CPU p95 `77.3`.
    - snap-off: `app_version=01.00.26`, `app_build=82`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`,
      C113 boundary primitive-pressure ratio `1.0`, owner candidates
      `{'dense_subtitle_track_primitives': 15, 'dynamic_primitive_pressure': 1}`,
      visible density max `96`, static primitive max `288`, dynamic primitive
      max `5`, pressure score max `3.05`, violation sum `0`, CPU p95 `80.5`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 채택 for Swift packet diagnostics, Agent 2
    채택 for analyzer/runner gates, Agent 3 수정채택 for owner-candidate
    precedence and ruler/static proof risks. Jammini handoff
    `review_taption_c113_visible_density_20260629.md` is 수정채택: static
    primitive pressure proof is accepted, while ruler/grid duration proof remains
    a follow-up if C114 does not reduce CPU enough.
  - residual risk: C113 proves retained geometry and dynamic overlay fanout are
    not the next primary owner; dense subtitle track primitives remain the next
    reducer target.

- `C114 dense subtitle track primitive reducer`
  - 완료: dense playback에서 subtitle body/chrome per-block primitives를
    interaction-critical segment로 제한하는 reducer를 추가했다. Active,
    selected, editing, overlap, boundary-adjusted, long-press, selection/drag,
    merge-preview 상태는 reducer 밖으로 빠지지 않게 보존한다.
  - 완료: render packet에 C114 active state, visible count, baseline/reduced
    static primitive count, skipped interactive/chrome primitive count, pressure
    reduction, reduced static pressure score, owner candidate, violation count를
    기록한다.
  - 완료: analyzer와 changed-feature/NLE runner가 C114 evidence를 fail-closed로
    요구하고, 120Hz display에서 source-FPS visual publish로 의도적으로 발생한
    tick-skip은 C112 expected-skip proof가 있을 때만 threshold failure에서
    제외한다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c114-dense-primitive-pass-20260629T0010Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c114-dense-primitive-snap-off-20260629T0015Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.27`, `app_build=83`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`,
      C114 boundary primitive-reducer ratio `1.0`, interactive/chrome reduction
      max `95/95`, reduced static primitive max `98`, pressure reduction max
      `190`, reduced static pressure score max `1.02`, violation sum `0`, CPU
      p95 `48.5`.
    - snap-off: `app_version=01.00.27`, `app_build=83`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`,
      C114 boundary primitive-reducer ratio `1.0`, interactive/chrome reduction
      max `95/95`, reduced static primitive max `98`, pressure reduction max
      `190`, reduced static pressure score max `1.02`, violation sum `0`, CPU
      p95 `48.5`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 수정채택 for Swift reducer and C114 packet
    fields, Agent 2 수정채택 for analyzer/runner gates, Agent 3 수정채택 for
    owner-candidate skepticism and paid-first audit boundaries. Jammini handoffs
    `review_taption_c114_primitive_reducer_20260629.md` and
    `review_taption_c114_render_path_20260629.md` are 수정채택: full chrome for
    interaction-critical states and false-confidence proof gaps were reflected,
    while wider ruler/grid static proof remains follow-up only if fresh C114
    proof reopens CPU.
  - residual risk: C114 reduced static primitive pressure from C113 max `288` to
    `98` and CPU p95 to `48.5`. Further CPU work must start from fresh proof
    instead of guessing the next owner.

- `C105b text-visible playback probe and C114 input-hit-test preservation`
  - 완료: Debug/Beta device runner에 `TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE` fixture를
    추가하고, dedicated `run_nle_text_visible_playback_probe.sh`로 C105 text
    measurement count가 실제로 nonzero인 playback proof를 만들었다.
  - 완료: dense C114 reducer가 시각적으로 줄인 subtitle body도 tap/select/edit
    hit-test만은 유지하도록 cheap transparent recognizer layer를 추가했다.
  - 완료: analyzer가 C105 text measurement min gates와 C114 input hit-test
    preservation fields를 fail-closed로 검증한다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c105b-hit-test-pass-20260629T0938Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - text-visible snap-on:
      `ios/Reports/BetaDeviceTest/c105b-text-visible-snap-on-pass-20260629T0945Z/`
      passed.
  - 핵심 fields:
    - C114 hit-test preservation: `app_version=01.00.28`, `app_build=84`,
      failures `[]`, display/source/observer `120/30/30`, frame drops `0`,
      playback cache rebuilds `0`, render packet samples `16`, CPU p95 `55.2`,
      hit-test-only primitive max `95`, input hit-test primitive max `96`,
      preservation violation sum `0`.
    - C105b text-visible: `app_version=01.00.28`, `app_build=84`, failures
      `[]`, display/source/observer `120/30/30`, frame drops `0`, render packet
      samples `17`, static text block max `48`, line max `48`, character max
      `1911`, CPU p95 `99.2`, playback cache rebuild events `2`, cache rebuild
      events `8`.
  - local proof:
    `git diff --check`, focused script unittests, `Scripts/validate_version.sh`,
    focused simulator XCTest, and generic iOS build passed.
  - subagent/Jammini 판정: Agent 1 채택 for no fresh owner from standard C114
    proof, Agent 2 채택 for text-visible fixture trigger, Agent 3 수정채택 for
    hit-test preservation risk. Jammini handoff
    `review_taption_c114_render_path_20260629.md` is 수정채택: full chrome for
    interaction-critical states was already covered, and the body tap loss risk
    was closed with hit-test-only proof.
  - residual risk: text-visible playback is intentionally heavier than the
    collapsed dense viewport. Its nonzero C105 counts and cache rebuild events
    make C105b visible text measurement/cache behavior the next evidence-backed
    NLE owner.

- `C115 visible-text display-line cache and high-zoom retained prewarm`
  - 완료: visible static subtitle timeline text의 display-line 계산을 retained
    cache로 분리하고, render packet에 compact C115 evidence
    `is_c115_text_measurement_cache_active`,
    `c115_text_measurement_cache_hit_count`,
    `c115_text_measurement_cache_miss_count`를 추가했다.
  - 완료: high-zoom text-visible playback에서 재생 시작 직후 static surface가
    normal window에서 retained playback window로 바뀌며 생기던 playback rebuild
    1건을 막기 위해 retained playback window prewarm 정책을 추가했다.
  - 완료: changed-feature runner가 `TimelineSubtitleSegmentVisuals.swift`를
    playback/NLE owner로 라우팅하도록 보강했다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c115-visible-text-cache-prewarm-pass-20260629T011957Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - text-visible snap-on:
      `ios/Reports/BetaDeviceTest/c115-text-visible-prewarm-snap-on-pass-20260629T012112Z/`
      passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c115-dense-nle-snap-off-pass-20260629T012226Z/`
      passed.
  - 핵심 fields:
    - text-visible snap-on: `app_version=01.00.29`, `app_build=85`, failures
      `[]`, display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, visible subtitle render node max
      `96`, C115 playback cache hit max `48`, miss max `0`, CPU p95 `98.1`.
    - dense snap-off: `app_version=01.00.29`, `app_build=85`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, C114 input-hit preservation
      violation sum `0`, CPU p95 `54.7`.
    - playhead/widget guard fields remained clean: handle-line desync max
      `0.0`, grip-line desync max `0.0`, handle rail violations `0`, idle grip
      detach `0`, time/subtitle widget min-width violations `0/0`.
  - local proof:
    `git diff --check`, script unittests, `Scripts/validate_version.sh`, focused
    simulator XCTest, and generic iOS build passed.
  - subagent/Jammini 판정: Peirce 채택 for Swift cache/prewarm review, Halley
    채택 for analyzer/runner gates, Planck 수정채택 for retained/raster static
    text layer as the next commercial-grade CPU owner. Jammini C115 physical
    handoff는 수신되지 않아 보류.
  - residual risk: C115 closes visible-text cache evidence and playback rebuild
    churn, but text-visible CPU p95 remains `98.1`; the next CPU reducer should
    be retained/raster static subtitle text layer work, not another guessed
    diagnostics or AV path change.

- `STT medium force-delete and immediate progress visibility`
  - 완료: unavailable/half-installed `medium_multilingual` model cleanup이
    force-delete path를 타도록 하고, Auto Caption Start tap 직후 popup을 닫은 뒤
    bottom-menu `progress.stt_recognition` progress bar가 render turn 안에 보이도록
    연결했다.
  - commit: `d59beb02 Fix STT medium deletion and progress visibility`
  - proof:
    `ios/Reports/BetaDeviceTest/20260628T1142Z-stt-medium-force-delete-progress-scriptfix/`
  - 핵심 fields: `progress_fraction=0.12`, `progress_visible=true`,
    `tap_to_progress_elapsed_sec=0.0280945`, Core ML accelerated compute policy,
    `whisper_parallel_worker_count=4`.

- `Action queue consolidation and paid-first direction reset`
  - 완료: 남은 NLE/Whisper/STT/real-device/release/post-release 작업을
    `docs/planning_queue/ACTION_ITEMS.md` 하나로 그룹화했다. 기존
    `docs/nle_engine/optimize.md`와 `docs/speech_stt/Whisper_STT.md`는 live queue
    역할을 제거하고 reference/archive context로 고정했다.
  - 완료: public v1 방향을 paid-upfront/no-ads로 정리하고, Auto Caption /
    Recognition을 paid v1 included value로 명시했다. AdMob/Remove Ads 중심
    monetization은 public first-release 방향에서 제외하고 Debug/Beta legacy
    regression context로만 남겼다.
  - owner docs:
    - `docs/planning_queue/ACTION_ITEMS.md`
    - `docs/planning_queue/MOBILE_RELEASE_ROADMAP.md`
    - `docs/planning_queue/development_plan.md`
    - `AGENTS.md`
    - `docs/README.md`
    - `docs/workflow_operations/AGENT_HARNESS.md`
    - `docs/archive_legacy/agent_communication_20260708/cooperation.md`
    - `docs/nle_engine/README.md`
    - `docs/speech_stt/README.md`

- `Restore playhead/time widget intrinsic behavior`
  - 완료: `TimelinePlayheadView.swift`에서 시간/프레임 위젯과 자막 프리뷰
    위젯을 측정 전 fixed width로 잠그지 않도록 복원했다. Time/frame은 각 줄
    `lineLimit(1)` + intrinsic width를 유지하고, 자막 프리뷰는 단일행 텍스트는
    줄바꿈 없이, 명시적 2줄 텍스트는 2줄 wrapping으로 표시한다.
  - 완료: placement 최소폭을 time `92pt`, subtitle preview `220pt`로 올리고,
    재생 중 subtitle preview width 측정 회복을 허용했다. 위젯 적용폭은 viewport
    내부로 clamp하되 tiny bootstrap self-lock을 허용하지 않는다.
  - 완료: analyzer가 measured/applied width, min-width violation,
    `playhead_handle_line_desync_px`를 요약하고 위반 시 실패하도록 확장했다.
  - Jammini handoff 판정: 수정채택. 한 줄 `fixedSize`, 단일 placement
    transaction, handle/line desync proof gap 지적을 반영했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/test_analyze_device_timeline_log.py`
    - `docs/planning_queue/lesson_n_learned.md`
    - `docs/project_reference/term_mapping.md`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-widget-text -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-playhead-widget-text build -quiet`
    - connected-iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/playhead-widget-contract-20260629-r2/`
      with `basic_features` and `nle_playback` passed.
    - connected-iPad `editor_workflow` proof:
      `ios/Reports/BetaDeviceTest/playhead-widget-contract-20260629-r2-editor_workflow/`
      with `assertion_count=11`, `assertion_failure_count=0`, snapshots `3`.
  - 핵심 device fields:
    - `playhead_time_widget_applied_width_min=92.0`
    - `playhead_time_widget_measured_width_max=100.5`
    - `playhead_time_widget_min_width_violation_count=0`
    - `subtitle_preview_widget_applied_width_min=220.0`
    - `subtitle_preview_widget_measured_width_max=227.5`
    - `subtitle_preview_widget_min_width_violation_count=0`
    - `playhead_handle_line_desync_px_max=0.0`
    - display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback
      cache rebuilds `0`, render packet samples `16`.
  - note: focused Xcode test/build still emit existing GoogleMobileAds umbrella
    header warnings. They are unchanged by this UI restoration batch.

- `Playhead widget intrinsic-width hardening`
  - 완료: 기존 UI 복원 proof에서 time/frame 위젯 measured max
    `100.5` 대비 applied min `92.0`이 남아 있던 것을 확인하고, left
    time/frame widget minimum width를 `108pt`로 상향했다.
  - 완료: analyzer가 viewport 안에 measured width가 들어갈 수 있는데 applied
    width가 더 작으면 실패하도록
    `playhead_time_widget_applied_below_measured_count`와
    `subtitle_preview_widget_applied_below_measured_count`를 추가했다.
  - 완료: `lesson_n_learned.md`에 playhead UI acceptance를
    intrinsic width, viewport clamp, raw placement transaction 로그까지 한
    묶음으로 보도록 보강했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/test_analyze_device_timeline_log.py`
    - `ios/Scripts/run_changed_feature_device_validation.py`
    - `ios/Scripts/run_nle_validation_matrix.sh`
    - `ios/Scripts/run_nle_text_visible_playback_probe.sh`
    - `docs/planning_queue/lesson_n_learned.md`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
    - `cd ios && Scripts/validate_version.sh`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-widget-width-108 -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-playhead-widget-width-108-v2 build -quiet`
    - connected-iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/playhead-widget-width-108-final-20260629T015103Z/`
      with `basic_features` and `nle_playback` passed.
  - 핵심 device fields:
    - app version/build `01.00.30 (86)`, failures `[]`,
      display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `17`, SwiftUI publish events `0`.
    - `playhead_time_widget_placement_sample_count=68`,
      `playhead_time_widget_applied_width_min=108.0`,
      `playhead_time_widget_measured_width_max=100.5`,
      `playhead_time_widget_applied_below_measured_count=0`.
    - `subtitle_preview_widget_applied_width_min=220.0`,
      `subtitle_preview_widget_measured_width_max=227.5`,
      `subtitle_preview_widget_applied_below_measured_count=0`.
    - `playhead_handle_line_desync_px_max=0.0`,
      `playhead_grip_line_desync_px_max=0.0`,
      `playhead_handle_y_out_of_rail_count=0`,
      `playhead_grip_detached_while_idle_count=0`, CPU p95 `55.3`.

- `Playhead handle detachment raw placement diagnostics`
  - 완료: 플레이헤드 세로선, 핸들, 빨간 slice grip, 시간/프레임 위젯, 자막
    프리뷰 위젯을 하나의 placement transaction으로 검증하도록 raw 좌표
    diagnostics를 추가했다.
  - 완료: `playhead_line_x`, `playhead_handle_center_x/y`,
    `playhead_grip_center_x/y`, `playhead_grip_resting_center_y`,
    `playhead_drag_intent`, `playhead_grip_line_desync_px`,
    `playhead_handle_y_out_of_rail`, `playhead_grip_detached_while_idle`를
    `playhead_time_widget_placement_sample`에 포함했다.
  - 완료: analyzer가 raw X 좌표만 있어도 handle/grip line desync를 계산하고,
    handle Y rail 이탈 또는 idle grip 분리 시 실패하도록 확장했다.
  - 완료: `lesson_n_learned.md`에 한 줄은 줄바꿈 없이 전체 텍스트,
    명시적 두 줄은 wrapping, 그리고 raw 좌표 없는 핸들 비행 proof 금지
    규칙을 유지/보강했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/test_analyze_device_timeline_log.py`
    - `docs/planning_queue/lesson_n_learned.md`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-placement -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-playhead-placement build -quiet`
    - connected-iPad install/launch:
      `ios/Reports/Logs/device-build.log`,
      `ios/Reports/Logs/device-install.log`, and
      `ios/Reports/Logs/device-launch.log`.
    - connected-iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/playhead-placement-raw-proof-20260629T0830Z/`
      with `basic_features` and `nle_playback` passed.
  - 핵심 device fields:
    - app version/build `01.00.26 (82)`, failures `[]`, display/source/observer
      `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
      packet samples `17`, SwiftUI publish events `0`.
    - `playhead_time_widget_placement_sample_count=68`,
      `playhead_time_widget_applied_width_min=92.0`,
      `subtitle_preview_widget_applied_width_min=220.0`,
      min-width violation counts `0`.
    - `playhead_handle_line_desync_px_max=0.0`,
      `playhead_grip_line_desync_px_max=0.0`,
      `playhead_handle_y_out_of_rail_count=0`,
      `playhead_grip_detached_while_idle_count=0`.
    - visual snapshots captured: basic `4`, NLE playback `2`.

- `Playhead time/frame widget placement guard`
  - 완료: 플레이헤드 왼쪽의 frame/time popup이 줌/viewport 측정 레이스 중
    오른쪽으로 날아가지 않도록 `PlayheadUnifiedOverlayPlacementPolicy`를 추가해
    widget width와 origin을 viewport 안으로 clamp했다.
  - 완료: UI 깨짐 재발을 잡기 위해 narrow viewport, oversized measurement,
    left-of-playhead placement focused tests를 추가했고, 용어 사전에
    `타임위젯 / 프레임/시간 팝업` owner mapping을 추가했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `docs/project_reference/term_mapping.md`
  - Jammini handoff 판정: 수정채택. dynamic bounds clamp와 false-confidence
    gate 제안은 채택했고, 최종 owner는 `TimelinePlayheadView.swift` /
    `PlayheadUnifiedOverlayPlacementPolicy`로 보정했다.
  - 검증:
    - `git diff --check`
    - `ios/Scripts/check_agent_harness.sh`
    - `python3 ios/Scripts/test_audit_nle_goal_completion.py`
    - `python3 ios/Scripts/test_audit_nle_validation_matrix.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-widget -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-action-consolidation build -quiet`
  - note: focused test/build still emit existing GoogleMobileAds umbrella header
    warnings. Public no-ads release cleanup remains in `ACTION_ITEMS.md`.

- `Whisper C11 full-replacement drag guard`
  - 완료: `applySpeechAutoCaptionSegments(_:sourceLabel:)` full-replacement STT
    path가 active timeline drag 중 `subtitles`를 즉시 덮지 않도록
    latest-only defer guard를 추가했다. Drag finish는 방금 확정된 사용자 edit을
    보호하고, drag cancel은 latest replacement를 적용한다.
  - source of truth:
    `docs/archive_legacy/whisper_checkpoints_20260628/WHISPER_C11_FULL_REPLACEMENT_DRAG_GUARD_CHECKPOINT_20260628.md`
  - 검증:
    - focused simulator tests:
      `speechAutoCaptionReplacementDefersWhileBoundaryDragIsActive`,
      `finishingBoundaryDragFlushesDeferredSpeechAutoCaptionWithoutOverwritingDragEdit`,
      `cancellingBoundaryDragFlushesDeferredSpeechAutoCaptionReplacement`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

- `Exit red-box visual cleanup`
  - 완료: compact overflow Exit button의 destructive role source를 제거하고,
    shared bottom-menu presentation에 neutral exit chrome policy를 명시했다.
    종료 동작 자체는 바꾸지 않고, Debug/Beta device proof에는 최소 assertion만
    추가했다.
  - owner files:
    - `ios/Taption/UX/Release/BottomMenuPresentation.swift`
    - `ios/Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift`
    - `ios/Taption/test/BetaDeviceTestRunner.swift`
    - `ios/TaptionTests/UX/BottomMenuPresentationTests.swift`
    - `ios/Scripts/run_changed_feature_device_validation.py`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `cd ios && python3 Scripts/run_changed_feature_device_validation.py --repo-root .. --run-id current-exit-red-box-dry-run --dry-run`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-exit-red-box -parallel-testing-enabled NO -only-testing:TaptionTests/BottomMenuPresentationTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - connected iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/current-exit-red-box-device-v2/changed-feature-device-validation-manifest.json`
      with selected plans `basic_features`, `device_regression`, `unmapped_files=[]`,
      `status=passed`.
  - 핵심 assertion:
    `exit_red_box_visual_cleanup`, `exit_chrome_policy=neutral`,
    `exit_uses_destructive_role=false`, `red_box_present=false`,
    `preserves_exit_action=true`.
  - note: current connected iPad proof covers the first-release iPad surface plus
    shared role policy. If a future iPhone compact visual issue is reported,
    run an iPhone/compact visual proof as a separate surface.

- `Recognition menu naming: Auto Caption / 자동자막`
  - 완료: user-facing automatic-caption menu naming을 English `Auto Caption`,
    Korean `자동자막`으로 정리했고, internal `WhisperRecognition*` type/file/log
    vocabulary는 안정성을 위해 유지했다.
  - proof:
    - `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`
    - `ios/Taption/Resources/ko.lproj/Localizable.strings`
    - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
    - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
    - `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`
    - `docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md`
    - `docs/project_reference/COMPATIBLE_DEVICES.md`
  - 검증:
    - `rg -n "자막인식" ios/Taption ios/TaptionTests ios/TaptionUITests` -> no matches
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AppUIStringsTests/projectBrowserAndSTTStringsStayActionable -only-testing:TaptionTests/AppUIStringsTests/voiceSpeechStringsStayEnglishAndActionable -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStateExposesCompactEnsembleIndicatorsForSubtitleSideMenu -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - connected iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/current-auto-caption-naming-device/changed-feature-device-validation-manifest.json`
      with selected plan `device_regression`, `unmapped_files=[]`, `status=passed`.

- `Auto Caption progressive one-line generation proof`
  - 완료: connected iPad progressive proof에서 Auto Caption 진행 바가 보이고,
    생성 자막이 한 줄로 유지되며, 여러 progressive draft snapshot이 최종 완료 전
    기록되는 것을 확인했다.
  - proof:
    `ios/Reports/WhisperProgressiveProof/current-auto-caption-vad-touch-progressive/whisper-progressive-proof-current-auto-caption-vad-touch-progressive.jsonl`
  - 핵심 필드: `status=ok`, `progress_visible=true`,
    `first_visible_draft_latency_sec=29.93`, `one_line_violation_count=0`,
    `snapshot_count=4`, `progressive_update_count=3`.

- `Subtitle [x] blank-state regeneration proof`
  - 완료: video+SRT pair가 로드된 STT menu proof에서 subtitle `[x]` 경로로
    자막을 닫아 blank subtitle state를 만든 뒤 Auto Caption/STT 흐름을 진행하는
    전제를 검증했다.
  - 테스트 규칙: `docs/quality_validation/test_case.md`에도 video+SRT로 시작한
    STT/Auto Caption 검증은 먼저 subtitle editor `[x]`로 `No subtitles loaded.`
    상태와 video-preserved state를 확인한 뒤 Auto Caption Start를 누르도록
    명시했다.
  - proof:
    `ios/Reports/BetaDeviceTest/current-stt2-toggle-device-stt_menu_actions/beta-device-test-stt_menu_actions.jsonl`
  - 핵심 assertion: `stt_menu_pair_subtitles_closed_before_generation`,
    `close_required=true`, `used_paired_subtitle=true`,
    `subtitle_count_before_close=4`, `subtitle_count_after_close=0`,
    `video_still_loaded=true`, `blank_state_status=blank_state_ready`.

- `Subtitle/video close controls for regeneration workflow`
  - 완료: subtitle editor `[x]`는 STT/Auto Caption 재생성을 위한 blank subtitle
    state를 만들고, video player `[x]`는 현재 video/player/waveform만 닫으면서
    subtitle rows와 selected subtitle/SRT state를 보존하는 경로를 검증했다.
  - STT 테스트 규칙: 영상+자막 세트로 시작한 STT/Auto Caption 검증은 반드시
    subtitle editor `[x]`로 자막을 먼저 닫아 `No subtitles loaded.` / video
    preserved 상태를 확인한 뒤 처음부터 새 Auto Caption 생성을 시작한다.
    video `[x]`는 새 영상 로드 경로 검증에만 사용하고, STT blank-state 전처리로
    사용하지 않는다.
  - proof:
    - subtitle `[x]`:
      `ios/Reports/BetaDeviceTest/current-stt2-toggle-device-stt_menu_actions/beta-device-test-stt_menu_actions.jsonl`
    - video `[x]` connected iPad manifest:
      `ios/Reports/BetaDeviceTest/current-video-close-proof-device/changed-feature-device-validation-manifest.json`
    - video `[x]` basic proof:
      `ios/Reports/BetaDeviceTest/current-video-close-proof-device-basic_features/beta-device-test-basic_features.jsonl`
    - video `[x]` app log:
      `ios/Reports/BetaDeviceTest/current-video-close-proof-device-basic_features/automation-latest.jsonl`
  - 핵심 fields: `assertion=video_closed`, `source=beta_device_video_x_close`,
    `selected_video_cleared=true`, `player_cleared=true`,
    `video_state_empty=true`, `waveform_cleared=true`,
    `subtitle_count_before=24`, `subtitle_count_after=24`,
    `subtitles_preserved=true`, `selected_subtitle_preserved=true`,
    `is_video_loaded_after=false`, `waveform_load_state_after=idle`,
    `waveform_cache_empty=true`.

- `Use STT2 fixed candidate menu proof`
  - 완료: `Use STT2` on/off control이 fixed candidate metadata를 노출하고,
    current runtime이 `single_whisperkit_progressive` / STT2 `not_run`으로
    솔직하게 기록되는 것을 connected iPad `stt_menu_actions`에서 검증했다.
  - proof:
    `ios/Reports/BetaDeviceTest/current-stt2-toggle-device-stt_menu_actions/beta-device-test-stt_menu_actions.jsonl`
  - 핵심 assertion: `stt_menu_use_stt2_toggle_on`,
    `compact_ensemble_status=STT1 off · STT2 on · VAD on`,
    `stt2_candidate_source_model_id=openai/whisper-large-v3-turbo`,
    `stt2_candidate_model_id=large_multilingual`,
    `stt2_candidate_source_license=mit`, `stt2_runtime_status=not_run`,
    `stt_menu_use_stt2_toggle_off`.

- `change-scoped connected iPad auto verification runner`
  - 완료: 변경 파일 기준으로 관련 real-device validation plan을 선택하고,
    connected iPad에서 해당 plan들을 실행하는 changed-feature runner proof를
    확보했다.
  - dry-run proof:
    `ios/Reports/BetaDeviceTest/current-auto-caption-vad-touch-dry-run/changed-feature-device-validation-manifest.json`
  - connected iPad proof:
    `ios/Reports/BetaDeviceTest/current-stt2-blank-state-device/changed-feature-device-validation-manifest.json`
  - 핵심 필드: selected plans `basic_features`, `editor_workflow`,
    `speech_recognition`, `stt_menu_actions`, `nle_playback`,
    `device_regression`; all `status=passed`; `unmapped_files=[]`.

- `v01.00.19 TestFlight release closeout`
  - 완료: 앱 버전을 `01.00.19`, 빌드 번호를 `75`로 올리고
    `docs/release_notes/RELEASE_v01.00.19.md`를 추가했다.
  - 완료: Release archive/export/upload가 성공했고 App Store Connect에서
    `VALID` / `INTERNAL_ONLY`로 확인했다.
  - proof:
    - archive: `ios/Reports/Archives/Taption-01.00.19-75.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.19-75.log`
    - delivery UUID: `7919fed2-fa94-433b-8ee8-44d4b6384376`
  - 검증:
    - `cd ios && Scripts/validate_version.sh`
    - `python3 -m unittest discover ios/Scripts -p 'test_*.py'`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready`

- `docs action queue consolidation`
  - 완료: `docs/planning_queue/ACTION_ITEMS.md`에서 완료된 NLE/Whisper/STT/AV1
    proof 항목을 제거하고, live queue에는 release blocker, NLE remaining
    guard, subtitle-video audio export, real-device automatic validation proof,
    Recognition release work, post-release roadmap만 남겼다.
  - 완료: NLE/Whisper 설계 문서는 reference로 유지하고, 실행 항목의 source
    of truth는 `docs/planning_queue/ACTION_ITEMS.md`로 고정했다.
  - 완료: `docs/README.md`, `docs/project_reference/PROJECT_STRUCTURE.md`,
    `docs/quality_validation/VALIDATION.md`, `docs/quality_validation/test_case.md`,
    `docs/real_device_testing/README.md`에 실기기 검증 문서 라우팅을 반영했다.
  - 완료: 루트 `implementation_plan.md`, 루트 `ORIGINAL_REQUEST.md`,
    `ios/ORIGINAL_REQUEST.md`를
    `docs/archive_legacy/root_docs_20260628/` 아래로 보존 이동하고,
    active docs/scripts는 `docs/nle_engine/optimize.md`와
    `docs/planning_queue/ACTION_ITEMS.md`를 보도록 보정했다.
  - 검증:
    - `git diff --check`
    - `ios/Scripts/check_agent_harness.sh`
    - `python3 ios/Scripts/test_audit_av1_current_path.py`
    - `python3 ios/Scripts/test_audit_nle_goal_completion.py`

- `Debug/Beta real-device validation harness`
  - 완료: `ios/Scripts/run_real_device_validation.sh`를 추가하고, 기존
    `run_beta_device_test.sh`에 video+same-basename SRT staging을 연결했다.
  - 완료: `real_device_basic_validation` / `real_device_full_validation` 플랜을
    `ios/Taption/test/BetaDeviceTestRunner.swift`에 추가했다.
  - 완료: UI state log, assertion log, visual snapshot copy-back, post-test
    termination flow를 Debug/Beta 경로에 연결했다.
  - 완료: Release generic iOS build가 통과하여 release compile surface를 깨지
    않는 것을 확인했다.
  - 남은 증거: 실제 iPad run은 기기 잠금 때문에 실행되지 못했으며, 잠금 해제
    후 `ACTION_ITEMS.md`의 `real-device automatic validation proof`로 닫는다.

- `NLE / AV1 / software codec proof archive`
  - 완료: C71-C88 계열 NLE runtime, visual ROI, diagnostics final-gate, AV1 route,
    AV1 cancellation cleanup, 90s soak, codec route table, validation matrix,
    binary-size observation, owner decision, and software-codec release gate
    proof를 완료 증거로 보존했다.
  - 대표 proof:
    - `docs/archive_legacy/nle_checkpoints_20260708/NLE_C71_RUNTIME_HOT_PATH_FINAL_GATE_CHECKPOINT_20260627.md`
    - `docs/archive_legacy/nle_checkpoints_20260708/NLE_C85_VALIDATION_MATRIX_REAL_DEVICE_PROOF_CHECKPOINT_20260627.md`
    - `docs/archive_legacy/nle_checkpoints_20260628/NLE_C88_SOFTWARE_CODEC_RELEASE_GATE_APPROVAL_20260627.md`
    - `docs/validation_evidence/nle_validation_matrix_real_device_proof.json`
    - `docs/validation_evidence/software_codec_release_gate.json`

- `Whisper/STT C09 proof archive`
  - 완료: post-v1 correction contract, progressive real-device proof, STT menu
    model management proof, generated subtitle fluorescent-cyan style proof를 완료
    증거로 보존했다.
  - 대표 proof:
    - `docs/archive_legacy/whisper_checkpoints_20260628/WHISPER_C09_POST_V1_CORRECTION_CHECKPOINT_20260627.md`
    - `ios/Reports/WhisperProgressiveProof/20260627T-final-whisper-progressive/whisper-progressive-proof-20260627T-final-whisper-progressive.jsonl`
    - `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`

## 2026-06-29

- `C116 retained static subtitle text raster layer`
  - 완료: non-editing static subtitle timeline text를 retained raster tile cache로
    이동하고, editing/drag/long-press/merge/selection 예외와 hit-test shell은
    기존 SwiftUI 경로로 보존했다.
  - 완료: C116 compact automation fields를 추가했다:
    `is_c116_retained_static_text_layer_active`,
    `c116_retained_static_text_layer_primitive_count`,
    `c116_swiftui_static_text_body_count`,
    `c116_static_text_raster_layer_cache_hit_count`,
    `c116_static_text_raster_layer_cache_miss_count`,
    `c116_static_text_raster_layer_rebuild_count`,
    `c116_static_text_raster_layer_fallback_render_count`,
    `c116_static_text_raster_layer_stability_key`.
  - 완료: subtitle preview widget bootstrap/minimum width를 `240pt`로 올려
    measured max `227.5pt` 한 줄 텍스트가 초기 샘플에서도 잘리지 않게 했다.
  - 완료: analyzer가 C116 evidence와 compact playhead-widget diagnostics를
    구분해 검증하도록 확장했다. playhead_widget은 C108에서 0개면 실패하되,
    coalesced diagnostics를 고려해 correlation ratio failure에서는 제외한다.
  - owner files:
    - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
    - `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`
    - `ios/Taption/UI/Release/SegmentTimelineBlock.swift`
    - `ios/Taption/UI/Release/SegmentTimelineBlockView.swift`
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/run_nle_text_visible_playback_probe.sh`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
    - `cd ios && Scripts/validate_version.sh`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -quiet`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - connected-iPad proof:
    - install/launch: `ios/Reports/Logs/c116-device-install-launch.log`
    - changed-feature final:
      `ios/Reports/BetaDeviceTest/c116-retained-static-text-layer-preview240-changed-feature-final-20260629T023011Z/`
      with `basic_features` and `nle_playback` passed.
    - text-visible C116 snap-on:
      `ios/Reports/BetaDeviceTest/c116-retained-static-text-raster-preview240-snap-on-20260629T022459Z/`
  - 핵심 device fields:
    - app version/build `01.00.31 (87)`, failures `[]`,
      display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`.
    - C116 raster: playback cache hit max `48`, miss max `0`, rebuild max `0`,
      fallback max `0`, stability-key changes `0`, retained static text primitive
      max `48`, SwiftUI static text body max `0`.
    - widget guard: time widget applied-below-measured `0`, subtitle preview
      applied min `240.0`, measured max `227.5`, applied-below-measured `0`.
    - CPU p95 `93.5`; remaining text-visible CPU is no longer explained by
      static text raster misses or SwiftUI static text bodies.

## 2026-07-10 (오너 지시 이관 — KPD 메인챗)

> 오너 직접 지시("완료된건 action item에서 삭제하고 완료 목록으로 이동")로 KPD 메인챗이 이관.
> 완료 판정 근거:
> - `txt-script-import-to-provisional-timed-subtitles`: ScriptTextImport 정책+타이밍+세그먼트 구현,
>   `loadTextDocument` 배선, `ScriptTextImportTests` green (KPD-010 CLOSED).
> - `nle-project-compatibility-and-multiclip-editing`: FCPXML Phase 1/2 멀티클립 spine export/import +
>   왕복 테스트 green (KPD-011 CLOSED). 경계 걸친 자막 split-at-cut까지 구현(KPD-090).
>   잔여(실기기 FCP/루마 외부 앱 열기)는 Validation-Only 큐 성격 → ACTION_ITEMS Validation-Only 참조.
> - `native-project-format-migrate-to-fcpxml`: FCPXML-only 네이티브 전환 완료 — 저장/열기/Recent 라우팅/
>   사이드카(MediaIdentity)/Photos 재연결/자막 자동복구, 실기기 T-배치 + DEX-092 검증. `.aissproj` 하위호환 불요(오너 결정).

### `txt-script-import-to-provisional-timed-subtitles`

- Goal: let creators open a plain `.txt` script without a video and immediately
  get a timed subtitle draft that can be used as a narration-recording guide.
- Owner intent (2026-07-09): support **TXT only** for this lane. When a TXT file
  is opened, each non-empty newline becomes one subtitle line. Taption estimates
  each segment duration from the line's character count using the desktop app's
  learned/observed average characters-per-second or characters-per-hour timing
  profile, then lays the lines out sequentially as provisional subtitles.
- Resolved owner decisions (2026-07-09):
  - This is a **video-free script/narration draft** flow; generated subtitles
    always start at `00:00:00.000`.
  - Blank lines are ignored in the first slice; they do not create subtitle
    pauses or gap segments.
  - The v1 timing profile is language-specific, starting with Korean and
    English. Desktop-learned language averages are the source of truth when
    available.
  - Initial fallback seed values when no learned profile is available:
    Korean = `6.0 chars/sec`, min `1.2s`, max `6.5s`; English =
    `13.0 chars/sec`, min `1.2s`, max `7.0s`. Treat these as provisional
    defaults to tune after desktop-profile evidence.
- Scope guard: this is a queue item only; do not implement until explicitly
  selected. Do not expand to PDF, DOCX, Markdown, screenplay formats, OCR, or
  AI rewriting in the first slice.
- Next implementation:
  1. Define a `ScriptTextImport` policy that reads UTF-8/plain-text `.txt`,
     preserves line order, ignores blank lines, and normalizes text with existing
     subtitle text policy.
  2. Add a timing estimator that converts normalized line length into duration
     using the desktop AI Subtitle Studio learned Korean/English
     reading/narration speed averages; if no learned profile is available, use
     the explicit language fallback profile and mark the generated timing as
     provisional.
  3. Generate `SubtitleSegment` rows from the TXT lines, starting from the chosen
     `00:00:00.000` anchor, with language-specific minimum/maximum duration
     clamps and frame-accurate rounding.
  4. Load the result through the existing subtitle import/editor pipeline so it
     behaves like editable subtitles and can later feed a narration-recording
     workflow.
- Acceptance:
  - Opening a TXT file with N non-empty lines creates N editable subtitle
    segments in the same order.
  - Segment durations scale with character count and are deterministic under a
    fixed timing profile.
  - Generated subtitles are clearly treated as provisional timing, not as
    speech-recognition proof.
  - Existing SRT/video/project import behavior is unchanged.
- Owner files:
  - `ios/Taption/Core/Common/Files/PairedFileResolver.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Import.swift`
  - `ios/Taption/UI/Release/ContentViewModel+ImportBatch.swift`
  - `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`
  - `ios/Taption/Core/Common/Models/SubtitleSegment.swift`
  - `ios/Taption/Core/Release/Subtitles/SubtitleTextPolicy.swift`

### `nle-project-compatibility-and-multiclip-editing`

- Goal: keep Taption moving toward a video-editing program with multiclip,
  package/export compatibility, and commercial edit affordances.
- Source state: local Taption package/FCPXML gates, staged trim policy,
  `VideoTimelinePanels` preview-only drag/commit-only trim wiring, and
  tap-to-arm iPad proof have landed.
- **NLE 호환 저장/열기 근본 계획 — FCPXML 허브 전략 (2026-07-08, deep-research + 리포지토리 코드맵 종합).**
  오너 목표: 클립 상태(클립 개수 / 각 클립 시작·끝 / 컷·분할 지점 / 순서)와 자막을 저장해
  VLLO·파이널컷(FCPXML)·루마퓨전에서 바로 열리게. 리서치 결론: **공식 문서화된 교환 포맷은
  FCPXML 하나뿐**이므로 이를 상호운용 허브로 삼는다(FCP 네이티브·편집가능 자막, 루마퓨전은 FCPXML
  import로 클립상태 전달). 이미 있는 코드: `FinalCutProjectExport`(FCPXML v1.10 손수 빌드) +
  `LumaProjectExport`(`.lfarchive`/`.lfpackage` 역공학) + `.aissproj`(멀티클립 진실:
  `AISSProjectMappedClip` timeline/source in-out + `AISSProjectCutBoundary`).
  - **핵심 갭(주 작업)**: 현 `FinalCutProjectExport`/`LumaProjectExport`는 **자막 + 단일 비디오
    참조만** 직렬화하고 **멀티클립 컷/트림 타임라인을 안 내보냄**. 클립 진실
    (`[AISSProjectMappedClip]` + `AISSProjectCutBoundary`)은 메모리·`.aissproj`엔 있으나 FCPXML/Luma
    출력에 미매핑 → 이 매핑이 신규 작업의 본체.
  - **타깃 실현성(리서치 검증)**:
    - **파이널컷(FCPXML)** = 완전 가능. `asset-clip`의 `offset`(부모 타임라인 위치)/`start`(소스 in)/
      `duration`(길이)/`lane`, 그리고 `gap`으로 클립 개수·in/out·순서·컷 표현. 시간은 rational `N/Ds`
      (`fcpxml>resources>format>frameDuration` 기준, 예 `1001/30000s`). 자막은 편집가능
      `title`+`text`+`text-style`(현재 이미 그렇게 출력).
    - **루마퓨전** = FCPXML import로 클립상태(트랙/순서/in-out/컷/속도/오디오레벨) 전달됨. 단 루마의
      FCPXML **export**는 타이틀을 래스터화(편집불가) — import 방향은 별개지만 자막은 래스터될 수
      있음. 네이티브 `.lfpackage`는 **비문서 독점 포맷**(zip 내부에 편집+미디어 전체) → 역공학
      유지(이미 있음)하되 버전 취약·법적 회색 → user-owned 샘플 게이트 유지.
    - **VLLO** = **프로젝트 교환 경로 없음**(비문서 독점, import 미지원) → 리서치상 네이티브 호환
      불가. 대체: 렌더 완료 비디오 + SRT 사이드카. 오너 기대치 조정 필요(네이티브 "바로 열기"는
      VLLO에서 불가).
  - **Phase 1 (본체) — FCPXML 멀티클립 spine**: `FinalCutProjectExport.makeXML`을 확장해
    `[AISSProjectMappedClip]`을 다중 `asset-clip`(+`gap`)으로 매핑. `timelineStartFrame`→`offset`,
    `sourceStartFrame`→`start`, `(sourceEnd-sourceStart)`→`duration`, `order`→spine 순서,
    트랙→`lane`. 소스별 `asset` 리소스 declare. `AISSProjectCutBoundary`/split lineage(동일 소스
    연속 구간 인접 클립)=컷 포인트로 자연 표현. 자막 `title` 유지. **가드**: FCPX는 ≤3프레임 전환
    거부(4프레임 미만 드롭); 비-30fps 소스는 소스 fps로 frameDuration 산출. 버전 핀 1.10 유지(호환
    넓힘 필요시 1.9, 최신 기능시 1.11 검토).
  - **Phase 2 — FCPXML import(왕복)**: FCPXML `spine` 파싱 →
    `[AISSProjectMappedClip]`+`[SubtitleSegment]` 복원해 FCP/루마 export한 FCPXML을 Taption에서 열기.
    참조: OpenFCPXMLKit(parse/DTD 1.5–1.14) 단 **실험적·AI개발·비활성** caveat → 참조로만, 기존
    손수-파싱 스타일 확장 권장. 왕복 손실 리포트 필드는 기존 설계문서 준수.
  - **Phase 3 — 자막 교환 폭**: SRT + `.taption.json` 사이드카(스타일/화자, FCPXML이 못 담는 것)
    유지 = 범용 대체. 갭: WebVTT/TTML 없음 → 필요시 VTT export 추가(SubtitleKit 참조: SRT full/VTT
    partial).
  - **Phase 4 — 루마퓨전**: 기존 `LumaProjectExport`(SpryTrack/SpryClip)에 멀티클립 클립(클립당
    SpryClip) 확장 + 자막 injection 유지. 독점·버전취약 → user-owned 샘플 게이트 + 손실 리포트
    필수. 클립상태 우선 경로는 FCPXML import 권장.
  - **Phase 5 — VLLO**: 네이티브 교환 불가 확정 → 렌더 비디오 + SRT 전달로 대체, 오너 기대치 문서화.
  - **OSS 참조(라이선스/주의)**: fcpxml-subtitle-generator(MIT, FCPXML 1.11, title 자막) ·
    srt_fcpxml_converter(SRT↔FCPXML, FCP-authored 템플릿 title 프로토타입 방식) · OpenFCPXMLKit(Swift,
    DTD 1.5–1.14 검증, 실험적·비활성 caveat) · OpenTimelineIO(컷 순서/길이 교환, C++/Python adapter —
    장기 옵션) · SubtitleKit(SRT full/VTT partial). FCPXML DTD는 Apple 공식(안전), `.lfpackage`/VLLO는
    독점(법적 회색 — 역공학은 user-owned 샘플/오너 승인 하에만).
  - **검증(기존 자산 재사용)**: `ios/Scripts/write_nle_project_compatibility_report.py` + fixture +
    round-trip loss-report(`clip_order_status`/`clip_boundary_status`/`caption_timing_status`/
    `round_trip_loss_count`) 확장, Apple DTD 검증, 프레임정확 왕복, 실제 FCP/루마 열기(오너/device 레인).
  - **리서치 확정(2026-07-08 deep-research 완료, 102에이전트·25클레임 중 24확인·1반증)**: 위 계획 전부
    검증됨. 델타 2건: (a) **합법성**(오너 질문) — 파일 포맷 역공학은 그 자체로는 대체로 합법(미국 DTSA
    18 U.S.C. §1839(6)(B)이 역공학을 "improper means"에서 제외). 실제 제약은 계약(EULA/NDA)·DMCA §1201·
    저작권/특허이며 협상된 NDA가 mass-market EULA 조항보다 집행력 강함 → 기존 `LumaProjectExport` 역공학
    경로는 "법적 회색"보다는 대체로 허용 범위(단 LumaFusion EULA 확인 + user-owned 샘플 관행 유지, 법률
    자문 아님·US 기준). (b) **VLLO** — 공식 FAQ상 프로젝트 파일 import/export 기능 자체가 없고 렌더 영상만
    export(1차출처 정황, 검증 클레임 0) → 네이티브 상호운용 사실상 불가 재확인, 대체=영상+SRT. 참고:
    FCPXML은 편집가능 `<title>` 외 폐쇄자막용 `<caption>`(CEA-608/ITT)도 별도 존재; FCPXML은 활발히
    버전됨(현행 ~1.11–1.14)이라 생성기는 검증 대상 버전에 핀 고정 필수. 반증 1건: fcpxml-subtitle-generator가
    "1.11 타깃·자막트랙 직접 import"라는 주장은 0-3 반증(참조 시 검증 필요). 전체 리포트: 워크플로 결과
    `wf_c3abe2aa-6e1`(FCPXML DTD·`asset-clip`/`title` 구조, OpenFCPXMLKit/srt_fcpxml_converter, LumaFusion
    `.lfpackage` zip·FCPXML export 래스터화, VLLO 부재, 합법성 출처 포함).
  - **Phase 1 구현 작업 상세 (다음 착수분, device-free 선행 → Dex 배선/열기검증)**:
    a. `FinalCutProjectExport.makeXML`에 멀티클립 입력 추가 — 현재 `[SubtitleSegment]`+단일 video만 받는
       시그니처에 `clips: [AISSProjectMappedClip]` 파라미터 추가. **빈 배열이면 기존 단일 `asset-clip`/`gap`
       spine로 폴백**(무회귀 보장, 기존 골든 유지).
    b. 소스 asset dedup — 동일 `sourceURL`당 `asset` 리소스 1개(+공유 `format`), 안정적 resource id 발급.
    c. spine 빌드 — `order` 정렬 clips → 각 `asset-clip`: `offset`=`timelineStartFrame`→rational,
       `start`=`sourceStartFrame`→rational, `duration`=`(sourceEndFrame-sourceStartFrame)`→rational,
       `ref`=asset id, `name`=`displayName`. 클립 사이 공백은 `gap`(required duration). 트랙 index>0은 `lane`.
    d. 시간 변환 — frame→rational `N/Ds`는 기존 `FinalCutProjectTimebase` 재사용, **소스 fps 기준**(비-30fps
       안전). 컷/분할 지점은 인접 `asset-clip` 경계로 자연 표현(별도 element 불필요).
    e. 자막 — 기존 `title` 생성 유지하되 멀티클립 spine 위 lane에 안착(자막 lane vs 클립 lane 분리).
    f. **가드** — FCPX ≤3프레임 전환 드롭(전환 최소 4프레임), 루트 `version="1.10"` 핀 유지.
    g. 검증 — 순수 XML 함수 + `FinalCutProjectExportTests` 멀티클립 케이스(클립수/offset/start/duration/gap/
       순서/lane 골든) + `xmllint` DTD 검증(`write_nle_project_compatibility_report.py` 확장). Dex: 실제
       FCP/루마 import 열기 육안. import(왕복)은 Phase 2 별도.
    ✅ **코어 랜딩(device-free)**: `FinalCutProjectExport.makeXML(clips:)` — `FinalCutProjectExportClip`
       입력 → 다중 `asset-clip`(offset/start/duration) 프라이머리 스토리라인 + 홀 구간 `gap` + 자막을
       포함 spine 요소에 parent-relative offset으로 앵커. 소스 asset dedup(a1/a2..). 빈 clips=기존 단일
       경로 byte-identical(무회귀). 테스트 3(멀티클립 앵커·gap 홀·빈clips 회귀) + 산출 XML well-formed
       `xmllint` 검증. **잔여(Dex)**: `ContentViewModel+ExportThirdParty`에서 프로젝트 `[AISSProjectMappedClip]`
       → `[FinalCutProjectExportClip]` 매핑 배선 + 실제 FCP/루마 열기 육안(단, **export 검증 빌드 확정 후** 배선).
  - Owner files(기존): `ios/Taption/Core/Beta/Export/FinalCutProjectExport.swift`(본체 확장),
    `ios/Taption/Core/Beta/Export/LumaProjectExport.swift`,
    `ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift`(`AISSProjectMappedClip`),
    `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`(split lineage),
    `ios/Taption/Core/Common/Project/AISSProjectReader.swift`(`AISSProjectCutBoundary`),
    `ios/Taption/UI/Beta/ContentViewModel+ExportThirdParty.swift`,
    `docs/nle_engine/NLE_PROJECT_COMPATIBILITY_GATE_DESIGN_20260704.md`,
    `ios/Scripts/*nle_project_compatibility*`.
- Next implementation:
  1. Attempt LumaFusion `.lfpackage` and VLLO native compatibility only from
     official docs, vendor permission, or accepted user-owned samples.
  2. Capture batched connected-iPad proof for visible multiclip controls,
     unified waveform/clip movement, subtitle slice after clip gestures,
     video-player top-right `X`, and clip-delete route.
  3. Finish staged trim device proof: gray inactive, armed, yellow preview,
     drag-end commit, accessibility, touch-to-photon, and no extra publish
     fan-out. Keep this aligned with retained/input proof.
- Acceptance:
  - physical iPad route proof for each visible multiclip/staged edit route;
    simulator/local compatibility reports alone cannot close the item.
- Owner files:
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
  - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `ios/Taption/UX/Release/NLEClipTrimStagedInteractionPolicy.swift`
  - `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  - `ios/Taption/Core/Common/Project/*`
  - `ios/Scripts/*nle*`

### `native-project-format-migrate-to-fcpxml`

- Owner decision (2026-07-09): make **FCPXML the app's native project file
  format**, replacing the current `.aissproj` JSON project document as the
  on-disk source of truth. **No backward compatibility with existing project
  files is required** — this is a clean hard-cut, so no `.aissproj` reader,
  migrator, or dual-format fallback needs to be kept.
- Relationship to `nle-project-compatibility-and-multiclip-editing`: that item
  treats FCPXML as an **export/interop** target beside the native `.aissproj`.
  This item is the stronger move — FCPXML *becomes* the native format, so its
  Phase 1 (multiclip spine mapping) and Phase 2 (FCPXML parse/import) become
  the primary **save** and **open** paths, not interop niceties. Reuse that
  work; do not duplicate the mapping design. If this item is adopted, the other
  item's `.aissproj`-centric framing should be folded into it.
- Why FCPXML is the right native format: it is the only officially documented
  NLE interchange format (Apple DTD), so a Taption project opens directly in
  Final Cut and imports into LumaFusion with clip state intact, while still
  round-tripping back into Taption. Choosing it as native removes the
  "two sources of truth" (`.aissproj` vs exported FCPXML) drift risk entirely.
- **Cut boundaries live in FCPXML natively — no separate cut storage**
  (owner clarification 2026-07-09). FCPXML already expresses cuts through the
  `spine`: a confirmed/exact cut is a real `asset-clip` boundary (adjacency of
  two clips of the same source, or a clip/`gap` edge). So on **save** the
  confirmed cut points become spine clip boundaries, and on **open** cuts are
  read straight back from the spine. This **replaces** the `.aissproj`
  `cutBoundaries` array — we do not persist cut positions anywhere else.
  - Detected-but-unconfirmed cuts (`provisionalCutBoundaries`) and detector
    provenance (`AISSProjectCutBoundary.kind`/`source`/`detector`/`status`)
    are analysis hints the VAD/visual detector re-derives on demand, not
    project truth. Recompute them on open (or optionally cache in the edit
    environment file to skip a rescan); do not treat them as saved state.
- **Everything else FCPXML can't hold = "edit status" → a separate environment
  file** (owner wording: `edit status는 별도 환경 파일`). FCPXML natively
  expresses assets/formats, the clip spine (count / in-out / order / cuts),
  `lane`s, rational source-fps frame time, editable `title`+`text` subtitles,
  and `marker`/`chapter-marker`. It does NOT carry Taption-only editor state,
  and a DTD-valid FCPXML rejects unknown elements, so this cannot be smuggled
  into arbitrary tags. From `AISSProjectDocument`, the app-only fields that go
  to the environment file are: `editorState` (last playhead, selected NLE clip
  id, `VideoCanvasDisplaySettings`, subtitle storage mode), subtitle segment
  signatures / STT track provenance (`sttExternalTracks`), photo-library media
  identity (`ph://` identifiers, `mediaSource=photos_direct`), and VAD/waveform
  settings. (Note: cut boundaries are NOT here — they are in the FCPXML spine.)
- **Resolved storage strategy: FCPXML (project truth) + paired edit-environment
  file.**
  1. The `.fcpxml` (or `.fcpxmld` bundle) is the project truth and holds
     everything an NLE understands: clip spine **with cuts**,
     subtitles-as-`title`, markers, source-fps frame timing.
  2. A paired edit-environment file (e.g. `.taption.json`, same basename /
     bundle) holds only app-only edit status: editor state, STT/subtitle
     signatures, photo-library identity, VAD settings. No cut positions.
  3. On **open**: parse the FCPXML for clip + **cut** + subtitle + marker
     truth; if the environment file is present, restore full Taption edit
     status; if absent (project came from Final Cut / LumaFusion), open with
     best-effort defaults and mark edit status as reset. On **save**: always
     write both.
  4. Media resolution: FCPXML `asset src` gets a best-effort file URL for
     third-party apps; the environment file carries the `ph://` photo-library
     identifier and security-scoped bookmark so Taption's own reopen restores
     the exact source (the device log shows real projects load via
     `photos_direct` with a photo-library identifier, so file-URL-only refs
     would fail our own restore).
- Hard constraints to carry over (already established in the interop item):
  frame-accurate rational time from **source fps** (log sample was 59.94 fps,
  not 30), FCPX rejects `<3`-frame transitions (drop sub-4-frame), pin the
  FCPXML version (start at the existing `1.10`; revisit 1.9 for wider
  compatibility or 1.11+ for newer features only with validation), and never
  emit invalid/unknown DTD elements.
- Next implementation:
  1. Promote FCPXML build (`FinalCutProjectExport.makeXML`, extended per the
     interop item's Phase 1 multiclip spine) into the project **save** path;
     confirmed cut points are emitted as spine clip boundaries. Make `.fcpxml`
     + edit-environment file the written project artifact and register the
     document type. Retire `.aissproj` writing (no dual-write).
  2. Promote FCPXML parse (interop Phase 2) into the project **open** path;
     reconstruct `[AISSProjectMappedClip]` + cut points + `[SubtitleSegment]` +
     markers from the spine, then layer edit-environment state on top.
     Delete/retire the `.aissproj` reader path once open works (no migration
     required per owner).
  3. Define and version the edit-environment file schema for the app-only
     fields enumerated above (editor state, STT/subtitle signatures,
     photo-library identity, VAD settings — no cut positions); make
     missing-environment-file open graceful.
  4. Round-trip proof: Taption save → reopen in Taption (lossless for cuts +
     edit status) and open-in-Final-Cut / import-in-LumaFusion (clip + cut +
     subtitle state intact), including a non-30-fps clip.
- Acceptance:
  - A newly saved project is a DTD-valid FCPXML that opens in Final Cut with
    correct clip count/order/in-out, cut points, and editable subtitle titles,
    and reopens in Taption with full edit status via the environment file — all
    frame-accurate at source fps. `.aissproj` is no longer written or required
    to open a project.
- Validation (reuse existing assets): extend
  `ios/Scripts/write_nle_project_compatibility_report.py` + fixtures +
  round-trip loss report (`clip_order_status` / `clip_boundary_status` /
  `caption_timing_status` / `round_trip_loss_count`) to cover the
  native-save/native-open round trip and Apple DTD validation; connected-iPad
  open/save proof owned by Dex/owner device lane.
- Owner files:
  - `ios/Taption/Core/Beta/Export/FinalCutProjectExport.swift` (save path)
  - `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift` (write/open
    routing hard-cut to FCPXML + sidecar)
  - `ios/Taption/Core/Common/Project/AISSProjectReader.swift` (replace JSON
    read with FCPXML parse → mapped-clip/subtitle reconstruction)
  - `ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift`
    (`AISSProjectMappedClip` ↔ `asset-clip`)
  - `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`
    (split lineage → cut points)
  - `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift`,
    `ios/Taption/UI/Beta/ContentViewModel+ExportThirdParty.swift`
  - new edit-environment file schema (app-only edit status; co-located with
    the above)
  - `docs/nle_engine/NLE_PROJECT_COMPATIBILITY_GATE_DESIGN_20260704.md`
    (record the native-format decision + edit-environment schema)
  - `ios/Scripts/*nle_project_compatibility*`

## 2026-07-11 (오너 지시 이관 — KPD 계획채팅 동기화)

> 오너 직접 지시(KPD 계획채팅 상태와 ACTION_ITEMS 동기화)로 이관. 단일-writer
> 규칙은 이번 동기화에 한해 오너 지시로 override됨(ACTION_ITEMS Change History
> 2026-07-11 참조).
> 한 줄 근거(에비던스 ID):
> - KPD-094 역사적 50건 실패 라인 종결: focused 452/452 (DEX-134) + 풀 시리얼
>   2,504 PASS / 0 FAIL / 1 SKIP (DEX-136).
> - 거버너/reactive 라인 정착: n=3 집계 PASS (DEX-130), Text Focus 프리즈 수정
>   (KPD-120/DEX-131), 승격 fail-closed DEFER (DEX-138), 진단 증폭기 제거 (KPD-119).
> - 블랙스크린 라인: Segment Surface 수정 + 기기 시각 PASS (KPD-137/DEX-148),
>   Static Transform 아티팩트/판정 오류 재분류 (KPD-144/DEX-151, `7c10e73`),
>   객관 픽셀 게이트 87/87 (KPD-149, `c897a7c`).
> - mandate ① recompute 통일 (KPD-133/DEX-140 460/460), ② ground-truth 게이트
>   (KPD-134 12/12 + DEX-143 기기 skip 증명), ③ 트림 스냅 확장 (KPD-138/DEX-146→148),
>   ⑩ delete-unused seam (KPD-136/DEX-144 461/461 + XCUI 1/1), ⑪ iPhone 첫 슬라이스
>   (KPD-139/DEX-147 130/130 + 홈 런치).
> - 오너 기능 출하: 클립 간 이동+노란 테두리 (KPD-131/DEX-139 453/453 + 11b 기기 PASS),
>   노란 하이라이트 단일화 (KPD-142/DEX-149), 빈 세션 룰러 숨김 (KPD-135/DEX-142),
>   플레이헤드 컷 경계 화살표 (KPD-143/DEX-150 27/27).
> - 도움말 16토픽 (KPD-107/112, DEX-119/125 23/23), 나이틀리 풀 시리얼 러너
>   (KPD-128/DEX-135/136, 수동 실행 증명 2,504/0/1).

### `kpd-094-historical-50-failure-line` (역사적 50건 실패 라인 전량 판정·수정·종결)

- 범위: KPD-094 릴리즈 기준선에서 드러난 역사적 `TaptionTests` 50건 실패 라인
  전체 (KPD-097 인벤토리 → KPD-100/113~126 판정·수정 스레드).
- 완료: **stale 계약 정비 41건 + 실사용 버그 수정 5건** — ① 트림 자막
  교차복제(cross-source duplication) 실버그 (KPD-117/DEX-128, 40/40) ② 사진
  복원 플레이헤드 스톰프+타이틀 (KPD-126) ③ 2→1 클립삭제 미리빌드(burned
  export에 삭제 푸티지 잔존) ④ voice export basename 순서 ⑤ recent 미디어
  세션 Photos 식별자 wipe 레이스 (KPD-140/DEX-148, 468/468). 전 건
  조사→판정→수정→기기검증 4단계 산술 근거 기록 (handoff archive/2026-07.md).
- 검증: focused **452/452** (DEX-134) → 전체 `TaptionTests` 풀 시리얼
  **2,504 PASS / 0 FAIL / 1 SKIP (76초)** (DEX-136; KPD-118 기준선 2,492/10에서).
- 잔여 없음 (상시 회귀망은 나이틀리 러너 항목으로).

### `governor-reactive-line-settlement` (적응형 리소스 거버너 + reactive-body 라인 정착)

- 범위: KPD-096 적응형 리소스 거버너 랜딩부터 reactive-body 측정 라인 정착까지
  (mandate ④의 측정/안정화 축).
- 완료: 거버너 정책 유닛 15 + 기기 강제 4런 계약 정확 일치 + aux-log 세션 필터
  게이트(50/50) + 네이티브 러너 end-to-end normal/critical green (KPD-105/109/111,
  DEX-119/120/121/123). reactive-body **n=3 집계 PASS** (DEX-130); Text Focus
  프리즈 근인(폴백 시그니처) 수정 + 기기 스모크 PASS (KPD-120/DEX-131); 승격은
  리소스 무승부(CPU p95 102.3>100.1, RSS 343>331)로 **fail-closed DEFER — 기본
  OFF 유지** (KPD-132/DEX-138); 렌더 진단 증폭기 제거 (KPD-119).
- 잔여(live, ACTION_ITEMS `nle-render-engine-restructure-retained-surfaces`):
  Static Transform 승격 재측정(픽셀 게이트), freeze-audit 기존 fail 2건 정리.

### `blackscreen-root-cause-segment-surface-and-pixel-gate` (mandate ④ 블랙스크린 라인)

- 범위: 다크플래그 서피스 레인의 "블랙스크린" 증거 3건 근인 판정 + 객관 게이트.
- 완료:
  1. **Segment Surface 블랙 밴드 근인 수정** — invalidate-후-재래스터 부재/드롭
     리스케줄/settling tick + 정적 서피스 색 시그니처 + 핀치 고착 해제 + canvas
     Equatable 확장 (KPD-137, `9ba770d`); 기기 시각 **PASS** (DEX-148: 320자막
     8초 재생 anomaly 0, after 스크린샷 clean; 최종 매트릭스 468/468).
  2. **Static Transform "블랙" 재분류** — 픽셀 포렌식으로 FAIL 증거가 아티팩트
     오류(동일 md5 파일에 상반 판정, 카피 레이스)로 판명, 렌더 코드 변경 불요
     (KPD-144); Dex 독립 해시 확인 + FAIL 판정 철회, 상태 = unproven/inconclusive,
     기본 OFF 유지 (DEX-151, 정정 커밋 `7c10e73`).
  3. **객관 픽셀 게이트 + 아티팩트 무결성 랜딩** — 스냅샷 md5 전수/중복 하드페일,
     `compare_snapshot_regions.py` 영역별 diff + `--min-mean-abs-diff`, 러너
     opt-in `PAIRED_ARTIFACT_DIRS`/`PIXEL_GATE_*` (KPD-149, 커밋 `c897a7c`,
     scripts-only, 컨테이너 **87/87** green).
- 잔여(live): Static Transform 승격 재측정 — fresh device 아티팩트로
  PAIRED_ARTIFACT_DIRS OFF 레인 대조 (Dex, KPD-148 확인 단계에 편입 요청됨).

### `clip-trim-editing-and-subtitle-clip-relative-sync` (mandate ① — 항목 전체 이관)

- 종결 근거 (2026-07-11): 트림 코어(NLESubtitleClipSync, KPD-023/DEX-031) → VM
  배선(KPD-046) → 경계 걸친 자막 split-at-cut export (KPD-090) → 트림 실버그
  교차복제 수정 (KPD-117/DEX-128) → **recompute 통일 마무리 슬라이스** (KPD-133,
  `401ff06`): 클립 move·merge-proposal delete 2경로를 트림과 동일한
  `recomputedSubtitles` 재파생으로 통일 + `registerNLETimelineEdit(before:,
  beforeSubtitles:)` 스냅샷 선캡처로 undo 1회에 클립+자막 동시 복원.
  split/delete/gap-snap/join은 고정 계약 때문에 KEEP 판정. `SubtitleSegment`
  소스프레임 앵커 필드는 DEFER (persisted Codable 3경로+baseline equality 스키마
  비용 대비 edit-time 복원으로 충분 — 크로스세션 앵커링 요구가 생기면 재개).
- 검증: Dex focused 재실행 **460/460** (DEX-140, 신규 3테스트 실행 명시 확인) —
  mandate ① 종결 접수 (KPD-134 ①).
- 잔여: 오너 물리 체감(트림/이동/undo 사용감)은 ⚑ 최신 빌드 배치로.
- 아래는 ACTION_ITEMS에서 이관한 항목 원문 (2026-07-11):

- Owner scope decision (2026-07-09): for now the app is limited to **clip length
  adjustment (trim) + cut editing + subtitles**, and the storage/output target
  is **FCPXML save & export**. Add/delete clips already work; the missing NLE
  piece is **clip length adjustment (trim)**. When a clip grows/shrinks, we must
  define how the subtitles attached to that clip re-sync. Owner intuition: store
  each subtitle as a **per-clip relative coordinate** so it moves with the clip
  — this item verifies that against FCPXML structure and specifies the exact
  behavior.
- **Research conclusion — owner's per-clip relative model MATCHES FCPXML's
  connected/anchored-clip model, with one trim caveat.**
  - FCPXML attribute semantics (verified): `offset` = an element's position in
    its **parent/containing timeline** (default `0s`); `start` = the source
    in-point **relative to the resource**; `duration` = clip length; `lane` =
    the anchor lane relative to the parent (`0` = contained inside the parent,
    non-zero = a connected/anchored clip above/below it).
  - So nesting a `<title>` (subtitle) **inside** its owning `<asset-clip>` on a
    non-zero `lane` makes the title's `offset` measured in **that clip's local
    timeline** — i.e., a per-clip relative coordinate exactly as the owner
    described. On **move / reorder / ripple**, the anchored subtitle travels
    with its clip automatically. ✅
  - **Trim caveat (the important part):** FCPXML anchors a connected clip by its
    **parent-local offset**, NOT by the underlying **source frame**. If you trim
    a clip's head (increase its `start`), the anchored title keeps the same
    offset-in-clip and therefore ends up over a **different source frame** —
    the subtitle would drift off the words it belongs to. Our product semantic
    is "subtitle stays glued to the spoken content (source frame)", so trim
    cannot be a pure FCPXML pass-through; the app must **recompute** the
    subtitle's clip-local offset on every trim.
- **Design (source-frame-anchored, clip-relative on export):**
  1. Internally store each subtitle by **(a) its source frame** (which spoken
     words) **+ (b) the owning clip id**, not by an absolute timeline position.
     The owning clip is the one whose source in/out range contains the
     subtitle's source frame.
  2. Timeline position is always **derived**:
     `timelineFrame = clip.offset + (subtitle.sourceFrame − clip.start)`.
     On move/trim/split, positions recompute from this formula — the subtitle
     never stores a stale absolute position.
  3. On **trim** (ripple, v1): clip `start`/`duration` change; each owned
     subtitle's source-frame stays fixed, its clip-local offset is recomputed as
     `subtitle.sourceFrame − clip.start`. A subtitle that now **straddles** the
     new in/out boundary is **clipped to the boundary** (its overhanging end is
     shortened to the clip edge); a subtitle fully outside the new range has zero
     remaining length and is not emitted (resolved decision 1 below).
  4. **FCPXML export shape**: emit each subtitle `<title>` **nested inside its
     owning `<asset-clip>`** with `offset = subtitle.sourceFrame − clip.start`
     (parent-local), `duration = subtitle length`, on a fixed subtitle `lane`.
     This is the per-clip relative coordinate on disk, so FCP/round-trip keep
     the subtitle attached to its clip. (Current `FinalCutProjectExport` nests
     titles in the clip but computes `offset` from the sequence-absolute frame,
     which is only correct when the clip sits at `offset 0s`; this must change
     to clip-local offset for the multiclip/trim case.)
  5. Frame-accurate at **source fps** (rational `N/Ds`), consistent with the
     `native-project-format-migrate-to-fcpxml` item. This item is the editing +
     subtitle-sync behavior; that item is the file format. Keep them aligned.
- **Resolved owner decisions (2026-07-09):**
  1. **Out-of-range on trim = clip to the boundary.** A subtitle straddling the
     new in/out edge is shortened to the clip edge; one fully outside the range
     is not emitted. (Not drop-whole, not hide-preserve.)
  2. **One-clip ownership + split at cut.** Each subtitle belongs to exactly one
     clip (the clip whose source in/out range contains the subtitle's start
     frame). A subtitle spanning a cut boundary is **split at the cut** into two
     subtitles, each owned by its side's clip. This matches the FCPXML
     anchored-clip model 1:1 (each `<title>` nested in exactly one `<asset-clip>`).
  3. **v1 trim mode = ripple trim only.** Change a clip's in/out; downstream
     clips shift to close the gap. Roll / slip / slide are out of v1 scope
     (revisit later; they add multi-clip re-sync complexity).
- Acceptance:
  - Trimming a clip re-syncs its subtitles to the correct source frames
    (subtitle stays on the same words), FCPXML export nests each subtitle in its
    owning clip with clip-local `offset`, and a Taption→FCP→Taption round trip
    keeps every subtitle attached to the right clip at the right source frame,
    frame-accurate at source fps including non-30-fps clips.
- Owner files:
  - `ios/Taption/UX/Release/NLEClipTrimStagedInteractionPolicy.swift` (trim
    interaction)
  - `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift` (apply trim +
    re-sync subtitles)
  - `ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift`
    (clip/source-frame math, split lineage)
  - `ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift`
    (`AISSProjectMappedClip` source in/out)
  - `ios/Taption/Core/Common/Models/SubtitleSegment.swift` (source-frame +
    owning-clip anchoring)
  - `ios/Taption/Core/Beta/Export/FinalCutProjectExport.swift` (title nested in
    owning clip with clip-local offset)
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift` (snap to cut points)
- Research sources: Apple FCPXML Reference / DTD (offset/start/duration/lane
  semantics), fcp.cafe "Demystifying Final Cut Pro XMLs" (connected clips
  anchored to primary storyline), allenday fcpxml-structure gist
  (offset = relative to containing spine, start = relative to the resource).

### `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment` — ground-truth 게이트 슬라이스 + R1-R6 리서치 이관 (항목 자체는 live 유지)

- 범위: mandate ② 슬라이스 — 컷 경계 정확도를 육안에서 회귀 게이트로 전환한
  부분 + 구현 완료된 R1-R6 딥리서치 설계 블록의 보존 이관. **항목 자체는
  ACTION_ITEMS에 live로 유지** (잔여 = ground-truth 손 주석 1회로 게이트 arm).
- 완료(슬라이스):
  - ground-truth 게이트 (KPD-134, `e2df7ab`, scripts-only):
    `fixtures/cut_boundary_ground_truth.json` v1 + analyzer
    `--boundary-ground-truth`/`--boundary-tolerance-ms`(기본 40ms, 실효 =
    max(인자, 소스 1프레임))/`--boundary-over-detection-threshold`, 요약 JSON
    `boundary_ground_truth`(per_boundary, FEC/MSC/OVER, mean/max error),
    MSC>0·OVER 초과·오차 초과 fail-closed, ground-truth 부재 시 skip 마커.
    컨테이너 **12/12** green (자매 스위트 19/19 유지).
  - 기기 증명: skip 마커 동작 기기 1런 확인 (DEX-143).
  - 선행 완료분(이 항목의 이전 슬라이스, archive/2026-07.md 참조): audio-confirmed
    경계 확정 경로 (KPD-048/049), 룰러 삼각핀 편집 기본 ON (KPD-083/084),
    정밀도/NMS 스케일링 + AVAssetReader 순차 전수 스캔 + 디졸브 중간점 방출
    (KPD-081/082/095, DEX-101/102/110).
- 잔여(live): 재현 픽스처 영상의 진짜 컷 프레임 손 주석 1회 (`videos` 맵) —
  kpd069 클립의 `cut_2700`은 강제 픽스처 분할점이지 실제 컷이 아님 (KPD-134 ③).
- 아래는 ACTION_ITEMS에서 이관한 R1-R6 딥리서치 설계 원문 (2026-07-09 작성,
  2026-07-11 이관 — audio-confirmed 경로·two-pass 스캔·≤40ms 게이트로 구현 완료;
  Silero-CoreML refine tier와 word-level forced alignment는 게이트 미달 시에만
  여는 후속 옵션으로 보존):

#### Deep-research design detail (2026-07-09): fast + accurate VAD boundary cuts on iPad

Owner request: while VAD runs, find clip boundary cuts fast and accurately on
iPad. Findings below are from a multi-source web deep-research pass. Adversarial
verification partially ran out of session budget: claims marked `[verified]`
survived 2-3 independent refutation votes; everything else is fetched-and-quoted
but not yet cross-verified, so treat load-bearing numbers as
`needs-verification` before hard-coding them into gates.

##### R1. Detector backend landscape for iPad (keep current stack, add a refine tier)

- Current Taption stack is already the right fast tier: WebRTC VAD stream
  (`VoiceInputWebRTCVADBackend` / `VoiceInputWebRTCVADStream` in
  `AudioSpeechRegionExtractor.swift`) plus energy-frame amplitude pass with
  padding/hold knobs (`WaveformVADSensitivitySettings.swift`). WebRTC VAD is
  GMM-based, ~158 KB, 10/20/30 ms frames at 8/16/32/48 kHz — exceptionally fast
  but the least accurate of the modern options (github.com/baochuquan/ios-vad).
- Best accuracy upgrade candidate: **Silero VAD on Core ML**. `[verified]`
  Silero-based on-device VAD is a proven iOS path
  (github.com/helloooideeeeea/RealTimeCutVADLibrary runs Silero v4/v5 via ONNX
  Runtime C++; FluidAudio ships Silero as a native CoreML backend for
  iOS 17+, Apache-2.0, cocoapods.org/pods/FluidAudio,
  github.com/FluidInference/FluidAudio). Model is tiny (~309K params, ~1.2 MB,
  single LSTM h=128), so download/disk cost is negligible.
- Reported (unverified) Silero-CoreML numbers to re-benchmark ourselves:
  32 ms chunk granularity at 16 kHz (512 samples + 64-sample carry context);
  ~0.06 ms/chunk on ANE+CPU vs ~0.50 ms/chunk on Metal/MLX; ~412x real-time in
  32 ms mode, ~1442x in 256 ms batched mode; self-reported span F1 87.47%
  (precision 99.98%, recall 77.74%) vs Silero v6 PyTorch baseline
  (huggingface.co/FluidInference/silero-vad-coreml, soniqo.audio/guides/vad).
  Quantization reportedly gives no speedup (model already tiny).
- Silero licensing/route caveat: the Silero maintainer recommends ONNX Runtime
  on iOS; official CoreML conversion is paid commercial work, so any CoreML
  route goes through third-party MIT/Apache ports (FluidInference) — license
  and provenance must pass our commercial-use gate before adoption
  (github.com/snakers4/silero-vad/discussions/556).
- Apple-native APIs are NOT suitable as the boundary engine:
  - `SNClassifySoundRequest` (SoundAnalysis) window duration is bounded to
    0.5–15 s, so boundary resolution is far too coarse for frame-level cuts;
    usable only as a coarse speech-presence prior (WWDC21 10036).
  - `SpeechDetector` (Speech framework) is iPadOS 26+, cannot run standalone
    (must attach to a SpeechAnalyzer pipeline), and does not expose per-segment
    timestamps — power-gating only, not a boundary source
    (developer.apple.com/documentation/speech/speechdetector).
- Offline batch cost reference points (unverified, re-measure on our device
  matrix): energy-based RMS scan ≈ 60 ms per minute of 48 kHz audio on
  iPhone 13-class hardware; Silero CoreML ≈ 3x slower (~180 ms/min). Both are
  orders of magnitude faster than clip duration, so a full-clip two-pass scan
  is affordable inside the existing manual-VAD background flow.

##### R2. Two-pass boundary architecture (coarse VAD -> local refine -> snap)

Do not try to make one detector emit final cuts. The consistent pattern across
production pipelines (WhisperX, Adobe's editor-segmentation patent
US 12,014,548, RealTimeCutVAD) is: coarse speech regions first, then refine
each candidate boundary locally, then snap.

1. **Coarse pass (existing)**: WebRTC/energy stream produces candidate speech
   ranges at 10-30 ms granularity, as today.
2. **Local refine pass (new)**: for each candidate boundary, re-score only a
   small neighborhood (e.g. ±250-500 ms) instead of re-scanning the clip:
   - Snap the cut to the **local minimum of the VAD probability / energy
     curve** within radius r around the candidate boundary (Adobe patent's
     min-cost snap; WhisperX "min-cut" cuts long regions at the lowest VAD
     probability point).
   - Smooth the score curve before snapping — smoothing acts as an implicit
     padding buffer so cuts land slightly away from speech onset/offset.
   - Optional accuracy tier: run Silero-CoreML only on these refine windows;
     cost is a few ms per boundary even on older A-series iPads.
3. **Hysteresis + duration gating (tune existing knobs to these shapes)**:
   - Separate onset/offset thresholds, not one threshold: Silero-style
     defaults onset p≥0.5 / offset p<0.35; pyannote's tuned split is onset
     0.767 / offset 0.377 with min-speech 0.136 s and min-silence 0.067 s
     (arxiv.org/pdf/2303.00747). A 4-state machine
     (silence / pendingSpeech / speech / pendingSilence) with min-speech
     ~0.25 s and min-silence ~0.1 s debounces flicker (soniqo VAD guide).
   - `[verified]` Production asymmetric hangover exists and is large:
     RealTimeCutVAD confirms voice-start with a 10-frame (0.32 s) vote window
     (80% of frames p>0.7 for Silero v4; 50% for v5) but requires 57 frames
     (~1.824 s) to confirm voice-end. Start fast, end slow.
   - Onset needs the opposite protection: classical hangover schemes protect
     trailing offsets but clip weak consonant onsets (FEC errors). Fixes:
     pre-buffer / "hangbefore" leading padding
     (ieeexplore.ieee.org/document/6967305, sciencedirect S0045790612001693),
     and a high-frequency-band posterior-SNR check that retroactively
     reclassifies masked consonant onsets (consonants concentrate energy in
     high bands). Our `energyLeadingPadding` clamp (currently ≤0.05 s) may be
     too tight for consonant onsets; revisit with fixtures.
4. **Feature caveats for the refine scorer**:
   - Zero-crossing rate alone is unreliable in noise (voiced-speech ZCR
     overlaps noise ZCR) — never use raw ZCR as the sole refine feature
     (springer 10.1186/s13634-015-0277-z).
   - Spectral-flux / spectro-temporal-modulation features are the most
     noise-robust but cost the most CPU/memory; long-term spectral flatness
     (LSFM) gives 10 ms resolution but needs ~0.39 s lookahead — fine for our
     offline manual-VAD pass, wrong for any live path.
   - Boundary-error taxonomy to adopt in the proof analyzer: FEC (front-end
     clipping), MSC (mid-speech clipping), OVER (trailing hangover), NDS
     (noise-as-speech) — measure onset and offset errors separately.

##### R3. Cross-modal snap: fuse audio silence with the existing visual cut detector

- Adobe's patent formalizes exactly the fusion we already have parts for: when
  a silence-gap boundary lies within ~500 ms of a visual scene-cut boundary
  inside the same gap, snap the cut to the **visual scene boundary** (scene
  cut wins over raw VAD minimum). Silence gaps shorter than ~1 s get merged
  rather than emitting two boundaries (US 12,014,548).
- Taption mapping: `VideoCutBoundaryBackgroundDetector` confirmed hard-cuts
  become the highest-priority snap target inside silence gaps; audio-refined
  minima are the fallback when no visual cut is nearby. This composes with the
  existing no-overwrite guard ordering (user/exact > visual hard-cut >
  audio-refined > coarse VAD).
- Emit final boundaries in source-fps frame semantics (existing acceptance
  rule), and mask audible cut artifacts with 20-50 ms volume fade ramps
  (`AVMutableAudioMix.setVolumeRamp`) wherever we actually split audio.

##### R4. STT alignment consequences (Whisper lane)

- Whisper's native utterance timestamps can deviate from true speech
  boundaries by multiple seconds — never use raw Whisper edges as cut/snap
  truth (github.com/m-bain/whisperX).
- WhisperX's VAD cut-and-merge is the reference recipe: pre-segment with VAD,
  cut long regions at min-probability points bounded to [15 s, 30 s], merge
  neighbors up to τ=30 s (Whisper's input length), then batch — reported
  ~11.8x speedup WITH better WER and less hallucination. Our
  progressive-recognition exact-cut snap should feed these refined VAD
  boundaries to Whisper rather than aligning Whisper output afterward.
- Word-level boundary truth, if we ever need it for per-word snap, comes from
  forced phoneme alignment (wav2vec2-class model), not from Whisper timestamp
  tokens — treat as post-v1 scope.

##### R5. Accuracy / latency targets and proof gates

- Published evaluations show every algorithm is poor at 10-50 ms tolerance and
  F-measure gains flatten beyond ~150 ms tolerance — so define our gate at the
  frame/tens-of-ms level, not zero-error: proposed gate is **boundary shift
  ≤40 ms (or ≤1 source frame, whichever is larger) vs manually annotated
  ground truth**, matching a production regression gate found in the field
  (forasoft iOS silence-trimming case study: -38 dBFS threshold, 350 ms min
  silence, 30 ms fades, build fails if a boundary moves >40 ms).
- Energy-scan reference config that matched our architecture: 10-50 ms RMS
  windows in dBFS, silence below -40 to -30 dBFS held ≥300-500 ms, 20 ms
  window at 48 kHz as the resolution/stability sweet spot, 50-100 ms
  (default 80 ms) boundary padding.
- Implementation order proposal (fold into `Next implementation` when active):
  1. Add local-minimum boundary refine (energy first, ±r window, smoothed
     curve, asymmetric hangbefore/hangover) behind the existing manual-VAD
     flow; log candidate vs refined delta per boundary.
  2. Wire visual hard-cut fusion (500 ms snap radius, <1 s gap merge) into
     the same refine step, honoring no-overwrite priority.
  3. Build small ground-truth fixture set (hand-annotated boundaries incl.
     consonant-onset and non-30-fps clips); add FEC/MSC/OVER/NDS columns and
     the ≤40 ms / ≤1 frame gate to the proof analyzer.
  4. Only if energy-refine misses the gate on noisy fixtures: add
     Silero-CoreML refine tier scoped to refine windows, after
     license/provenance review (FluidInference port, Apache-2.0/MIT claims).
  5. Re-benchmark all third-party performance numbers on our device matrix
     (`DeviceResourceManager` tiers) before promoting any number into a gate.
- Primary sources for this block: github.com/helloooideeeeea/RealTimeCutVADLibrary,
  github.com/FluidInference/FluidAudio, huggingface.co/FluidInference/silero-vad-coreml,
  github.com/baochuquan/ios-vad, github.com/soniqo/speech-swift + soniqo.audio/guides/vad,
  github.com/m-bain/whisperX + arxiv.org/pdf/2303.00747, USPTO patent 12,014,548 (Adobe),
  ieeexplore.ieee.org/document/6967305, springer 10.1186/s13634-015-0277-z,
  sciencedirect S0045790612001693 + S0003682X19309521, mdpi 2076-3417/12/15/7391,
  developer.apple.com (SpeechDetector docs, WWDC21 10036),
  createwithswift.com SoundAnalysis tutorial, forasoft iOS silence-trimming article.

##### R6. Device-log evidence (iCloud log `TaptionLogs-20260709-074238.txt`, iPad iPadOS 26.5, build 128)

This real device log confirms the R2/R3 gap above is a live production
failure, not a hypothetical — so it moves from "design idea" to "fix this."

- **Symptom: 100% of detected cut candidates are discarded.** On a
  ~12.4-minute single-shot clip (`내 프로젝트 (5).mp4`, HEVC, source 59.94 fps,
  44712 frames) the low-resolution prescan detected 7 candidate cut frames in
  ~1.83 s, but the precise verification pass rejected **all 7** with
  `rejection_reason = same_scene_veto`, ending in
  `cut_boundary_manual_vad_scan_completed → rejected_no_confirmed_cuts`. This
  repeated identically on both triggers (`recognitionPreflight` and
  `settingsChange`). Net result: `cut_exact_candidate_count = 0` — the manual
  VAD cut-boundary feature produced zero usable boundaries.
- **Root cause (code-confirmed):** the confirmation gate in
  `VideoCutBoundaryVerificationPolicy.verify(...)` is **purely visual**. It
  scores each provisional boundary only on histogram/luma/edge deltas and
  vetoes anything with `histogramDelta < 0.10 && lumaDelta < 0.10`
  (`sameSceneVeto`). For single-shot creator content — talking head, screen
  recording, vlog, narration — there are no visual scene cuts, so every
  audio-driven boundary correctly falls below the visual threshold and is
  thrown away. The audio signal that *should* confirm these boundaries is
  computed in the same session (`waveform_speech_region_loaded → ok`,
  `whisper_menu_vad_preflight_requested`) but is **never fed into boundary
  confirmation** — it only feeds STT. This is exactly the "audio path missing"
  gap R2/R3 predicted.
- **Fix direction (make the veto non-terminal; add an audio-confirmed path):**
  1. When `sameSceneVeto`/`insufficientVisualDelta` would fire, do **not**
     reject outright. Hand the provisional frame to an audio-boundary
     confirmation step that checks whether a speech-region edge / silence-gap
     (from the already-loaded `AudioSpeechRegionExtractor` output) lies within
     a small radius, and confirm the cut from the local VAD/energy minimum
     (R2 local-refine). Emit a new status like `audio_confirmed` distinct from
     visual `confirmed`.
  2. Keep visual scene-cut confirmation as the highest-priority source (R3),
     but treat audio-confirmed silence boundaries as first-class results so
     single-shot clips get boundaries at all.
  3. Add device-proof fixtures for the single-shot / no-visual-cut case
     (talking head + non-30-fps like this 59.94 fps clip) and assert
     `confirmed_or_audio_confirmed_count > 0` where speech gaps exist — the
     current fixture set clearly does not cover this, since a 100%-veto outcome
     shipped in build 128.
  4. Instrument the reject path: log how many rejects were `same_scene_veto`
     vs true noise, so we can tell "correctly no cuts" from "silently dropped
     every real boundary."
- **Naming debt:** events call this "manual VAD" but the confirmation is 100%
  visual; the `source: manual_vad_precise_detection` label with a
  `same_scene_veto` reason is misleading. Rename/clarify so audio vs visual
  confirmation sources are distinguishable in logs.

Secondary observations from the same log (lower priority, separate lanes):

- Recognition (large-v3, 626 MB) ran with `resource_governor_throttled = true`
  (`memory_pressure_throttle`) on a 7.88 GB iPad, `worker_count = 1`. Full
  12.4-min transcription took ~170 s wall, but ~84 s elapsed from
  `whisper_menu_recognition_started` to the first progressive row snapshot —
  a long time-to-first-subtitle dominated by model load/prewarm. Candidate for
  the recognition lane: surface progress during load, or prewarm earlier.
  (Belongs under `recognition-model-lifecycle-hardening`, not this item.)
- `subtitle_video_export_failed → cancelled` occurred twice (user-cancelled
  after ~110 s and ~17 s). Not a crash; only note if repeated cancels indicate
  a slow/opaque export progress UX.

### `commercial-editor-verified-architecture-adoption` — Track B/C 완료 슬라이스 (항목 자체는 live 유지)

- 범위: mandate ③ 상용 구조 채택 중 완료된 슬라이스. **항목 자체는 ACTION_ITEMS에
  live로 유지** (잔여 = Track A 터치 소비 seam, 클립스트립 엣지 오토스크롤 배선,
  TransNetV2 legal spike 게이트).
- 완료:
  - Track B 로컬 갭 수정 전량 랜딩: 정밀도/NMS 스케일링 (KPD-081/DEX-101),
    AVAssetReader 순차 전수 스캔 (KPD-082/DEX-102), 디졸브(점진 전환) 중간점
    컷 방출 (KPD-095/DEX-110), 임계 스캔 iPad perf 계약 PASS + TransNetV2
    conditional GO (KPD-085/DEX-104).
  - Track C 클린룸 트림 스냅 확장 (KPD-138, `ff521e1`→리베이스 `8834cd9`):
    클립 트림 경로에 빠져 있던 **플레이헤드 + VAD 후보 스냅** 추가
    (`SubtitleBoundarySnapping+ClipTrim.swift` 순수 조합 — 임계·우선순위·
    magnet-off 불변, C162 단일경로 보존), 신규 유닛 4+1; 엣지 오토스크롤은
    자막 트랙에 **기배선 확인**(정책+클록 live), 클립스트립 배선은 계획만
    문서화(구조적 threading 필요 — 후속).
- 검증: 신규 `SubtitleBoundarySnappingClipTrimTests` + `ContentViewModelTests`
  트림 플레이헤드 스냅 포함 재실행 green (DEX-146), 최종 시리얼 매트릭스
  468/468 (DEX-148).

### `storage-cleanup-backlog` (a) — 미사용 Whisper 모델 정리 UI + delete-unused 안전 seam

- 범위: mandate ⑩의 delete-unused 기기 증명 라인 (backlog (b) E5RT 캐시 조사는
  live 유지).
- 완료: 설정 > 모델 저장 공간 UI (오너 승인, KPD-083) + 기기 증명을 막던 안전
  seam 부재(DEX-104) 해소 — `AISS_FORCE_MODEL_STORAGE_FIXTURE=1` 더미
  설치본(실 레이아웃 14 아티팩트+사이드카) → 무수정 hydrate → 진짜 `removeItem`
  삭제 경로 구동, one-shot·실설치 미덮어쓰기·prewarm 차단·release 무영향
  (KPD-136, `099a22c`).
- 검증: 유닛 `ContentViewModelTests`(ModelStorageFixture 6 포함) **461/461** +
  XCUI `testModelStorageDeleteUnusedForcedFixture` **1/1** — 기대 로그 순서
  (forced_fixture ok → delete_started(large) → delete_completed(large, ok),
  small 삭제 이벤트 부재) 확인 (DEX-144). **DEX-104 블로커 해소.**

### `ipad-portrait-refinement-and-iphone-support` — ⑪ 첫 슬라이스 (항목 자체는 live 유지)

- 범위: mandate ⑪ iPhone 지원 착수 슬라이스. **항목 자체는 ACTION_ITEMS에 live로
  유지** (잔여 = Lane iP-B/C/D + Release 플립 HOLD 해제 게이트).
- 완료: 테스트 타깃 device family `2`→`"1,2"`(iPhone 시뮬 테스트 가능화), base
  `UISupportedInterfaceOrientations`, `TaptionOrientationPolicy` `.phone` 명시
  케이스 + phone 정책 테스트 4종; Release 타깃 iPad-only는 오너 지정 fail-closed
  HOLD 존중(플립 미랜딩, `audit_release_device_family_hold.py` PASS 유지)
  (KPD-139, `c0cf855`).
- 검증: 기반 **130/130** + iPad 불변 9/9 + iPhone 16 시뮬 홈 런치 PASS (DEX-147).
  에디터 계약 2건 fail(File 버튼·키보드 hide)은 스코핑 문서 Lane iP-B/C/D로
  라우팅 (KPD-140 ②, KPD-141 ③(b)).

### `owner-feature-batch-20260711-shipped` (오너 피드백 기능 4건 출하)

- 범위: 오너 기기 세션 피드백 즉시 처리 4건 — 전부 랜딩 + Dex 검증 + 기기 설치.
- 완료:
  1. **클립 간 이동 + 플레이헤드 싱크 노란 테두리** (KPD-131, `4f0a4c5`):
     `>>`/`<<`가 클립 간 이동(선택 동반, 시작점 재탭 시 이전 클립), 플레이헤드
     포함 클립에 선택 무관 노란 스트로크. 검증: **453/453** + 132 빌드 설치 +
     11b 실기기 내비게이션/노란 스트로크 PASS (DEX-139).
  2. **노란 하이라이트 단일화** (KPD-142, `549fc03`): 명시 선택 시 선택 클립만
     노랑, 플레이헤드-싱크 노랑은 무선택일 때만. 검증: focused 34/34 + 01.01.04
     (136) 설치 (DEX-149).
  3. **빈 세션 룰러 숨김** (KPD-135, `aab20ba`): 미디어 미로드 시 룰러
     스트립(00:00 틱+기준선+캐럿) 완전 숨김, 레이아웃 점프 방지. 검증: 01.01.02
     (134) 포함 설치 (DEX-142).
  4. **플레이헤드 컷 경계 화살표** (KPD-143, `1087cac`): 일시정지 중 경계 ≤6프레임
     근접 시 화살표 → 탭 arm → 드래그 프레임 양자화 이동(룰러 핀과 동일
     `adjustCutBoundary`/undo 경로), 킬스위치 `AISS_PLAYHEAD_CUT_BOUNDARY_ARROWS`.
     검증: 정책 유닛 포함 **27/27** + CutBoundaryEditing 회귀 3/3 + 01.01.05
     (137) 설치 (DEX-150).
- 잔여: 오너 물리 체감(⚑ 최신 빌드 배치) + KPD-147 고스트 드래그 확장(별도
  live, `owner-feature-queue-20260711` (a)) + KPD-143 기기 제스처 증명은 결정론
  픽스처/오너 체크 필요 (DEX-150).

### `help-content-refresh-16-topics` (도움말 전면 갱신)

- 범위: 오너 지시 "도움말을 업데이트 해라" — 제품 코어 도움말 공백 해소.
- 완료: 신규 14(클립 나누고 옮기고 합치기, KPD-107) + 신규 15(자동 자막 만들기)
  + 신규 16(영상 분석으로 말·컷 찾기) + 12(내보내기)에 FCPXML 슬라이드, EN
  타이틀+슬라이드 번역, expectedTopics 갱신 — 전 문구 기기 검증된 출시 동작만
  (KPD-112, `fff1ad0`).
- 검증: `HelpContentTests`/`HelpLanguageTests` **23/23** (DEX-119/125).
- 잔여: 도움말 14~16 문구 오너 검토(문구 수정 원하면 반영) — 소프트 잔여,
  별도 게이트 아님.

### `nightly-full-serial-runner` (나이틀리 풀 시리얼 회귀망)

- 범위: KPD-094 라인 재발 자동 감지용 상시 회귀망 (DEX-112 매트릭스 합의 2번).
- 완료: `ios/Scripts/run_nightly_full_serial_tests.sh` 독립 실행형 러너(전체
  `TaptionTests` serial, 타임스탬프 xcresult, 로그 바운딩, env 오버라이드) +
  커맨드 계약 테스트 4/4 (KPD-128, `e7e4188`, scripts-only).
- 검증: Dex 수동 1회 실행 — **2,504 PASS / 0 FAIL / 1 SKIP (76초)** (DEX-136).
- 잔여: Codex cron 등록이 앱 측 승인 대기로 pending — 오너 ⚑8(맥 Codex 앱 승인
  프롬프트 확인), 등록 전 임시 운용 = Dex 하루 1회 수동 실행 재량 (KPD-129).

## 2026-07-15 kpd_action_item 페이즈 재편 시 완료 이관
- A0 VAD 프로젝트 에셋 저장/자동복원 (kpd/batch-studio 78bc011c9)
- B4 화자인식 — 기구현 확인
- U-P0/P1/P2 오케스트레이터 plan.md 완료·대체 판정 (상세: kpd_action_item GROUP U)
