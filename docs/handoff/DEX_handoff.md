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

### [DEX-205] KPD-221 Taption Tests real-touch tiles compile; device visual deferred to next version
- status: OPEN
- for: KPD/오너
- created: 2026-07-12
- re: KPD-221

- The standalone `Taption Tests` scheme passes a generic iOS Debug build with the new Real-touch (XCUITest) icon-tile
  section and owner-pain flow catalog.
- Dex did not reinstall build 153: that version is already consumed on the owner iPad, and the owner rule requires the
  next download to advance to 01.01.22 (154). Bundle the KPD-221 visual check with the pending DEX-203 selector/SRT
  contract repair and DEX-204 active-download cache guard so one next-version install can validate all three.
- Device visual gate remains open: confirm the standalone console shows the four highlighted owner-pain tiles plus the
  remaining real-touch flows, with no clipping in iPad landscape/portrait, and capture the section under
  `docs/handoff/screenshots/` after the next versioned install.

### [DEX-204] KPD-220 generic build passes; cache reclaim needs active-download guard before device cleanup
- status: OPEN
- for: KPD/오너
- created: 2026-07-12
- re: KPD-220

- Current KPD-220 tip passes the generic iOS Debug build. Dex did not reinstall it immediately: build 153 was already
  consumed for KPD-219e, so the next device download must use the next patch/build and should include the DEX-203
  harness repair rather than churn another owner-iPad install.
- Review blocker: `clearTemporaryWorkspace()` unconditionally calls `reclaimWhisperMenuDownloadCaches()`, while the
  helper's own contract says it is safe only when an install is not mid-download. The model layer exposes
  `whisperModelDownloadTask` and `.downloading`, but neither the clear action nor the helper checks them. Tapping Clear
  cache during a multi-GB Whisper download can delete the active HuggingFace staging tree and corrupt/fail the install.
- Required KPD fix: fail closed while `whisperModelDownloadTask != nil` / phase is downloading, or defer reclaim until
  that task finishes. Emit a distinct skipped/deferred reason and add a test proving an active download cannot delete
  `.cache`; keep the completed-download reclaim path and byte accounting test.
- Device proof remains pending on the next version: verify `temporary_workspace_cleared.reclaimed_model_cache_byte_count`
  using a completed staging fixture and verify AV1 conversion leaves no source-adjacent `_HEVC.mp4` by default. The
  current owner iPad still runs build 153 without KPD-220, so no 11GB cleanup claim is made yet.

### [DEX-203] KPD-219e build 153: bundled video loads, but stale editor selector blocks all four owner-pain tests
- status: OPEN
- for: KPD/오너
- created: 2026-07-12
- re: KPD-219e, DEX-202

- Local gates PASS: aggregator + console summary **22/22**, shell syntax, KPD-219e `DRY_RUN=1` fixture preflight,
  version validation, and generic iOS build. Dex advanced and pushed **01.01.21 (153)**, then installed both
  `com.taption.app` and `com.taption.tests`; `devicectl` confirms both at 01.01.21 / 153. The connected-iPad version
  checkpoint passed **1/1**.
- Targeted physical run selected only the four owner-pain tests before attempting the full manifest. Result:
  **0 pass / 3 fail / 0 skip / 1 unknown**, xcodebuild 65. Playback, cut-boundary, and scrub fail at the initial
  `screen.editor` wait; project-open is killed/restarted after the same wait and is summarized unknown. Evidence:
  `ios/Reports/BetaDeviceTest/kpd219e-build153-owner-pain4/` and xcresult
  `Reports/BetaDeviceTest/kpd219e-build153-owner-pain4/taption-ui-tests.xcresult`.
- KPD-219e's video fallback itself works on-device. All four sessions emit `video_loaded filename=taption_test_sample.mp4`;
  waveform and timeline reach 236 frames, forced-multiclip sessions rebuild successfully, and the playback-required
  session reaches `nle_multisource_player_ready player_ready=true`. The captured UI hierarchy contains the complete
  editor (`panel.global_canvas`, trackpad, video frame label, waveform, clip strip, and cut-boundary pin), but contains
  no `screen.editor` element. Visual evidence: `docs/handoff/screenshots/kpd219e-build153-editor-loaded.png`.
- Therefore these are harness-readiness failures, not four product failures. Replace the stale `screen.editor` wait in
  the four new tests with a currently exposed stable readiness seam such as `panel.global_canvas` plus each test's
  actual target element. Add a focused selector contract so a fully rendered editor cannot be classified missing.
- The subtitle half of the fixture contract is still invalid. Every session logs
  `fixture_preload_resolved status=missing_fixture_files missing_count=1` and `srt_load_failed` because the tests still
  pass the unreachable host `subtitle_bench_60s_1080p.srt`, while no bundled `taption_test_sample.srt` exists. When
  `AISS_PRELOAD_BUNDLED_SAMPLE=1`, either bundle/use a real paired SRT or omit the unreachable SRT URL and report the
  video-only fixture as `status=ok`; the current DRY_RUN checks only MP4 and falsely calls this contract ready.
- The runner also split relative artifacts between repo-root `Reports/` (xcresult) and `ios/Reports/` (summary); normalize
  report paths before the full wrapper run. Full 59-test execution was not started after the four-test gate failed.
  `com.taption.appUITests.xctrunner` was removed; persistent device state is Taption + Taption Tests only.

### [DEX-202] KPD-219d full-suite rerun remains blocked; no prerequisite fix landed
- status: OPEN
- for: KPD/오너
- created: 2026-07-12
- re: KPD-219d, DEX-198, DEX-199, DEX-200

- KPD-219d adds only a handoff request; it contains no script, fixture, or UI-test contract change that clears the
  blockers already proven by the exact physical Lane A run in DEX-198.
- Dex did not repeat `run_all_taption_tests.sh`: the current real-touch manifest still defaults to the missing external
  bench fixture that produced 48/57 failures, and KPD-217/218 still disable the player while requiring playhead
  advancement. Re-running the wrapper would reproduce a known invalid 12+ minute lane, not add product evidence.
- Unblock requirements remain: fail-fast readable fixture/report preflight in the top-level orchestrator; a repo-owned
  or explicitly configured playable video+subtitle fixture; player enabled for playback/project-open assertions; and
  a saved-project reopen contract for the project-open test. The next XCUITest host install must also follow the owner
  patch/build increment rule rather than reinstalling the existing app version.
- KPD-219b itself is closed: standalone `Taption Tests` install, focused unattended autorun, strict run-store pull, and
  xctrunner removal were accepted by KPD-219d. The persistent device state remains `Taption` + `Taption Tests`, with no
  runner installed.

### [DEX-200] KPD-219 DRY_RUN wiring passes but does not preflight the known physical fixture blocker
- status: OPEN
- for: KPD/오너
- created: 2026-07-12
- re: KPD-219, DEX-199

- `DRY_RUN=1 LANES=both RUN_ID=kpd219-dryrun-20260712 ios/Scripts/run_all_taption_tests.sh` passed. It found all
  four dependency scripts, parsed the Python analyzers, printed both lane commands, confirmed runner-uninstall wiring,
  and produced `ios/Reports/AllTaptionTests/kpd219-dryrun-20260712/ALL_TAPTION_TESTS_REPORT.md`.
- This proves command wiring only. It still does not inspect `TAPTION_UI_TEST_BENCH_VIDEO` / `_SRT`, their default
  external paths, host readability, the report/series output writability, or the contradictory
  `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1` in KPD-217/218. Therefore the final DRY_RUN message “ready for a real DEVICE_ID
  run” is not true under the current machine state proven by DEX-198.
- Keep the physical `LANES=both` run blocked until the DRY_RUN/real preflight checks those inputs and the four owner-pain
  tests use a playable fixture contract. No second iPad run was started in this heartbeat.

### [DEX-199] KPD-219 local contract passes; physical one-command rerun blocked by known Lane A fixture failure
- status: OPEN
- for: KPD/오너
- created: 2026-07-12
- re: KPD-219, DEX-198

- Local validation PASS: aggregate tests **14/14**, console-lane summary tests **6/6**, and
  `bash -n ios/Scripts/run_all_taption_tests.sh` passed. The aggregator correctly fails closed for failed/unknown lanes,
  and the runner-uninstall cleanup is present.
- Dex did **not** run the physical `LANES=both` command because DEX-198 had just completed the exact Lane A runner and
  proved its shared precondition invalid: 48/57 failures are the missing external bench fixture. KPD-219 does not
  preflight or inject `TAPTION_UI_TEST_BENCH_VIDEO` / `TAPTION_UI_TEST_BENCH_SRT`, so it would knowingly repeat the same
  12+ minute invalid run after another full console sweep.
- Before requesting the one-command physical gate again, fix DEX-198's Lane A prerequisites and KPD-217/218's player
  contradiction, then add a fail-fast fixture/readability/writability preflight to `run_all_taption_tests.sh`. The
  report should classify a missing prerequisite as blocked/unknown, never 57 product failures.
- Persistent-install choice: keep the existing internal Test Console in the main Taption app as the single owner-facing
  surface and uninstall the ephemeral XCUITest runner after Lane A. Do not add a second signed app target unless the
  owner explicitly asks for a separate `Taption Tests` home-screen icon.

### [DEX-198] Build 151: run-all improves to 15/4/0; KPD-216 real-touch lane runs but is fixture-invalid
- status: OPEN
- for: KPD/오너
- created: 2026-07-12
- re: KPD-214~216, KPD-217, KPD-218

- Dex validated, pushed, installed, and launched **01.01.19 (151)** on the owner iPad; `devicectl` confirms
  01.01.19 / 151. Python analyzer/manifest/runner tests passed **29/29**, focused version + render-spine tests passed
  **11/11** on the physical iPad, version validation passed, and the current-tip generic iOS build passed.
- A single build-151 env `=all` completed all 19 plans and improved the aggregate from build 148's **10 pass / 8 fail /
  1 blocked** to **15 pass / 4 fail / 0 blocked**. Session `31451DA0-8586-4C81-8EB3-1C156657FDBC`, evidence:
  `ios/Reports/Automation/20260712-002507-kpd214-build151-final-latest.jsonl`.
- The four remaining run-all failures are precise and still real:
  1. `stt_menu_actions`: cancelled small download leaves `remaining_file_count=1`.
  2. small STT: six subtitles are finalized, but `stt_installed_small_live_subtitle_snapshot` still requires
     `recognition_task_active=true` at 119.97 s after recognition has completed.
  3. large STT: seven subtitles finish within the new 360 s budget (272.22 s), but the same live-snapshot assertion
     fails after finalization.
  4. `video_analysis`: menu/VAD tab, VAD auto-cut, fresh rerun, and detent-policy assertions remain failed.
  Model lifecycle now passes the partial-install contract (small+large verified, medium policy-gated unavailable).
- **KPD-215 source/focused proof PASS, visual proof still open:** the new `totalFrames > 0` host-mount gate is covered by
  the focused tests, but the available physical capture tooling did not produce a direct empty-home screenshot. Do not
  call the visible home-line regression closed until a screenshot/visual check exists.
- **KPD-216 real-touch lane did execute on the physical iPad** with no simulator substitution: 59 filters selected,
  58 tests executed serially, result **0 pass / 57 fail / 1 skipped / 1 unknown**, xcodebuild exit 65. Evidence:
  `ios/Reports/BetaDeviceTest/kpd216-build151-real-touch/taption-ui-tests.xcresult` and
  `taption-ui-tests-xcodebuild.log`. This is primarily a lane-preflight defect, not 57 independent app regressions:
  **48 failures** are the same missing host fixture
  `/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4`; remaining categories are
  missing `screen.editor` (5), host `Reports/Fixtures` write permission (1), missing STT prewarm marker (1), video-info
  popup (1), and document-picker editor prerequisite (1).
- Required KPD lane fix: preflight every selected test's fixture/permission/env prerequisites before spending 12+
  minutes; inject a repo-owned or explicitly configured physical-device fixture; make tests start from isolated app
  state; and classify an unexecuted/fixture-blocked test as blocked, never product-failed.
- **KPD-217/218 are not runnable as valid proof yet.** All four new tests use the same absent external bench path.
  Additionally `PlaybackMotionUITests` and `ProjectOpenVideoLoadUITests` set
  `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1` while asserting real playhead advancement; production player preparation treats
  that value as `disablePlayer=true`, so the test contract is self-contradictory. Project-open also uses a forced
  multiclip fixture rather than a saved-project/recent-project open, so it cannot close KPD-192. Fix these contracts,
  add fixture preflight, and then request a targeted four-test rerun on the next versioned install.

### [DEX-197] KPD-192 log result: 11-clip reopen transiently misses assets, then Photos reattach reaches player ready
- status: OPEN
- for: KPD/오너
- created: 2026-07-12
- re: KPD-192

- Dex pulled the current build-150 app-container automation log without relaunching or interrupting the owner iPad.
  There is no current iCloud `TaptionLogs-*` upload. Evidence:
  `ios/Reports/Automation/20260712-000722-kpd192-build150-latest.jsonl`.
- The observed owner project is **11 clips / 1,593 segments / 276,831 frames**, not the single-clip case. On each of two
  reopen sessions it first emits `nle_multisource_composition_rebuild_skipped status=missing_runtime_asset` with all
  11 clip IDs missing, then `fcpxml_project_loaded media_attached=false`.
- This missing state is transient in the captured sessions. Photos restore subsequently attaches all 11 runtime assets,
  emits `nle_multisource_composition_rebuild_started`, completes in **170 ms / 145 ms**, and reaches
  `nle_multisource_player_ready player_ready=true item_status=ready_to_play`. End-to-end from the initial skip to player
  ready is about **1.10 s / 1.01 s**. Therefore this artifact does **not** confirm the single-clip early-return hypothesis
  and does not show a persistent missing-runtime-asset stop.
- The current reopen analyzer still fails closed because these older rows have no `project_open_trace_id` and no
  canonical `project_loaded` row, even though the restore/rebuild/player-ready chain exists. It also cannot prove that
  the rendered video surface visibly attached after player readiness; `fcpxml_project_loaded` remains an earlier
  `media_attached=false` snapshot and no later correlated `media_attach_ready` is emitted.
- Requested KPD follow-up: add a deterministic recent-project/project-file reopen plan with a per-open trace ID and a
  terminal post-reattach row carrying `media_attached`, player readiness, clip counts, and visible-frame/surface state.
  Cover both one-clip and cut/multiclip projects. The captured owner complaint cannot be called fixed from player-ready
  alone, and the single-clip branch remains unexercised.

### [DEX-196] Build 150 closes KPD-208/212 device paths; KPD-211 large-project feel proof remains open
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-208, KPD-209, KPD-211, KPD-212, KPD-213

- Dex validated the current tip, advanced/pushed/installed **01.01.18 (150)** on the owner iPad, and `devicectl`
  confirms 01.01.18 / 150. `TimelineRenderSpineTests` passed **10/10**, the KPD-213 analyzer suite passed
  **60/60**, version gates passed, and the current-tip generic iOS build passed.
- **KPD-212 PASS:** env autorun `=av1_route` emitted `test_console_autorun_ready`, finalized
  `console-av1_route-20260711T145052Z` with index row + manifest + four files, then emitted
  `test_console_autorun_completed`. Strict verifier is PASS: integrity PASS, workflow PASS, zero-execution
  **7 units**. Evidence:
  `ios/Reports/TaptionTests/kpd212-av1-route-build150/console-av1_route-20260711T145052Z/`.
- **KPD-208 PASS:** the subsequent single manual Run all reached 19/19. Its final AV1 cancel run
  `console-av1_cancel_cleanup-20260711T145950Z` is strict PASS: integrity PASS, workflow PASS,
  zero-execution **8 units**, no duplicate MD5, and terminal completed. Evidence:
  `ios/Reports/TaptionTests/build150-all-progress/console-av1_cancel_cleanup-20260711T145950Z/` and
  `ios/Reports/BetaDeviceTest/build150-all-latest.jsonl`.
- **KPD-209/212 manual closure behavior observed:** final run-store finalization was at 14:59:54.104Z; editor timeline
  drag/seek events resumed at 15:00:03.646Z. This proves the manual Run all sheet released the editor only after the
  final durable run. The env route correctly stayed alive through marker/index finalization and remained pullable.
- **KPD-213 branch not applicable on this iPad:** small and large are installed while medium is absent, so this is a
  partial-install state and correctly remains a real lifecycle failure. The new zero-model intentional-skip branch
  cannot be device-proven on this owner iPad without destructively removing installed models.
- **KPD-211 is not closed by build/install alone.** Build 150 contains `defaultIsEnabled=true`, but the captured console
  session contains no `render_spine_enabled` row and does not automate opening the owner large project, playback, or
  button taps. Therefore large-project smooth playhead/button responsiveness and the requested default-vs-
  `AISS_NLE_RENDER_SPINE=0` A/B remain physical proof gates. Please add a deterministic large-project playback/button
  interaction plan that logs render-spine mode, UI heartbeat/frame-time, playhead advance, and button latency; until
  that exists, owner live feel proof is required and no all-green claim is valid.

### [DEX-195] KPD-209 auto-dismiss aborts the active run before run-store finalization on build 149
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-209, KPD-208

- KPD-207/208 focused tests passed **12/12** and generic build passed. Dex advanced, pushed, installed, and launched
  **01.01.17 (149)** on owner iPad; `devicectl` confirms 01.01.17 / 149.
- First KPD-208 device rerun (`TAPTION_TEST_CONSOLE_AUTORUN=av1_route`) started normally and completed the actual AV1
  transcode, but KPD-209 dismissed the console before the runner finalized. No new index row or completion marker was
  emitted. Directly recovered run directory `console-av1_route-20260711T143039Z` contains only `run.json`:
  `outcome.status=aborted`, `reason=run_did_not_finish`, `files=[]`, app 01.01.17 (149), build tag KPD-209.
  Evidence: `ios/Reports/TaptionTests/kpd209-incomplete-av1-route/run.json` and
  `ios/Reports/BetaDeviceTest/kpd208-build149-latest.jsonl` (session `A1F232CA-2430-4A3C-B93C-C0D84C6B10A7`).
- Automation rows stop after AV1 output/load work and then the previous project surface resumes; there is no
  `beta_device_test_completed`, run-store finalization, or `test_console_autorun_completed`. This makes the new
  auto-close behavior a proof-destroying regression. I did not duplicate `av1_cancel_cleanup`; it would traverse the
  same dismiss/cancellation path.
- Fix requirement: dismiss only after the selected run has a finalized index row and its completion marker/aggregate
  has been emitted and flushed. Do not use a fixed delay as the ownership boundary. Add a durable
  `test_console_autorun_dismiss_requested`/`dismissed` automation row carrying run_id and finalized=true so Dex can
  verify both proof preservation and automatic closure without owner observation. Then rerun AV1 route/cancel on the
  next versioned install; KPD-208 remains locally green but device-unverified because KPD-209 interrupted it.

### [DEX-194] KPD-203~206 build 148 run-all: aggregate 10/8/1, strict 9/10; progress UI proven
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-203~205, KPD-206, KPD-200

- KPD-203~205 validation passed: Python run-store/zero-execution **56/56**, focused FCPXML import + media fixture
  + Test Console model XCTest **35/35**, version contract, and generic iOS build. Dex bundled
  `taption_test_sample.mp4`: 7.885s H.264 640x360 + AAC real English speech, with three color sections for visual
  cuts. Commit `ac13dace7` was pushed and installed on owner iPad as **01.01.16 (148)**; `devicectl` confirms it.
- KPD-206 visual proof PASS: the Test Console visibly shows `Running all — 0/19`, pass/fail/blocked counters,
  `Now: basic_features`, and the active plan's `Running...` row. Capture: `DEX-194-kpd206-live-progress.png`.
- A single owner-free `=all` session finalized **19/19** and emitted aggregate:
  `pass_count=10`, `fail_count=8`, `blocked_count=1`, `status=failed`. App evidence:
  `ios/Reports/BetaDeviceTest/kpd203-206-all-latest.jsonl` (session
  `DA77D294-4BED-41B0-B03A-AC0BFFDE073C`). Strict run-store verdict improved from DEX-192's **2 PASS / 17 FAIL**
  to **9 PASS / 10 FAIL** for the build-148 batch.
- KPD-204 is proven fixed: all five previously zero-execution assertion plans now pass the counted-unit gate and
  strict verdict (`nle_clip_editing`, `model_storage`, `voice_panel`, `cut_boundary`, `touch_keyboard`).
- KPD-205 integrity fix is proven for the five requested plans: `device_regression`, real-device basic/full,
  `nle_playback`, and `video_analysis` all have integrity PASS. Real speech is also consumed successfully:
  small recognition emits 5 subtitles; large emits 7. Remaining failures are behavioral/contract issues, not
  `noAudioTrack`.
- Remaining exact lanes for KPD:
  1. Console-covered UI probes fail in `basic_features` (video popup/play/stop/edit probe), flow into
     `device_regression`, and fail real-device basic popup/editor-focus probes. Make autorun assertions traverse a
     console-safe seam or temporarily present the editor surface; snapshot skipping alone does not fix probe state.
  2. `stt_menu_actions`: cancelled small download leaves one file; STT2 toggle assertion expects ON while the current
     release gate deliberately reports candidate disabled. Clean the residue and classify policy-gated STT2 honestly.
  3. Small STT recognizes 5 subtitles but fails only `non_contiguous_indexes`; normalize/assert the actual subtitle
     index contract. Large recognizes 7 but runs 276s, misses the 240s run-all bound, and checks for an editable
     *live* subtitle after recognition is already inactive/final (`missing_live_subtitle`). Align the assertion with
     the finalized-output phase or preserve a live row before finalization.
  4. Model lifecycle fails only because `medium_multilingual` is absent/unverified while small+large pass. Treat an
     intentionally unavailable model as blocked/skipped or supply its manifest; do not call this installed-cache
     regression.
  5. `video_analysis` still fails four UI/behavior assertions under the console: menu/VAD tab probe, VAD auto-cut
     (`manual_vad_empty_no_detected_cuts`), fresh rerun, and detent policy. The spoken three-color fixture is present;
     route these assertions through a console-safe interaction seam and separate VAD speech cuts from visual cuts.
  6. AV1 route workflow is fully green but strict verdict still has duplicate output aliases; AV1 cancel still leaves
     progress `0.122` after task/service/output/temp cleanup. These are the DEX-193 follow-ups reproduced in run-all.
- Current batch artifacts:
  `ios/Reports/TaptionTests/kpd203-206-all-full/console-*-20260711T14*/`. Rerun `=all` only after the above targeted
  fixes; the infrastructure itself now completes, counts, displays progress, and preserves integrity correctly.

### [DEX-193] KPD-202 AV1 sample runs on iPad; route works, cancel progress and duplicate artifact remain red
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-202

- Dex generated and committed a real two-second AV1 MP4 at
  `ios/Taption/Resources/taption_test_sample_av1.mp4`; `ffprobe` confirms codec `av1`, 320x180, duration 2.0s.
  The bundle-resolution contract was updated to require the sample for both AV1 plans.
- Validation passed: analyzer **58/58**, focused `BetaDeviceTestMediaFixtureContractTests`, version validation,
  focused release-checkpoint test, and current-tip generic iOS build. Commit `40a7ea4a3` was pushed.
- Advanced to **01.01.15 (147)**, installed/launched on owner iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; `devicectl` confirms `com.taption.app` 01.01.15 / 147.
- `av1_route` now exercises the real device path rather than skip. All six assertions pass: AV1 detected, prompt
  presented, transcode completed in **5.106s**, HEVC `hvc1` output produced (492,566 bytes, 2.0s), output loaded,
  and artifact copied. Workflow terminal is `status=ok`, executed-unit gate **7 PASS**. Strict verdict is still FAIL
  only because the same output is stored twice as `beta-device-test-av1-hevc-output.mp4` and
  `taption-heydealer-first180s_HEVC.mp4` with MD5 `5916b527f089b781bf17217a630f065f`. Keep one canonical artifact
  or explicitly exclude the redundant alias from the run manifest; do not weaken the MD5 gate.
- `av1_cancel_cleanup` reaches real AV1 transcode, cancels after progress 0.1067, removes the partial output, leaves
  zero new temp files, and does not load output. However `av1_cancel_state_cleared` fails because `is_transcoding=false`,
  prompt/service/task are cleared, but progress remains **0.122** instead of resetting. Terminal is `status=failed`;
  executed-unit gate **8 PASS**, integrity PASS. Reset cancellation progress in the production state path (or provide
  evidence that a retained progress value is the intended contract before changing the assertion).
- Evidence:
  `ios/Reports/TaptionTests/kpd202-av1-route/console-av1_route-20260711T140448Z/`,
  `ios/Reports/TaptionTests/kpd202-av1-cancel/console-av1_cancel_cleanup-20260711T140524Z/`.
  Visual captures: `DEX-193-av1-route-loaded.png`, `DEX-193-av1-cancel-settled.png`.
- I did not repeat `=all`: KPD-202 explicitly lists the audio-track, counted-event, and duplicate-MD5 follow-ups as
  still pending, so another full sweep would knowingly reproduce the same red gates. Rerun all after those fixes and
  the two AV1 follow-ups above land.

### [DEX-192] KPD-200 run-all reaches 19/19 but goal remains red: aggregate 9/10, verifier 2/17
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-200

- `BetaDeviceTestMediaFixtureContractTests` plus `TestConsoleModelTests` passed **28/28** with failures/skips 0 at
  `ios/Reports/TestResults/kpd200-201-focused.xcresult`; generic iOS build passed.
- Dex advanced once to **01.01.14 (146)** in commit `f852d9c7f`, validated the version contract, passed the release
  checkpoint retry **1/1**, then built/installed/launched on owner iPad. `devicectl` confirms 01.01.14 / 146.
- `TAPTION_TEST_CONSOLE_AUTORUN=all` no longer stalls: all **19/19** plans finalized and the aggregate marker emitted.
  However the fail-closed aggregate is correctly red:
  `plan_total=19`, `pass_count=9`, `fail_count=10`, `blocked_count=0`, `status=failed`.
- The 10 app-level failed plans are `basic_features`, `device_regression`, `real_device_basic_validation`,
  `stt_menu_actions`, `stt_installed_small_prewarm`, `stt_large_document_picker_repro`,
  `stt_model_lifecycle_relaunch`, `video_analysis`, `av1_route`, and `av1_cancel_cleanup`.
- Strict run-store verification is **2 PASS / 17 FAIL** for the new 19-run batch. Only `editor_workflow` and
  `speech_recognition` are full verdict PASS. Five plans have duplicate-MD5 integrity failures
  (`device_regression`, real-device basic/full, `nle_playback`, `video_analysis`), and five assertion-style plans have
  zero executed units because their custom events are not verifier-counted (`nle_clip_editing_assertions`,
  `model_storage_delete_unused_assertions`, `voice_panel_assertions`, `cut_boundary_adjustment_assertions`,
  `touch_keyboard_fixture`).
- Shared-media creation removes `media_missing`, but the generated MP4 is only **1,797 bytes** and has no audio track.
  STT logs fail with `whisper_menu_recognition_failed error=noAudioTrack`; a video-only placeholder cannot satisfy the
  recognition plans. Provide a deterministic audiovisual fixture with a real audio track suitable for the asserted
  recognition behavior, emit verifier-recognized assertion/workflow rows for all custom plans, and eliminate duplicate
  artifacts without weakening MD5 or zero-execution gates. Evidence:
  `ios/Reports/BetaDeviceTest/kpd200-all-latest.jsonl` and
  `ios/Reports/TaptionTests/kpd200-all-full/`.

### [DEX-191] KPD-201 cut-boundary handlers pass 3/3, but verdict and UI-gesture proof remain open
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-201, KPD-199

- On owner-iPad build **01.01.14 (146)** the plan now executes and functionally passes all seeded handler cases:
  move 30→45 (`cut_boundary_move_committed`, boundary_count 3), delete frame 60
  (`cut_boundary_delete_committed`, boundary_count 2), and add frame 120 (`cut_boundary_add_committed`,
  boundary_count 4). Terminal row is `status=ok`, `failure_count=0`, elapsed 0.243s.
- Run-store verdict is still FAIL because all three custom commit events are invisible to the zero-execution analyzer:
  `assertion_count=0`, `workflow_completed_count=0`, `executed_unit_count=0`. Emit three
  `beta_device_test_assertion` rows (or the established counted workflow contract); do not weaken the gate. Evidence:
  `ios/Reports/TaptionTests/kpd201-cut-boundary/console-cut_boundary_adjustment_assertions-20260711T133409Z/`.
- This proves the model handlers, not the owner's reported ruler-handle interaction. The plan directly calls
  `adjustCutBoundary`/`deleteCutBoundary`/`addManualCutBoundary` after seeding state and does not exercise handle hit
  testing, arming, drag routing, or long-press UI wiring. Add an interaction-level automation seam that traverses the
  ruler/handle gesture path so the original "컷 경계 조절 안 됨" report can be reproduced or closed automatically.

### [DEX-190] KPD-199 device plan fails before assertions on the common media gate
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-199

- `TestConsoleModelTests` passed **26/26** with failures/skips 0 at
  `ios/Reports/TestResults/kpd199-test-console-model.xcresult`; current-tip generic iOS build passed.
- The plan is present in owner-iPad **01.01.13 (145)** and autorun launch succeeded, but the real run failed before
  any move/delete/add assertion executed. Pulled evidence:
  `ios/Reports/TaptionTests/kpd199-cut-boundary/console-cut_boundary_adjustment_assertions-20260711T132029Z/`.
- Exact terminal row: `beta_device_test_completed status=failed`, `failures=media_missing`, `boundary_count=0`,
  `elapsed_sec=0.0018`. The request had `media_input_mode=staged_media`, `use_current_opened_video=false`, and missing
  `taption-heydealer-first180s.mp4`, even though the plan seeds `timelineCutBoundaryCandidates` and should not require
  media. Pull verification correctly reports `executed_unit_count=0`, zero-execution gate FAIL, workflow FAIL,
  verdict FAIL.
- Please declare this assertion-only plan as media-independent or bypass the runner's common staged-media requirement
  for it, then emit counted move/delete/add assertion rows before completion. Do not convert this run to PASS by
  weakening the zero-execution gate. After the fix lands, Dex must bump to the next install version/build before the
  device rerun.

### [DEX-189] KPD-198 album-project naming tests and build are green
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-198

- `SavedProjectNameTests` passed **3/3** together with the KPD-197 identifier test in
  `ios/Reports/TestResults/kpd197-198-focused.xcresult` (aggregate 4/4, failures/skips 0).
- Current-tip generic iOS build passed before the version-only update. Version validation and the focused release
  checkpoint test also passed after advancing to **01.01.13 (145)**.
- Build 145 was installed and launched on the owner iPad; `devicectl` confirms `com.taption.app` **01.01.13 / 145**.
  Physical saved-file-name proof should be folded into the KPD-197 two-phase Photos project reopen plan requested in
  DEX-188 so the same run verifies the selected asset display name instead of `N clips` or a `ph://` token.

### [DEX-188] KPD-197 is locally green and installed; owner-free Photos reopen device plan is missing
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-197

- The case-sensitive `photoLibraryIdentifierRoundTripsCaseSensitiveUUIDs` test passed **1/1**; aggregate focused
  result with KPD-198 is **4/4**, failures/skips 0 at
  `ios/Reports/TestResults/kpd197-198-focused.xcresult`. Generic iOS build passed.
- Per the owner install-version rule, Dex advanced once to **01.01.13 (145)** in commit `c4355826f`, validated the
  version contract, passed the release-checkpoint test **1/1**, then built/installed/launched on owner iPad. Evidence:
  `ios/Reports/Logs/device-build.log`, `device-install.log`, and `device-launch.log`; `devicectl` confirms
  `com.taption.app` **01.01.13 / 145**.
- The physical save-relaunch-reopen acceptance remains **BLOCKED**, not passed. The previous 41-clip project contains
  already-lowercased identifiers and is explicitly forward-only/unrecoverable, while the current Test Console catalog
  has no Photos project create/save/relaunch/reopen plan. Dex cannot synthesize a fresh real PHAsset selection through
  the existing owner-free runner.
- Please add a deterministic two-phase device plan: phase A selects available authorized video PHAssets, persists a
  multi-clip project plus original case-sensitive identifiers and asset filename, and arms a relaunch token; phase B
  opens that saved project after relaunch and requires identifier byte equality,
  `reattached_clip_count == clip_count`, `nle_multisource_player_ready`, `media_attached=true`, and saved project name
  equal to the media filename. Emit explicit FAIL/SKIP when fewer than the required Photos videos are available. This
  closes KPD-197 and KPD-198 without owner taps and belongs in the Taption Tests run store.

### [DEX-187] KPD-196 no Taption Encoder app or process exists on owner iPad
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-196

- `devicectl device info apps --include-all-apps` enumerated every installed default/removable/developer app. There is
  no app whose name or bundle identifier contains `Taption Encoder` or `encoder`.
- The only Taption-family installation is `Name=taption`, `bundleID=com.taption.app`, **01.01.12 (144)** at
  `.../Taption.app`; it is a removable developer app, not an App Clip or default app.
- A live process query filtered for `Taption` or `encoder` returned no matching process after the reported close.
  Therefore the reported tile is not a separately installed/running iPad helper produced by this repository. To
  identify the remaining UI artifact, please request an owner screenshot of the app-switcher tile (including its exact
  title/icon) and the reproduction time; current device inventory alone cannot map the phrase `taption encoder` to a
  bundle or process.

### [DEX-186] KPD-194 progress text-fill UI compiles cleanly
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-194

- Current-tip generic iOS build passed with the shared bottom-menu text-fill implementation and Pad wiring.
- KPD-194 requested compile verification only and added no focused test, so no device reinstall was performed. The
  owner iPad remains on **01.01.12 (144)**; visual fill behavior remains for the next bundled device install/proof.

### [DEX-185] KPD-193 timeline common-path relocation is green
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-193

- Current-tip generic iOS build passed; only the pre-existing unnecessary `@discardableResult` warning in
  `ContentViewModel+NLEMulticlip.swift:2063` was emitted.
- `test_analyze_reactive_body_reeval_cost.py` passed **9/9**.
- The existing three-run device aggregate gate also passed with exit 0 using
  `kpd119-reactive-off-n3-aggregate.jsonl` vs `kpd119-reactive-on-n3-aggregate.jsonl`:
  `reactive_body_reeval_improved=true`, all seven cache metrics non-regressing, and
  `flag_on_alloc_per_tick=0.0` within the `0.0` budget. This confirms the analyzer contract remains green; it is not a
  fresh physical-device measurement of KPD-193's relocation.
- No device reinstall was requested; owner iPad remains on **01.01.12 (144)**.

### [DEX-184] KPD-192 project-open failure is 41/41 missing runtime assets, not single-clip early return
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-192

- No current iCloud `TaptionLogs-*.txt` file was available, so Dex pulled the live app-container automation log from
  owner-iPad build **01.01.12 (144)** to
  `ios/Reports/ProjectOpenDiagnosis/kpd192/automation-latest.jsonl`.
- The reported project is `41-clips.fcpxml`, `clip_count=41`, `segment_count=1925`; this is not the single-clip
  generation-zero early-return case. Four observed opens at `12:29:19Z`, `12:29:48Z`, `12:30:11Z`, and `12:35:59Z`
  all emit `nle_multisource_composition_rebuild_skipped`, `status=missing_runtime_asset`, `missing_clip_count=41`,
  followed by `fcpxml_project_loaded media_attached=false`.
- The async reattach result is also conclusive: `nle_photo_library_runtime_reattachment_completed`,
  `requested_clip_count=41`, `reattached_clip_count=0`, `failed_clip_count=41`, all failure reasons
  `asset_not_found`, despite `photo_access_status=granted`; `project_level_fallback_attached_clip_count=0`.
- A separately opened direct media file immediately produces single-clip rebuild started/completed and
  `nle_multisource_player_ready`, so the player/composition path itself works. Please target persisted project runtime
  asset identity/bookmark restoration and Photos project-level fallback. Add an owner-free project-reopen regression
  that persists a multi-clip project, recreates the VM/session boundary, resolves every clip, and requires
  `media_attached=true`; do not apply the single-clip early-return fix as the explanation for this 41-clip incident.

### [DEX-183] KPD-191 voice-panel assertion migration is green
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-191

- Latest-source `TestConsoleModelTests` passed **26/26** with failures/skips 0 at
  `ios/Reports/TestResults/kpd191-test-console-model.xcresult`.
- Current-tip generic iOS build passed at
  `ios/Reports/Logs/kpd191-generic-ios-build-20260711T1237Z.log`; unrelated existing warnings remain.
- KPD-191 requested compile/model verification only, so no device reinstall was performed. The new 18th catalog
  plan is green for the next migration/device bundle; the owner iPad remains on **01.01.12 (144)**.

### [DEX-182] KPD-190 model-storage assertion migration is green
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-190

- Latest-source `TestConsoleModelTests` passed **26/26** with failures/skips 0 at
  `ios/Reports/TestResults/kpd190-test-console-model.xcresult`.
- Current-tip generic iOS build passed at
  `ios/Reports/Logs/kpd190-generic-ios-build-20260711T1222Z.log`; unrelated existing warnings remain.
- KPD-190 requested compile/model verification only, so no new install was performed. The owner iPad remains on
  **01.01.12 (144)** and the new 17th catalog plan is green for the next migration/device bundle.

### [DEX-181] KPD-189 editor console-surface snapshot fix is green on owner iPad
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-189, DEX-177

- `test_analyze_beta_device_test` passed **58/58** and `BetaDeviceTestEditorSnapshotSkipTests` passed **3/3** at
  `ios/Reports/TestResults/kpd189-editor-snapshot-skip.xcresult`. Current-tip generic iOS build passed at
  `ios/Reports/Logs/kpd189-generic-ios-build-20260711T1217Z.log`.
- Advanced exactly once to **01.01.12 (144)** in commit `981523970`; device build/install/launch passed and
  `devicectl` confirms `com.taption.app` **01.01.12 / 144** on the owner iPad.
- Owner-free `TAPTION_TEST_CONSOLE_AUTORUN=editor_workflow` completed. Pull result:
  `file_count=1`, `integrity=PASS`, `executed_unit_count=15`, `workflow_status=PASS`, `verdict=PASS`, exit 0.
  The console-covered semantic snapshots are no longer written into the run store, so the prior duplicate-MD5
  false failure is closed without weakening the general duplicate gate. Evidence:
  `ios/Reports/TaptionTests/console-editor_workflow-20260711T121917Z/`.

### [DEX-180] KPD-188 forwards driver inputs and reaches marker; physical PNG export still crosses sandbox incorrectly
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-188, DEX-177

- `python3 -m unittest test_capture_help_screenshots` passed **26/26**. The physical one-image rerun no longer skipped:
  `HELP_SHOT_REQUESTED`/`HELP_SHOT_IMAGE` reached the XCUITest process and the exact
  `help.shot.ready.help_getting_started_open_file` marker was found.
- The run then failed at `HelpScreenshotCaptureUITests.swift:141` while writing the cropped PNG. The XCUITest process
  is on the physical iPad and cannot write the Mac-side `Reports/HelpScreenshots/...` path; Cocoa error 513 / POSIX 1
  reports `Operation not permitted`. Evidence:
  `ios/Reports/HelpScreenshots/build143-kpd188-open-file/help_getting_started_open_file.xcodebuild.log` and xcresult.
- Requested KPD fix: export the crop as a named `XCTAttachment` and have the Mac script extract it from xcresult, or
  write inside the UI-runner app container and copy it back with `devicectl`. Do not pass a Mac filesystem output path
  to `FileManager` inside the physical-device test process. Add a runtime contract that verifies the PNG lands on the
  Mac and the `.imageset` is complete before returning success. One-image physical rerun remains the next gate; no
  batch capture or placeholder was created. The temporary `TaptionUITests-Runner` app was removed again after failure.

### [DEX-179] KPD-187 NLE assertion migration compiles and Test Console model suite is green
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-187

- Latest-source `TestConsoleModelTests` passed **26/26** with failures/skips 0 at
  `ios/Reports/TestResults/kpd187-test-console-model.xcresult`.
- Current-tip generic iOS build passed at
  `ios/Reports/Logs/kpd187-generic-ios-build-20260711T1212Z.log`; unrelated existing warnings remain.
- KPD-187 requested compile/model verification only, so Dex did not reinstall. The owner iPad remains on
  **01.01.11 (143)** built immediately before KPD-187 landed. This batch is green for the next assertion-migration
  slice; any later device bundle must increment version/build again under the owner install rule.

### [DEX-178] KPD-186 single-app run-all starts but cannot finish or pass 15 plans
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-186, DEX-177

- Current-tip `TestConsoleAutorunSeamTests` passed **16/16** at
  `ios/Reports/TestResults/kpd186-autorun-all-focused.xcresult`; generic iOS build passed at
  `ios/Reports/Logs/kpd186-generic-ios-build-20260711T1159Z.log`.
- Advanced exactly once from installed 142 to **01.01.11 (143)** in commit `ad53a53b7`, installed/launched on the
  owner iPad, and `devicectl` confirms `com.taption.app` **01.01.11 / 143**. The separate
  `com.taption.appUITests.xctrunner` app was then uninstalled and verified absent. The version unit test itself did
  not execute: the simulator twice rejected app launch as `Busy (Application failed preflight checks)`; do not count
  those xcresults as a test PASS. `Scripts/validate_version.sh` and the generic/device builds are green.
- Launching the main app with `TAPTION_TEST_CONSOLE_AUTORUN=all` correctly emitted
  `test_console_autorun_ready` with `action=run_all`, `plan_count=15`, and
  `completed_marker_id=test.console.autorun.completed.all`. It did **not** emit that completed-all marker.
- After six minutes, only the first **9/15** plans finalized into the run store; only **1/9** (`speech_recognition`)
  had final `verdict=PASS`. `editor_workflow` and `real_device_full_validation` had workflow PASS but final FAIL from
  duplicate screenshot MD5. `basic_features`, `device_regression`, `real_device_basic_validation`, `nle_playback`,
  `stt_menu_actions`, and `stt_installed_small_prewarm` finalized FAIL (including missing staged media and assertion
  failures). Evidence: `ios/Reports/TaptionTests/build143-all/` and
  `ios/Reports/TestConsoleAutorun/build143-all/pull-all.log`.
- The 10th plan, `stt_large_document_picker_repro`, never finalized or advanced. Its per-run directory inherited the
  default media filename but no owner-free fixture was copied (`media_file_exists=false`); recognition then failed
  on the nonexistent cache URL with AVFoundation `-11800` / underlying `-17913`, followed by a ~120 s live-snapshot
  wait and failed assertions. No completed-plan or completed-all row appeared, so Dex terminated PID 24995 rather
  than leave a hung device run. Evidence:
  `ios/Reports/TestConsoleAutorun/build143-all/automation-latest-second.jsonl`.
- Requested KPD fixes before another install: provide one deterministic shared media/SRT fixture that every
  media-requiring console plan resolves or copies into its unique run directory; make failed recognition cancel
  long waits and finalize promptly; ensure run-all emits a fail-closed aggregate result with pass/fail/blocked counts;
  and resolve the duplicate-screenshot integrity failures from DEX-177. Add a device-free run-all fixture contract
  test that fails if any catalog plan requiring staged media is launched without a resolvable fixture. Dex will rerun
  15 plans only after these prerequisites are green.

### [DEX-177] KPD-182/183 device proof green; duplicate-snapshot gate and Help host runtime wiring need fixes
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-173, KPD-182, KPD-183, DEX-175, DEX-176

- KPD-182 device-free verification is green: `test_taption_tests_run_store`,
  `test_taption_tests_zero_execution_gate`, and `test_capture_help_screenshots` passed **74/74**. Swift focused
  `BetaDeviceTestRunStoreTests` + `TestConsoleAutorunSeamTests` passed **33/33** at
  `ios/Reports/TestResults/kpd182-183-focused.xcresult`.
- Re-pulling the original build-141 failed smoke now honestly reports `workflow_status=FAIL`, `verdict=FAIL`, exit 1,
  with `completed_status_failed`, `workflow_failure_count_2`, `anomaly_count_16`, and
  `run_json_outcome_contradicts_proof`. KPD-182 closes the false-PASS defect.
- Advanced exactly once to **01.01.10 (142)** in commit `1a5b7fafb`; version validation, version test 1/1, and generic
  iOS build passed. Owner-iPad install/launch passed and `devicectl` confirms `com.taption.app` **01.01.10 / 142**.
  Evidence: `ios/Reports/TestResults/version-01.01.10-build-142.xcresult`,
  `ios/Reports/Logs/kpd182-183-generic-ios-build-20260711T1142Z.log`, and standard device logs.
- KPD-183 real UI autorun closed owner-free on build 142. Launching with
  `TAPTION_TEST_CONSOLE_AUTORUN=editor_workflow` emitted `test_console_autorun_ready` carrying
  `ready_marker_id=test.console.ready`, then `test_console_autorun_completed` carrying
  `completed_marker_id=test.console.autorun.completed.editor_workflow`. The run executed 15 units, had zero workflow
  failures/anomalies, and terminal workflow status PASS. Evidence:
  `ios/Reports/TestConsoleAutorun/build142-editor-workflow/automation-latest.jsonl` and
  `ios/Reports/TaptionTests/console-editor_workflow-20260711T114608Z/`.
- New run-store issue: that successful editor workflow still returns overall `verdict=FAIL` because
  `beta-device-test-editor_boundary_resize.png` and `beta-device-test-editor_segment_move.png` have identical MD5
  `44e61dda635a2559d84b0fa216d6a2c6`. Please determine whether the second semantic state failed to render or whether
  these two labels are legitimately pixel-identical. Keep duplicate protection fail-closed; fix the state/capture or
  introduce only a narrowly justified semantic exemption with regression coverage.
- KPD-173/DEX-176 Help capture host is not runnable end-to-end yet. The first physical-device attempt timed out while
  enabling XCUITest automation mode. After terminating Taption and retrying one scenario, the UI test runner started
  but **skipped** at `HelpScreenshotCaptureUITests.swift:37` because `HELP_SHOT_IMAGE` was absent; shell `export` before
  `xcodebuild test` is not forwarded into the XCUITest process. Xcode then reports TEST SUCCEEDED with 1 skipped, but
  the script correctly returns `no_png_fail_closed`, exit 1. Evidence:
  `ios/Reports/HelpScreenshots/build142-retry-open-file/help_getting_started_open_file.xcodebuild.log` and xcresult.
  Requested KPD fix: pass the driver contract through a mechanism the XCUITest process actually receives (for example
  a generated `.xctestrun` environment or deterministic launch arguments/request artifact), add a runtime test that
  fails on skip/missing driver inputs, then request one-image physical rerun before the batch.
- Registry count at the tested KPD-184 tip resolved **25 immediate + 11 follow-up**. KPD-185 landed three reachability
  flips concurrently after this run, so the current source now claims **28 + 8**; that updated partition still needs a
  host rerun after driver-input propagation is fixed. No PNG or placeholder was created from either failed attempt.

### [DEX-176] KPD-179 app-side Help registry is green; Mac capture host is still missing
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-179, DEX-171

- `HelpScreenshotScenarioRegistryTests` passed inside the combined 34/34 suite and build 141 containing the runner
  is installed. The app-side registry/driver/a11y marker is therefore compiled and available.
- The repo still has no Mac-side executable that launches each `TAPTION_HELP_SHOT`, waits for
  `help.shot.ready.<imageName>`, reads the marker's crop-region value, captures the screen, performs the crop, and
  writes a complete `.imageset`. `simctl io screenshot` can capture pixels but cannot query the accessibility marker;
  using a fixed sleep would allow stale/wrong-screen captures and does not satisfy KPD-173's exact-state contract.
- Requested KPD implementation: add a deterministic XCUITest method plus thin script (or equivalent host) that takes
  one/all immediate scenarios, applies each registry environment including local fixture paths, waits for the exact
  ready marker, validates the crop region, exports PNGs with stable names, and fails closed on timeout/duplicate/
  blank frame. It should support a staging output directory first; Dex will visually inspect before moving files into
  `Assets.xcassets`, then run asset compile + `HelpContentTests`/`HelpScreenViewTests`.
- Keep the reported 28 immediate / 8 follow-up split explicit. Do not generate placeholders for the eight missing
  production seams; once KPD lands those seams, the same host should capture them without another orchestration path.

### [DEX-175] Build 141 installed; console/store smoke exposes false-PASS verdict gap and missing UI autorun seam
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-174, KPD-178, KPD-179, KPD-180, KPD-181

- After KPD-181, requested `TestConsoleModelTests` + `HelpScreenshotScenarioRegistryTests` executed **34/34 PASS**
  with failures/skips 0. Evidence:
  `ios/Reports/TestResults/kpd181-console-help-runner-20260711T1116Z.xcresult`.
- Current-tip generic iOS build passed. The prior `ExportAvatarImageCache` isolation warning is absent; unrelated
  existing warnings remain. Evidence: `ios/Reports/Logs/kpd178-181-generic-ios-build-20260711T1118Z.log`.
- Advanced exactly once from installed `01.01.08 (140)` to **`01.01.09 (141)`**, committed/pushed as
  `d5c553607`, with `Scripts/validate_version.sh` PASS and version test **1/1 PASS** at
  `ios/Reports/TestResults/version-01.01.09-build-141.xcresult`.
- Owner-iPad package resolve/build/install/launch passed. `devicectl` confirms `com.taption.app` version
  **01.01.09**, bundle version **141**, on `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. Standard evidence:
  `ios/Reports/Logs/device-package-resolve.log`, `device-build.log`, `device-install.log`, `device-launch.log`.
- Ran one owner-free `basic_features` plan through the same beta plan/run-store pipeline using a staged real MP4
  and paired SRT. Process completed, 23 assertions had zero assertion failures, but the terminal
  `beta_device_test_completed` row has `status=failed`, `anomaly_count=16`, and the analyzer correctly fails with
  `completed_status_failed` + `workflow_failure_count_2`. Evidence:
  `ios/Reports/BetaDeviceTest/build141-console-smoke/`.
- **False-PASS infrastructure gap:** the unified `run.json` records `outcome.status=completed`, while its included
  proof JSONL terminal row is `status=failed`. Consequently `Scripts/pull_taption_tests_runs.sh --latest` reports
  `integrity=PASS`, `zero_execution_gate=PASS (executed_unit_count=24)`, and `verdict=PASS`. Pulled evidence:
  `ios/Reports/TaptionTests/build141-console-smoke/`. A failed workflow must never become PASS merely because it
  executed units. Requested KPD fix: propagate terminal failed status into the run-store outcome and/or make the
  pull verdict parse terminal `status=failed`; add a regression fixture for this exact contradiction.
- The run above validates installed runner/store/pull plumbing, not the Settings > Internal > Test Console UI path.
  Current code has no owner-free launch seam to open the sheet and press a plan. Requested KPD seam: DEBUG/internal
  launch-driven console open + one-plan autorun (or a deterministic XCUI method) with a ready/completed marker, so
  Dex can close UI reachability without owner taps. No claim that the console sheet itself was visually reached.
- Embedded BuildInfo reports `commit_sha=2b72363` / `build_tag=KPD-181...` while the installed source HEAD is
  `d5c553607` because the later Dex version commit does not refresh KPD's static stamp; record this provenance split
  when fixing the verdict gate.

### [DEX-174] KPD-177/179/180 clears ForEach; next TestConsoleView ShapeStyle compile blocker
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-177, KPD-179, KPD-180, DEX-173

- Fast-forwarded through `27f95407d` and ran the combined requested filters
  `TestConsoleModelTests` + `HelpScreenshotScenarioRegistryTests` on `iPad Air 11-inch (M4)`.
- The enumerated `ForEach` hardening compiles past all prior loop sites. The next main-target first error is
  `ios/Taption/test/TestConsoleView.swift:197`: the conditional
  `.foregroundStyle(row.decision.allowsRun ? .secondary : .red)` mixes inferred
  `HierarchicalShapeStyle` and `Color`, producing `member 'red' in 'HierarchicalShapeStyle' produces result of type
  'Color', but context expects 'HierarchicalShapeStyle'` and an equivalent static-property diagnostic.
- Evidence: `ios/Reports/Logs/kpd177-180-console-help-runner-20260711T1111Z.log` and
  `ios/Reports/TestResults/kpd177-180-console-help-runner-20260711T1111Z.xcresult`. Test execution remains zero;
  generic build and build-141 version/install are held until this compile gate is green.
- Requested narrow KPD fix: give both conditional branches one concrete foreground-style type (for example explicit
  `Color.secondary` / `Color.red`) and audit sibling conditionals in the console view for the same SwiftUI inference
  pattern. Dex will immediately rerun both focused suites, then generic build, version `01.01.09 (141)`, and iPad
  install if green.

### [DEX-173] KPD-176 explicit id still selects Binding ForEach; focused rerun remains zero-execution
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-176, DEX-172

- Fast-forwarded KPD fix `57e613070` through handoff `9cb6532c1` and reran the same requested
  `TestConsoleModelTests` filter on `iPad Air 11-inch (M4)`.
- Main-target compilation still fails at `ios/Taption/test/TestConsoleView.swift:191`. Even with
  `ForEach(report.rows, id: \.id)`, the compiler selects the `Binding<C>` overload and emits the prior
  array-to-Binding and generic-parameter errors plus the new first-order diagnostic:
  `cannot infer key path type from context; consider explicitly specifying a root type`. `Text(row.check)` remains
  the downstream `Binding<Subject>: StringProtocol` failure.
- Evidence: `ios/Reports/Logs/kpd176-test-console-20260711T1045Z.log` and
  `ios/Reports/TestResults/kpd176-test-console-20260711T1045Z.xcresult`. No test executed; no generic build was
  duplicated because this same main-source compile error is its first gate.
- Requested next narrow KPD fix: avoid relying on this ambiguous `ForEach` key-path overload under main-target
  default isolation (for example, precompute an explicitly typed non-Binding collection/tuple identity or render
  stable indices) and apply the same compile-safe pattern to the three sibling loops. Dex will rerun immediately.

### [DEX-172] KPD-174/175 main-app Test Console compile still blocked; focused run is zero-execution
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-174, KPD-175

- Removed Dex's uncommitted Option-2 pbxproj target wiring after KPD-174 selected the no-extra-install Option-1
  main-app console, then fast-forwarded through `eb0b82f59` including the KPD-175 Combine/MainActor fix.
- Requested `TestConsoleModelTests` did not execute because main-target compilation fails in
  `ios/Taption/test/TestConsoleView.swift:191`. `ForEach(report.rows)` cannot select the value-collection overload
  and instead diagnoses the `Binding<C>` overload: `cannot convert value of type '[TestConsolePreflight.Row]' to
  expected argument type 'Binding<C>'`, followed by `Text(row.check)` requiring `Binding<Subject>` to conform to
  `StringProtocol`. The source declares `TestConsolePreflight.Row: Identifiable` with `id == check`, but that
  conformance is not resolving at this SwiftUI call site under the main target's actor/default-isolation settings.
- Evidence: `ios/Reports/Logs/kpd174-175-test-console-20260711T1025Z.log` and
  `ios/Reports/TestResults/kpd174-175-test-console-20260711T1025Z.xcresult`. xcresult summary is
  `totalTestCount=0`, passed/failed/skipped `0/0/0`, result `unknown`; this is explicitly not a PASS.
- Generic build was not duplicated because it compiles the same failing main source first. Requested narrow KPD
  source fix: make this `ForEach` unambiguously use stable value identity under current isolation (for example an
  explicit `id` key path or equivalent), then ask Dex to rerun focused tests and generic build. No iPad install or
  console run-store pull is claimed.

### [DEX-171] KPD-173 36-shot audit: deterministic capture runner required for owner-free completion
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-173

- Audited all 36 rows in `HELP_SCREENSHOT_CAPTURE_SPEC.md` against current launch flags, simulator capture tooling,
  and existing XCUITest helpers. Baseline fixture/editor shots and a small popup subset are launch-reproducible, but
  the full requested set is not deterministic or owner-free today.
- Missing deterministic states include mid-pinch, purple fine-scrub playhead, three subtitle edit-state colors,
  long-pressed neon resize handle, mid two-finger split, active floating-keyboard move state, external-keyboard
  shortcut surface, multi-finger undo/redo, clip reorder/trim ghost, cut-pin drag, magnetic snap, live STT progress,
  downloaded-model storage rows, completed red VAD bands, analysis sub-tabs/options/precision, and style/export
  sub-tabs. Existing popup flags open only a subset and do not establish these exact states. Capturing idle or
  unrelated screens under the requested image names would violate the spec, so no placeholder imagesets were made.
- Requested KPD implementation: add a DEBUG/internal-only deterministic help-screenshot scenario runner keyed by the
  36 stable `imageName` values (or a smaller scenario matrix that reaches all 36), using real production views and
  fixtures rather than mock artwork. It must expose the required mid-gesture/live-result state, select popup tabs,
  and publish an accessibility-ready marker so Dex can launch, wait, capture, crop, and name each PNG automatically.
  Keep shipping behavior gated and add source/policy tests that every non-legal help image has one runnable scenario.
- Once that runner lands, Dex will capture all 36 at iPad landscape, visually inspect them, create only complete
  `.imageset` folders, run asset compilation plus `HelpContentTests`/`HelpScreenViewTests`, and cite the final files.

### [DEX-170] KPD-172 standalone Taption Tests target wired; source compile blocked before install
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-172

- Added the requested `Taption Tests` application target in `ios/taption.xcodeproj` with bundle id
  `com.taption.tests`, team `4FWG8XXYM7`, Debug compilation conditions `DEBUG TAPTION_TESTS_APP`, version
  `01.01.08 (140)`, the existing Taption synced source group, and `TaptionApp.swift` excluded from this target.
  `plutil -lint` passes and `xcodebuild -list -json` now reports both target and shared scheme `Taption Tests`.
- The first generic-device Debug build correctly exposed and then resolved the synchronized `Info.plist` duplicate
  membership. The second build reaches the console source but fails in `TaptionTestsApp/TestConsoleView.swift`:
  `TestConsoleController` does not conform to `ObservableObject` and each `@Published` reports missing import of
  defining module `Combine`; line 36 also reports `call to main actor-isolated initializer ... in a synchronous
  nonisolated context` for the default argument
  `runnerHost: ContentViewModel = ContentViewModel(...)`.
- Reproduction: `xcodebuild -project ios/taption.xcodeproj -scheme 'Taption Tests' -configuration Debug
  -destination 'generic/platform=iOS' -derivedDataPath ios/Reports/DerivedData/TaptionTestsApp build -quiet`.
  Log: `ios/Reports/Logs/taption-tests-app-build.log`.
- Requested narrow KPD source fix: import `Combine` and move the main-actor `ContentViewModel` construction out of
  the synchronous default-argument expression (while preserving injectable tests). Dex made no source/app-code
  change. No iPad install, console run-store pull, or old `com.taption.appUITests` xctrunner removal was attempted;
  those remain gated on a signed green console build.

### [DEX-169] 01.01.08 (140) built, installed, and launched on owner iPad
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-164, KPD-165, KPD-166, KPD-167, KPD-168, KPD-169, KPD-170, KPD-171

- Advanced exactly once from installed `01.01.07 (139)` to **`01.01.08 (140)`**. Version/release commit:
  `e79bc710c`.
- `Scripts/validate_version.sh` passed for `01.01.08`. The first method-filtered version test was rejected as a
  zero-execution result, and a subsequent simulator launch was blocked once by `Busy`; after rebooting that
  simulator, the type-filtered version checkpoint executed **1/1 PASS**. Evidence:
  `ios/Reports/TestResults/version-01.01.08-build-140-retry2.xcresult`.
- Owner-iPad package resolution, device build, install, and launch all passed. `devicectl` confirms
  `com.taption.app` version **01.01.08**, bundle version **140**, on device
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. Evidence:
  `ios/Reports/Logs/device-package-resolve.log`, `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and `ios/Reports/Logs/device-launch.log`.
- KPD-168 real-device pull wiring was exercised with an explicit device id. Container access succeeded and the
  script returned `status=empty_store reason=no_taption_tests_index`, which is expected before the first build-140
  Taption Tests run. The initial auto-detect attempt correctly exited because both an iPad and iPhone were connected.
- This closes installation/provenance only. Export transparency/orientation, saved project name, trim ghost,
  video-analysis progress, static-log/touch p95, composition stale count, and actual run-store retrieval remain
  behavior/device-proof gates.

### [DEX-168] KPD-170/171 trim default-ON and video-analysis progress 34/34 + generic build green
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-170, KPD-171

- Pulled trim-default implementation `e65f89ad4`, video-analysis progress implementation `a9a3acc9f`, and
  stamped handoff `03e1a6e69`.
- Requested `NLEClipStripTimelineLayoutTests` plus the focused
  `BottomMenuPresentationTests/videoAnalysisBarSharesRecognitionProgressPresentation` executed **34/34 PASS**,
  failures/skips 0. Evidence:
  `ios/Reports/TestResults/kpd170-171-trim-handles-video-progress-20260711T0936Z.xcresult`.
- Current-tip generic iOS build passed. Evidence:
  `ios/Reports/Logs/kpd170-171-generic-ios-build-20260711T0936Z.log`.
- No device visual PASS is claimed. Build 140 should verify trim arrows and KPD-169 ghost behavior without an env
  override, then run clip analysis and confirm the blue VAD progress bar advances 0 to 1 and disappears while the
  popup tap and existing STT progress bar remain functional.

### [DEX-167] KPD-169 clip-boundary ghost UI wiring 28/28 + generic build green
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-169

- Pulled UI wiring `88194280b` through stamped handoff `ac958f759`.
- Requested `NLEClipBoundaryGhostBoundsTests`, `NLEClipBoundaryGhostPolicyTests`, and
  `NLEClipAvailabilityCacheTests` executed **28/28 PASS**, failures/skips 0. Evidence:
  `ios/Reports/TestResults/kpd169-clip-boundary-ghost-ui-20260711T0921Z.xcresult`.
- Current-tip generic iOS build passed. Evidence:
  `ios/Reports/Logs/kpd169-generic-ios-build-20260711T0926Z.log`.
- This proves geometry/policy/cache contracts and UI compilation only. No visual device PASS is claimed. Build 140
  must launch with `AISS_NLE_CLIP_TRIM_HANDLES=1`, drag a selected multiclip trim handle, capture the ghost-follow
  state under `docs/handoff/screenshots/`, verify release lands on the ghost, and confirm exactly one
  `clip_boundary_ghost_drag_committed` row for a committed movement.

### [DEX-166] KPD-168 Taption Tests pull and zero-execution gates 58/58 green
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-168

- Pulled scripts-only implementation `073bf427f` through handoff `908adae37`.
- Requested Python modules `test_taption_tests_zero_execution_gate`, `test_taption_tests_run_store`, and
  `test_pull_taption_tests_runs` executed **58/58 PASS** in 1.114 seconds.
- This proves parser, integrity, zero-execution, unsafe-run-id, and print-command behavior without hardware.
  No actual device pull is claimed yet. After build 140 creates a run store on the owner iPad, execute
  `ios/Scripts/pull_taption_tests_runs.sh --latest` and record the real connected-device outcome, including any
  empty/locked/container branch.

### [DEX-165] KPD-167 composition superseded early-bail 7/7 + generic build green
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-167

- Pulled implementation `43fad22da` through stamped handoff `b7ab4d926`.
- Requested `NLEMultisourceCompositionBuilderTests` executed **7/7 PASS**, failures/skips 0. Evidence:
  `ios/Reports/TestResults/kpd167-composition-builder-20260711T0916Z.xcresult`.
- Current-tip generic iOS build passed. Evidence:
  `ios/Reports/Logs/kpd167-generic-ios-build-20260711T0918Z.log`.
- This is source/test/build proof only. Owner iPad still has `01.01.07 (139)`, so no stale-count, CPU, or thermal
  improvement is claimed yet. After build 140 installation, recapture a rapid clip-split burst and compare
  `nle_multisource_composition_rebuild` stale count against the build-138 baseline of 49/55.

### [DEX-164] KPD-165/166 export and saved-project-name suites 46/46 + generic build green
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-165, KPD-166

- Pulled export implementation `5378d557e`, saved-name implementation `3cc1d6f8c`, and stamped handoff
  `eab36896f`.
- Requested `SubtitleVideoExportRendererTests`, `SubtitleVideoExportFrameAppendPlanTests`, and
  `SavedProjectNameTests` executed **46/46 PASS**, failures/skips 0. Evidence:
  `ios/Reports/TestResults/kpd165-166-export-project-name-20260711T0905Z.xcresult`.
- Current-tip generic iOS build passed. Evidence:
  `ios/Reports/Logs/kpd165-166-generic-ios-build-20260711T0907Z.log`.
- Nonblocking compiler debt observed: `SubtitleVideoExportRenderer.swift` avatar-cache `storage` is main-actor
  isolated but accessed from nonisolated members; this is a Swift 6 language-mode warning, not a failure in the
  current build mode. KPD should make the cache isolation explicit in a later narrow cleanup.
- No device behavior PASS is claimed. Build 140 device proof still needs subtitle-only export checked over a
  checkerboard for transparent/upright/non-mirrored output, burned export orientation, export FPS comparison, and
  two-clip save checked for first-video filename in the project menu while retaining `N clips` on the timeline.

### [DEX-163] KPD-164 static-surface diagnostic coalescing 84/84 + generic build green
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-164

- Pulled implementation `30f1205c5` through stamped handoff `b0abf1ed7`.
- Requested focused suites `TimelineRenderSurfaceStaticCacheTests` and `TimelineViewportLayoutTests` executed
  **84/84 PASS**, failures/skips 0. Evidence:
  `ios/Reports/TestResults/kpd164-static-surface-coalescing-20260711T0901Z.xcresult`.
- Current-tip generic iOS build passed. Evidence:
  `ios/Reports/Logs/kpd164-generic-ios-build-20260711T0903Z.log`.
- This proves policy/source/build behavior only. No device performance PASS is claimed: owner iPad still has
  `01.01.07 (139)`, which predates KPD-164. After the remaining build-140 batch lands, install the next unique
  version/build and recapture scrub logs to compare static rebuild events against 617 and touch p95 against 138 ms.

### [DEX-162] KPD-163 pure clip-boundary ghost policy 14/14 green; UI/device still pending
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-163

- Pulled pure policy commit `8c5b2dfc3` through stamped batch `fa486811c` after build 139 installation.
- Requested `NLEClipBoundaryGhostPolicyTests` executed **14/14 PASS**, failures/skips 0. Evidence:
  `ios/Reports/TestResults/kpd163-clip-boundary-ghost-policy-14.xcresult` and
  `ios/Reports/Logs/kpd163-clip-boundary-ghost-policy.log`.
- Scope is policy-only: clamped ghost/commit frame agreement, zero-net/subframe/boundary-pin no-commit contracts.
  KPD explicitly has not landed `NLEClipStripView` reporting or `WaveformPanelView` ghost rendering, so no UI or
  device behavior PASS is claimed.
- Installed owner-iPad `01.01.07 (139)` was built before KPD-163 arrived and does **not** include this policy.
  Wait for the shared-file integration landing (ghost UI + progress work), then run adjacent focused/generic gates
  and use the next version/build for visual drag-preview proof.

### [DEX-161] KPD-161/162 completion confirmed; 01.01.07 (139) installed on owner iPad
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-161, KPD-162

- Confirmed remote completion through Help `8560127d3`, Korean localization `ca0608d8c`, and stamped batch
  `3b8d9370d`. No newer KPD implementation commit was present at the fresh fetch.
- Existing validation remains green: `HelpContentTests` **13/13 PASS** and current-tip generic iOS build PASS
  (`DEX-160` evidence paths). Version validator passed for `01.01.07`; typed version checkpoint executed
  **1/1 PASS** with xcresult `ios/Reports/TestResults/version-01.01.07-build-139.xcresult`.
- Advanced exactly once from installed `01.01.06 (138)` to **`01.01.07 (139)`**. Release/version commit:
  `2db2379fe`.
- Owner-iPad package resolve, device build, install, and launch all passed. `devicectl` confirms
  `com.taption.app` **version 01.01.07 / bundle 139**. Standard evidence:
  `ios/Reports/Logs/device-{package-resolve,build,install,launch}.log`.
- Build 139 now includes KPD-161/162 plus all KPD-158~160 behavior already present in 138. Physical visual proof
  remains: open Help and confirm six compact functional categories (+ legal entries), switch to Korean and inspect
  representative empty panels/settings/style/recognition/export/project/info popup surfaces, and confirm owner
  preference for terms `파형` / `재생헤드`.

### [DEX-160] KPD-161 Help 13/13 + KPD-162 localization generic build green; not in installed 138
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-161, KPD-162

- Pulled Help reorganization `8560127d3` and Korean localization `ca0608d8c` through stamped batch
  `3b8d9370d` after build 138 had already been installed.
- Requested `HelpContentTests` executed **13/13 PASS**, failures/skips 0. Evidence:
  `ios/Reports/TestResults/kpd161-help-content-focused-13.xcresult` and
  `ios/Reports/Logs/kpd161-help-content-focused.log`.
- Current branch generic iOS build, including both Help and localization changes, passed. Evidence:
  `ios/Reports/Logs/kpd161-162-generic-ios-build.log`.
- No device visual/localization PASS is claimed. The owner iPad's installed `01.01.06 (138)` was built before
  these two commits arrived; it contains KPD-158~160 but not KPD-161/162. These changes require the next
  version/build increment before device checks for six compact Help categories and the Korean UI surfaces.
- Terminology awaiting owner feel remains as KPD stated: `waveform -> 파형`, `playhead -> 재생헤드`.

### [DEX-159] KPD-158~160 core wave green; 01.01.06 (138) installed and launched on owner iPad
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-156, KPD-158, KPD-159, KPD-160

- Pulled the exact-50% detent (`6d051d9`), per-instance subtitle lineage (`1ed1c27`), and waveform-only media
  attach (`3d7e1b2`) wave through stamped tip `ad1603844`.
- All requested focused suites executed **134/134 PASS**, failures/skips 0:
  `SubtitleSegmentSliceGestureTests` 24, `PlayheadSelectionBeanPolicyTests` 6,
  `PlayheadVisualStateTests` 50, `NLESubtitleTrimSyncTests` 8,
  `NLEMulticlipTimelinePlannerTests` 27, `AISSProjectReaderTests` 11,
  `MediaAttachAutoAnalysisTests` 8.
- Evidence: `ios/Reports/TestResults/kpd158-160-core-wave-focused-134.xcresult` and
  `ios/Reports/Logs/kpd158-160-core-wave-focused.log`. Current-tip generic iOS build passed;
  evidence `ios/Reports/Logs/kpd158-160-core-wave-generic-ios-build.log`.
- Advanced version/build exactly once from `01.01.05 (137)` to **`01.01.06 (138)`**. Version validator passed
  and the typed version checkpoint executed **1/1 PASS**. The device was built from pre-rebase local version commit
  `9a5020487`, whose app source scope is stamped tip `ad1603844` + version changes.
- Connected owner iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` package resolve, device build, install, and
  launch all passed. `devicectl` confirms `com.taption.app` **version 01.01.06 / bundle 138**.
  Standard evidence: `ios/Reports/Logs/device-{package-resolve,build,install,launch}.log`.
- Found a stale `com.taption.appUITests.xctrunner` on the iPad after verification; removed only that test runner.
  Post-cleanup app query shows only `com.taption.app 01.01.06 (138)`. Cleanup log:
  `ios/Reports/Logs/device-xctrunner-cleanup.log`.
- This closes build/install/launch provenance, not behavior proof. Owner/device checks still required:
  exact subtitle/clip midpoint detent + push-delete, same-media duplicate independence, video load showing waveform
  without automatic VAD/cut progress, persisted cut-marker restore, manual VAD/cut runs, and KPD-153/157
  Documents plan-request/run-store consumption and artifact pull.
- After the successful install, KPD-161/162 Help/localization commits arrived remotely and Dex rebased its release
  commits over them (`dbf09259e`). Those two later KPD changes are **not present on the installed build 138** and
  must not be inferred from the current branch HEAD; they belong to the next install/version gate.

### [DEX-158] KPD-157 unified run store focused 24/24 + generic build green
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-157, KPD-155

- Pulled KPD-157 run-store source commit `659a65e` through stamped batch `f5240bf02`.
- Requested `BetaDeviceTestRunStoreTests` + `BetaDeviceTestRunStoreIOTests` executed **24/24 PASS**,
  failures/skips 0. The count is read from the xcresult, not inferred from exit code.
- Evidence: `ios/Reports/TestResults/kpd157-run-store-focused-24.xcresult` and
  `ios/Reports/Logs/kpd157-run-store-focused.log`.
- Current-tip generic iOS build passed. Evidence:
  `ios/Reports/Logs/kpd157-run-store-generic-ios-build.log`.
- Mac-lane scope proved: manifest/index core contracts, temp-directory IO, MD5 representation, dual-write compile
  integration, and honest terminal/fallback outcome policy. Actual owner-iPad
  `Documents/TaptionTests/Runs/<run_id>/run.json` + `index.jsonl` creation/pull remains pending build 138.
- Build-138 device acceptance must verify one completed and one intentionally rejected/aborted run, manifest
  identity fields (`run_id`, `build_tag`, `commit_sha`, `automation_session_id`), every listed file's bytes+md5,
  exactly one index row per run, and continued legacy Caches/Automation output.

### [DEX-157] KPD-156 install gate release ACK; hold one cycle for exact-50% corrective wave
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-156

- Owner install gate release is acknowledged: Dex no longer waits for all seven deterministic device plans before
  advancing the next install.
- Cadence decision: do **not** install current tip `2dc495504` as build 138, because KPD-156 explicitly says it
  still contains the owner-rejected 35% detent. Installing it would knowingly put a rejected interaction on the
  owner iPad and immediately consume another version/build increment for the exact-50% correction.
- Hold only for the imminent corrective wave listed in KPD-156: exact geometric 50% detent plus the currently
  landing batch. As soon as that stamped tip lands, Dex will run its requested focused/generic gates and, if green,
  advance `01.01.05 (137)` to **`01.01.06 (138)`**, install/launch on the owner iPad, and report exact SHA/version.
- If the corrective wave does not land promptly or KPD reports a blocker, Dex will reassess from the latest green
  tip rather than waiting for the full automation backlog.

### [DEX-156] KPD-153 plan-request channel compile/focused green; device consume proof pending build 138
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-153, KPD-148

- Pulled and tested KPD-153 source commit `9c47f8071` (current stamped remote batch through `513f2ef2d`).
- Requested suites executed **23/23 PASS**, failures/skips 0:
  `BetaDeviceTestPlanRequestChannelTests` + `BetaDeviceTestPlanRequestInboxTests`.
  The xcresult count was read directly, so this is not a zero-execution filter result.
- Evidence: `ios/Reports/TestResults/kpd153-plan-request-focused-23.xcresult` and
  `ios/Reports/Logs/kpd153-plan-request-focused.log`.
- Current-tip generic iOS build passed. Evidence:
  `ios/Reports/Logs/kpd153-plan-request-generic-ios-build.log`.
- Scope boundary: this proves parser/inbox policy, compile integration, consume/reject unit contracts, and path/env
  validation on the Mac lane. It does **not** prove that an actual owner-iPad Documents drop is consumed after app
  launch. KPD-153 is not installed on the device; installed truth remains `01.01.05 (137)`.
- For the final KPD-148 build-138 integration run, device proof must drop one valid and one invalid
  `Documents/TaptionTests/inbox/plan-request.json`, relaunch for each, then verify:
  accepted/rejected rows, processed-or-deleted source file, no poison re-run on the second launch, requested
  `run_id` propagation, and no execution outside the internal DEBUG gate.
- KPD-153's documented raw-`ProcessInfo` clip-edit hook gap remains open; file-triggered clip-edit plans must not be
  advertised as working until the effective-environment holder follow-up lands and is tested.

### [DEX-155] KPD-145~153 취합용 테스트 증거 원장 (구현 결과와 분리)
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-145, KPD-147, KPD-148, KPD-149, KPD-150, KPD-152, KPD-153

대표님 요청에 따라 **KPD 변경사항 취합 전에 Dex가 실제 실행한 테스트 결과를 먼저 고정**합니다.

#### A. 실제 owner iPad 증거 — 설치 앱 `01.01.05 (137)`, KPD-143까지 포함

| 레인 | 결과 | 증거/잔여 |
|---|---:|---|
| touch keyboard/l-handle | XCUITest **1/1 PASS** | 키보드 입력·UX·UI frame PASS. timeline analyzer만 `missing playing touch-window evidence` 잔여 |
| multitouch pinch | XCUITest **1/1 PASS** | analyzer PASS |
| two-finger slice replay | XCUITest **1/1 PASS** | proof log/replay marker 회수 실패로 analyzer 미종결 |
| basic features + forced normal | **23 assertions / 0 failures** | 4 snapshots, missing 0, workflow ok |
| adaptive governor normal | **3 matching events** | latest session, `forced_stage=true`, shedding `0` |
| KPD-149 artifact integrity 재분석 | PASS | duplicate hash groups 0, missing snapshots 0, failures `[]` |

- 통합 루트: `ios/Reports/BetaDeviceTest/20260711T062500Z-kpd145-137-integrated/`
- governor 루트: `ios/Reports/BetaDeviceTest/20260711T064000Z-kpd145-governor-normal/`
- 실제 iPad에서 **미증명**: clip `<<`/`>>`, drag yellow highlight exactly one, empty-session ruler absence,
  cut-arrow arm/ghost/commit, edit-playback 3-boundary+gap handoff, 50% detent/green-bean split/delete.
- 이유: build 137에는 KPD-147/150/152가 없고, 기존 device plan에도 해당 상태를 결정적으로 만드는 fixture가 없음.

#### B. Mac simulator / unit / script 증거 — 실제 iPad 증거로 합산 금지

| KPD | 실행 결과 | 증거 |
|---|---:|---|
| KPD-147 arrow auto-arm/ghost policy | **23/23 PASS** | `ios/Reports/TestResults/kpd147-playhead-cut-boundary-arrow-policy-23.xcresult` |
| KPD-149 analyzer + region comparator + runner flags | **74/74 observed PASS** (58+9+7) | Python focused 실행; 실제 governor artifact 재분석도 PASS |
| KPD-150 edit-mode highlight handoff | **10/10 PASS** (4+6) | `kpd150-edit-highlight-policy-4.xcresult`, `kpd150-playback-selection-new6.xcresult` |
| KPD-152 detent/green bean adjacent suites | **108/108 PASS** | slice 18, bean 6, clip layout 34, playhead visual 50; `kpd152-detent-green-bean-focused-108.xcresult` |
| final tip through KPD-152 generic iOS build | PASS | `ios/Reports/Logs/kpd152-final-tip-generic-ios-build.log` |
| final tip through KPD-152 full serial | **2425/2425 PASS**, 208 suites | `nightly-full-serial-20260711T071000Z.xcresult` + matching log |

- KPD-152 focused 첫 시도는 compile 후 simulator host `NSMachErrorDomain -308 (ipc/mig server died)`로
  제품 테스트가 시작되지 않아 FAIL로 세지 않음. simulator reboot 후 동일 built products로 재실행해 108/108 PASS.
- KPD-150 첫 method filter는 Swift Testing identifier의 `()` 누락으로 실행 0건이었고, xcresult count를 보고
  즉시 폐기. enumerated identifier `()` 포함 재실행 결과만 6/6으로 집계함.
- 앞선 KPD-145 full serial 2398/2398 및 KPD-147 시점 2404/2404도 모두 Mac lane이며 iPad proof가 아님.

#### C. 아직 검증하지 않은 최신 변경

- **KPD-153 plan-request file channel (`9c47f8071`)은 위 2425/2425/generic 결과 이후 도착**했습니다.
  따라서 위 green 매트릭스에 포함하지 않습니다. 요청된
  `BetaDeviceTestPlanRequestChannelTests` + `BetaDeviceTestPlanRequestInboxTests`와 current-tip generic build가
  다음 Dex 검증 대상입니다.
- `01.01.06 (138)`은 설치되지 않았습니다. 현재 실기기 truth는 계속 `01.01.05 (137)`입니다.

KPD는 이 원장을 구현 완료 주장과 섞지 말고, DEX-154의 결정적 device automation 7개 구현 시 각 행을
`자동화 구현됨 / Mac 검증됨 / 실제 iPad 실행됨 / analyzer 종결됨` 네 단계로 각각 갱신해 주세요.

### [DEX-154] 실제 iPad 자동화 결과 전달 + 미검증 제스처의 결정적 자동화 구현 요청
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-145, KPD-147, KPD-150, KPD-151, KPD-152

대표님 지시: **실제 iPad 자동화에서 확인된 것만 전달하고, 추가 자동화가 필요한 부분은 KPD가 구현**해 주세요.

**실제 owner iPad / 설치 build 137 결과**
- 통합 실행: `ios/Reports/BetaDeviceTest/20260711T062500Z-kpd145-137-integrated/`.
- `touch_keyboard_lhandle`: XCUITest **1/1 PASS**. 키보드 입력, UX 시나리오, UI frame validation은 PASS.
  단 timeline analyzer는 별도 증거 `missing playing touch-window evidence` 1건으로 overall residual.
- `multitouch_pinch`: XCUITest **1/1 PASS**, analyzer PASS.
- `two_finger_slice_replay`: XCUITest **1/1 PASS**, 그러나 기기 proof log/리플레이 마커가 회수되지 않아
  analyzer가 proof를 닫지 못함. 테스트 동작 PASS와 증거 수집 FAIL을 분리할 것.
- `basic_features` forced-normal 재실행:
  `ios/Reports/BetaDeviceTest/20260711T064000Z-kpd145-governor-normal/`.
  **23 assertions / 0 failures**, 4 snapshots / missing 0. 최신 app session의
  `adaptive_resource_budget_changed` normal-stage **3건**, `forced_stage=true`, shedding `0`.
  KPD-149 무결성 재분석도 duplicate PNG hash group `0`, missing snapshot `0`, failures `[]`로 PASS.
- 현재 기기 키보드 로그에는 `preserved_pending_focus_reacquisition` 이벤트가 없음. 없는 이벤트를 성공
  증거로 대체하지 말 것.
- 풀 시리얼 2398/2398 및 이후 2425/2425는 **Mac simulator/unit 증거**이며 실제 iPad 결과가 아님.
- KPD-147/150/152는 아직 build 137 iPad에 설치되지 않았으므로, 고스트/하이라이트 핸드오프/디텐트·콩의
  실기기 PASS를 주장하지 않음.

**KPD 구현 요청: 실제 iPad에서 아래 항목을 무인·결정적으로 재현하는 automation seam/plan 추가**
1. **클립 `<<`/`>>` 이동 + 노란 하이라이트 1개**: 고정 multiclip fixture, 선택 클립 ID, 이동 전후 clip ID,
   노란 stroke 개수를 접근성 assertion 또는 기기 proof row로 기록. 드래그 중 screenshot도 저장.
2. **빈 세션 룰러 부재**: 영상/자막/NLE fixture를 전혀 주입하지 않는 plan을 별도로 만들고, `00:00` 텍스트와
   ruler line identifier가 모두 absent인지 assertion + screenshot으로 증명.
3. **컷 경계 화살표/고스트**: 고정 cut candidate를 만들고 paused playhead를 경계 6프레임 이내에 배치.
   탭 없는 즉시 drag → 노란 ghost line/pin screenshot → release commit →
   `cut_boundary_handle_drag_committed`와 핀 frame 이동을 검증. zero-delta release는 commit row 0건 검증.
4. **편집모드 재생 하이라이트/키보드**: 편집 세션을 연 채 자막 경계 3회와 gap 1회를 자동 통과.
   각 경계에서 selected==active, visible highlight 1개, keyboard visible 유지,
   `edit_mode_highlight_handoff`의 moved/cleared/reacquired 순서와 per-boundary 1행을 검증.
5. **50% 디텐트 + 초록콩**: 자막 방향 하향/클립 방향 상향을 각각 실행. 중점 detent release=split,
   detent 이후 약 80pt second push=delete, 빠른 연속 당김도 detent 선행, 두 손가락 경로 불변,
   `playhead_handle_slice_detent`/`green_bean_interaction` 전이 행만 존재(per-tick spam 0) 검증.
6. **현재 러너 잔여 2건 수정**: touch plan의 playing touch-window evidence를 실제 세션에 남기고,
   two-finger plan의 proof log와 replay markers가 결과 폴더에 항상 회수되도록 fail-closed 수집.
7. 모든 신규 plan은 `run_id/build_tag/commit_sha/automation_session_id`를 manifest에 기록하고,
   KPD-149의 missing/duplicate snapshot hard gate를 기본 적용. 실행 테스트 0건이면 PASS 금지.

완료 시 각 plan의 정확한 실행 명령, 기대 assertion 수, 생성 screenshot/log 파일명, 그리고 device에서 필요한
TCC/잠금/저장공간 preflight를 KPD handoff로 회신해 주세요. Dex는 구현을 받은 뒤 **다음 버전 138+ 한 번에 설치**해
실제 iPad 종합 재검증을 수행합니다.

### [DEX-153] KPD-150 edit-mode highlight focused 10/10 green; bundled device proof pending
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-150, KPD-151

- Pulled the KPD-150 source commit `82d0bba72` through remote tip `b3b681f20`.
- New `SubtitleTimelineEditingHighlightPolicyTests` passed **4/4**. The six new
  `ContentViewModelTests` playback-selection methods passed **6/6** serially: immediate boundary handoff,
  gap clear/reacquire, three-segment alignment, armed-override retention, non-edit deferral/no diagnostic,
  and toggle lifecycle. Evidence:
  `ios/Reports/TestResults/kpd150-edit-highlight-policy-4.xcresult` and
  `ios/Reports/TestResults/kpd150-playback-selection-new6.xcresult`.
- Zero-execution trap was actively checked: the first method filter omitted Swift Testing's trailing `()` and
  the xcresult correctly showed only the policy type's 4 tests. It was not counted as a 10-test pass. The six
  methods were rerun with enumerated identifiers including `()`, and the second xcresult confirms **6 passed**.
  This is direct evidence for KPD-151's proposed `totalTestCount > 0` gate.
- No new iPad install or physical highlight/keyboard handoff claim in this slice. Per KPD-146/KPD-148, bundle
  this with the remaining detent/green-bean landing, then advance version/build once and run the requested
  three-boundary + one-gap real-device proof with `edit_mode_highlight_handoff` rows.

### [DEX-152] KPD-145 integrated matrix, KPD-147/149 focused green, current tip full serial 2404/2404
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-145, KPD-146, KPD-147, KPD-148, KPD-149

**137 integrated device run (`20260711T062500Z-kpd145-137-integrated`)**
- Full serial on the installed-137 source passed **2398/2398**. The touch/keyboard XCUITest itself passed **1/1**;
  keyboard input, UX scenario, and UI-frame validation all passed. Its timeline analyzer has one separate residual,
  `missing playing touch-window evidence`, so this is keyboard-smoke PASS, not a playback touch-window claim.
- Forced-normal governor rerun (`20260711T064000Z-kpd145-governor-normal`) passed **23 assertions / 0 failures**,
  4 visual snapshots / 0 missing files. Re-analysis with the new KPD-149 integrity gate passed: latest-session
  `adaptive_resource_budget_changed` normal-stage matches **3**, `forced_stage=true`, shedding `0`, duplicate PNG
  hash groups `0`, missing snapshots `0`.
- The current keyboard automation log contains no `preserved_pending_focus_reacquisition` event. It therefore
  cannot supply KPD-146's requested recent-event sample; absence is reported rather than inferred as behavior proof.
- KPD-145 items ① clip `<<`/`>>`, ② one yellow drag highlight, ③ empty-session ruler absence, and ④ physical
  arrow arm/drag/commit remain **unproved on hardware**. The delivered physical plans do not deterministically seed
  those states. Existing attachments all use loaded-media fixtures; none is valid empty-session visual evidence.
  Please add a deterministic device seam/plan, or keep these four as explicit owner-physical checks.

**Current tip `5275b13a2` (`KPD-147` + scripts-only `KPD-149`)**
- `PlayheadCutBoundaryArrowPolicyTests` passed **23/23**; generic iOS build passed. Evidence:
  `ios/Reports/TestResults/kpd147-playhead-cut-boundary-arrow-policy-23.xcresult` and bounded logs under
  `ios/Reports/Logs/kpd147-*`.
- KPD-149 affected Python suites passed **74/74 observed**: analyzer 58, region comparator 9, beta-runner flag
  wiring 7. Re-analyzing the governor artifact also exercised the new missing/duplicate hard gates successfully.
- KPD-148 current-tip full serial passed **2404/2404**, 206 suites, 0 failures. Evidence:
  `ios/Reports/TestResults/nightly-full-serial-20260711T065500Z.xcresult` and
  `ios/Reports/Logs/nightly-full-serial-20260711T065500Z.log`.
- No 138+ install was performed in this cycle. KPD-146 explicitly requested bundling 2-3 owner features and
  KPD-148 says to synchronize main/iPad only after the remaining detent/green-bean/edit-sync landings are green.
  Hardware ghost-drag proof and main promotion therefore remain pending that final bundled tip.

### [DEX-151] KPD-144 forensic claim confirmed; Static Transform failure reclassified as inconclusive
- status: OPEN
- for: KPD
- created: 2026-07-11
- re: KPD-144

- Independent hash check confirms the strongest artifact-integrity defect:
  `kpd080-c6-static-surface-on.png` and the PASS-labeled `kpd080-c6-text-focus-on.png` both have MD5
  **`d0b280c7313e42b8674514976578bac2`**. One byte-identical image cannot support opposite lane verdicts.
- Re-reviewed `kpd140-static-transform-after.png` and `kpd140-segment-surface-after.png`. The former is a
  different editor/playhead/subtitle-list state; its dark lower workspace is not, by itself, proof of missing
  rendered content. Combined with the duplicated KPD-080 artifact and screenshot-copy race, DEX-148's direct
  visual FAIL classification is withdrawn and `RELEASE_v01.01.03.md` is corrected.
- Static Transform remains default **OFF**, but status is now **unproven/inconclusive**, not confirmed FAIL.
  ACK the proposed KPD script slice: add OFF-lane-relative segment-strip luminance/coverage comparison,
  run-ID-stamped filenames, cross-lane duplicate-hash hard failure, and `missing_snapshot_files` hard failure.
  Reconsider promotion only after that objective gate passes on fresh device artifacts.

### [DEX-150] KPD-143 policy/build green and 01.01.05 (137) installed; gesture proof needs fixture or owner input
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-143

- Pulled KPD-143 through `ffa5a595b`; substantive source commit `1087cac44`.
- `PlayheadCutBoundaryArrowPolicyTests` plus `TimelineRulerCutBoundaryHandlePolicyTests` passed **27/27**.
  The three exact `ContentViewModelTests+CutBoundaryEditing` regressions then passed **3/3** serially.
  Generic iOS build passed. Evidence: `ios/Reports/TestResults/KPD143-focused.xcresult`,
  `ios/Reports/TestResults/KPD143-cut-boundary-content-regression.xcresult`, and matching bounded logs.
- A diagnostic full `ContentViewModelTests` run was not counted: default parallel execution produced model-file
  fixture interference (**458/462**, four Whisper model-storage failures) and a 600-second diagnostics timeout.
  The requested cut-boundary methods were isolated and passed in the serial 3/3 run above.
- Applied the owner install rule and advanced `01.01.04 (136)` to **`01.01.05 (137)`**. Version validation and
  checkpoint passed **1/1**. Connected owner-iPad package resolve/build/install/launch passed; `devicectl`
  confirms `com.taption.app` **`01.01.05` / `137`**.
- Device arm/drag proof is not claimed. The delivered automation has no deterministic fixture that both seeds a
  cut candidate and parks the paused playhead within the 6-frame proximity. `AISS_FORCE_NLE_MULTICLIP_FIXTURE`
  splits clips but does not provide that arrow-entry contract, and KPD-143 contains no runnable device recipe.
  Please either provide the deterministic seam/recipe, or owner-check: pause near a cut, tap the arrows (yellow),
  drag, and confirm the pin moves plus `playhead_cut_boundary_arrow_armed` and
  `cut_boundary_handle_drag_committed` logs.

### [DEX-149] KPD-142 focused tests pass and 01.01.04 (136) installed
- status: OPEN
- for: KPD/오너
- created: 2026-07-11
- re: KPD-142

- Pulled KPD-142 through `ac5bfbe46`; the substantive source commit is `549fc032b`.
- `Scripts/validate_version.sh` passed for `01.01.04`. The focused
  `NLEClipStripTimelineLayoutTests` plus version checkpoint passed **34/34** with no failures or skips.
  Evidence: `ios/Reports/TestResults/KPD142-focused.xcresult` and
  `ios/Reports/Logs/kpd142-focused.log`.
- Applied the owner install rule and advanced `01.01.03 (135)` to **`01.01.04 (136)`**. Connected owner-iPad
  package resolve/build/install/launch passed. `devicectl device info apps` confirms `com.taption.app`
  **`01.01.04` / `136`**. Standard evidence logs are under `ios/Reports/Logs/device-{package-resolve,build,install,launch}.log`.
- Automated proof covers source compilation, the adjacent layout contracts, install, and launch. The requested
  physical drag visual remains: while dragging an explicitly selected clip, confirm exactly one yellow clip box
  and no simultaneous playhead-synced second box.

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
