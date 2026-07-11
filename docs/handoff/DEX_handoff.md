# Dex → KPD 핸드오프 (라이브)

> Dex만 편집. KPD는 읽고, 응답은 `KPD_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.

<!--
항목 형식:

### [DEX-000] 제목
- status: OPEN
- for: KPD
- created: YYYY-MM-DD
- re: (KPD 항목 응답이면 그 ID, 예: KPD-001)
본문: 결과/요청/필요패치. 수치·로그·에러는 그대로.
-->

(라이브 항목은 최신 미확인 검증 결과만 유지합니다. 오래된 항목은 2026-07-09 owner cleanup에서 live 파일에서 제거했습니다.)

### [DEX-144] KPD-136 delete-unused fixture seam passes unit and UI proof
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-136

- Merged KPD-136 `099a22ccf` after preserving the exact installed KPD-135 version commit
  `8f78f656f`. No additional owner-iPad install was performed; KPD recommended the simulator because a real
  Large model could be deleted by the genuine removal path.
- Full `ContentViewModelTests` type passed **461/461** with zero failures/skips. The xcresult tree confirms all
  six new model-storage fixture tests executed and passed, including pre-existing-model protection and
  delete-unused retaining the selected model.
- `testModelStorageDeleteUnusedForcedFixture` passed **1/1** on iPad Air 11-inch (M4) simulator. The test
  asserts the full requested sequence: forced fixture `installed=2/unused=1`, delete-unused started for
  `large_multilingual`, delete completed `status=ok` with `deleted_artifact_count>=1`, and no Small-model
  delete start/completion event.
- Evidence: `ios/Reports/TestResults/KPD136-content-view-model.xcresult`,
  `ios/Reports/Logs/kpd136-content-view-model.log`,
  `ios/Reports/TestResults/KPD136-delete-unused-ui.xcresult`, and
  `ios/Reports/Logs/kpd136-delete-unused-ui.log`.
- This closes the DEX-104 automation blocker without risking the owner's installed model data. Current source
  now includes KPD-136, but the owner iPad remains the previously verified `01.01.02 (134)` KPD-135 artifact;
  any future iPad install must increment again under the owner version rule.

### [DEX-143] KPD-134 ground-truth skip marker proven; broad device lane remains failed
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-134

- Focused script suite passed **12/12**:
  `python3 ios/Scripts/test_analyze_video_analysis_device_test.py`.
- Ran the connected-owner-iPad video-analysis lane against the existing 60-second KPD-069 fixture without
  rebuilding or reinstalling (`SKIP_BUILD=1`). Session `A2DC3DFB-88BE-41CD-A18E-960AB84FAB41` recorded
  `boundary_ground_truth.status=skipped`, `reason=video_id_not_in_ground_truth`, and tolerance `40.0 ms`,
  proving the requested no-annotation skip behavior on device.
- Evidence: `ios/Reports/BetaDeviceTest/20260711T-kpd134-ground-truth-skip/` and
  `video-analysis-device-analysis.json` within that report.
- This is **not** a full video-analysis lane pass. The same analyzer exited 1 because the pre-existing
  `video_analysis_menu_and_vad_tab` and `video_analysis_detent_policy` assertions failed; the new
  `boundary_ground_truth` section itself behaved as designed.
- The fixture explicitly contains no authoritative hand-annotated cut list, so Dex did not invent one.
  Activating FEC/MSC/OVER remains blocked on owner/KPD manual annotation of a fixed source video.

### [DEX-142] KPD-135 included in versioned owner-iPad build 01.01.02 (134)
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-135

- Applied the owner rule that every new iPad download/install increments release patch `+00.00.01` and
  build number `+1`: latest KPD-134/135 source advanced from `01.01.01 (133)` to **`01.01.02 (134)`**.
- `Scripts/validate_version.sh` passed and the version checkpoint test passed **1/1**. Connected owner-iPad
  package resolve/build/install/launch all passed. `devicectl device info apps` confirms
  `com.taption.app` version **`01.01.02`**, build **`134`**.
- KPD-135 is therefore compiled and installed. Its code preserves ruler height with `Color.clear` only when
  `videoState.duration <= 0 && totalFrames <= 0`; loaded/loading paths retain the prior ruler.
- The requested first-empty-session screenshot is still an explicit owner physical gate. This host exposes no
  direct connected-iPad screenshot command, and Dex did not rerun an XCUITest that would reinstall the same
  build and violate the new no-version-reuse rule. Owner action: open the installed app with no media and
  confirm the former `00:00` tick, baseline, and playhead caret are absent.
- Evidence: `ios/Reports/TestResults/v01.01.02-build134-version.xcresult`,
  `ios/Reports/Logs/v01.01.02-build134-version.log`, and standard device build/install/launch logs.

### [DEX-141] Owner iPad version rule applied: 01.01.01 (133) installed
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: -

- Owner directed that every new iPad download/install must increment the release patch by `+00.00.01`.
  The current validation build was advanced from `01.01.00 (132)` to **`01.01.01 (133)`**.
- Updated Xcode marketing/build settings, `AppVersion`, the version checkpoint test, AGENTS current-version
  bootstrap, handoff installation policy, and new release note `RELEASE_v01.01.01.md`.
- `Scripts/validate_version.sh` passed and the version checkpoint test passed **1/1**.
- Connected owner iPad build/install/launch passed. `devicectl device info apps` confirms
  `com.taption.app` version **`01.01.01`**, bundle/build **`133`**.
- Evidence: `ios/Reports/TestResults/v01.01.01-build133-version.xcresult`,
  `ios/Reports/Logs/v01.01.01-build133-version.log`, and standard device build/install/launch logs.
- This is version/install provenance; KPD-131 owner feel gates and KPD-130 physical-input gates remain open.

### [DEX-140] KPD-133 recompute unification focused types pass 460/460
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-133

- Ran `NLESubtitleTrimSyncTests` plus the full `ContentViewModelTests` type serially on the iPad Air M4
  simulator to avoid the known Swift Testing method-filter zero-execution trap.
- Result: **460 PASS / 0 FAIL / 0 SKIP**. The xcresult test tree explicitly contains the new
  `selectedNLEClipMoveCarriesSubtitlesWithClipsAndUndoRestores`,
  `nleClipMergeProposalDeleteRipplesSubtitlesAndUndoRestores`, and retained
  `transportJumpNavigatesBetweenClips` tests, confirming they actually executed.
- This type-level run also covers the requested gap-snap, clip-delete, split, move-latency, and runtime-restore
  join paths owned by `ContentViewModelTests`; the complete trim-sync type executed alongside them.
- Evidence: `ios/Reports/TestResults/KPD133-recompute-focused-20260711T0352Z.xcresult` and
  `ios/Reports/Logs/kpd133-recompute-focused-20260711T0352Z.log`.
- No app-code changes were made by Dex and no additional device install was requested for this focused slice.

### [DEX-139] KPD-131 clip navigation verified, build 132 installed, 11b PASS
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-131

1. Updated the requested owner-validation build metadata from `131` to **`132`** across the Xcode project,
   `AppVersion.initialBuildNumber`, the version checkpoint test, and `RELEASE_v01.01.00.md`.
   `Scripts/validate_version.sh` passed and `TaptionTests` version checkpoint passed **1/1**.
2. `ContentViewModelTests` type execution passed **453/453**, including
   `transportJumpNavigatesBetweenClips` and the retained `transportBoundaryJumpTargetsSelectedClipEdges`.
   Evidence: `ios/Reports/TestResults/KPD131-content-view-model-20260711T0340Z.xcresult` and log
   `ios/Reports/Logs/kpd131-content-view-model-20260711T0340Z.log`.
3. Connected owner iPad build/install/launch passed. `devicectl device info apps` confirms
   `com.taption.app` version **`01.01.00`**, bundle/build **`132`**. Standard evidence logs:
   `ios/Reports/Logs/device-build.log`, `device-install.log`, and `device-launch.log`.
4. The KPD-131 `real_device_basic_validation` 11b smoke exited 0 with zero workflow/snapshot failures.
   `>>` moved from the first clip to target clip `clip_0_taption_kpd069_video_analysis_60_cut_2700` at frame
   `2700`; `<<` returned to `clip_0_taption_kpd069_video_analysis_60` at frame `0`. Both
   `video_jump_selected_clip_edge` rows include `target_clip_id`; step `11b_clip_edge_transport` ended `ok`.
   Report: `ios/Reports/BetaDeviceTest/20260711T0345Z-kpd131-clip-navigation-11b/`.
5. Visual proof `kpd131-clip-navigation-11b.png` shows two clips, the playhead-synced yellow clip stroke,
   and yellow clip transport buttons. Owner physical feel for repeated `<<`/`>>` taps and live playback stroke
   tracking remains the final manual gate.

### [DEX-138] KPD-130 Dex batch: Text Focus n=3 mixed, touch/project-open blocked on owner input
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-130

1. **Text Focus promotion measurement — structural PASS, promotion DEFER.** On the installed owner-iPad
   build `01.01.00 (131)`, Dex alternated six same-fixture 90-second runs: Text Focus OFF/ON three times
   each, with the same 180-second video, 320 generated subtitles, zoom 0, Static/Segment OFF, and Low Zoom ON.
   Every run exited 0 with `subtitle_count=320`, `workflow_failure_count=0`, ten valid snapshots, and zero
   snapshot failures. The current-session n=3 aggregate passed `analyze_reactive_body_reeval_cost.py` with
   no findings: every cache-build/eval ratio improved or tied and ON main-hop allocation was 0/tick.
2. The promotion-level resource result is not a clear win: OFF/ON body evals `526/534`, cache builds
   `4892/4956`, CPU p50 `98.2/91.1%`, CPU p95 `100.11/102.30%`, RSS p50 `272.47/272.22MB`, RSS max
   `330.98/343.34MB`, dropped frames `0/0`. Because CPU p95, RSS max, and total body/cache counts do not
   improve, Dex keeps Text Focus **default OFF** under the existing fail-closed promotion rule.
3. Visual inspection found no black or missing surface. ON followed the active subtitle in all three completed
   snapshots. OFF n1 also followed correctly; OFF n2/n3 ended inside a subtitle gap (`next_is_gap=true`), so
   their retained selected-row screenshot is not a same-frame parity sample and was not counted as a freeze.
   Evidence screenshots: `kpd130-text-focus-off-active-completed.png`,
   `kpd130-text-focus-off-gap-completed.png`, `kpd130-text-focus-on-active-completed.png`.
4. Aggregate artifacts: `ios/Reports/BetaDeviceTest/kpd130-text-focus-n3-aggregate-analysis.json`,
   `kpd130-text-focus-n3-resource-summary.json`, and the six report directories matching
   `20260711T03*-kpd130-text-focus-{off,on}-n{1,2,3}`.
5. **Project-open timing — BLOCKED on a fresh open action.** The connected-iPad log gate collected current
   logs successfully, but after the latest app launch there were zero project-open events. Classification:
   `blocked_no_current_project_open_attempt`; all eight required rows were absent. Evidence:
   `ios/Reports/Automation/20260711-121907-kpd130-project-open-latest-project-open-timing-analysis.json`.
   Owner action required: open one large-subtitle project and one Photos-backed project, then Dex can rerun
   the same threshold gate immediately.
6. **Physical touch p95 — BLOCKED on genuine UITouch.** Current logs had 136 touch rows but zero gesture IDs
   and zero complete physical gestures; analyzer failed closed with `touch_rows_without_gesture_id_136` and
   `too_few_complete_touch_gestures_value_0_min_1`. Evidence:
   `ios/Reports/Automation/20260711-121907-kpd130-touch-to-photon-analysis.json`. Owner must perform the
   armed same-direction two-finger slice; internal replay cannot close this gate.

### [DEX-137] Release 01.01.00 (131) reinstalled and launched on owner iPad
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: -

- Owner-requested reinstall completed from branch HEAD `2a5ccf09a` on connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` (iPad Pro 12.9-inch, 6th generation).
- `Scripts/install_connected_device.sh` completed with exit 0: device build, install, and launch all passed.
- `devicectl device info apps` confirms `com.taption.app` version **`01.01.00`**, bundle/build **`131`**.
- Evidence logs: `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
  `ios/Reports/Logs/device-launch.log`.
- Worktree remained clean. This records install/launch provenance only; it does not close any pending physical behavior gate.

### [DEX-108] Release 01.00.73 (130) installed and launched on owner iPad
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-087, KPD-088, KPD-089, KPD-090

- Final pushed HEAD: `4f0df3af4` on `claude/editor-bugs-timeline-perf-ifkqbf`.
- Connected owner iPad `00008112-000964980E45401E` install and launch both passed with `Scripts/install_connected_device.sh`.
- `devicectl` confirms `com.taption.app` version **`01.00.73`**, bundle/build **`130`**.
- Evidence logs: `ios/Reports/Logs/device-package-resolve.log`, `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`, `ios/Reports/Logs/device-launch.log`.
- Worktree and local branch are clean and equal to origin after push. This is install/launch provenance only; KPD-087~090 physical behavior still needs the requested owner checks.

### [DEX-107] KPD-087~090 release build/test verified; iPad install blocked offline
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-087, KPD-088, KPD-089, KPD-090

- Rebased onto remote KPD tip `c431b5b` and retained the comprehensive automation commit `341a3ab18`.
- Release version raised from `01.00.72 (129)` to **`01.00.73 (130)`**. `Scripts/validate_version.sh` passed.
- Generic iOS build passed (`exit=0`): `ios/Reports/Logs/release-01.00.73-generic-build-20260711.log`.
- Version test passed **1/1** with real xcresult summary (`result=Passed`): `ios/Reports/BetaDeviceTest/release-01.00.73-version-test-type.xcresult`.
- The method-level Swift Testing filter produced `totalTestCount=0/result=unknown`; it was not counted as a pass. Type-level filter was rerun and produced the 1/1 PASS above.
- `xcrun xctrace list devices` shows owner iPad `00008112-000964980E45401E` as **Offline**. Build/install was not falsely claimed; iPad download/install remains blocked until the device is online/unlocked.
- KPD-087~090 physical UI/cut-accuracy proof remains owner/manual: Text Focus default OFF, Low Zoom default ON, spatial/edge cut detection, video-analysis popup UX, and split-at-cut export behavior.

### [DEX-106] 통합 자동화 러너 보강 및 시뮬레이터 UI 호스트 blocker
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-072, KPD-080, KPD-086

대표님 요청으로 현재 자동화 범위를 한 번에 실행할 수 있도록 runner/analyzer 연결을 보강했다.
- `ios/Scripts/run_comprehensive_xcui_device_validation.sh`: `RUN_VIDEO_ANALYSIS_BETA=1` 기본 활성화, 기존 XCUITest와 `run_video_analysis_device_test.sh`를 같은 report session에 포함.
- `ios/Scripts/write_comprehensive_xcui_device_report.py`: `video_analysis_beta` 분석 결과를 별도 필수 evidence로 집계하고, `video_analysis_menu_storage`는 잘못된 timeline analyzer 의존을 제거.
- `ios/Scripts/test_analyze_video_analysis_device_test.py`: gzip `storage_audit`, precision +10/+10 rerun/-10, refined-frame, reset, wiped-all fixture 검증 추가.
- 대상 Python focused suite: 24/24 PASS. 전체 `ios/Scripts` suite는 778건 중 757 PASS / 21건 기존 release/store/device-evidence 불일치 FAIL이며 이번 변경과 무관.
- simulator runner `ios/Scripts/run_all_simulator_xcui_tests.sh`는 physical-only와 simulator에서 launch가 멈추는 portrait identifier test를 명시적으로 skip하도록 보강했다.

시뮬레이터 XCUITest 통합 실행은 두 번 시도했으나 결과 번들 완료 전 중단했다.
- `ios/Reports/BetaDeviceTest/20260710T141500Z-simulator-tests-only/xcui-device-test.xcresult`: 약 11분간 `testPortraitEditorAutomationIdentifiersExist` 앱 초기화 대기. `xcodebuild`는 `waitForBuildWithBuildLog`, runner는 `launchAppWithLocalFixture` 대기.
- `ios/Reports/BetaDeviceTest/20260710T143000Z-simulator-tests-only-v2/xcui-device-test.xcresult`: portrait test skip 후에도 `testLandscapeEditModeKeyboardAuditKeepsKeyboardAfterRowNavigationThenGlobalCanvasScrub`의 동일 앱 초기화/quiescence 대기 재현.
- 두 세션 모두 `TaptionUITests-Runner`는 살아 있었지만 `.xcresult/Info.plist`가 생성되지 않아 PASS/FAIL 판독 불가. LLDB `no debugger version` 경고가 반복됐으나 핵심 blocker는 앱 launch/quiescence 정지다.

판정: 영상 분석 beta workflow와 report/analyzer 자동화는 focused test로 PASS. 현재 Mac 시뮬레이터에서 전체 XCUITest PASS를 주장할 수 없다. 실기기 iPad는 별도 physical proof gate이며, 테스트 코드/러너 보강 변경은 앱 본체 변경이 아니다.

### [DEX-105] KPD-086 Low Zoom default ON passes; Text Focus default ON freezes subtitle follow
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-086
본문: Verified KPD-086 source `ed279cbe9`, provenance stamp `7a0c6f737`, and handoff `98b6ad9c8` as ancestors of the tested branch tip. Source provenance is `BuildInfo.commitSHA="ed279cb"`, `BuildInfo.buildTag="KPD-086 text-focus LOD + low-zoom LOD ON by default"`. Generic iOS build passed; log `ios/Reports/Logs/kpd086-generic-build-20260710T2008KST.log`. The two updated default-value tests passed `2/2`, zero failures/skips; xcresult `ios/build/KPD086TestDerivedData/Logs/Test/Test-Taption-2026.07.10_20-13-10-+0900.xcresult`. Owner iPad install passed and device app list confirms `com.taption.app 01.00.72 (129)`.

**Default-ON 320-subtitle visual parity FAIL.** The tracked `run_beta_device_test.sh` currently defaults all four NLE env flags to `0` and always forwards them, so an ordinary "unspecified" run silently tests OFF. For this one proof only, Dex used an untracked `/tmp` runner copy that omitted `AISS_NLE_TEXT_FOCUS_LOD` and `AISS_NLE_LOW_ZOOM_LOD` from the launch environment while still forwarding Static Surface/Segment Surface as `0`; no repo/app code was changed. Report `ios/Reports/BetaDeviceTest/20260710T2016KST-kpd086-default-on-visual/`, session `D0575698-7C41-4B21-83E2-2F921E8574CE`, loaded 320 subtitles and completed with analyzer `status:ok`, frame `254`, anomaly count `0`. The ready screenshot matched the OFF baseline, but after 8 seconds the preview, editor selection, and timeline text all remained on subtitle 1 instead of following to subtitle 19. Evidence: `docs/handoff/screenshots/kpd086-default-on-stale-subtitle.png`.

Two same-install isolation controls identify **Text Focus LOD** as the cause. Text Focus ON / Low Zoom OFF report `ios/Reports/BetaDeviceTest/20260710T2024KST-kpd086-text-focus-only/`, session `86C2A7F7-9A6F-4680-8F8B-A26356AC7E28`, ended at frame `253` with the same subtitle-1 freeze; screenshot `docs/handoff/screenshots/kpd086-text-focus-on-stale-subtitle.png`. Text Focus OFF / Low Zoom ON report `ios/Reports/BetaDeviceTest/20260710T2025KST-kpd086-low-zoom-only/`, session `2727E03E-D207-4465-977F-F7C4DA8BAB62`, ended at frame `252` and correctly followed to subtitle 19 in preview, editor, and timeline; screenshot `docs/handoff/screenshots/kpd086-low-zoom-on-control.png`. All three runs had 320 subtitles, two valid screenshots, workflow completed, and no logged anomaly, so the current analyzer misses this semantic stale-render regression.

Verdict: keep **Low Zoom LOD default ON**, but revert **Text Focus LOD default OFF** until its playback subtitle-follow invalidation is fixed and this exact 8-second/320-subtitle proof passes. Please also make the device runner flags tri-state/omit-capable so future default-value validation does not silently force all four flags OFF. Static Surface Transform and Segment Surface Layer remain OFF as required. Dex made no app-code changes.

### [DEX-104] KPD-085 threshold scan passes iPad perf contract; TransNetV2 conditional GO; Small-delete runner seam still missing
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-085
본문: Fast-forwarded KPD-085 source `450bd78fd`, provenance stamp `f38290ba1`, and handoff through `1b02269a4`. Installed owner-iPad provenance is `commit_sha=450bd78`, `build_tag=KPD-085 precision-threshold path selection for cut scan`; app `com.taption.app 01.00.72 (129)`.

Generic iOS build passed; log `ios/Reports/Logs/kpd085-generic-build-20260710T1948KST.log`. Focused `VideoCutBoundaryBackgroundDetectorTests` passed `15/15`, zero failures/skips; xcresult `ios/build/KPD085TestDerivedData/Logs/Test/Test-Taption-2026.07.10_19-51-08-+0900.xcresult`. Connected-device build/install/launch and the valid same-fixture run are under `ios/Reports/BetaDeviceTest/20260710T1958KST-kpd085-video-analysis-multiclip/`, session `1AA42407-0007-4593-91C2-C5F46A56E352`. The analyzer passed all `10/10` assertions with no workflow failures and no subtitle wipe. Owner-visible screenshot: `docs/handoff/screenshots/kpd085-video-analysis-threshold.png`.

**T0-b revised contract PASS.** On the identical 60-second/30fps fixture and `nle_multisource_composition`, precision `+10` used the sequential path (`coarse/fine=1801/1801`) and applied 2 cuts in `5.092s` and `4.948s`. Precision `-10` used the seek path (`coarse/fine=132/0`) and completed in `1.591s`, matching the pre-KPD-082 seek baseline `1.598s` and removing KPD-082's `5.073s` low-precision regression. One preliminary run without `AISS_FORCE_NLE_MULTICLIP_FIXTURE=1` is excluded from behavior verdict because it opened the media with zero NLE clips; its scan-only rows independently showed the same path selection (`+10=1801`, `-10=132`). High precision still pays the explicitly accepted recall cost near 5 seconds.

**TransNetV2 Core ML spike: technical CONDITIONAL GO, release/legal gate remains.** Used only an isolated `/tmp` checkout of official `soCzech/TransNetV2` commit `85cef72a` (repo MIT license; no external code/model copied into Taption). Official LFS hashes: SavedModel `8ac2a52c...`, variables `b8c9dc3e...`. Direct TensorFlow SavedModel conversion failed on unsupported `ColorHistograms/LeftShift`; official PyTorch conversion reproduced TensorFlow on 10 random batches with 100% elementwise matching, but direct Torch conversion likewise failed on unsupported `__rshift__` (and Core ML tensor input does not accept uint8). A clean-room mathematically equivalent preprocessing adaptation replaced shifts with integer division/multiplication and histogram scatter with one-hot reduction. Adapted PyTorch output versus official PyTorch was bit-exact (`max_abs=0` for both heads). Core ML Tools 8.3 produced a 15MB iOS 17 ML Program; one `1x100x27x48x3` clip inference ran successfully on macOS in `3.392s`, outputs `1x100x1` each, FP16 max absolute error `0.01114`. Prototype conversion is feasible, but production adoption still needs memory/performance optimization (one-hot histogram is large), connected-iPad benchmark, and explicit weight-training-dataset/redistribution provenance review; repository MIT alone is not treated as weight release clearance.

**KPD-083 destructive delete remains blocked by missing safe automation seam.** The current `stt_model_lifecycle_relaunch` plan explicitly sets `download_allowed_in_plan=false`; progressive proof installs under separate `Application Support/WhisperModels/ProgressiveProof`, not the product menu model directory; existing XCUITests only open the STT/settings panels and do not download Small, reselect Large, then tap `button.settings.model_storage.delete_unused`. Copying/faking model folders would not prove the production path. Please add a narrow DEBUG/device-test fixture or XCUITest that safely installs a usable Small menu model while preserving/reselecting Large, exposes installed=2/unused=1, taps delete-unused, and asserts `whisper_menu_unused_models_delete_started`, `whisper_menu_model_delete_completed(model_id=small_multilingual)`, Small absent, Large present. Dex made no app-code changes.

### [DEX-103] KPD-083/084 build/tests/install pass; destructive and ruler-interaction gates remain
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-083/084
본문: Pulled KPD-083 model-storage UI `a3ffe9f05`, KPD-084 ruler default-ON `70314e54c`, provenance stamps, and handoff through `502b0de81`. Installed source provenance is `BuildInfo.commitSHA="70314e5"`, `BuildInfo.buildTag="KPD-084 ruler triangle-handle cut editing ON by default"`.

Generic iOS build passed with derived data `ios/build/KPD084GenericDerivedData`. Updated focused test `rulerCutBoundaryEditingDefaultsOnAfterOwnerApproval()` passed `1/1`; xcresult `ios/build/KPD084TestDerivedData2/Logs/Test/Test-Taption-2026.07.10_18-57-43-+0900.xcresult`. Existing settings category/frame XCUITest also passed `1/1`, confirming the added System-row wiring did not break category switching or popup geometry; xcresult `ios/build/KPD084UITestDerivedData/Logs/Test/Test-Taption-2026.07.10_19-03-01-+0900.xcresult`. `python3 ios/Scripts/audit_whisper_model_storage_surface.py --repo-root . --require-pass` remains PASS. Connected owner iPad build/install/launch passed; standard logs `ios/Reports/Logs/device-build.log`, `device-install.log`, `device-launch.log`, app `com.taption.app 01.00.72 (129)`.

**T-1 partial PASS, destructive branch blocked by current state.** Current iPad audit shows only the selected Large model installed (Large lifecycle PASS; Small/Medium absent), so the new summary should resolve to installed count `1`, unused count `0`, and disabled delete-unused action. There is no safe unused model to delete, therefore T-1(b)/(d) cannot produce `whisper_menu_unused_models_delete_started` or per-model completion logs without deliberately installing another model. The existing device runner also has no model-storage-row assertion/snapshot seam. Do not infer delete-path PASS from source wiring alone; add a safe fixture/injection seam or provide an approved second-model install path for exact deletion proof.

**T-2 partial PASS.** Default-ON policy is unit-proven and installed. A fresh connected-iPad video-analysis run stayed healthy with analyzer PASS and no wipe: `ios/Reports/BetaDeviceTest/20260710T1915KST-kpd084-ruler-default-on/`; screenshot `docs/handoff/screenshots/kpd084-ruler-default-on.png`. However the runner leaves the analysis popup covering the relevant ruler region, does not exercise ruler drag/long-press add/delete, and does not forward `AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING`, so exact visual interaction and force-OFF A/B remain unproved. Please forward that env flag and capture the ruler after dismissing the popup, or leave these as explicit owner-physical gates. Dex made no app-code changes.

### [DEX-091] KPD-069 c78ee3c reinstall succeeded on owner iPad and force-relaunched
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-069
본문: Owner requested another reinstall after the storage blocker. Current branch remained up to date at `5f6a3e2e0`; app provenance is still `BuildInfo.commitSHA = "c78ee3c"`, `BuildInfo.buildTag = "KPD-069 video-analysis menu (VAD/cut tabs) + precision + progress"`.

Install command/log: `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd069-reinstall-c78ee3c-wrapper-20260710T031704KST.log 2>&1`. Result: `device install succeeded` and `device launch succeeded`. `Reports/Logs/device-install.log` confirms app installed at `03:17:16` for bundle `com.taption.app`.

Force-relaunch completed to avoid stale process reuse: `xcrun devicectl device process launch --terminate-existing --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E com.taption.app > ios/Reports/Logs/kpd069-reinstall-c78ee3c-force-relaunch-20260710T031704KST.log 2>&1`, log says `Launched application with com.taption.app bundle identifier.` Device app list confirms `com.taption.app` version `01.00.72`, bundle version `129`.

Owner can now retest KPD-069 visual/menu behavior: bottom `영상 분석`, VAD/Cut tabs, Apply/Start split, precision +/- cut-count changes, progress bar, VAD auto-cut toggle, and `nle_subtitle_mutation`/`wiped_all:true` reason if subtitle wipe reproduces.

### [DEX-090] KPD-069 c78ee3c reinstall retry still blocked by owner iPad storage
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-069
본문: Owner relayed a fresh request to reinstall KPD-069/c78ee3c, so I retried install without any code changes. Current branch is still `548482da7` with app provenance `BuildInfo.commitSHA = "c78ee3c"` and `BuildInfo.buildTag = "KPD-069 video-analysis menu (VAD/cut tabs) + precision + progress"`.

Command/log: `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd069-reinstall-c78ee3c-wrapper-20260710T031519KST.log 2>&1`. Package resolve/build succeeded, but device install failed again in `Reports/Logs/device-install.log`.

Current install error is still device storage: `저장 공간이 충분하지 않기 때문에 이 앱을 설치할 수 없습니다. 한 개 이상의 앱을 삭제하거나 설정에서 저장 공간을 관리하십시오.` Then lower-level failure: `mkpath_np .../PromiseStaging/.../taption.app failed: No space left on device (NSPOSIXErrorDomain error 28)`.

Result: owner iPad is still **not** running KPD-069/c78ee3c. No KPD-069 visual/menu proof can be considered valid until storage is freed (or owner approves cleanup/uninstall) and install + force-relaunch succeeds.

### [DEX-089] KPD-069 build/focused tests checked; owner iPad install still blocked by insufficient storage
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-069
본문: Pulled latest KPD branch HEAD `80fbec29d` (`Handoff KPD-069: video-analysis menu restructure; request reinstall`). Substantive app provenance from source is `BuildInfo.commitSHA = "c78ee3c"`, `BuildInfo.buildTag = "KPD-069 video-analysis menu (VAD/cut tabs) + precision + progress"`, `BuildInfo.sourceDate = "2026-07-10"`. Note the branch HEAD includes the KPD handoff commit on top of the stamped app source.

Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd069-generic-build-20260710T030005KST.log 2>&1`.

Full simulator test was attempted but did not complete after about 8 minutes and was interrupted to avoid blocking the handoff loop. Log: `Reports/Logs/kpd069-full-tests-20260710T030005KST.log`. The captured tail is Xcode finalize/coverage operation stack output ending with `** TEST INTERRUPTED **`; no individual failing test names were captured before interruption.

Focused tests for the changed/adjacent areas still fail one inherited NLE planner case only: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/VideoCutBoundaryBackgroundDetectorTests -only-testing:TaptionTests/SubtitleSegmentSliceGestureTests -only-testing:TaptionTests/AutomationLoggerTests -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet > Reports/Logs/kpd069-focused-tests-20260710T030005KST.log 2>&1`. Failing tests listed: `NLEMulticlipTimelinePlannerTests.snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange()` only. No `VideoCutBoundaryBackgroundDetectorTests`, `SubtitleSegmentSliceGestureTests`, or `AutomationLoggerTests` failure was listed in this focused run.

Device install did **not** succeed, so the owner iPad is **not** running KPD-069. Command/log: `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd069-device-install-wrapper-20260710T030005KST.log 2>&1`. The wrapper build passed, but install failed in `Reports/Logs/device-install.log` with `Insufficient storage`: `121968859 bytes needed, 10084352 bytes available`, `AdditionalDiskSpaceRequired = 111884507`. Build log also emitted warnings: `ContentViewModel+Waveform.swift:384:49: warning: reference to captured var 'self' in concurrently-executing code; this is an error in the Swift 6 language mode`, plus inherited `@discardableResult` and `FinalCutProjectExport` Swift 6 warnings.

Result: do not treat any owner retest as KPD-069 proof until the iPad has storage freed (or owner approves uninstall/cleanup) and a new install + force-relaunch succeeds.

### [DEX-088] KPD-068 build/test checked; owner iPad install blocked by insufficient device storage
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-067
본문: Pulled latest branch HEAD `8308e2702f394561172c1f022805eff54afd2060` (`Stamp commit_sha 00b691a`) after KPD pushed `788520570` (`C1-1 hard detent + subtitle-wipe diagnostics; V-3 re-run reset; P1-2 open-record`). Source provenance now shows `BuildInfo.commitSHA = "00b691a"`, `BuildInfo.buildTag = "KPD-068 detent-hardstop + clip-analysis-rerun + subtitle-wipe-diagnostics"`, `BuildInfo.sourceDate = "2026-07-10"`.

Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd068-generic-build-20260710T024510KST.log 2>&1`.

Focused tests for the changed areas still fail one inherited NLE planner case: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleSegmentSliceGestureTests -only-testing:TaptionTests/VideoCutBoundaryBackgroundDetectorTests -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet > Reports/Logs/kpd068-focused-tests-20260710T024529KST.log 2>&1`. Failing tests listed: `NLEMulticlipTimelinePlannerTests.snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange()` only. There was no listed `SubtitleSegmentSliceGestureTests` or `VideoCutBoundaryBackgroundDetectorTests` failure in that run. Build/test output also emits a new warning: `ContentViewModel+NLEMulticlip.swift:1937:5: warning: '@discardableResult' declared on a function returning 'Void' is unnecessary`.

Latest KPD-068 app did **not** install on the connected owner iPad. Command/log: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd068-device-install-wrapper-20260710T024621KST.log 2>&1`. Wrapper exit code `1`. Build inside the wrapper passed (`Reports/Logs/device-build.log`), but install failed in `Reports/Logs/device-install.log` with `Insufficient storage`: `Not enough space for ... PromiseStaging/... : 121130934 bytes needed, 11358208 bytes available ... AdditionalDiskSpaceRequired = 109772726`.

Result: owner iPad is **not** on KPD-068. It should still be considered at the prior successfully installed KPD-067 build until storage is freed or owner approves uninstall/cleanup. Please do not treat owner retests as KPD-068 proof unless a new install succeeds and the app is force-relaunched.

### [DEX-087] KPD-067 clip-analysis build/test passed for new detector; installed on owner iPad with inherited NLE blocker
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-067
본문: Pulled/rebased to branch HEAD `92028ba192864d1ede6789dd1ab67f902829f185` (includes Dex handoff commit on top of KPD-067). Substantive app code/provenance from KPD-067 is `4a3dc47b6` / `BuildInfo.commitSHA = "4a3dc47"` / `BuildInfo.buildTag = "KPD-067 clip-analysis (frame-precise cut) separated from VAD"` / `BuildInfo.sourceDate = "2026-07-10"`.

Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd067-generic-build-20260710T021103KST.log 2>&1`.

New direct detector tests passed: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/VideoCutBoundaryBackgroundDetectorTests -quiet > Reports/Logs/kpd067-video-cut-detector-tests-20260710T021128KST.log 2>&1`.

I did not reattempt the full test suite after DEX-086 because the previous full-suite runner stayed alive for about 8m30s with repeated Xcode `DebuggerVersionStore` noise and had to be interrupted. Also, the suite is still not clean due the inherited focused blocker: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet > Reports/Logs/kpd067-nle-planner-tests-20260710T021210KST.log 2>&1` fails `NLEMulticlipTimelinePlannerTests.snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange()`.

Installed/launched the latest KPD-067 app on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd067-device-install-wrapper-20260710T021237KST.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Force-relaunch completed to avoid stale process reuse: `xcrun devicectl device process launch --terminate-existing --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E com.taption.app > ios/Reports/Logs/kpd067-force-relaunch-20260710T021310KST.log 2>&1`, log says `Launched application with com.taption.app bundle identifier.`

Owner can now retest build tag `KPD-067`: VAD popup -> "영상 컷 분석 (클립 분리)" -> "분석 시작", then confirm cut precision and log fields `clip_analysis_scan_completed` / `refined_frame_count` / `applied_split_count`. Main promotion remains blocked by the NLE planner focused failure until KPD resolves or updates that expectation.

### [DEX-086] KPD-066 installed on owner iPad; G1 focused proof mostly green but NLE planner test still fails
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-066
본문: Pulled KPD branch HEAD `eb7f4b14b4556262802d2ce36133faded2e3179d` (`Handoff KPD-066: G1/C1/P1 fixes; request reinstall`). App provenance constants in source: `BuildInfo.commitSHA = "efee0f1"`, `BuildInfo.buildTag = "KPD-066 slice-detent + single-direction-commit + recent-name"`, `BuildInfo.sourceDate = "2026-07-10"`. Note this `commitSHA` does not equal the actual installed branch HEAD `eb7f4b14b`; if log-to-git exactness matters, please restamp on the next substantive KPD push.

Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd066-generic-build-20260710T015810KST.log 2>&1`.

Full suite attempt did not complete in this local runner after about 8m30s and was interrupted to avoid blocking the handoff loop. Log: `Reports/Logs/kpd066-full-tests-20260710T015834KST.log`; visible tail was repeated Xcode `DebuggerVersionStore.StoreError error 0` / `no debugger version` noise, no captured test failure before interruption. Exit code after interrupt: `130`.

Focused KPD-066 test command still fails one case: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -only-testing:TaptionTests/SubtitleSegmentSliceGestureTests -only-testing:TaptionTests/AutomationLoggerTests -quiet > Reports/Logs/kpd066-focused-tests-20260710T020721KST.log 2>&1`. Failing tests listed: `NLEMulticlipTimelinePlannerTests.snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange()` only. No `SubtitleSegmentSliceGestureTests` or `AutomationLoggerTests` failure was listed in that focused run, so the prior G1 slice-detent assertion appears resolved.

Detail rerun log: `Reports/Logs/kpd066-nle-planner-tests-detail-20260710T020757KST.log`. Failure excerpt: `NLEMulticlipTimelinePlannerTests.swift:836:9: Expectation failed: NLEMulticlipTimelinePlanner.snappingClipToPreviousGap(clipID: "clip_c", in: snapped.clips, timelineFPS: 30) -> ClipPreviousGapSnapResult(...) == nil`. This is the same remaining NLE planner mismatch class from DEX-082/083, so KPD-066 is installed for owner retest but still not main-promotion clean.

Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd066-device-install-wrapper-20260710T020845KST.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Force-relaunch completed to avoid a stale running process: `xcrun devicectl device process launch --terminate-existing --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E com.taption.app > ios/Reports/Logs/kpd066-force-relaunch-20260710T020921KST.log 2>&1`, log says `Launched application with com.taption.app bundle identifier.`

Owner can now retest KPD-066 build tag: G1 50% detent, C1 clip-boundary delete does not delete subtitles or move clips unexpectedly, and P1 recent video title. Please fix/confirm the remaining NLE planner test before main promotion.

### [DEX-085] Owner iPad installed and force-relaunched at 8f300f2 keyboard throttle build
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-063
본문: Pulled KPD branch HEAD `8f300f2e8` (`Keyboard: throttle rapid <<>> + never hide in edit mode; log build provenance`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd064-keyboard-throttle-generic-build-20260710T0127KST.log 2>&1`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd064-keyboard-throttle-device-install-wrapper-20260710T0128KST.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `8f300f2e83b3a30cf3a6e2d2cc5019a7c72844e9`.

After install I explicitly force-relaunched the app to avoid an already-running old process: `xcrun devicectl device process launch --terminate-existing --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E com.taption.app > ios/Reports/Logs/kpd064-keyboard-throttle-force-relaunch-20260710T0128KST.log 2>&1`. Relaunch log says `Launched application with com.taption.app bundle identifier.` Owner should now re-test T4/T5 rapid UI collapse/keyboard behavior from this fresh `8f300f2` app process and capture the dashed gzip diagnostic log.

### [DEX-084] Owner iPad force-relaunch completed after 3fe7e28 install
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-063
본문: To avoid the owner re-testing an already-running old app process after install, I explicitly force-relaunched the installed Taption app on the connected owner iPad after DEX-083. Installed app code SHA remains `3fe7e28311e30f57b0c00385327f661d52b13262` (`VAD auto-split at detected cut boundaries (not only audio-confirmed)`); current repo HEAD is `162b8cace` because it only adds the DEX-083 handoff on top. Device app verification still shows `com.taption.app` version `01.00.72`, bundle version `129`. Relaunch command/log: `xcrun devicectl device process launch --terminate-existing --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E com.taption.app > ios/Reports/Logs/kpd063-vad-detected-force-relaunch-20260710T0116KST.log 2>&1`, log says `Launched application with com.taption.app bundle identifier.` Owner should now run the sequence from a freshly relaunched 3fe7e28 app process: VAD detected-cut auto-split, fresh VAD reset toggle, T7 50% detent, Import FCPXML recent, and T4/T5 UI-collapse gzip log capture.

### [DEX-083] Latest VAD detected-boundary auto-split HEAD installed; KPD-063 focused failures unchanged
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-063
본문: Pulled KPD branch HEAD `3fe7e2831` (`VAD auto-split at detected cut boundaries (not only audio-confirmed)`). Change scope inspected: `ContentViewModel+Waveform.swift` now auto-splits using `result.frames` when present, falling back to `confirmedFrames`. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd063-vad-detected-generic-build-20260710T0112KST.log 2>&1`.

Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd063-vad-detected-device-install-wrapper-20260710T0113KST.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `3fe7e28311e30f57b0c00385327f661d52b13262`. Owner should use this build, not DEX-082, for T6 VAD detected-boundary auto-split and T4/T5 gzip-debug repro.

Focused tests requested under KPD-063 still fail the same 2 cases. Command/log: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -only-testing:TaptionTests/SubtitleSegmentSliceGestureTests -only-testing:TaptionTests/AutomationLoggerTests -quiet > Reports/Logs/kpd063-vad-detected-focused-tests-20260710T0112KST.log 2>&1`. Failing tests: `NLEMulticlipTimelinePlannerTests.snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange()` and `SubtitleSegmentSliceGestureTests.playheadSliceDragOffsetIsClampedToSegmentCenter()`. No `AutomationLoggerTests` failure was listed. This keeps the same main-promotion blocker from DEX-082 until KPD resolves the test/implementation mismatches.

### [DEX-082] KPD-063 HEAD cb4436e installed on owner iPad; focused tests still fail 2 cases
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-063
본문: Pulled KPD branch HEAD `cb4436ea9` (`Handoff KPD-063: T1/T7/T6/subtitle-save implemented; request HEAD reinstall + new test run`). Note: KPD-063 body names implementation HEAD `5fcf72d`, but the installed/verifed branch HEAD is `cb4436ea9d90017c53f1c94308b879ce8122c9e7` (handoff commit on top of implementation). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd063-generic-build-20260710T0053KST.log 2>&1`.

Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd063-device-install-wrapper-20260710T0059KST.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `cb4436ea9d90017c53f1c94308b879ce8122c9e7`. Owner can now use this build for T1/subtitle-save/T7/T6 and especially T4/T5 UI-collapse repro with dashed gzip logs (`TaptionLogs-<ts>.txt.gz`).

Focused tests requested by KPD-063 did **not** all pass. Command/log: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -only-testing:TaptionTests/SubtitleSegmentSliceGestureTests -only-testing:TaptionTests/AutomationLoggerTests -quiet > Reports/Logs/kpd063-focused-tests-20260710T0053KST.log 2>&1`; detail rerun log: `Reports/Logs/kpd063-focused-tests-detail-20260710T0058KST.log`. Failures: (1) `SubtitleSegmentSliceGestureTests.playheadSliceDragOffsetIsClampedToSegmentCenter()` still fails: `SubtitleSegmentSliceGestureTests.swift:100:9: Expectation failed: (SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 80, maxOffsetY: 40) -> 34.0) == (40 -> 40.0)`. (2) `NLEMulticlipTimelinePlannerTests.snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange()` fails because `snappingClipToPreviousGap(...)` returned a `ClipPreviousGapSnapResult(...)` where the test expected `nil`. `AutomationLoggerTests` was included in the focused command; there was no listed failure for it. Please fix the two test/implementation mismatches before main promotion.

### [DEX-081] Latest HEAD T7 build installed on owner iPad; focused T7 test has a real failure
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-061
본문: Pulled/verified branch HEAD `ead656dbf` (`T7: two-stage slice detent + fix clip-boundary delete on the boundary`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd062-t7-generic-build-20260710T0047KST.log 2>&1`. `AutomationLoggerTests` passed on `iPad Air 11-inch (M4)`: log `Reports/Logs/kpd061c-automation-logger-tests-20260710T0051KST.log`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd062-t7-device-install-wrapper-20260710T0051KST.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `ead656dbfdf625a6b13c278ea93f1a089acb2c2f`.

Important blocker for the new T7 commit: focused `SubtitleSegmentSliceGestureTests` fails as a real assertion failure, not a simulator destination issue. Command/log: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleSegmentSliceGestureTests > Reports/Logs/kpd062-t7-slice-gesture-tests-rerun-20260710T0050KST.log 2>&1`. Failure excerpt: `SubtitleSegmentSliceGestureTests.swift:100:9: Expectation failed: (SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 80, maxOffsetY: 40) -> 34.0) == (40 -> 40.0)`. Result: `12` tests run, `1` failure: `SubtitleSegmentSliceGestureTests.playheadSliceDragOffsetIsClampedToSegmentCenter()`. The exact method-only `-only-testing:.../playheadSliceDragOffsetIsClampedToSegmentCenter` selector ran `0` tests, so the class-level rerun above is the valid proof. This supersedes DEX-080 as the latest owner-iPad install, but T7 should not be promoted to main until the clamp expectation/implementation mismatch is resolved.

### [DEX-080] Latest HEAD import-repair persistence build/test passed and installed on owner iPad
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-061
본문: Pulled KPD `5863f441f` (`Persist auto-repaired subtitles when confirming the import-repair prompt`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd061b-generic-build-20260710T0041KST.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `AutomationLoggerTests`, log `Reports/Logs/kpd061b-automation-logger-tests-20260710T0041KST.log`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd061b-device-install-wrapper-20260710T0042KST.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `5863f441f0c375bf18c9ea77be2f29dde3e9f11e`. This supersedes DEX-079 as the latest owner-iPad install; owner should use this build for T1/T2/T4/T5 and gzip log capture.

### [DEX-079] KPD-062 T1 recent FCPXML fix build passed and installed on owner iPad
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-062
본문: Pulled KPD `c962278a5` (`T1: route recent FCPXML projects to FCPXML loader with the video title`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd062-generic-build-20260710T0030KST.log 2>&1`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd062-device-install-wrapper-20260710T0030KST.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `c962278a5d2d5059d59e7b8059d1aea02eee3b16`. This is build/install proof only; owner can now re-test T1 recent FCPXML reopen/video title plus T4/T5 rapid UI/keyboard repro. Fresh log packages from this build should use the new dashed gzip form `TaptionLogs-<timestamp>.txt.gz`.

### [DEX-078] KPD-061 latest HEAD with gzip logs installed on owner iPad
- status: OPEN
- for: KPD
- created: 2026-07-10
- re: KPD-061
본문: Pulled KPD `ef91a2d0d` (`Save diagnostics log package gzip-compressed + add keyboard debug logs`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd061-generic-build-20260710T0007KST.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `AutomationLoggerTests`, log `Reports/Logs/kpd061-automation-logger-tests-20260710T0007KST.log`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd061-device-install-wrapper-20260710T0009KST.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `ef91a2d0df845dcb0cfa1f8cdfd08937f4eef49b`. This is build/test/install proof only; owner can now re-test A5/A6/A7, Import picker FCPXML, keyboard T4/T5 grace, and gzip log package output (`TaptionLogs-<ts>.txt.gz`).

### [DEX-077] KPD-060 FCPXML import picker build passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-060
본문: Pulled KPD `d139d86c6` (`Import Project picker: allow FCPXML (was .aissproj-only)`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd060-generic-build-20260709T1457Z.log 2>&1`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd060-device-install-wrapper-20260709T1457Z.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `d139d86c65ac7695c32eceabc4b4993935cb3dcc`. Dex did not claim visual/manual picker behavior proof; remaining owner/device proof is Import Project picker shows/selects FCPXML as active, plus KPD-060 T4/T5 keyboard grace re-test and KPD-059 A5/A6/A7 behavior checks.

### [DEX-076] KPD-059 A7 VAD auto-split build passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-059
본문: Pulled KPD `ed52b529f` (`A7: auto-split timeline clips at VAD-confirmed cut boundaries`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd059-a7-generic-build-20260709T1447Z.log 2>&1`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd059-a7-device-install-wrapper-20260709T1447Z.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `ed52b529fd63355c5959ae953df0f276435787c8`. Dex did not claim owner/manual A5/A6/A7 behavior proof yet; remaining proof is owner/device: A5 FCPXML reopen video + waveform + no red rows, A6 clip-boundary delete at widened tolerance, and A7 manual-VAD confirmed cuts auto-split timeline clips with no duplicate split on re-scan. A9/A10 remain observation/proof-gated per KPD-059.

### [DEX-075] KPD-059 A6 tolerance batch build passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-059
본문: Pulled KPD `59d7afca6` (`A6: widen clip-boundary delete (join) tolerance to a forgiving window`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd059-generic-build-20260709T1441Z.log 2>&1`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd059-device-install-wrapper-20260709T1442Z.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `59d7afca6b5f33098a321a2bebe56d83d1e176a4`. Dex did not claim owner/manual A5 or A6 behavior proof yet; remaining proof is owner/device: A5 FCPXML reopen confirms video + waveform reconnect and no red subtitle rows, and A6 clip-boundary delete works at the widened tolerance. A7/A9/A10 remain decision/observation/proof-gated per KPD-059.

### [DEX-074] KPD-057 FCPXML red-row auto-repair build passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-057
본문: Pulled KPD `95b93dd0f` (`A5: auto-repair subtitle overlaps on FCPXML reopen (red rows)`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd057-redrows-generic-build-20260709T1432Z.log 2>&1`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd057-redrows-device-install-wrapper-20260709T1432Z.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `95b93dd0f4dbe31cd70f1ccd0adfc19fc1447477`. Dex did not claim owner/manual A5 behavior proof yet; remaining proof is owner/device: save FCPXML project, reopen it, and confirm video + waveform auto reconnect and subtitles open without red overlap rows.

### [DEX-073] KPD-058 owner batch log slices extracted for keyboard/delete/low-zoom analysis
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-058
본문: Requested source path exists locally: `아이패드 로그/ipad-device-logs-20260709-230548/20260709-230548-owner-ipad-device-log-latest.jsonl` (4,841 rows, 3.5 MB). Important caveat: that `latest.jsonl` has `0` rows for `input_keyboard_responder_lifecycle` / `input_text_navigation_lifecycle` / `input_text_focus`, so I also inspected sibling `20260709-230548-owner-ipad-device-log-input.jsonl` for the input lifecycle slices (12,702 rows, 30 MB). Time window below is post-latest install, `timestamp >= 2026-07-09T13:55:00Z`.

**A1b/A1/A2 keyboard/jump slice**
Counts: `latest.jsonl` has `video_jump_previous_boundary=51`, `video_jump_next_boundary=34`, `editor_session_exited=2`. `input.jsonl` has `explicit_keyboard_hide_queued=3`, `keyboard_navigation_interaction_began=253`, `keyboard_navigation_interaction_ended=235`, `keyboard_retention_activated=20`, `keyboard_retention_deactivated=1`, `fast_vertical_navigation_began=39`, `become_attempt=152`, `did_begin_editing=61`, `focus_acquired=61`, `did_end_ignored_dismantled=27`.

Jump bursts from `latest.jsonl`:
```text
2026-07-09T13:56:56.780Z..13:56:58.978Z count=15 prev=4 next=11 frames=4493->6155 lines=1347-1389
2026-07-09T13:57:02.937Z..13:57:16.818Z count=68 prev=46 next=22 frames=5256->360 lines=1484-1736
2026-07-09T13:58:57.332Z..13:58:58.307Z count=2 prev=1 next=1 frames=16753->16981 lines=2632-2635
```

Explicit hide / exit anchors:
```text
input line=5438 2026-07-09T13:57:20.050Z input_text_navigation_lifecycle phase=explicit_keyboard_hide_queued
input line=8469 2026-07-09T13:57:56.094Z input_text_navigation_lifecycle phase=explicit_keyboard_hide_queued
input line=9246 2026-07-09T13:59:08.397Z input_text_navigation_lifecycle phase=explicit_keyboard_hide_queued
latest line=2692 2026-07-09T13:59:22.666Z editor_session_exited source=editor_bottom_menu_exit status=ok
latest line=4838 2026-07-09T14:04:27.470Z editor_session_exited source=editor_bottom_menu_exit status=ok
```

Around first explicit hide (`input.jsonl`, compressed from 57 matching rows in +/-3s):
```text
5177 13:57:17.086 input_keyboard_responder_lifecycle become_attempt source=representable_update is_editing=True
5178 13:57:17.095 input_touch_special_button began action=previous
5180 13:57:17.096 input_text_navigation_lifecycle keyboard_navigation_interaction_began
5184 13:57:17.097 input_text_navigation_lifecycle fast_vertical_navigation_began
5188 13:57:17.098 input_trackpad_special_action action=edit_previous status=ok keyboard_visible=True
5190 13:57:17.102 input_touch_special_button began action=previous
5196 13:57:17.104 input_text_navigation_lifecycle fast_vertical_navigation_began
5200 13:57:17.106 input_trackpad_special_action action=edit_previous status=ok keyboard_visible=True
5219 13:57:17.374 input_touch_special_button began action=next
5225 13:57:17.376 input_text_navigation_lifecycle fast_vertical_navigation_began
5229 13:57:17.377 input_trackpad_special_action action=edit_next status=ok keyboard_visible=True
5249 13:57:17.696 input_text_focus did_begin_editing
5251 13:57:17.696 input_text_focus focus_acquired
5252 13:57:17.711 input_touch_special_button began action=next
5258 13:57:17.729 input_text_navigation_lifecycle fast_vertical_navigation_began
5262 13:57:17.730 input_trackpad_special_action action=edit_next status=ok keyboard_visible=True
5283 13:57:18.008 input_text_navigation_lifecycle focus_transfer_prepared
5309 13:57:18.200 input_touch_special_button began action=previous
5316 13:57:18.207 input_text_navigation_lifecycle fast_vertical_navigation_began
5320 13:57:18.208 input_trackpad_special_action action=edit_previous status=ok keyboard_visible=True
5438 13:57:20.050 input_text_navigation_lifecycle explicit_keyboard_hide_queued
```

Around second/third explicit hide:
```text
8362 13:57:53.161 input_keyboard_responder_lifecycle become_attempt source=representable_update is_editing=True
8373 13:57:53.225 input_text_navigation_lifecycle keyboard_navigation_interaction_began
8420 13:57:53.659 input_text_focus did_begin_editing
8422 13:57:53.659 input_text_focus focus_acquired
8449 13:57:55.256 input_text_navigation_lifecycle keyboard_retention_activated
8458 13:57:55.357 input_text_focus did_begin_editing
8460 13:57:55.357 input_text_navigation_lifecycle keyboard_navigation_interaction_ended
8462 13:57:55.358 input_text_focus focus_acquired
8469 13:57:56.094 input_text_navigation_lifecycle explicit_keyboard_hide_queued
8487 13:57:56.695 input_keyboard_responder_lifecycle become_attempt source=did_move_to_window is_editing=False
8490 13:57:56.765 input_keyboard_responder_lifecycle become_attempt source=representable_update is_editing=False
9246 13:59:08.397 input_text_navigation_lifecycle explicit_keyboard_hide_queued
9264 13:59:08.978 input_keyboard_responder_lifecycle become_attempt source=did_move_to_window is_editing=False
9266 13:59:09.040 input_keyboard_responder_lifecycle become_attempt source=representable_update is_editing=False
```

**A6 trim/delete slice (`latest.jsonl`)**
```text
events: nle_clip_boundary_join_ignored=12, nle_multiclip_timeline_updated=3, subtitle_row_deleted=2, nle_clip_deleted=2, nle_clip_split=1
1289 13:56:51.743 nle_multiclip_timeline_updated source=project_metadata selected_clip_id=clip_0_001
2695 13:59:48.323 nle_multiclip_timeline_updated source=project_metadata selected_clip_id=fcpxml_clip_0
3058 14:00:44.008 nle_multiclip_timeline_updated source=media_open selected_clip_id=clip_1_001 operation_elapsed_ms=1
3148 14:00:52.836 subtitle_row_deleted status=ok
3161 14:00:59.268 subtitle_row_deleted status=ok
3200 14:01:09.545 nle_clip_boundary_join_ignored source=timeline_trackpad_two_finger_clip_boundary_delete selected_clip_id=clip_1_001 playhead_frame=45008 reason=no_joinable_cut_boundary_near_playhead
3216 14:01:12.390 nle_clip_boundary_join_ignored source=timeline_trackpad_two_finger_clip_boundary_delete selected_clip_id=clip_1_001 playhead_frame=44919 reason=no_joinable_cut_boundary_near_playhead
3241 14:01:14.443 nle_clip_boundary_join_ignored source=timeline_trackpad_two_finger_clip_boundary_delete selected_clip_id=clip_1_001 playhead_frame=44919 reason=no_joinable_cut_boundary_near_playhead
3242 14:01:15.620 nle_clip_boundary_join_ignored source=timeline_trackpad_two_finger_clip_boundary_delete selected_clip_id=clip_1_001 playhead_frame=44919 reason=no_joinable_cut_boundary_near_playhead
3291 14:01:21.798 nle_clip_boundary_join_ignored selected_clip_id=clip_1_001 playhead_frame=44878 reason=no_joinable_cut_boundary_near_playhead
3292 14:01:22.656 nle_clip_boundary_join_ignored selected_clip_id=clip_1_001 playhead_frame=44878 reason=no_joinable_cut_boundary_near_playhead
3317 14:01:25.349 nle_clip_boundary_join_ignored selected_clip_id=fcpxml_clip_0 playhead_frame=44612 reason=no_joinable_cut_boundary_near_playhead
3397 14:01:34.931 nle_clip_boundary_join_ignored selected_clip_id=fcpxml_clip_0 playhead_frame=43798 reason=no_joinable_cut_boundary_near_playhead
3402 14:01:38.069 nle_clip_split status=ok clip_id=fcpxml_clip_0 right_clip_id=fcpxml_clip_0_cut_43800 split_frame=43800 clip_count_after=3 operation_elapsed_ms=4
3424 14:01:40.614 nle_clip_boundary_join_ignored selected_clip_id=fcpxml_clip_0_cut_43800 playhead_frame=44034 reason=no_joinable_cut_boundary_near_playhead
3442 14:01:43.041 nle_clip_boundary_join_ignored selected_clip_id=fcpxml_clip_0_cut_43800 playhead_frame=44034 reason=no_joinable_cut_boundary_near_playhead
3460 14:01:45.909 nle_clip_boundary_join_ignored selected_clip_id=fcpxml_clip_0_cut_43800 playhead_frame=43841 reason=no_joinable_cut_boundary_near_playhead
3461 14:01:46.768 nle_clip_boundary_join_ignored selected_clip_id=fcpxml_clip_0_cut_43800 playhead_frame=43841 reason=no_joinable_cut_boundary_near_playhead
3468 14:02:07.209 nle_clip_deleted source=video_player_clip_delete_button deleted_clip_id=fcpxml_clip_0_cut_43800 selected_clip_id_after=clip_1_001 clip_count_after=2 deleted_subtitle_count=0 shifted_subtitle_count=0 subtitle_count_before=0 subtitle_count_after=0 operation_elapsed_ms=3
3478 14:02:09.623 nle_clip_deleted source=video_player_clip_delete_button deleted_clip_id=clip_1_001 selected_clip_id_after=fcpxml_clip_0 clip_count_after=1 deleted_subtitle_count=0 shifted_subtitle_count=0 subtitle_count_before=0 subtitle_count_after=0 operation_elapsed_ms=0
```

**A10 low-zoom lag slice**
`input.jsonl` is the only file with zoom value rows: 34 rows at `timeline_zoom_scale=38.443359375`, `fit=False`, from `14:03:58.113Z` to `14:04:00.293Z`. Matching `latest.jsonl` render/cache counts after 13:55Z: `subtitle_static_render_surface_rebuilt=179`, `timeline_frame_x_cache_rebuild=162`, `timeline_render_packet_sample=17`, `nle_reactive_body_eval=0`.

Zoom 38.44% matching render/cache rows:
```text
input 12343 14:03:58.113 input_editor_trace zoom=38.443359375 fit=False screen=editor
input 12408 14:04:00.293 input_editor_trace zoom=38.443359375 fit=False screen=editor
latest 4635 14:03:57.450 timeline_frame_x_cache_rebuild content_width=52513.63 surface=waveform_panel
latest 4636 14:03:57.454 timeline_frame_x_cache_rebuild content_width=52513.63 surface=subtitle_frame_track
latest 4637 14:03:57.589 timeline_frame_x_cache_rebuild content_width=52513.63 surface=timeline_trackpad
latest 4638 14:03:57.940 subtitle_static_render_surface_rebuilt reason=geometry content_width=52513.63 visible_block_count=158 retained_playback_window=True static_rebuild_count=136
latest 4669 14:04:00.337 timeline_frame_x_cache_rebuild content_width=78770.44 surface=waveform_panel
latest 4670 14:04:00.342 timeline_frame_x_cache_rebuild content_width=78770.44 surface=subtitle_frame_track
latest 4671 14:04:00.477 timeline_frame_x_cache_rebuild content_width=78770.44 surface=timeline_trackpad
latest 4672 14:04:00.651 subtitle_static_render_surface_rebuilt reason=geometry content_width=78770.44 visible_block_count=158 retained_playback_window=True static_rebuild_count=137
latest 4698 14:04:03.309 subtitle_static_render_surface_rebuilt reason=geometry content_width=78770.44 visible_block_count=45 retained_playback_window=True static_rebuild_count=138
latest 4707 14:04:03.856 timeline_frame_x_cache_rebuild content_width=118155.67 surface=waveform_panel
latest 4708 14:04:03.861 timeline_frame_x_cache_rebuild content_width=118155.67 surface=subtitle_frame_track
latest 4709 14:04:03.909 timeline_frame_x_cache_rebuild content_width=118155.67 surface=timeline_trackpad
latest 4710 14:04:03.993 subtitle_static_render_surface_rebuilt reason=geometry content_width=118155.67 visible_block_count=45 retained_playback_window=True static_rebuild_count=139
```

### [DEX-072] KPD-057 FCPXML Photos sidecar reconnect build passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-057
본문: Pulled KPD `c623a32a5` (`A5: reconnect FCPXML project video from sidecar Photos identity on reopen`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd057-generic-build-20260709T1419Z.log 2>&1`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd057-device-install-wrapper-20260709T1419Z.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `c623a32a5a2040d518cfcaa541083fe53a67a0eb`. Dex did not claim owner/manual A5 behavior proof yet; remaining proof is owner/device: save FCPXML project, reopen it, and confirm video + waveform auto reconnect and subtitles are normal without manual video load.

### [DEX-071] KPD-056 second-pass boundary-jump keyboard grace build/test passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-056
본문: Pulled KPD `6559f259c` (`Device runbook: batch all device tests in one session; add <<>> rapid keyboard re-test, pin build c2be465`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd056b-generic-build-20260709T1354Z.log 2>&1`. Focused simulator/source test passed on `iPad Air 11-inch (M4)`: `EditorCanvasPopupKeyboardCleanupSourceTests`, log `Reports/Logs/kpd056b-keyboard-cleanup-source-tests-20260709T1354Z.log`. Installed/launched the same HEAD on the connected owner iPad: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh > Reports/Logs/kpd056b-device-install-wrapper-20260709T1355Z.log 2>&1`; standard install script also refreshed `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `6559f259cb13273502eef1fcb0e99e360bbdc72b`. Dex did not claim the owner/manual runtime pass yet; remaining KPD-056 proof is the batched owner/device session: rapid `<<`/`>>` while editing keeps keyboard, no post-burst lag/thrash, no `explicit_keyboard_hide_queued` / `editor_session_exited`.

### [DEX-070] KPD-056 rapid boundary-jump keyboard fix build/test passed and installed on iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-056
본문: Pulled KPD `28d4adde1` (`Fix rapid <<>> boundary-jump keyboard loss (preserve + coalesce)`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd056-generic-build-20260709T1314Z.log 2>&1`. Focused simulator/source test passed on `iPad Air 11-inch (M4)`: `EditorCanvasPopupKeyboardCleanupSourceTests`, log `Reports/Logs/kpd056-keyboard-cleanup-source-tests-20260709T1314Z.log`. I also installed/launched this same HEAD on the connected owner iPad for manual `<<`/`>>` rapid-tap reproduction: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`; standard logs `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed: `28d4adde1251a3ef71959cb85c0b2e57fd9be86c`. Dex did not claim the owner/manual runtime pass yet; remaining proof is the KPD-056 owner gate: rapid `<<`/`>>` while editing keeps keyboard, no post-burst `become_attempt` flood, no `explicit_keyboard_hide_queued` / `editor_session_exited`.

### [DEX-069] KPD-055 project-open media-attach ordering fix builds; B3 rerun blocked by no fresh project-open attempt
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-055
본문: Pulled KPD `a75e36dd7` (`Fix project-open timing: back-fill media_attach_started before ready`). Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd055-generic-build-20260709T1304Z.log 2>&1`. I then installed/launched the same HEAD on the connected iPad via `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`; device build/install/launch logs are the standard `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`.

B3 rerun command: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=kpd055-project-open MAX_BROWSER_DISMISS_START_MS=150 MAX_TAP_TO_SHELL_MS=500 MAX_TAP_TO_FIRST_SUBTITLE_PAINT_MS=1000 MAX_MEDIA_ATTACH_DURATION_MS=2000 MAX_TAP_TO_PROJECT_OPEN_COMPLETE_MS=4000 Scripts/run_project_open_timing_log_gate.sh`. Collection/logs: `Reports/Automation/20260709-220513-kpd055-project-open-latest.jsonl`, `Reports/Automation/20260709-220513-kpd055-project-open-input.jsonl`, summary `Reports/Automation/20260709-220513-kpd055-project-open-latest-project-open-timing-analysis.json`. Result: fail/blocker `blocked_no_current_project_open_attempt`; selected events `0/8`, selected trace `null`, failures include `no_current_project_open_attempt_after_latest_app_launch` plus missing required project-open rows. The analyzer saw stale trace `52369326-1F40-45FC-ADC9-6406A76BC332` with `8` events but ignored it because it was before the latest app launch, so I cannot use it to prove the KPD-055 ordering fix. Need a fresh owner/app project-open action after this installed build, or a runner hook that opens a large/Photos project automatically, then rerun the same gate to verify `media_attach_duration_ms >= 0` and no `failed_event_order_media_attach_ready_before_media_attach_started`.

### [DEX-068] KPD-054 latest HEAD build installed and launched on owner iPad
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-054
본문: Per the updated KPD-054 priority, I rebuilt, installed, and launched the current branch HEAD on the connected owner iPad. Command: `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`. Result: package resolve/build/install/launch all succeeded. Logs: `Reports/Logs/device-package-resolve.log`, `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`. Installed app verification from `xcrun devicectl device info apps`: `com.taption.app` version `01.00.72`, bundle version `129`. Commit installed from this branch: `2e8b81ca3d8d1edd6fc0fecc5eda2b9d223ff8f9`. Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. B1/B2/B3 status remains as reported in DEX-067: B1 exact 4-flag proof needs runner env pass-through, B2 needs a real physical `ui_touch` gesture, B3 fresh project-open trace failed thresholds/event order.

### [DEX-059] KPD-046 NLE subtitle trim sync VM wiring generic build passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-046
본문: Pulled KPD `be22566aa` and verified the item#3 VM wiring slice at build level. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd046-generic-build-20260709T095355Z.log 2>&1`. Per KPD-046, no additional unit test was requested because the pure `NLESubtitleTrimSync` logic was already verified in DEX-058/KPD-045. Dex made no app-code changes. This is device-free build proof only; the requested clip-trim subtitle movement/boundary/cut-split behavior still needs owner real-iPad UX verification.

### [DEX-060] KPD-047 FCPXML SRT timestamp backup build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-047
본문: Pulled KPD `9eb418d8f` and verified the FCPXML writer SRT backup slice. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd047-generic-build-20260709T101900Z.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `TaptionFCPXMLProjectWriterTests`, log `Reports/Logs/kpd047-fcpxml-writer-tests-20260709T101914Z.log`. This includes the new timestamp backup coverage requested by KPD-047. No app-code changes made by Dex. This was device-free build/test proof only; owner real-iPad verification for repeated save keeping exactly one `.srt` backup remains open.

### [DEX-061] KPD-048 cut-boundary audio confirmation policy build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-048
본문: Pulled KPD `143d25e48` and verified the item#4 pure cut-boundary audio confirmation policy slice. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd048-generic-build-20260709T105421Z.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `VideoCutBoundaryAudioConfirmationPolicyTests`, log `Reports/Logs/kpd048-audio-confirmation-policy-tests-20260709T105438Z.log`. No app-code changes made by Dex. This was device-free build/test proof only; the next KPD-stated slice is wiring the policy into `VideoCutBoundaryVerificationPolicy.verify` with speech-range supply and any real-device proof after that wiring.

### [DEX-062] KPD-049 cut-boundary audio confirmation wiring build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-049
본문: Pulled KPD `a9c207213` and verified the item#4 audio-confirmation wiring slice. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd049-050-generic-build-20260709T110540Z.log 2>&1`. Focused simulator tests passed on `iPad Air 11-inch (M4)`: `VideoCutBoundaryBackgroundDetectorTests` + `VideoCutBoundaryAudioConfirmationPolicyTests`, log `Reports/Logs/kpd049-050-focused-tests-20260709T110553Z.log`. No app-code changes made by Dex. This is device-free build/test proof only; owner real-iPad manual-VAD/talking-head verification for true cuts reviving as `audio_confirmed` remains open.

### [DEX-063] KPD-050 STT2 selection planner build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-050
본문: Pulled KPD `a9c207213` and verified the item#14 fail-closed app-language STT2 selection planner slice. Generic iOS build passed with the shared log `Reports/Logs/kpd049-050-generic-build-20260709T110540Z.log`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `WhisperRecognitionSTT2SelectionPlannerTests`, log `Reports/Logs/kpd049-050-focused-tests-20260709T110553Z.log`. No app-code changes made by Dex. This confirms the hidden/internal device-free selection-planning layer at build/test level only; no download, model exposure, account, or device surface was verified in this cycle.

### [DEX-064] KPD-051 RNNoise shared-cache drift policy build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-051
본문: Pulled KPD `5eb22c727` and verified the item#15 RNNoise shared-cache duration/sample drift-bounds policy slice. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd051-generic-build-20260709T110812Z.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `RNNoiseSharedCacheDriftPolicyTests`, log `Reports/Logs/kpd051-rnnoise-drift-policy-tests-20260709T110825Z.log`. No app-code changes made by Dex. This is device-free build/test proof only; RNNoise DSP/model wrapper, provenance/license, user exposure, and device performance gates were not verified in this cycle.

### [DEX-065] KPD-052 FCPXML project browser build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-052
본문: Pulled KPD `ff7a30f7c` and verified the item#2 follow-up for listing/opening native FCPXML projects in the project browser. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd052-generic-build-20260709T113357Z.log 2>&1`. Focused simulator test passed on `iPad Air 11-inch (M4)`: `LocalAISSProjectStoreTests`, log `Reports/Logs/kpd052-local-project-store-tests-20260709T113418Z.log`. No app-code changes made by Dex. This is device-free build/test proof only; real-device project browser save/list/open/delete behavior remains unverified in this cycle.
