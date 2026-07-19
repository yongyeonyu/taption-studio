# test_result.md

## Current verification snapshot

### `01.03.46 (378)` playhead clip selection and theme readability

- Playback and timeline scrub crossings now move the selected NLE clip to the
  playhead clip, so trim arrows appear without an extra tap and do not remain
  attached to the previously selected clip.
- Light themes use dark primary/subtitle text, subdued non-white surfaces and
  palette-aware recent-project, project-browser, special-button and time/frame
  widget colors. Theme swatches expose dark/light/contrast appearance families.
- Connected-iPad focused version, playhead/clip-selection and accent-palette
  tests are `17/17 PASS`, failures `0`, skipped `0`; generic iOS build,
  version validation and `git diff --check` PASS. Evidence:
  `ios/Reports/TestResults/release-01.03.46-378-focused-20260719.xcresult`.
- Connected-iPad device build/install/launch PASS; installed-app readback is
  `com.taption.app 01.03.46 (378)`. Logs:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- Installation does not claim owner-visible playback/theme behavior proof.
  TestFlight archive/upload was not requested.

### `01.02.72 (304)` Subtitle Learning release UI disable

- Owner-approved fast-track `3604e38b6` is applied to the current main layout.
  The System settings entry point and Subtitle Learning sheet are both gated by
  `SubtitleLearningFeature.isEnabled == false`; core and view files remain.
- `git diff --check`: PASS; M5 simulator tripwire `1/1 PASS`; generic iOS
  build-for-testing PASS.
- Connected iPad `01.02.72 (304)` Debug install/launch/readback PASS and the
  Settings → System hidden-entry UI test is `1/1 PASS`. The runner's auxiliary
  CoreDevice diagnostics warning does not change the passing test result.
- TestFlight upload was not requested or performed.
- Evidence: `docs/validation_evidence/subtitle_learning_disable_20260716.md`.

### `01.02.71 (303)` durable Exit-save hotfix

- Connected-iPad logs from `01.02.70 (302)` confirmed that direct Save wrote a
  durable FCPXML, but a later overwrite followed by Exit wrote only a recovery
  backup before reopening the older durable project. This was a durability
  boundary bug, not a Save tap or disk-write failure.
- Dirty video Exit now awaits native FCPXML + sidecar persistence before
  clearing the editor. Save failure blocks the transition and keeps the dirty
  editor open; repeated Exit requests coalesce during the async save.
- Version validation and `git diff --check` PASS. M5 simulator focused suite
  `4/4 PASS`; connected-iPad focused suite `2/2 PASS`; generic iOS
  build-for-testing PASS.
- Connected iPad install/launch/readback PASS at `01.02.71 (303)` Debug. The
  pre-install project directory was copied to
  `Reports/BetaDeviceTest/01.02.70-302-pre-exit-save-hotfix-device-project-backup/`.
- Build/install proof is separate from owner-visible Save → edit → Exit →
  reopen UX proof. TestFlight upload was not requested or performed.
- Evidence: `docs/validation_evidence/durable_exit_save_hotfix_20260716.md`.

### `01.02.61 (293)` low-zoom timeline/subtitle block suppression

- The displayed `0...50%` zoom range now keeps ruler, waveform, playhead and
  navigation surfaces while skipping subtitle and NLE clip blocks, text,
  handles, highlights, hit geometry, subtitle block collection and clip-cache
  construction. Blocks return at `51%`; the triangle-to-maximum editing gate is
  unchanged.
- The v290 A/B-off physical baseline used the 1,800-second / 1,000-subtitle /
  300-clip fixture. At 50% its `LZ1` probe recorded Tier-A p95 `0.02 ms`, Tier-B
  input p95 `305.31 ms`, dropped intervals `45`, body evaluations `403` and
  `subtitle_blocks_visible=true`.
- The recovered v290 A/B-on `LZ1` from the same fixture recorded Tier-B input
  p95 `120.23 ms` (`-60.62%`), input max `202.04 ms` (`-34.08%`) and body
  evaluations `379` (`-5.96%`) with `subtitle_blocks_visible=false`. This is a
  material tail-latency improvement, but dropped intervals stayed `45` and the
  longest stall increased from `304.75` to `317.31 ms`; verdict remains `OPEN`.
- Final `01.02.61 (293)` validation: version and diff checks PASS, flag tests
  `12/12 PASS`, generic iOS app+test build and generic Release PASS, connected-
  iPad focused policy/cache suite `107/107 PASS`, failures `0`, skipped `0`.
  The hidden path proves 10,000 subtitle resolutions invoke the block builder
  `0` times and 10,000 NLE clip resolutions perform cache rebuild/hit `0/0`.
- Connected-iPad install/launch/readback PASS at `01.02.61 (293)` Debug. The
  final-v293 performance runner did not return its JSON/PNG, so the recovered
  timing above is the same-build v290 A/B pair rather than a v293 measurement;
  Mac-side visual review is not claimed. Owner-visible 0...50% disappearance,
  51% return and finger-drag feel remain the final tactile/visual gate.
- Evidence:
  `docs/validation_evidence/low_zoom_block_suppression_20260716.md`. No
  TestFlight upload is claimed.

### `01.02.70 (302)` phase1 iPad multiscene Exit candidate

- The original connected-scene-only cleanup missed hidden open sessions. A
  disconnected secondary could not be destroyed until it was foreground-active;
  activating it also displaced the retained hosting scene unless that scene was
  explicitly restored after cleanup.
- Exit now snapshots every open session, retains one hosting session, activates
  and destroys all secondaries sequentially through public scene APIs, then
  restores the retained session. `Darwin.exit` and private suspend APIs remain
  absent. The iPad target declares usable multiwindow and all-iPad-orientation
  support while the iPhone orientation mask remains unchanged.
- Version validation and `git diff --check` PASS. The final `main` integration
  suite covering AppExit, Pad/Phone orientation, version, low-zoom visibility,
  zoom-state and widget-input fencing is `45/45 PASS`; generic iOS app+test
  build-for-testing PASS. The narrower phase1 pre-merge suite was `14/14 PASS`.
- M5 simulator real two-session UI gate: `1/1 PASS`. Connected iPad
  `01.02.70 (302)` install/readback PASS and physical two-session Exit UI gate:
  `1/1 PASS`. The gate proves `open sessions 2 -> 1`, one destruction request,
  no destruction error, retained app foreground, hidden-window pill absent and
  exactly one Taption app-switcher card. The retained-home screenshot was
  exported from the xcresult and reviewed on the Mac.
- Evidence:
  `docs/validation_evidence/ipad_multiscene_exit_cleanup_20260716.md`.
  TestFlight upload was not requested and is not claimed.

### `01.02.56 (288)` read-only timeline dismiss-loop hotfix

- The connected-iPad v287 incident log captured five one-second
  `dismiss_active_subtitle_editor` cycles while the editor was already normal,
  each followed by global keyboard responder resign/reacquire churn. The
  selected subtitle ID remained stable until editor Exit.
- `SubtitleFrameTrackView` now dismisses on read-only zoom enforcement only
  when an actual subtitle editing or keyboard-preservation context exists.
  Selection/popup/drag cancellation below the editable zoom threshold remains
  unchanged.
- Version validation and `git diff --check` PASS. Connected-iPad focused
  `TimelineZoomStateTests` are `19/19 PASS`; generic app+test compilation and
  generic Release PASS.
- Connected-iPad final Debug build/install/launch/readback PASS at
  `01.02.56 (288)`. Controlled fit-to-view session
  `5007154D-6502-4C80-8A6A-471FF5156373` kept the render width at `1366`, with
  normal-mode dismiss requests `0` and responder resigns `0`. Its unrelated
  shared `edit_mode_probe` failure does not expand this into a full basic-plan
  PASS. Original-project owner-visible observation remains separate. Evidence:
  `docs/validation_evidence/read_only_timeline_dismiss_loop_20260715.md`.
- No TestFlight upload is claimed.

### `01.02.55 (287)` fixed-center playhead widget sync hotfix

- Fixed the owner-reported regression where Play caused the green bean,
  time/frame widget and subtitle-preview widget to leave the viewport together.
  The narrow live frame had been projected through the playback-start offset
  even though the shipping timeline keeps the playhead fixed and moves content
  underneath it.
- Version validation, `git diff --check`, generic iOS app+test compilation and
  generic Release PASS. M5 focused overlay-position/playback-boundary/panel
  suite: `25/25 PASS`, failures `0`, skipped `0`.
- Connected-iPad final Debug build/install/launch/readback PASS at
  `01.02.55 (287)`. The 1,800-second / 1,000-subtitle / triangle-scale-225
  fixture completed 16 seconds of actual playback to frame `475`, status ok,
  workflow failures `0`; two 1366×1024 snapshots were generated status ok.
- Physical XCTest did not start because Xcode waited 282 seconds for workers to
  materialize. CoreDevice also failed to return the generated snapshot PNGs and
  auxiliary automation log, so Mac-side visual inspection is not claimed. The
  corrected binary is installed for immediate owner-visible confirmation.
  Evidence: `docs/validation_evidence/playhead_widget_sync_hotfix_20260715.md`.

### `01.02.54 (286)` playback subtitle-boundary root isolation

- Cherry-picked KPD `65b6065ab` as `10abeb514`. Dex review hardened the editor
  panel consumer so a live bus transaction replaces stale root selection and
  visible-target state, including the bus-active-with-`nil` case, and returns to
  root ownership on pause/media change.
- Generic iOS Debug/Release, version validation and `git diff --check` PASS.
  Connected-iPad focused tests are `23/23 PASS`; final Debug
  build/install/launch PASS at `01.02.54 (286)`.
- Final 1,800-second / 1,000-subtitle / 300-clip proof has `35/35` case records,
  missing `0`, D1 rebuild case IDs none, STEP1 failures none, maximum `120Hz`
  and C2/C3 thermal nominal.
- C2 v285→v286 is Tier A `2.97→3.01 ms`, Tier B `119.02→117.14 ms`, dropped
  `1,100→1,099`, body eval `3,476→3,483`. C3 is Tier A `2.93→2.78 ms`, Tier B
  `150.09→152.53 ms`, dropped `148→150`, body eval `495→505`. These are
  effectively unchanged, so existing Tier-B frame-health remains OPEN and no
  performance gain is claimed.
- Runtime producer evidence captured 45 localized playing transitions with
  explicit root publishes `0`, suppressed `45`, bus publishes `45`, and
  edit-mode handoffs `45/45 ok`. The C2/C3 harness intentionally preserves edit
  selection, so normal-playback-only body-eval savings and real-finger visual
  feel are not inferred. Evidence:
  `docs/validation_evidence/playback_boundary_hitch_20260715.md`.

### `01.02.53 (285)` off-main Whisper launch hydration

- Cherry-picked KPD content commit `a3b9fcb45` as `7a13be5c7`. The real Swift
  compiler exposed an actor-isolation error in the build-unverified patch;
  disk-only restore helpers are now explicitly `nonisolated`. Repeated launch
  hydration is coalesced and an older detached snapshot is discarded if model
  storage changes while the scan is active.
- Final M5 simulator focused gates are `10/10 PASS`; generic Debug/Release,
  strict-concurrency compilation, version validation and `git diff --check`
  PASS. Connected-iPad build/install/launch/readback PASS at `01.02.53 (285)`.
- A real 598 MiB Large Multilingual install produced `app_launched -> editor
  screen = 0.125 s` and `app_launched -> SHA verified/menu populated = 0.687 s`.
  The screen-view event preceded completion of the detached full-directory
  digest; async menu restore reported one installed and checksum-verified
  `large_multilingual` model.
- Physical Large recognition PASS. The 69.906-second Core ML prewarm retained
  UI responsiveness, recognition reused the prepared model with effectively
  zero prepare wait, and five non-empty live subtitles appeared 3.192 seconds
  after recognition start and were editable.
- Physical integrity recovery PASS: a deliberately wrong install-metadata SHA
  was reported as `checksum_mismatch_model_count=1` and
  `checksum_mismatch_repaired_model_count=1`; the on-device metadata returned to
  canonical SHA `097c5bf2290cd278...` without removing the model from the menu.
- The current 1,800-second / 1,000-subtitle / 300-clip matrix recorded all
  `35/35` cases, missing `0`, D1 rebuild regressions `0`, scrub STEP1 contract
  failures `0`, maximum refresh `120Hz`, thermal nominal. Its existing proxy
  gate remains `PASS 0 / OPEN 35`: launch/edit Tier-B frame-health and manual
  finger-to-photon proof are not converted to PASS by this launch-only change.
- Physical `XCTApplicationLaunchMetric` was blocked before execution by
  `Timed out while enabling automation mode`; no direct comparison to the
  historical `0.806 s` XCTest baseline is claimed. Evidence:
  `docs/validation_evidence/whisper_launch_hydration_20260715.md`.

### `01.02.51 (283)` 30-minute / 1,000-subtitle felt-latency matrix

- Implemented the 35-case Tier A/B/C device matrix and deterministic analyzer.
  Final connected-iPad proof contains `35/35` unique records with no missing or
  duplicate IDs; focused physical tests are `18/18 PASS`, analyzer tests `2/2
  PASS`, and generic Debug/Release plus `git diff --check` PASS.
- Result is `PASS 0 / OPEN 35`; 24 cases have the decisive signal “Tier A p95
  under 8.33 ms while Tier B drops display intervals.” `TimelineViewportCanvas`
  is the top body-evaluation surface in every counted case.
- Cold A2 is `9.90 ms`. C2 real 60-second playback records Tier A p95 `2.93 ms`,
  Tier B p95 `116.81 ms`, `1,094` dropped intervals and CPU p50/p95
  `84.0/96.0%`. H1 five-minute and H2 1,800-operation streams stay thermal
  nominal but record `1,449/1,475` dropped intervals.
- Runtime regression findings: D1/D2/D3 mid-scrub root `videoState` publishes
  `14/21/19`, D4 release publishes `2`, and E8 gap-add performs one D1 full
  rebuild. Split/merge/delete rebuild counts remain `0/0/0`.
- Two physical XCUI attempts were blocked before test execution by iPad UI
  automation-mode enablement timeouts. Real gesture/high-speed-camera behavior
  therefore remains OPEN and is not inferred from the internal proxy.
- Evidence: `docs/validation_evidence/editing_latency_matrix_20260715.md` and
  `ios/Reports/BetaDeviceTest/01.02.51-283-editing-latency-matrix-35case-final/`.
- Installed/read-back app is `01.02.51 (283)` Debug. No TestFlight upload is
  claimed.

### `01.02.48 (280)` KPD interaction micro-optimization migration

- Cherry-picked only the four requested content commits from
  `origin/kpd/consolidated-20260715`: boundary cut-count memoization, move-log
  field deferral, cold-p95 owner audit and interaction-path audit. Merge scaffold
  commits and the separate move cursor-constraint cache candidate were not
  imported or implemented.
- M5 simulator `SubtitleBoundarySnappingTests`,
  `SubtitleFrameTrackGestureManagerTests`, `SubtitleTimelineRowsTests` and
  `SubtitleTimelineRowsSingleEdgeTests`: `168/168 PASS`, failures `0`, skipped
  `0`; xcresult `Test-Taption-2026.07.15_12-49-57-+0900.xcresult`.
- Generic Debug/Release, version validation and `git diff --check` PASS.
  Connected-iPad build/install/readback PASS at `01.02.48 (280)`.
- Accepted device session `2F6FBC29-92F8-430A-80AC-A9A89E6B5A8D` used the
  1,800-second / 1,000-subtitle / 300-clip fixture. Triangle p95 values were
  boundary length `5.412 ms`, whole-subtitle move `5.210 ms`, edit-mode move
  `5.217 ms` and edit-mode boundary length `5.425 ms`; all passed the `8.33 ms`
  frame budget. Maximum refresh was `120Hz`, zoom failures `0`, triangle failures
  `0`, the subtitle document stayed unchanged, D1 supported rebuilds stayed
  `0/0/0/0` and the intended fallback remained `1`.
- The old `01.02.41` historical values were `4.797 / 4.960 / 4.979 / 5.037 ms`.
  Because the comparison spans many intervening commits and the candidate ran
  immediately after a separate 120-codec Encoder device load, it is not a controlled A/B and
  does not demonstrate the expected micro-gain. The evidence closes behavior
  equivalence and frame-budget safety only.
- A first attempt after app reinstall correctly failed the fixture gate because
  the old app container had been replaced (`media_file_exists=false`, 24 fallback
  subtitles). It produced no performance samples and is excluded. Accepted proof:
  `ios/Reports/BetaDeviceTest/01.02.48-280-kpd-interaction-microopts-restaged-30m-1000/`.
- Cold p95 remains intentionally OPEN at `9.632 ms`. The synchronous lane does
  not collect dropped-frame time series or real-finger touch-to-photon evidence;
  no TestFlight upload is claimed.

### `01.02.47 (279)` KPD optimization gate and scrub-videoState coalescing

- All nine KPD optimization/test commits are present. God-object STEP 1 routes
  waveform and timeline-navigation mid-scrub positions through
  `silentVideoState` plus `playTimePublisher`; committed `@Published videoState`
  stays frozen until release. The bridge line, localized playhead overlay and
  interactive slice all render from the same live frame.
- Final iPad Pro 11-inch (M5) simulator focused gate: `161/161 PASS`, failures
  `0`, skipped `0`, xcresult
  `Test-Taption-2026.07.15_11-43-55-+0900.xcresult`. Final connected-iPad gate,
  excluding one checkout-source inspection and one unbundled host fixture test:
  `159/159 PASS`, failures `0`, skipped `0`, xcresult
  `Test-Taption-2026.07.15_11-44-55-+0900.xcresult`.
- Highest-risk live-VAD processor proof runs the real serial PCM pipeline on the
  connected iPad: five ordered buffers, `+6 dB` gain, file frame count, duration,
  converter/VAD consume and finalize ordering all match. Dedicated physical
  result: `1/1 PASS`, xcresult
  `Test-Taption-2026.07.15_11-40-57-+0900.xcresult`. A live person speaking into
  the microphone through final Speech transcription remains a manual input gate.
- Burned export physical tests pass `38/38`, including 30 unique cues through the
  actual AVAssetExportSession path, canonical/on-demand pixel-profile parity,
  DEX-001 upright/non-mirrored checks, and an enforced resident LRU count of
  `24`; xcresult `Test-Taption-2026.07.15_11-50-08-+0900.xcresult`. This closes
  the bounded-cache and short-fixture end-to-end path, not a 30-minute RSS trace.
- After the final test-seam review, the combined live-VAD, binary-cache and
  burned-export addendum passed `40/40` on both the connected iPad and the M5
  simulator. Final xcresults are
  `Test-Taption-2026.07.15_11-53-57-+0900.xcresult` and
  `Test-Taption-2026.07.15_11-53-02-+0900.xcresult` respectively.
- Combined waveform/VAD cache proof rejects a legacy v1 JSON payload by magic,
  regenerates `TPWVAD01` v2 binary and round-trips peaks, ranges, duration and
  detector provenance. APM whole/chunked output remains identical.
- Connected-iPad basic automation separately passed waveform load, playhead seek,
  global-canvas scrub, playback start/stop, `120Hz`, dropped frames `0` and
  playhead desync `0`. Its unrelated edit-mode probe failed because the short
  fixture had no paired subtitle and generated overlapping synthetic rows, so
  the full basic plan is not claimed as PASS. Evidence:
  `ios/Reports/BetaDeviceTest/01.02.47-279-kpd-basic-scrub-vad/`.
- `git diff --check`, version validation and final generic Debug/Release builds
  PASS. Connected-iPad build/install/launch/readback PASS at `01.02.47 (279)`.
  No TestFlight upload or real-finger touch-to-photon claim is made.

### `01.02.46 (278)` source responsibility refactor, warning cleanup and KPD export policies

- Current-main Subtitle Learning revalidation PASS: M5 simulator requested
  learning plus D1/index/gesture/frame-grid/undo/SRT/FCPXML slice `182/182`,
  Settings → Subtitle Learning → Correction Note XCUI `1/1`,
  AISS read-only Python compact/fit parity `5/5 + 1/1` with receipt
  `686420b508d18d58bda37be6a5c1bc09c59dbc6c1f71af92b7b613f6d71d1822`,
  and installed `01.02.46 (278)` connected-iPad spelling/translation/grammar
  probe all `changed=true`. Generic Debug/Release builds PASS.
- Release warning audit reduced `46` emitted warnings across `13` owners to
  `0`. The fixes cover actor isolation, Sendable transfer, deprecated APIs,
  asynchronous lock usage, adaptive-governor initialization, and owned audio
  buffer snapshots.
- Oversized NLE editing, project import, playback, Whisper recognition,
  timeline render/cache, waveform loading, keyboard navigation, and trackpad
  touch code is separated by responsibility. Project Photos identifier
  normalization is now a pure policy with direct tests; product behavior and
  the D1/frame-grid seams are unchanged.
- Review-time regressions fixed: an explicit invalid Whisper manifest/proof can
  no longer bypass validation through the built-in pinned catalog, and subtitle
  packaging no longer strips an internal sentence period by normalizing each
  generated chunk twice.
- The final KPD consolidated export branch is merged. Xcode review fixed its
  missing `VideoToolbox` test import, default-actor isolation warnings, unsafe
  delay tuning, overflow-prone bitrate conversion and invalid output dimensions.
  Connected-iPad thermal/HEVC policy tests pass `16/16` in
  `Test-Taption-2026.07.15_10-45-20-+0900.xcresult`. These files are the reviewed
  device-free policy candidate; the documented burned-export AVAssetWriter
  pipeline migration remains intentionally unshipped.
- Connected-iPad focused results: NLE `85/85`, project import `45/45`, playback
  `67/67`, timeline/waveform/project-policy `100/100`, Whisper/menu/VAD `91/91`,
  keyboard/trackpad policy `250/250`, and final merged subtitle-index/splice
  `25/25` PASS. Latest xcresults:
  `Test-Taption-2026.07.15_10-22-44-+0900.xcresult` and
  `Test-Taption-2026.07.15_10-24-34-+0900.xcresult`, plus final-merge result
  `Test-Taption-2026.07.15_10-33-43-+0900.xcresult`.
- M5 simulator source-inspection plus Whisper gates PASS: `91/91` and
  `271/271 + 1/1`; xcresults
  `Test-Taption-2026.07.15_10-19-33-+0900.xcresult`,
  `Test-Taption-2026.07.15_10-20-11-+0900.xcresult`, and
  `Test-Taption-2026.07.15_10-21-57-+0900.xcresult`. The physical-device run of
  repository source-inspection tests is not a behavior failure: those tests
  cannot read checkout files from the app sandbox and were excluded from the
  final physical policy gate.
- `git diff --check`, version validation, TaptionSubtitlePolicy `6/6`, and final
  generic Debug/Release builds PASS with no emitted warnings. Connected-iPad
  Debug build/install/launch/readback PASS at `01.02.46 (278)`. This proves the
  build and automated policy paths; no new real-finger UX or TestFlight upload
  is claimed.

### `01.02.43 (275)` cold timeline top-N and triangle-zoom interaction proof

- Connected-iPad 1,800-second / 1,000-subtitle / 300-clip candidate reduced
  same-instrumentation cold p50/p95/max from `11.001/12.120/13.853 ms` to
  `9.446/9.542/9.901 ms`; p95 improved `21.3%` but remains above the `8.33 ms`
  120-Hz cold budget, so the workflow's sole assertion failure is intentional.
- Timeline-row p95 fell `4.960 -> 2.538 ms` after removing formatted silence-ID
  allocation/parsing and reserving output capacity. A frame-index offset-map
  follow-up regressed cold p95 to `10.091 ms` and is not present in final source.
- Triangle-zoom p95: subtitle length `4.797 ms`, subtitle drag `4.960 ms`, edit
  entry `0.035 ms`, text input `0.002 ms`, edit-mode drag `4.979 ms`, edit-mode
  length `5.037 ms`; all six computation lanes are below `8.33 ms`. This is
  physical-device model/gesture-engine evidence, not SwiftUI-focus or
  real-finger touch-to-photon proof.
- D1 supported timing/cancel/delete/add full rebuilds are `0/0/0/0`; intended
  unsupported fallback is `1`. Maximum refresh `120Hz`, zoom failures `0`.
  CPU/RSS series and dropped-frame counter were not collected by this
  synchronous lane and are not inferred from earlier playback sessions.
- Historical silence-ID parity plus timeline rows/sorted-hint/playback sync/
  subtitle index/timeline-cache splice focused tests, version validation,
  generic Debug/Release builds and connected-iPad `01.02.43 (275)` Debug
  install/launch/readback PASS. Focused result: `153/153 PASS`, failures `0`,
  skipped `0`, xcresult `Test-Taption-2026.07.15_08-25-56-+0900.xcresult`. No
  TestFlight upload is claimed.
- Proof boundary: the installed `01.02.43` contains the accepted row candidate
  but predates the final rebase over nine unrelated `main` performance commits.
  The exact integrated source passed focused and generic Debug/Release gates but
  was not reinstalled under the same version; next install is `01.02.44 (276)`.
- Evidence:
  `docs/validation_evidence/timeline_cold_performance_20260715.md`.

### `01.02.38 (270)` Subtitle Learning post-integration review

- All merged KPD feature work remains enabled. Review hardening added canonical
  ISO 639-3/path and payload validation for custom policies, permanent bounded
  correction-suggestion persistence, off-main revision-gated training and
  correction, stale translation rejection feedback, standalone-FCPXML marker
  reset, minimum-duration validation and a built-in-policy recovery toggle.
- iPad Pro 11-inch (M5) simulator combined learning/D1/index/gesture/
  frame-grid/undo/SRT/FCPXML gate: `183/183 PASS`, failures `0`, skipped `0`.
  xcresult: `Test-Taption-2026.07.15_04-29-04-+0900.xcresult`.
- Generic Debug and Release builds plus `git diff --check` PASS. The final
  Debug log contains no new Subtitle Learning/Word Correction/custom-policy
  concurrency warnings; only retained unrelated warnings remain.
- Source-only review: no connected-device reinstall, version bump, archive or
  TestFlight upload is claimed. Existing `01.02.38 (270)` physical framework
  proof remains the device truth.

### `01.02.38 (270)` Subtitle Learning / Correction Note integration

- KPD's 14-commit feature branch is integrated with post-STT opt-in correction,
  Settings navigation, shipped policy availability, persistent edit-derived
  suggestions, lint highlighting, learning guidance and bilingual SRT/FCPXML.
  Custom activation is fail-closed behind validation, enablement and the pinned
  Python/Swift parity receipt.
- AISS remained read-only. Compact-character and fitted-policy fixtures are
  byte-identical across Python/Swift; receipt SHA-256 is
  `686420b508d18d58bda37be6a5c1bc09c59dbc6c1f71af92b7b613f6d71d1822`.
- iPad Pro 11-inch (M5) simulator focused learning plus adjacent timeline/
  frame-grid/undo suites `147/147 PASS`; Settings → Subtitle Learning →
  Correction Note `1/1 PASS`.
- Generic Debug/Release builds, version validation, `git diff --check` and
  connected-iPad Debug install/launch/readback PASS at `01.02.38 (270)`.
- Connected-iPad framework probe PASS with changed output for `UITextChecker`
  spelling, installed Korean→English Translation and available Foundation
  Models grammar rewriting. Evidence:
  `ios/Reports/Automation/20260715-035156-subtitle-learning-probe-final-latest.jsonl`.
- Physical XCUI navigation was blocked before assertions by the repeated Xcode
  Automation Mode enablement timeout. No TestFlight upload is claimed. Optional
  MLX P3 is deferred to its own license/resource-gated batch.

### `01.02.35 (267)` KPD R1/R5 and D1 device gate

- Connected-iPad Debug install/launch/readback PASS at `01.02.35 (267)`.
- Dex focused splice/row/index/slice/frame-grid/undo suites `66/66 PASS`;
  generic Debug and generic Release builds PASS.
- Forced-cold timeline p95 improved from the v33 `12.090 ms` baseline to
  `11.212 ms` with 1,000 subtitles / 2,000 rows; refresh stayed `120Hz` and all
  five zoom checks passed. The cold `8.33 ms` target remains OPEN.
- DEBUG device probe recorded supported timing/cancel/delete/add full rebuilds
  `0/0/0/0`, and the intended unsupported fallback rebuild `1`.
- Evidence:
  `ios/Reports/BetaDeviceTest/01.02.35-267-kpd-d1-splice-probe-30m-1000/`.
- Actual-finger two-finger/handle detent feel remains OPEN; no archive or
  TestFlight upload is claimed for build `267`.

- date: `2026-07-16`
- current source/device candidate: `01.02.70 (302)` with the iPad multiscene
  Exit cleanup integrated over the `01.02.61` low-zoom block suppression.
- current release-source checkpoint: `01.02.70` at Git `HEAD`; low-zoom block
  suppression checkpoint `56fc2dd7a`; read-only dismiss-loop checkpoint
  `044709fec`;
  fixed-center playhead-widget checkpoint `c056cc8de`; language-policy checkpoint
  `61105025f`; editor-windowing checkpoint `12b603fff`; waveform-isolation checkpoint
  `f723c682b`; LoRA candidate checkpoint `7b9bc8d5d`; interaction-performance
  checkpoint `c14da0081`; static-preparation checkpoint
  `06bc7f367`; functional STT2 handoff checkpoint `a02f26a05`
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- connected iPhone: `C44AF739-127D-572D-AD83-417C7E879045`
- installed app checkpoint: `01.02.70 (302)` Debug on iPad,
  install/test/readback PASS.
  iPhone remains at `01.02.23 (255)`.
- validated candidate: `01.02.70 (302)` for the physical iPad two-session Exit
  cleanup; `01.02.61 (293)` retains low-zoom block-suppression focused physical
  tests `107/107`, generic builds and install/launch/readback while its owner-
  visible finger feel remains separate; `01.02.56 (288)` retains the read-only
  timeline dismiss-loop focused
  physical tests, build/install and controlled fit-to-view runtime;
  `01.02.55 (287)` retains the fixed-center playhead-widget automated proof;
  `01.02.33 (265)` retains editor/timeline viewport windowing and cold timeline
  structural reduction; `01.02.31 (263)` retains Release install, waveform/P2/P3 and
  LoRA active/candidate separation; the unchanged
  `01.02.28` current-iPad interaction A/B; `01.02.27 (259)` for playback A/B;
  `01.02.25 (257)` for the
  STT2/video-analysis/codec lanes;
  `01.02.14 (246)` remains the retained large-project cut/popup baseline
- next physical gate: owner-visible 0...50% block disappearance/51% return and
  finger-drag feel, original-project fit-to-view confirmation,
  actual external-keyboard input, direct finger/two-finger feel, Home/lock
  background completion, iPhone codec/STT2 and oldest-device performance proof
- next iPad/iPhone physical install: `01.02.71 (303)` or later
- release note: `docs/release_notes/RELEASE_v01.02.70.md`
- completed baseline:
  `docs/validation_evidence/current_candidate_proof_v01.01.65.md`
- live queue: `docs/planning_queue/ACTION_ITEMS.md`

### Source-only language policy `01.02.00`

- AI canonical manifest/registry/Korean LoRA/Korean DL/generic/symbol JSON is
  vendored byte-for-byte. Bundle SHA-256 is
  `efbcab2136e186e93e9384fbd2c1eee4a58b45d46b0c9b7a2c3f3071bd7b02ad`.
- Promoted source is the completed `52/52` corpus: `30,240` unique truth rows,
  `194` media, `707` windows, source revision
  `55cf75c11ca95f64e4f83e3cedae62af3544074e929e992dbe310d99bc1c9e3f`,
  and Korean lexicon counts `40/40/32` for preferred/avoid/context.
- Python canonical byte/hash/routing parity PASS; Python tests `2/2 PASS`;
  Swift Package tests `6/6 PASS`; generic iOS Debug build PASS. Help and FCPXML
  manifest identities point to `01.02.00` and the same bundle hash. Runtime
  auto-replace remains disabled.
- No physical device was reinstalled for this source-only transfer. Help and
  Korean/non-Korean Auto Caption behavior proof remain OPEN.
- Evidence:
  `docs/validation_evidence/language_policy_bundle_01_02_00_20260715.md`.

### Prior source-only language policy `01.01.00`

- AI canonical manifest/registry/Korean LoRA/Korean DL/generic/symbol JSON is
  vendored byte-for-byte. Bundle SHA-256 is
  `a3c30b3adaacaff2d8e51d2a4b4a92c3b1182e0ecbfe4af32f5df2e9ed4dbd48`.
- Swift routing loads `kor_lora+kor_dl` only for `ko`, `ko-KR`, `kor` and
  `korean`; unknown/non-Korean routes to `generic_policy` without a Korean
  lexicon. Generic character limits are 1.5x while timing/cut priority remains
  shared. The all-language symbol policy removes only one terminal ASCII period
  per subtitle line.
- Python canonical byte/hash/routing parity PASS; Python tests `2/2`, Swift
  Package tests `6/6`, focused iPad simulator app tests `25/25`, version check,
  generic Debug and generic Release builds PASS. Implementation commit:
  `61105025f`.
- Help and FCPXML manifest now point to `01.01.00` and the same bundle hash.
  No device was reinstalled for this source-only policy batch; current-session
  Korean/non-Korean Auto Caption behavior proof remains OPEN.
- Evidence: `docs/validation_evidence/language_policy_bundle_01_01_00_20260714.md`.

### `01.02.33 (265)` editor/timeline viewport windowing

- Same connected iPad, same 1,800-second / 1,000-subtitle / 300-clip fixture:
  flag-off session `687FC48D-F17A-4329-8A57-4F640CA133B7`, final flag-on session
  `AAD279D9-7CBB-49B5-8931-5175161D1696`.
- Editor rows materialized `2,000 -> 75` (`-96.25%`). Timeline subtitles during
  movement fell `27/14/7/7/7 -> 11/6/3/3/3` and equaled visible counts at every
  triangle-to-maximum zoom sample.
- Cold timeline p50/p95/max improved
  `13.323/13.793/15.037 -> 11.978/12.090/12.739 ms`; the structural change clears
  the `2%` adoption gate but cold p95 remains above `8.33 ms`, so that residual is
  OPEN for one later profiler top-N micro-optimization batch.
- Boundary-drag p95 stayed `5.069...5.336 ms`, below the 120Hz `8.33 ms` budget;
  device maximum refresh remained `120Hz`.
- Focused regressions, version validation, generic iOS build, Release build and
  connected-iPad Debug install/launch PASS. The device workflow final status is
  expected `failed` solely because the new cold p95 assertion is not yet met.
- Evidence:
  `docs/validation_evidence/editor_viewport_windowing_20260714.md`.

### Post-`01.02.31` source-only iPhone background Auto Caption prewarm fix

- Latest iCloud artifact: `TaptionLogs-20260714-122104.txt.gz`, app
  `01.02.23 (255)`, iPhone/iOS `26.5`.
- `BGContinuedProcessingTask` registration/submission/start PASS, CPU + Neural
  Engine compute policy PASS. The run stopped at progress `0.333` on
  `whisper_menu_model_prewarm_await_started`; a new process/session launched
  about ten minutes later without prepare, STT, VAD, expiration or cancellation
  completion.
- Current source disables passive Phone prewarm and routes recognition through
  recognition-owned direct preparation. Pad cache-hit prewarm remains supported
  at `.utility` priority. Continued-analysis progress reports five actual
  preparation milestones before packet progress begins.
- iPhone 17 Pro Max / iOS 26.5 simulator focused tests `6/6 PASS`; version,
  generic iOS and Release builds PASS. Current physical iPhone is unavailable,
  so install plus Home/lock/app-switch completion remains OPEN and does not count
  as device behavior proof.
- Evidence:
  `docs/validation_evidence/iphone_background_autocaption_prewarm_20260714.md`.

### `01.02.31 (263)` waveform owner, P2/P3 and LoRA candidate

- Existing app-log correlation named root SwiftUI waveform invalidation fan-out
  as the post-C116 owner. Commit `f723c682b` isolates large waveform snapshots in
  a leaf store; no new signposts were added.
- 30-minute/1,000-subtitle current-iPad P1 heartbeat p95/max improved
  `58.21/97.13 -> 45.24/74.77 ms`. Dense playback post-waveform CPU
  p50/p95/max is `40.4/59.6/59.6%`, display/observer `120/120Hz`, drops `0`,
  pressure `normal`.
- P2 detached composition `clip_delete`: total `55 ms`, main apply `2 ms`.
  P3 starts cut analysis from partial waveform in `7...14 ms`, not final load.
- LoRA `1.1.0` candidate canonical SHA is `5c72cae…`, progress `8/52`; candidate
  ready/release/auto-replace are false. Active runtime and Help remain
  `1.0.0 / c32ba642…`. All four transferred artifact hashes match; package and
  connected-iPad Help tests PASS.
- Waveform/P3 connected-iPad tests `5 PASS`; NLE/frame-grid connected-iPad tests
  `8 PASS`; generic/Release builds and Release iPad install/launch/readback PASS.
- Archive/export/upload PASS. IPA SHA-256
  `48300c1838c9decfb3c0fc68eabe2d32e25aad05f8998d14121b5c66bbc26ba7`;
  App Store Connect `VALID / INTERNAL_ONLY`, delivery UUID
  `20243e51-a8a0-4284-ae70-8e714fc83b32`.
- Evidence: `docs/validation_evidence/post_c116_waveform_owner_20260714.md` and
  `ios/Reports/BetaDeviceTest/01.02.30-262-*-30m-1000/`.

### `01.02.29 (261)` release-metadata alignment

- The active-release audit found the app fallback build constant still at
  `259` while Xcode, archive and installed metadata were `260`. The fallback,
  version test and all Xcode configurations now agree on `01.02.29 (261)`.
- Focused version test, version validation, active-release snapshot audit and
  generic/Release builds PASS. No performance owner code changed after the
  `01.02.28` connected-iPad interaction automation.
- IPA SHA-256
  `4e21b9676432cf51b174bca8ec5ba2369fc10e3cd5e1ce92e81cccee9ee9cfd3`;
  App Store Connect `VALID / INTERNAL_ONLY`, delivery UUID
  `0a8bfa82-4bee-4059-8898-89dffd482abd`. Connected-iPad Release
  install/launch/readback PASS for `com.taption.app` / `01.02.29 (261)`.

### `01.02.28 (260)` 30-minute/1,000-subtitle interaction proof

- Connected-iPad fixture: 1,800 seconds, exactly 1,000 real SRT captions, 300
  synthetic clip blocks and five logarithmic triangle-to-maximum zoom samples.
  The final session `F1A233B1-1D30-40CF-ADFB-8436DD92664A` passed all fixture
  and performance assertions at device maximum `120Hz`.
- Clip materialization fell from all `300` blocks to the padded visible window
  `5/3/2/2/2`; parent editor publishes during 400 synchronized keyboard updates
  fell `400 -> 0`; post-text-commit timeline refresh was `0.009 ms`.
- Cold timeline calculation p50/p95/max was
  `14.478/14.760/15.060 ms`, improved from baseline p95 `17.564 ms`.
- Boundary drag p50/p95 at triangle zoom was `5.855/6.075 ms` and at maximum
  zoom `5.255/5.917 ms`; intermediate p95 values were `6.114/6.057/5.985 ms`.
  Every sampled p95 stayed below the 120Hz `8.33 ms` frame budget. Cancel left
  source text/order/timing and document state unchanged.
- Focused regressions `268/268 PASS`; version/diff checks and generic/Release
  builds PASS. Evidence:
  `ios/Reports/BetaDeviceTest/01.02.28-260-interaction-performance-final2-30m-1000/`
  and `ios/Reports/Logs/release-build-01.02.28-260.log`.
- Archive/export/upload PASS. IPA SHA-256
  `c13532f8e9525e60e83422a619a600fe23f01502b0f83fc59b087e3c4b3f9ff5`;
  App Store Connect `VALID / INTERNAL_ONLY`, delivery UUID
  `c7d0ba5a-6cbe-4aa6-bb41-480eed7a4e8b`. Connected-iPad Release
  install/launch/readback PASS for `com.taption.app` / `01.02.28 (260)`.
- OPEN remains real-finger touch-to-photon and popup feel, a valid SwiftUI
  Instruments trace and the oldest-supported-iPad performance matrix.

### `01.02.27 (259)` 30-minute/1,000-subtitle performance and frame-grid proof

- Identical fixture for baseline and candidate: 1,800.0023-second HEVC/AAC,
  1280x720 at 59.94fps, exactly 1,000 evenly distributed subtitles. Both runs
  loaded all rows, reached frame 894 during a 30-second playback window and
  completed with anomalies `0`.
- Connected-iPad post-warmup CPU median/p95/max improved from
  `152.4/176.4/178.6%` to `125.2/141.5/156.9%`; RSS median/p95/max improved
  from `178.31/198.48/200.13 MB` to `175.81/183.14/183.77 MB`. Body evaluations
  stayed `42/42`, main-hop allocations and dropped frames stayed `0/0`, and
  observed minimum refresh stayed `120Hz`.
- Static-preparation and frame-grid focused connected-iPad tests PASS. The one
  initial failure was an invalid bit-exact floating-point delta assertion; the
  corrected acceptance assertion compares the authoritative integer frame
  difference and passes. Version validation, `git diff --check`, generic iOS
  and generic Release builds PASS.
- Connected iPad Release install/launch/readback PASS for `com.taption.app` /
  `01.02.27 (259)`. Archive/export/upload PASS; App Store Connect
  `VALID / INTERNAL_ONLY`, delivery UUID
  `103bdd08-70d5-48ee-b45a-718a1cc43b9f`.
- Evidence:
  `ios/Reports/Instruments/01.02.25-257-30m-1000-baseline/`,
  `ios/Reports/Instruments/01.02.26-258-30m-1000-candidate/`,
  `ios/Reports/Archives/Taption-01.02.27-259.xcarchive`, and
  `ios/Reports/Logs/testflight-upload-01.02.27-259.log`.
- OPEN: valid SwiftUI Instruments trace, real-finger drag p50/p95 and the
  oldest-supported-iPad performance matrix. Build/install/upload does not close
  these behavior gates.

### `01.02.25 (257)` STT2 lane handoff and remaining-device proof

- Focused policy/configuration tests `25/25 PASS`; adjacent focused batch
  `138/138 PASS`; script tests `11/11 PASS`; failures `0`. Version validation,
  `git diff --check`, generic iOS and generic Release builds PASS.
- Connected iPad Pro 12.9-inch (6th generation), DEBUG automation:
  - selective STT2: preflight/final PASS, lane `complete`, 181.05s, candidate
    rows `2`, inserted rows `2`, final publish count `1`, final subtitles `6`;
  - Full STT2 Comparison: preflight/final PASS, lane `complete`, 181.92s,
    six-second full-track comparison, workflow failures `0`;
  - video analysis: app assertions `10/10 PASS`, workflow failures `0`;
  - AV1 route `7/7 PASS`, VP8 transcode `5/5 PASS`, VP9 transcode `5/5 PASS`.
- STT2 root cause/fix proof: pre-handoff memory was `warning`; after the STT1
  stream/cache lifetime ended, bounded recovery reached `normal` and Turbo ran.
  A separate full-comparison run began at `normal` with zero recovery polls.
- Current-iPad dense-timeline app-log A/B: body evals `11/11`; every audited
  cache build/eval rate non-regressing; main-hop allocation/tick `0`; RSS p95
  `146.66 MB -> 143.16 MB`. Three physical SwiftUI Instruments candidate
  captures did not produce valid SwiftUI data, so trace p50/p95 and the oldest
  supported iPad gate remain OPEN.
- Archive/export/upload PASS. App Store Connect `VALID / INTERNAL_ONLY`,
  delivery UUID `57157331-d04a-4549-9608-a6ecb9076d72`. Connected iPad Release
  install/launch/readback `com.taption.app` / `01.02.25 (257)` PASS.
- Evidence:
  `ios/Reports/BetaDeviceTest/01.02.25-257-stt2-selective-physical-r2/`,
  `ios/Reports/BetaDeviceTest/01.02.25-257-stt2-full-physical-r2/`,
  `ios/Reports/BetaDeviceTest/01.02.25-257-video-analysis-alignment-physical/`,
  and `ios/Reports/Instruments/01.02.25-257-current-ipad-ab-r2/`.

### `01.02.24 (256)` integrated keyboard/STT release proof

- Focused policy/input/layout/Help/STT tests: `134 PASS`, failures `0`, skipped
  `0`; focused STT2 surface, Help detail and popup XCUITests PASS.
- Generic iOS and generic Release builds PASS; version validation and
  `git diff --check` PASS.
- Archive/export/upload PASS. App Store Connect: `VALID` / `INTERNAL_ONLY`,
  delivery UUID `e9a3edf8-d7aa-4666-90a9-6fece5cffbee`.
- Connected iPad Pro 12.9-inch (6th generation): Release install/launch/readback
  PASS at `01.02.24 (256)`.
- In-app physical DEBUG automation: touch-keyboard fixture completed with two
  paired SRT rows; editor workflow `11/11 PASS` with three snapshots; STT menu
  actions `19/19 PASS` with download/cancel/delete/toggle/start-stop paths and
  real model backup/restore. Evidence:
  `ios/Reports/BetaDeviceTest/01.02.24-256-touch-keyboard-debug/`,
  `ios/Reports/BetaDeviceTest/01.02.24-256-editor-workflow-debug/`, and
  `ios/Reports/BetaDeviceTest/01.02.24-256-stt-menu-actions-debug-r2/`.
- Physical XCUITest key injection remains OPEN: the runner timed out enabling
  device Automation Mode before the test body began. This is not counted as an
  app assertion failure. No July 14 iCloud-uploaded Taption log was present;
  current-session app-container automation logs are the runtime evidence.

### Current source — integrated edit-mode interaction hotfix

- Current frame is retained across normal/edit mode transitions and playback
  entry; the active playback subtitle row remains centered. The main playback
  cluster is centered in its actual touch region.
- Edit mode restores the playhead handle and red/green grips, enables the slice
  route, enforces a true 50% first detent plus one-second dwell/fresh movement,
  and reduces the split popup footprint.
- Subtitle editor and timeline share live text/caret presentation. External
  keyboard ESC/Space/Shift and split-popup arrow/Enter routes are integrated;
  boundary-arrow double tap presents the existing merge/overwrite proposal.
- Edit-mode Backspace/Space replaces `<<`/`>>`; normal-mode yellow unified
  boundary navigation remains unchanged. Holding `<`/`>` scans rapidly and
  releasing stops the scan.
- Connected-iPad focused logic tests: `121/121 PASS`, failures `0`, skipped `0`.
  Simulator-only source-inspection tests: `50/50 PASS`, failures `0`, skipped
  `0`. Generic Simulator and generic Release iOS builds PASS.
- `01.02.23 (255)` installed on both connected devices and launched on iPad.
  The locked iPhone rejected only automatic launch; installed metadata was read
  back as `com.taption.app`, `01.02.23 (255)` on both devices.
- Current-session visual/touch, external-keyboard and edit performance proof is
  OPEN and is not replaced by the logic tests or install metadata.

### Current source — permissive AV1 + VP8/VP9 WebM compatibility stack

- SwiftVLC/libVLC and their package pin, decoder owners and target products are
  removed. No VLC or FFmpeg source/binary is present in the current app graph.
- AV1 prefers Apple's available decode path and otherwise uses pinned
  `dav1d 1.5.2` for decode only. WebM uses `libwebm 1.0.0.32` for demux,
  decoder-only `libvpx 1.15.2` for VP8/VP9 and `Opus 1.5.2` for audio decode;
  AVFoundation/Core Media/VideoToolbox remain authoritative for HEVC/AAC
  output and native AVPlayer editing. Motion JPEG is unsupported.
- Pinned source and device/simulator framework hashes all match; both codec
  build scripts produced identical hashes on two consecutive clean rebuilds.
  Seven BSD/AOM/
  WebM notice files are copied into the Release app bundle. Exact hashes and
  file paths are recorded in
  `docs/validation_evidence/software_codec_release_observations.json`.
- Device and simulator slices of both vendored frameworks include
  `CFBundleVersion=1` and `CFBundleShortVersionString=1.0.0`. The release audit
  now fails closed when either key is missing. The final archive and IPA both
  passed direct metadata inspection and strict code-sign verification.
- iPhone 16 simulator focused route/inspection/help plus real fixture decode/
  transcode tests: `34/34 PASS`; after moving VP8/VP9 fixtures out of the
  shipping app bundle, the codec integration subset reran `4/4 PASS`.
  Python license/support/release-audit suites: `32/32 PASS`. Generic device
  Release build PASS; built-app audit reports VLC/FFmpeg bundle names `0`,
  forbidden symbols `0`, WebM test fixtures `0`, bundled new notice files `7`.
- Release approval remains OPEN for fresh legal/product review, archive/IPA
  size review, App Store review-risk review and current dav1d + VP8/VP9 WebM
  iPad/iPhone behavior/thermal proof. Historical VLC-era approvals are not
  reused.
- Connected iPad Pro 12.9-inch (6th generation) Release build, install and
  launch PASS at `01.02.22 (254)`. Installed metadata was read back as
  `com.taption.app`, version `01.02.22`, bundle version `254`; this does not
  replace physical codec playback or thermal proof.
- `01.02.23 (255)` archive/export/upload PASS. App Store Connect reports
  `VALID / INTERNAL_ONLY`, delivery UUID
  `b1554aaa-d9fe-4fd0-bfad-4e37ac50f2f0`. IPA SHA-256 is
  `9092a73013596daf3c48c181d7ca82b41a920a16bfcf51a9d430a7a150a086ba`
  and size is `14,963,221` bytes. This is distribution/package proof only.

### Current documentation consolidation

- The former standalone runtime optimization worklist was transferred in full
  to `docs/planning_queue/ACTION_ITEMS.md` and deleted.
- Acceptance baseline, oldest-supported-iPad profiling, conditional retained
  render-surface work, touch/Pencil latency, retained evidence and verified API
  references now share the same live queue owner.
- Historical release notes retain their original wording; current documentation
  no longer depends on the deleted path.
- The completed Optimize2 findings and device runbook were reconciled into
  retained evidence and this queue. Its remaining profile-first axes now live
  only in `ACTION_ITEMS.md`; `docs/optimize2.md` was deleted.

### Current source — Optimize2 hot paths and desktop visual grouping parity

- Boundary drag reuses one immutable rows/ranges/ID context and snap cache for
  the gesture; volatile requested frames no longer poison the cache key, and
  diagnostic payload derivation is lazy.
- Subtitle row/timeline block/global-canvas equality boundaries and indexed
  playhead subtitle/clip lookup remove unchanged-body/full-array work from live
  playback ticks.
- AV1 target-size image generation and per-frame autorelease scoping reduce
  transient decode memory. Cut analysis reuses a locked 32x18 bitmap scratch
  and sorts samples only once at completion.
- AI Subtitle Studio's dense aggregation was ported only to the read-only static
  render surface. Up to 4 device-pixel gaps may be visually joined at its
  ultra-dense thresholds; interaction-critical segments and the entire
  triangle-to-maximum editing range remain ungrouped.
- Boundary, segment and selection moves now retain the complete immutable range
  map inside one gesture context while scheduling only changed rows/neighbors
  for SwiftUI preview. Release remains one full reconciliation/commit, and
  cancellation preserves document content and undo depth.
- Focused iPad Air 11-inch (M4) simulator suites: `156/156 PASS`, failures `0`,
  skipped `0`; generic iOS build PASS. Evidence:
  `docs/validation_evidence/optimize2_execution_20260713.md`.
- Follow-up localized-preview and StoreKit/STT2 focused iPhone simulator runs:
  `13/13 PASS`; adjacent segment/selection/boundary move tests: `4/4 PASS`.
  Project-open/export/cache-lane local analyzer tests: `45/45 PASS`; the NLE
  freeze audit is synchronized to the implemented display-rows cache at
  `90/90` source owner instances.
- Physical Instruments p50/p95/body-count/peak-RSS comparison remains OPEN and
  is not replaced by simulator or build evidence.

### Current source — selective STT2 Turbo refinement and TestFlight visibility hotfix

- Internal/TestFlight Auto Caption now owns a separate Turbo 632 MB
  download/delete surface, `Use STT2` check and explicit full-comparison check
  without requiring hidden Admin Mode. Public App Store builds remain
  fail-closed; iPhone is selective-only and full iPad comparison is
  resource/power gated.
- STT1 is visible progressively. STT2 rechecks only low-confidence, uncovered
  VAD speech and speech-backed long-gap ranges; mobile publishes no separate
  candidate track and at most one final assembled snapshot.
- Focused policy tests `4/4 PASS` and menu/catalog adjacency `5/5 PASS`. The
  iPhone internal-channel/Admin-off regression lane is `6/6 PASS`, failures
  `0`, skipped `0`;
  `ios/Reports/Logs/stt2-testflight-visibility-iphone-tests.log`. Generic iOS
  build PASS;
  `ios/Reports/Logs/stt2-testflight-visibility-generic-build.log`. Evidence:
  `docs/validation_evidence/selective_stt2_turbo_20260713.md`.
- The `01.02.20 (252)` iPhone screenshot showed that requiring the sandbox
  receipt file itself was insufficient. Current source recognizes the bundle
  receipt URL without a file-existence dependency and asynchronously verifies
  `StoreKit.AppTransaction` sandbox environment as fallback. Production/public
  Release remains fail-closed.
- Real 632 MB Turbo download/prepare and same-media iPhone/high-tier-iPad
  latency/quality/thermal proof remain OPEN.

### Current source — background Auto Caption GPU-permission failure

- Artifact: iCloud `TaptionLogs-20260713-124940.txt.gz`, generated
  `2026-07-13T03:49:40.527Z` from iPadOS 26.5 build `01.02.17 (249)`.
- At `2026-07-13T03:23:48.208Z`, continued-processing was active but Whisper
  Core ML failed with
  `kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted`; the logged
  policy showed mel `cpu_and_gpu`. Task registration/submission/start had
  succeeded, disproving the scheduler-registration hypothesis.
- Current fix loads WhisperKit with the continued-analysis-safe policy for
  the whole session: mel, audio encoder and text decoder are CPU + Neural
  Engine, with `whisper_compute_uses_gpu=false` and no Background GPU capability
  requirement.
- Focused start-log/policy tests: `2/2 PASS`, failures `0`; generic iOS build
  PASS. Current-session Home/lock physical proof remains OPEN because the iPad
  and iPhone are unavailable.

### Current source — adaptive editor presentation quality

- Hardware high/medium/low tiers now resolve explicit editor presentation
  budgets for render-window work scale, timeline LOD, decorative effects,
  shadows and waveform detail. Fair thermal/warning memory pressure steps down
  one tier; serious/critical thermal, Low Power Mode or critical memory pressure
  selects the low tier and recovers when the transient signal clears.
- Existing 720p/540p preview proxy evidence retains original selected media,
  NLE source, metadata and export truth. The old post-STT software 30-fps cap was
  removed; app policy preserves the device display maximum at every tier.
- Focused governor/device/render-clock suites: `35/35 PASS`, failures `0`,
  skipped `0`; generic iOS build PASS. Evidence:
  `docs/validation_evidence/optimize_adaptive_presentation_20260713.md`.
- Current-session physical visual/performance proof is not claimed because the
  iPad and iPhone are unavailable. The oldest-supported iPad Instruments gate
  remains OPEN.

### Current source — media scheduling and cache pressure

- Source audit found no editor-thumbnail production owner. Waveform and cut
  decode are asynchronous/cancellable; compatibility conversion stays in async
  service/transcoder owners; scrub uses tolerant/coalesced seek and release uses
  exact seek.
- Sequential cut decode now checks cancellation and yields every 120 samples.
  Memory-warning/critical governor shedding clears waveform, combined
  waveform/VAD and speech-region memory memoizers while bounded/versioned disk
  caches remain intact.
- Focused media/governor/seek/cache suites: `74/74 PASS`, failures `0`, skipped
  `0`. Evidence:
  `docs/validation_evidence/optimize_media_scheduling_20260713.md`.
- No new current-session physical performance claim is made; retained 4K media
  memory evidence remains the profile source.

### Current source audit — array and cache disposition

- The editable document retains Swift Array source truth; a type-only blanket
  `ContiguousArray`/struct-of-arrays/SIMD rewrite was rejected without measured
  benefit. Production hot paths already use sorted reserved block arrays,
  upper-bound visible-window culling, ID dictionaries and O(1) viewport frame-X
  projection.
- Retained block/layout/text/waveform/ruler/static-surface caches reuse unchanged
  tick inputs and invalidate by precise generation/signature. Visible/page
  dictionaries evict inactive keys; waveform/VAD memory and disk caches are
  bounded and pressure-aware.
- Focused interval/culling/cache suites: `94/94 PASS`, failures `0`, skipped `0`.
  Evidence:
  `docs/validation_evidence/optimize_array_cache_disposition_20260713.md`.
- Current combined source generic iOS build: PASS; log:
  `ios/Reports/Logs/optimize-execution-final-generic-build.log`.

### Current source — progressive cut/subtitle live alignment

- Every resolved precision cut now routes through
  `applyProgressiveClipAnalysisBoundary`: a new boundary splits the lightweight
  NLE clip and publishes any cut-aligned subtitle timing immediately.
- When a matching clip boundary already exists, the duplicate-safe path re-runs
  subtitle edge alignment against the current subtitle snapshot. This closes
  the ordering case where a cut exists before Auto Caption/current subtitles.
- External subtitle import now applies existing exact clip/cut boundaries
  before the imported document is first published. Every gap strictly shorter
  than 1.0 second closes at one shared frame in `cut_exact > VAD > 50:50
  midpoint` priority; exact-aligned edges remain immutable and IDs, text,
  order and speaker metadata are preserved.
- Auto Caption now includes `Align Cuts & Gaps`, which runs that same policy in
  one undoable commit and becomes an idempotent no-op once aligned. Main
  playback `<<` / `>>` remain yellow and traverse the sorted union of real
  subtitle starts/ends, video clip starts/ends and timeline endpoints without
  using clip/subtitle selection as a target input.
- Connected-iPad focused policy, import, manual-command, progressive display,
  transport and Help tests: `19/19 PASS`, failures `0`, skipped `0`. Host static
  UI contract: PASS (two yellow jump controls, selected-clip route absent,
  Auto Caption callback present). Generic iOS build: PASS. Evidence logs:
  `ios/Reports/Logs/approved-subtitle-alignment-focused-device-tests-rerun.log`
  and
  `ios/Reports/Logs/approved-subtitle-alignment-generic-build-final.log`.
- Focused simulator tests for new-split and existing-boundary runtime
  document/display parity plus detector callback wiring: `3/3 PASS`, failures
  `0`. The attempted broad suite was
  rejected as runner-selection noise after it selected `518` tests and produced
  cascading test-host crashes; it is not counted as feature evidence.
- Current-session large-project visual behavior proof remains OPEN even though
  the iPad and iPhone are connected: the focused device run proves executable
  policy/runtime logic, not owner-observed import animation, touch navigation
  or the full-project performance gate.

### Current source — triangle-to-maximum timeline editing range

- Owner contract: subtitle editing is enabled only from the triangle preset
  (default 8 visible seconds) through maximum zoom. Wider zoom and fit-to-view
  are read-only overview surfaces.
- Below the threshold, per-segment edit bodies, boundary handles and the track
  hit-test overlay are not materialized; static composited overview surfaces
  remain visible. Crossing below the threshold cancels text focus and local
  gesture previews without a document commit.
- `TimelineZoomStateTests` PASS; adjacent
  `TimelineRenderSurfaceStaticCacheTests` PASS.
- Focused UI transition test PASS on iPhone 16 and iPad Air 11-inch (M4)
  simulators: read-only -> triangle editing -> fit-to-view read-only.
- Generic iOS build PASS. Physical-device behavior and performance comparison
  are not claimed by this simulator proof.

### Current source — external keyboard normal-layout and ESC hotfix

- Artifact source: iCloud
  `TaptionLogs-20260713-121903.txt.gz`, generated at
  `2026-07-13T03:19:03.483Z` from iPad build `01.02.17 (249)`.
- Root cause confirmed: physical key events arrived while
  `hardware_keyboard_present=false`; the app retained a synthetic `320pt`
  software-keyboard height, selected `landscape_keyboard_editing`, and logged
  ESC `pressed` without an editing-to-normal transition.
- Current fix treats actual UIKit physical key presses as a fallback
  hardware-keyboard connection signal, keeps effective keyboard layout height
  at 0, and makes ESC explicitly dismiss the editing session and focus owner.
- Focused `SubtitleMultilineTextInputViewTests`,
  `GlobalKeyboardShortcutResponderTests`, `EditorUIModeTests`, and
  `KeyboardNavigationOverlayPolicyTests`: `80/80 PASS`, failures `0`.
- Generic iOS build and `git diff --check`: PASS. Simulator
  `typeKey(.escape)` was rejected as behavior proof because it does not enter
  the physical iPad press route; connected-keyboard install/retest remains
  OPEN.

### Current source — empty-subtitle keyboard-hide hotfix

- Artifact source: the same current iCloud package
  `TaptionLogs-20260713-121903.txt.gz`, iPad `01.02.17 (249)` around
  `2026-07-13T03:18:57Z`–`03:18:59Z`.
- Root cause confirmed: UIKit emitted `hidden_or_collapsed`, and active/focused
  text-input registrations were false, but `timeline_subtitle_count=0` still
  had one computed full-duration editor gap. The gap editing ID remained under
  keyboard retention, so `recent_timeline_focus_grace` scheduled focus again
  after every hide event.
- Current fix gives the empty document timeline an early explicit-hide
  path before pending-focus/recent-focus preservation. It clears retention and
  deferred focus, sets keyboard height to 0, exits editing and records
  `empty_timeline_editing_dismissed`.
- Focused `KeyboardNavigationOverlayPolicyTests` plus
  `EditorTextInputNavigationControllerTests`: `97/97 PASS`, failures `0`.
  Generic iOS build and `git diff --check`: PASS. Connected devices are
  unavailable; current-session physical iPad behavior proof remains OPEN. A
  supplemental empty-SRT simulator attempt was discarded because its synthetic
  gap never opened a software keyboard and therefore did not reproduce the
  stale-real-subtitle-ID state from the device log; it is not counted as a
  product failure or behavior pass.

### Current 01.02.21 release candidate

- version validation: `Version OK: 01.02.21`; target family `1,2`.
- local fixtures, active release snapshot audit and its `7/7` unit tests: PASS.
- version plus iPhone STT2/TestFlight channel focused tests: `6/6 PASS`,
  failures `0`, skipped `0`;
  `ios/Reports/XCResult/testflight-01.02.21-253-focused.xcresult`.
- Generic Release iOS build: PASS;
  `ios/Reports/Logs/testflight-generic-release-build-01.02.21-253.log`.
- Archive/export: PASS,
  `ios/Reports/Archives/Taption-01.02.21-253.xcarchive` and
  `ios/Reports/TestFlightExport/01.02.21-253/Taption.ipa`.
- IPA metadata: `01.02.21 (253)`, iPhone+iPad `[1,2]`, Apple Distribution
  signed; SHA-256
  `016f6c128ca7c083a1b73d159e86d2043db8cb0aa2fc0298633d10836f5673e9`.
- Upload PASS; delivery UUID `bd91d3be-76d6-4f12-bd6b-2802f0b10aaa`;
  App Store Connect `VALID / INTERNAL_ONLY`, errors `0`;
  `ios/Reports/Logs/testflight-upload-01.02.21-253.log`.
- No physical-device validation is claimed.

### Retained 01.02.20 TestFlight candidate

- version validation: `Version OK: 01.02.20`; target family `1,2`.
- active release snapshot audit v2 PASS; audit unit tests `7/7 PASS`.
- local fixture validation PASS.
- version plus iPhone STT2/TestFlight visibility focused tests: `7/7 PASS`,
  failures `0`, skipped `0`;
  `ios/Reports/XCResult/testflight-01.02.20-252-focused.xcresult`.
- Generic Release build PASS:
  `ios/Reports/Logs/testflight-generic-release-build-01.02.20-252.log`.
- archive/export PASS:
  `ios/Reports/Archives/Taption-01.02.20-252.xcarchive` and
  `ios/Reports/TestFlightExport/01.02.20-252/Taption.ipa`.
- IPA metadata: `01.02.20 (252)`, iPhone+iPad `[1,2]`, Apple Distribution
  signed; SHA-256
  `5f218e4e6e59a3ad5438b2a25a966be47cdb9a149f08a1197b3b251f9c3f5a29`.
- upload PASS; delivery UUID `e7522fdc-865f-4b76-945b-6f38b6a7a814`;
  App Store Connect `VALID` / `INTERNAL_ONLY`, errors `0`.
- This is distribution proof only; real iPhone Turbo menu/download/recognition
  behavior remains OPEN.

### Retained 01.02.19 TestFlight distribution

- version validation: `Version OK: 01.02.19`; target family `1,2`.
- active release snapshot audit v2 PASS; audit unit tests `7/7 PASS`.
- local fixture validation PASS.
- version plus selective STT2 policy/menu/catalog tests: `10/10 PASS`, failures
  `0`, skipped `0`;
  `ios/Reports/XCResult/testflight-01.02.19-251-focused.xcresult`.
- Generic Release build PASS:
  `ios/Reports/Logs/testflight-generic-release-build-01.02.19-251.log`.
- archive/export PASS:
  `ios/Reports/Archives/Taption-01.02.19-251.xcarchive` and
  `ios/Reports/TestFlightExport/01.02.19-251/Taption.ipa`.
- IPA metadata: `01.02.19 (251)`, iPhone+iPad `[1,2]`, Apple Distribution
  signed; SHA-256
  `f988cdbe8730df2ffec36bb5df9687d174c8b1a5176c86f25c874e7904bd969a`.
- upload PASS; delivery UUID `ed9f54cd-039e-4c96-a03f-8f2b66afbfbd`;
  App Store Connect `VALID` / `INTERNAL_ONLY`, errors `0`.
- This is distribution proof only; physical install/launch and live behavior
  remain OPEN.

### Retained 01.02.18 TestFlight distribution

- version validation: `Version OK: 01.02.18`; target family `1,2`.
- active release snapshot audit v2 PASS; audit unit tests `7/7 PASS` with
  source/TestFlight, installed-app and device-validated behavior checkpoints
  audited independently.
- focused version/background-compute tests: `3/3 PASS`, failures `0`, skipped
  `0`.
- Generic Release build PASS:
  `ios/Reports/Logs/testflight-generic-release-build-01.02.18-250.log`.
- archive/export PASS:
  `ios/Reports/Archives/Taption-01.02.18-250.xcarchive` and
  `ios/Reports/TestFlightExport/01.02.18-250/Taption.ipa`.
- IPA metadata: `01.02.18 (250)`, iPhone+iPad `[1,2]`, Apple Distribution
  signed; SHA-256
  `47145063fa434de4a8853672c96f1a59b65ef1dbe4ce9314e1023c7d3f7b29a8`.
- upload PASS; delivery UUID `238ecfd0-82b0-4b4a-bd81-c0fad2839561`;
  App Store Connect `VALID` / `INTERNAL_ONLY`, errors `0`.
- This is distribution proof only; physical install/launch and live behavior
  remain OPEN.

### Retained 01.02.17 TestFlight distribution

- version validation: `Version OK: 01.02.17`; target family `1,2`.
- Generic Release build PASS:
  `ios/Reports/Logs/testflight-generic-release-build-01.02.17-249.log`.
- archive/export PASS:
  `ios/Reports/Archives/Taption-01.02.17-249.xcarchive` and
  `ios/Reports/TestFlightExport/01.02.17-249/Taption.ipa`.
- IPA metadata: `01.02.17 (249)`, iPhone+iPad `[1,2]`, Apple Distribution
  signed; SHA-256
  `49613550380ff668d0961554a0514f411c6a02fa8c8cd0e91e8f8a3763e77259`.
- upload PASS; delivery UUID `47843da0-8727-4c3a-9bb0-428b4bc1ed3f`;
  App Store Connect `VALID` / `INTERNAL_ONLY`, errors `0`.
- This is distribution proof only; physical install/launch and live behavior
  remain OPEN.

### Retained 01.02.16 source and simulator delta

- iPad+iPhone Release target, Phone overlay menu/X/three-row layout, canonical
  FCPXML plus sibling assets, actual confirmed-cut clip splitting and Release
  `.aissproj` removal are implemented.
- `git diff --check`: PASS; version validation: `Version OK: 01.02.16`.
- Generic Release iOS build: PASS,
  `ios/Reports/Logs/phone-playback-global-canvas-no-overlap-release-build-248.log`.
- iPad Air 11-inch (M4) simulator focused project suites: `21 PASS`, `7 SKIP`,
  failures `0`; UI Canvas smoke `1/1 PASS`.
- iPhone 16 simulator Phone layout/policy plus overlay menu/Canvas/X/Exit,
  three-row editor and playback-widget global-canvas/toolbar no-overlap checks:
  `42/42 PASS`, plus final focused placement rerun `1/1 PASS`.
- Final LoRA source hash matches the AI Subtitle Studio source byte-for-byte;
  Python `6/6`, Swift Package `1/1`, and iPad simulator Swift parity/layout
  `45/45` PASS.
- Physical iPad/iPhone `01.02.16 (248)` install/launch/visual proof is OPEN;
  both devices are unavailable and the iPad is away. Installed physical
  checkpoint remains `01.02.15 (247)`.

### Retained 01.02.15 install delta

- completed runtime optimization entries removed after source/Git/evidence audit;
  remaining oldest-device, conditional render-surface and touch/Pencil gates
  stay open.
- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.02.15`.
- generic iOS build: PASS,
  `ios/Reports/Logs/optimize-cleanup-generic-build-247.log`.
- connected iPad build/install/launch and installed metadata: `01.02.15 (247)`
  PASS.
- connected iPhone build/install/launch and installed metadata: `01.02.15 (247)`
  PASS. This historical install did not itself approve public iPhone support;
  public iPhone scope was subsequently enabled in the `01.02.16 (248)` source.
- No new focused behavior test or visual proof is claimed for this docs-only
  product delta; `01.02.14 (246)` remains the behavior source below.

### Retained 01.02.14 behavior proof

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.02.14`.
- generic iOS build: PASS,
  `ios/Reports/Logs/cut-snap-popup-visible-edit-generic-build-246-final.log`.
- connected-iPad focused cut-snap, progressive batch, popup-state, packaging
  and phone-layout tests: `13/13 PASS` after one fixed-ID test correction.
- simulator-only host-source popup guard: `1/1 PASS`; cut-snap merge/edge-revert
  supplement: `2/2 PASS`.
- connected-iPad build/install/launch: PASS; installed metadata and runtime log
  both report `01.02.14 (246)`.
- visual real-drag popup and full large-project clip-analysis synchronization /
  performance proof remain OPEN and are not implied by the tests above.

### Retained earlier source and build

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.02.04`.
- VP8/VP9 codec/console focused connected-iPad tests: `49/49 PASS`.
- VP8 and VP9 real-WebM inspection plans: `3/3 PASS` each, including Opus
  audio metadata.
- current Debug and Release generic iOS builds: PASS,
  `ios/Reports/Logs/codec-inspection-generic-debug-236.log` and
  `ios/Reports/Logs/codec-inspection-generic-release-236.log`.
- optimize automation/analyzer/runner/sharding tests: `19/19` PASS.
- focused policy and visual snapshot tests: `18/18` PASS.
- generic Taption build: PASS,
  `ios/Reports/Logs/optimize-generic-ios-203.log`.
- installed app metadata verified as `01.02.04 (236)`; final normal-app launch
  PASS.
- connected-iPad package resolve, build, one-time install and basic-feature
  execution: PASS.
- latest app-container event records `app_launched`, `version=01.01.71`,
  `build=203`; this is current runtime-entry evidence.
- final launch without test environment succeeded with PID `27539` and left
  Taption open on the connected iPad.

### Current public-iPad visual proof

- Editor, project browser, subtitle text/background style, Settings and Help
  were captured on the connected iPad.
- all six normalized PNGs are `2732x2048`; Help displays
  `Version v01.01.65`.
- evidence:
  `docs/handoff/screenshots/app_store_submission_v01.01.65/`.
- screenshot presence and local packet readiness do not prove App Store Connect
  entry, pricing, privacy, review-note or screenshot approval.

### Current automation/optimization proof

- VP8/VP9 WebM routes are implemented and connected-iPad verified for HEVC/AAC,
  duration/audio preservation, managed `_enc` reuse, playback and cancellation
  cleanup. Evidence:
  `docs/validation_evidence/optimize_webm_hevc_execution_20260713.md`.
- The oldest-device Instruments harness is implemented and current-device
  rehearsal is fail-closed: SwiftUI was dominant, but the candidate increased
  CPU/main-thread/SwiftUI-update counts and was not promoted. Evidence:
  `docs/validation_evidence/optimize_instruments_harness_rehearsal_20260713.md`.
- Existing AV1 software-codec release audit is PASS after archived C79/C80/C81/
  C85 evidence references were corrected; this does not approve VP8/VP9.

- Completed optimization body/appendix dispositions remain in Git history,
  release notes and retained `docs/validation_evidence/` artifacts; completed
  checklist text was removed from the active runtime optimization queue.
- deterministic randomized public-XCUI smoke: seed `20260712`, `32/32` actions,
  three action kinds, failures `0`, foreground retained.
- parallel simulator proof: two independent classes on Clone 1/Clone 2,
  `2/2` PASS; build reuse and optional retained-duration sharding are covered.
- retained physical scrub artifact re-analysis: PASS at mean `>=45fps` and
  `<=10ms/s`, actual `47.732fps` and `6.797ms/s`.
- current iPad basic-feature proof: `23/23` assertions, waveform/VAD idle,
  four valid screenshots and workflow failures `0`,
  `ios/Reports/BetaDeviceTest/optimize-final-basic-features-203/`.
- current subtitle-only export proof: `task_priority=utility`, 360 frames,
  `2060.8ms`, `174.7fps`, render `ok` and memory start/end,
  `ios/Reports/BetaDeviceTest/optimize-subtitle-only-export-qos-203/`.
- burned export was blocked before task creation by the intentional
  `hidden_in_current_surface` gate. It is not counted as a product failure or a
  current behavior pass; its retained `24.118s` proof remains the behavior
  source while the new priority policy is covered by unit/generic build.
- AV1 QoS/parallel experiments on builds 199–201 failed device proof three
  times and were removed. Build 202 retains the previous AV1 implementation;
  failed runner output is not counted as product completion.
- the historical `01.02.04 (236)` codec-inspection proof does not replace the
  full `01.01.65 (197)` behavior baseline. After the current `01.02.15 (247)`
  physical installs, the next changed iPad/iPhone install is `01.02.21 (253)`
  or later.

### Proof boundaries still open

- manual same-direction two-finger `ui_touch` latency;
- physical empty-document software-keyboard hide regression proof;
- real iPad-connected external-keyboard ESC/layout and shortcut matrix;
- owner tactile/visual feel checks;
- real boundary-crossing overwrite popup and full large-project cut-analysis
  global-canvas/performance proof;
- oldest-supported-iPad Instruments A/B from the runtime optimization section
  in `docs/planning_queue/ACTION_ITEMS.md`;
- low-end iPhone release-quality proof;
- model/license/account/legal gates in `ACTION_ITEMS.md`;
- FCPXML external-app validation, explicitly deferred by the owner.

Build/install success, XCUITest success, runtime behavior, physical input,
visual judgment and release/account state remain separate evidence stages. A
runner failure is not a product failure, and synthetic/replay evidence does not
close a physical-input gate.
