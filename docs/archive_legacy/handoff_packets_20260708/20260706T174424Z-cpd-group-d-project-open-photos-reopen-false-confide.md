DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T174424Z-cpd
TIMESTAMP=2026-07-06T17:47:39Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T174424Z-cpd.json

I have enough to complete the read-only review. Emitting the handoff.

DEX_REVIEW_READY
역할: 크피디
범위: Group D project open + Photos reopen false-confidence review (read-only, main cdcfd1562 기준)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (blockers 2/9, order list, Group D grouping L214–219, `project-open-time-to-interactive-and-browser-tap-feedback` L730–828, `photos-album-project-reopen-video-restore-regression` L1247–1348)
- ios/Scripts/analyze_photos_project_reopen_log.py (full)
- ios/Scripts/analyze_project_open_timing.py (full)
- ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift (loadAISSProject L217–362, restorePhotoLibraryVideoForProjectLoad L364–435, attachPhotoLibraryProjectVideo L437–492, identifier helpers L494–515)
- ios/Taption/UI/Common/SharedEditorHomeViews.swift (HomeRecentProjectsView L3–75, ProjectBrowserView rows L77–130)
- ios/Taption/ContentView.swift (home onOpenProject L51–53, projectBrowserSheet L138–158)
- 보조 확인: ContentViewModel+NLEMulticlip.swift / BetaDeviceTestRunner.swift betaDeviceTestPlayerFields L2232+ (player_ready 산출 근거만)

결론:
두 analyzer 모두 논리적으로는 "direct picker ≠ reopen closure"를 방어하도록 잘 설계돼 있으나, **player-ready / restore-ok 판정이 `player != nil` 및 clip-count 산술에만 근거**하여 "프로젝트는 열렸지만 영상은 죽어있는" 바로 그 회귀를 통과시킬 수 있는 false-confidence 창이 남아 있음. 또한 **project-open timing analyzer가 요구하는 8개 이벤트가 앱 코드 어디에도 emit되지 않음** → 이 analyzer는 현재 합성/fixture 로그로만 pass 가능하고 실디바이스 로그로는 절대 pass 불가. 두 item 모두 device behavior proof 없이 닫으면 안 됨(문서 게이트와 일치).

findings:

(a) false-confidence risks
1. **player_ready == (player != nil) 위장**: `attachPhotoLibraryProjectVideo`가 `project_photo_video_restored`에 `is_player_ready: .bool(player != nil)`로 로깅(ProjectImports.swift L484). analyzer의 `player_ready()`(reopen L353–360)는 `is_player_ready`/`player_ready`/`ui_player_ready` 중 하나만 truthy면 통과. `BetaDeviceTestRunner.betaDeviceTestPlayerFields()`도 `player`가 nil만 아니면 `player_ready: true`(L2233–2243)로 로깅하며 `item_status=.failed` / `time_control_status=waiting`여도 true. → **AVPlayerItem이 failed여도 chain의 player_ready step이 초록불**. 이게 owner가 보고한 "video 안 뜸" 증상의 정확한 위장 경로.
2. **restore "ok"가 asset 유효성이 아니라 산술**: `runtimeAttachmentStatus`(L476–478)는 `attachedClipCount == projectVideoClipCount`면 "ok". attach가 identifier 매칭만 하고 실제 AVAsset이 재생 가능한지 검증하지 않으면, 카운트만 맞아도 "ok" → analyzer `successful_status`는 status ""/"ok"를 성공으로 봄(reopen L346–350).
3. **project-open timing analyzer는 계약만 있고 계측이 없음**: `project_row_touch_down`, `project_browser_dismiss_started`, `project_shell_interactive`, `project_subtitles_first_painted`, `media_attach_started/ready`, `waveform_deferred_started`, `project_open_complete` — grep 결과 ios/Taption 전체에 emit 지점 0개. 즉 이 analyzer의 어떤 "pass"도 앱이 실제로 찍은 로그가 아니라 손으로 만든 fixture 로그에서만 성립. **analyzer 통과 = 구현/성능 증명 아님.**
4. **permission이 restore를 gate하지 않음(race)**: `loadAISSProject`에서 `ensurePhotoLibraryReadAccess(context:"project_open")`가 unawaited detached `Task`(L268–270)로 던져지고, 곧바로 `replaceSelectedPhotoLibraryVideo` + `restorePhotoLibraryVideoForProjectLoad`가 진행됨. 로그 순서상 access-checked가 restore 뒤에 찍힐 수 있어 "permission 먼저"라는 required behavior(문서 L1301–1302)를 로그가 증명하지 못함. analyzer는 순서를 강제하지 않음(존재 여부만 판정).
5. **latest-trace 선택이 실패 trace를 가릴 수 있음**: 두 analyzer 모두 `--latest-trace`가 timestamp max 기준으로 한 trace만 남김(reopen L281–291 / timing L250–263). 한 세션에서 실패 후 direct-picker control이 뒤에 성공하면 latest trace가 control 쪽으로 잡혀 "직전 실패 reopen"을 놓칠 수 있음. trace_id 명시 없이 latest-trace pass는 신뢰 불가.

(b) Photos project reopen을 증명해야 하는 event chain (unacceptable substitution 방지)
필수 완전 사슬(reopen analyzer REQUIRED_PROJECT_REOPEN_CHAIN, L60–68):
`project_loaded` → `project_photo_video_restore_requested` → `project_photo_video_loaded` → `project_photo_video_restored` → `nle_photo_library_runtime_asset_attached` (또는 `..._reattachment_completed`) → `nle_multisource_composition_rebuild_completed` → player_ready.
증명 추가 조건(analyzer가 강제 못 하므로 Dex가 로그 필드로 직접 확인해야 함):
- player_ready step은 `player != nil`이 아니라 **AVPlayerItem `item_status == readyToPlay`**로 확인. `beta_device_test_player_ready`의 `item_status`/`time_control_status`/`reason_for_waiting` 필드를 반드시 읽을 것.
- `project_photo_video_restored.status == "ok"` + `nle_runtime_attached_clip_count == nle_video_clip_count` **그리고** attach된 clip이 실재생 가능(waveform 스케줄 + 첫 프레임/재생 시작)까지.
- reattach 경로면 `failure_reasons`에 `asset_not_found`(2026-07-07 진단의 실제 실패 사유) 부재 확인.
- 반드시 connected-iPad, current-session, cold-launch → album-backed `.aissproj` open 로그. project-file open을 recent-project/autosave/direct-picker와 분리(reopen_type_matrix L512–545가 이미 lane 분리).

(c) pressed-card feedback should-not-block-open semantics
- 문서 계약(L783–792): pressed feedback는 **paint-only** — `onOpenProject` semantics 불변, 새 user text 없음, open 요청 전 model mutation 없음, accessibility label/identifier 유지.
- 현재 코드 기준선: `HomeRecentProjectsView`/`ProjectBrowserView` 행은 `Button{ onOpenProject(entry) }` + `.buttonStyle(.plain)`(SharedEditorHomeViews L18/63, L101). pressed state/ButtonStyle 없음 → 눌림 피드백 자체가 부재(문서 근거 확인됨).
- **핵심 non-blocking 경계**: `ContentView.projectBrowserSheet`의 tap 클로저가 `model.dismissProjectBrowser()` **직후 같은 클로저에서** `model.openRecentProject(entry)`를 호출(L141–144). 즉 pressed feedback은 sheet dismiss/open과 **동일 동기 tap 클로저**에서 그려져야 하며, feedback을 위해 open을 지연(sleep/asyncAfter)시키면 안 됨. `onImportProjectFile`이 이미 `asyncAfter(0.15)`(L150)를 쓰는데, open 경로에는 그런 지연을 절대 도입하지 말 것 — feedback은 press로 인한 애니메이션이지 open latency가 아니어야 함(문서 L790–792 "without adding avoidable open latency").
- unacceptable: pressed 상태를 model에 저장하며 open 전에 상태를 mutate하거나, feedback 가시성 확보 목적으로 openRecentProject 호출을 타이머 뒤로 미루는 것. 허용: 순수 view-local pressed/opening-ID paint.

(d) owner 파일 경계 (보조1 wrapper / 보조2 UI branch와 overlap 회피)
- **보조1 (background parse/autosave single-decode wrapper)** 담당 예상: `ContentViewModel+ProjectImports.loadAISSProject`의 동기 파싱 → 배경 이동 wrapper, `AISSProjectEditableTrackLoader.swift`, `AISSProjectReader.swift`, `LocalAISSProjectStore.swift`, `RecentProjectStore.swift`, autosave 이중 decode 제거. → **크피디/타 보조는 이 파일들의 파싱/스레딩 구조를 수정 제안하지 말 것.**
- **보조2 (UI branch, pressed-state)** 담당 예상: `SharedEditorHomeViews.swift`(ProjectBrowserView / HomeRecentProjectsView 행 ButtonStyle), `ContentView.swift`의 projectBrowserSheet tap 클로저 및 timing signpost 필드. → **pressed-state ButtonStyle과 project-open timing 이벤트 emit은 보조2 영역.**
- **크피디(read-only) 안전 영역**: 코드 수정 없음. Photos restore **failure-routing 경계**(`restorePhotoLibraryVideoForProjectLoad` L364–435, `routePhotoLibraryProjectRestoreFailureIfNeeded` L425–435, `attachPhotoLibraryProjectVideo`의 status 산출 L476–491) + 두 analyzer의 판정 로직에 대한 false-confidence 리뷰만. reattach 세부는 `ContentViewModel+NLEMulticlip.swift`가 owner이므로 크피디는 참조만.
- Photos reopen correctness 구현은 **Dex 직접**(문서 L1337 "Dex owner"). 크피디는 "Dex가 fresh log 확보 후" failure-routing 경계 read-only 리뷰(L1343)로 한정.

(e) 무엇이 unacceptable proof인가
1. Direct Photos picker 성공(`photo_video_loaded`/`photo_video_batch_loaded`)으로 reopen 종료 선언 — analyzer가 이미 `direct_photos_picker_control_only`/`control_only_not_project_reopen`으로 명시적 차단(L415–416, L537–544, L604–606). 문서 L219/L1325와 일치.
2. Simulator/source/build/focused-test 통과만으로 종료 — 문서 L806–808, L1338, `proof_boundary.simulator_source_or_build_closes_project_reopen=False`(reopen L614).
3. `player_ready:true`(= player != nil)만 있고 `item_status=readyToPlay` 확인 없는 로그 — finding a-1/a-2 위장.
4. project-open timing analyzer의 "pass" (현재 앱이 이벤트를 안 찍으므로 fixture-only pass) — finding a-3.
5. `--latest-trace`만으로 뽑은 pass, trace_id 미지정, 또는 같은 세션 내 실패 trace 미검토 — finding a-5.
6. TestFlight VALID / iPad install·launch 로그를 behavior proof로 사용(AGENTS.md L82, L222).
7. autosave recovery 또는 recent-project open만으로 project-file reopen 증명 대체(reopen lane notes L531/L534).
8. pressed feedback을 위해 open을 지연시킨 구현(feedback 가시성과 open latency 혼동) — (c) 경계.

defer:
- 크피디는 Photos reopen 실제 수정/재라우팅 구현, connected-iPad 로그 캡처, analyzer 코드 패치 제안을 하지 않음(read-only, Dex/보조 소관).
- betaDeviceTestPlayerFields의 `player_ready` 정의 강화(item_status 반영) 여부는 Dex 판단 사항으로 남김 — 다만 finding a-1로 리스크만 표면화.
- Jammini/Antigravity 라우팅 미사용(토큰 부재), main 직접 수정 없음, dirty worktree 없음(clean) 보존.

덱스 확인 포인트:
1. reopen analyzer의 player_ready step을 `player != nil`이 아니라 AVPlayerItem `readyToPlay`로 승격할지 결정 — 안 하면 owner 회귀가 그대로 초록불(finding a-1/a-2).
2. project-open timing 8개 이벤트 emit 계측이 보조2에서 실제 landing되기 전에는 `analyze_project_open_timing.py` pass를 증거로 쓰지 말 것(finding a-3). 계측 landing 후 device 로그로 재검.
3. loadAISSProject의 unawaited `ensurePhotoLibraryReadAccess`(L268) → "permission 먼저" required behavior를 로그 순서로 증명하려면 access-checked가 restore_requested보다 앞서는지 device 로그로 확인(finding a-4).
4. 소유권 경계 확정: 크피디 리뷰는 ProjectImports failure-routing + analyzer 판정에 한정, 보조1(parse/autosave 파일군)·보조2(SharedEditorHomeViews/ContentView timing·pressed) 영역 미침범 확인.
5. 종료 게이트: connected-iPad, cold-launch, album-backed `.aissproj`, 완전 chain + item_status=readyToPlay 로그가 없으면 두 item 모두 open 유지(문서 L806–808, L1338–1339와 일치).
