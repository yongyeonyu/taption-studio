# Handoff

This compact handoff contract defines what a future Codex session should leave
behind before closing a meaningful task. The full pre-compaction handoff history
lives in `docs/archive_legacy/live_doc_full_snapshots_20260628/HANDOFF_full.md`.

## Current Baseline

- repo root: `/Users/u_mo_c/Documents/taption`
- active iOS workspace: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- canonical branch: `main`
- current source candidate: `01.03.46 (378)`; playhead-synchronized NLE clip
  selection and light/contrast theme readability release candidate
- latest installed checkpoint: `01.03.46 (378)` Debug on the connected iPad;
  installed-app readback `com.taption.app 01.03.46 (378)` PASS. The connected
  iPhone remains unchanged.
- next physical gate: unlocked iPhone launch and current-session editor/keyboard/performance/codec behavior proof; install/behavior remains separate from distribution
- latest TestFlight checkpoint: `01.02.31 (263)` / `VALID` / `INTERNAL_ONLY`, delivery UUID `20243e51-a8a0-4284-ae70-8e714fc83b32`
- latest release tag: `v01.00.19`
- active execution queue: `docs/planning_queue/ACTION_ITEMS.md`
- agent workflow router: `docs/workflow_operations/AGENT_HARNESS.md`
- latest verification snapshot: `docs/quality_validation/test_result.md`
- completed queue history: `docs/planning_queue/complete_action_item.md`

Always verify live repo state with `git status --short --branch`. Treat
TestFlight/build/install proof and actual UX behavior proof as separate
evidence surfaces.

## Latest Repository Note

2026-07-19:

- `01.03.46 (378)` synchronizes selected NLE clip trim arrows with playback and
  scrub boundary crossings, and makes editor/project-browser/widget surfaces
  readable across dark, light and contrast accent families. Connected-iPad
  focused tests `17/17`, generic/device build, install, launch and installed-app
  readback PASS. Owner-visible behavior remains a separate gate.

2026-07-15:

- Language policy `01.02.00` is vendored byte-for-byte from AI Subtitle
  Studio's completed `52/52` corpus at bundle SHA-256
  `efbcab2136e186e93e9384fbd2c1eee4a58b45d46b0c9b7a2c3f3071bd7b02ad`.
  Python canonical parity and Swift Package tests pass; runtime auto-replace
  remains disabled.
- Source evidence is `30,240` truth rows, `194` media, `707` windows, with
  `40/40/32` preferred-after/avoid-after/preferred-context entries. The next
  device proof must show `LoRA Policy v01.02.00` and verify Korean/non-Korean
  routing plus exact-cut behavior; no physical proof is claimed yet.

2026-07-14:

- Prior language policy `01.01.00` was vendored at bundle SHA-256
  `a3c30b3adaacaff2d8e51d2a4b4a92c3b1182e0ecbfe4af32f5df2e9ed4dbd48`.
  Korean aliases use `kor_lora+kor_dl`; unknown languages fail closed to
  generic without Korean lexicon. Source/parity/build gates pass at
  `61105025f`; physical Auto Caption behavior remains OPEN.
- `01.02.23 (255)` integrates the accumulated edit-mode frame retention,
  playhead/grip restoration, 50%+dwell slice detent, live subtitle text/caret,
  external-keyboard routes, split-popup control, touch-region centering and
  hold-to-scan changes. Focused physical logic tests are `121/121 PASS` and
  simulator source-inspection tests are `50/50 PASS`; physical touch/keyboard/
  performance behavior remains OPEN.
- The permissive codec frameworks now carry App Store-required version metadata
  in all slices and the release audit fails closed on omissions. Archive/export,
  strict signing and upload pass; App Store Connect reports `VALID /
  INTERNAL_ONLY`, delivery UUID `b1554aaa-d9fe-4fd0-bfad-4e37ac50f2f0`.
- `01.02.23 (255)` is installed on both connected devices. iPad launch passes;
  iPhone automatic launch was denied because the phone was locked. This does
  not close live behavior or codec legal/product gates.

2026-07-13:

- `01.02.21 (253)` archive/export/upload completed from clean release-source
  checkpoint `3af7f90ee`. App Store Connect reports `VALID` /
  `INTERNAL_ONLY`, delivery UUID
  `bd91d3be-76d6-4f12-bd6b-2802f0b10aaa`. The IPA is iPhone+iPad `[1,2]`,
  Apple Distribution signed, SHA-256
  `016f6c128ca7c083a1b73d159e86d2043db8cb0aa2fc0298633d10836f5673e9`.
  Distribution does not close physical behavior gates.
- Current source fixes the remaining iPhone STT2 TestFlight visibility cause:
  receipt URL classification no longer waits for a materialized file, and a
  verified StoreKit sandbox AppTransaction asynchronously unlocks the internal
  controls. Production remains fail-closed. It also completes the accepted
  local-preview phase for boundary/segment/selection moves: full ranges stay in
  one immutable gesture context, SwiftUI receives only changed rows/neighbors,
  release commits once and cancellation has zero document/undo mutation.
- `docs/optimize2.md` was reconciled and deleted. The seven unprofiled axes now
  live only in `docs/planning_queue/ACTION_ITEMS.md`; local analyzer/audit tests
  pass, while physical performance and behavior gates remain open.
- Retained `01.02.20 (252)` source separated STT2 availability from hidden
  Admin Mode: the internal/TestFlight channel shows and permits the Turbo
  download/toggles on iPhone and iPad, while public App Store builds remain
  hidden and fail-closed. Version plus focused iPhone regression tests are
  `7/7 PASS`; local fixtures, active release audit and Generic Release build
  pass. Archive/export/upload completed from clean release-source checkpoint
  `13c88c330`; App Store Connect reports `VALID` / `INTERNAL_ONLY`, delivery
  UUID `e7522fdc-865f-4b76-945b-6f38b6a7a814`. The IPA is iPhone+iPad `[1,2]`,
  Apple Distribution signed, SHA-256
  `5f218e4e6e59a3ad5438b2a25a966be47cdb9a149f08a1197b3b251f9c3f5a29`.
- `01.02.19 (251)` archive/export/upload completed from clean release-source
  checkpoint `0307594e8`. App Store Connect reports `VALID` /
  `INTERNAL_ONLY`, delivery UUID
  `ed9f54cd-039e-4c96-a03f-8f2b66afbfbd`. The IPA is iPhone+iPad `[1,2]`,
  Apple Distribution signed, SHA-256
  `f988cdbe8730df2ffec36bb5df9687d174c8b1a5176c86f25c874e7904bd969a`.
  Distribution does not close physical behavior gates.
- Current `01.02.19 (251)` source applies the Optimize2 editor/index/memory pass
  and the internal selective STT2 Turbo lane. Optimize2 focused suites are
  `156/156 PASS`; version plus STT2 policy/menu/catalog tests are `10/10 PASS`,
  and Generic Release build passes. Physical behavior proof remains separate.
- `01.02.18 (250)` archive/export/upload completed from clean release-source
  checkpoint `c7cd0c601`. App Store Connect reports `VALID` /
  `INTERNAL_ONLY`, delivery UUID
  `238ecfd0-82b0-4b4a-bd81-c0fad2839561`. The IPA is iPhone+iPad `[1,2]`,
  Apple Distribution signed, SHA-256
  `47145063fa434de4a8853672c96f1a59b65ef1dbe4ce9314e1023c7d3f7b29a8`.
  Distribution does not close physical behavior gates.
- Current source fixes the logged background Auto Caption GPU-permission
  failure by loading WhisperKit with CPU + Neural Engine compute, publishes
  cut-aligned subtitle timing with each progressively resolved clip boundary,
  limits subtitle editing to triangle-through-maximum zoom, restores normal
  layout/ESC behavior for external keyboards, closes the empty-document
  keyboard-hide focus loop, and adds adaptive editor presentation/cache
  pressure policies. Focused tests and the combined generic build pass; all
  physical Home/lock, keyboard, large-project and oldest-device gates remain
  open.
- Retained `01.02.17 (249)` iPhone+iPad archive/export/upload completed. App Store
  Connect reports `VALID` / `INTERNAL_ONLY`, delivery UUID
  `47843da0-8727-4c3a-9bb0-428b4bc1ed3f`. Distribution does not close physical
  install, Help/Auto Caption or live project round-trip behavior gates.
- `01.02.16 (248)` adds iPhone to Release with shared behavior and Phone-only
  layout, adds the top-left hamburger menu and persistent top-right video X,
  and makes `<VideoName>.fcpxml` plus `<VideoName>.assets/` the sole project
  contract. Confirmed cuts are real same-source FCPXML clip splits. Phone keeps
  exactly three standard subtitle rows and reserves a 64pt no-overlap lane for
  the top main playback widget.
- Generic Release build passed. iPad simulator project suites are `21 PASS`,
  `7` removed legacy skips, failures `0`; iPhone layout/overlay/no-overlap tests
  are `42/42 PASS` and iPad Canvas UI smoke is `1/1 PASS`. Final LoRA Python,
  package and iPad Swift parity gates pass at hash `c32ba64257a9dc46...`.
  Physical `248` install/visual proof remains open.
- Current product code is landed at `fb5a9c39a`
  (`feat: stabilize analysis and editor interaction policies`). Documentation
  commits may follow it; always verify the exact HEAD with `git log -1`.
- `01.02.15 (247)` is installed and launched on the connected iPad and iPhone
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. Generic build, focused connected-iPad
  tests `13/13`, popup host-source guard `1/1`, and cut reconciliation simulator
  supplement `2/2` passed. Install/test/build proof does not close visual
  behavior.
- Latest large-project device artifact showed 785 real captions, 7 overlapping
  exported rows, 317 progressive clip splits/composition requests with 315
  stale rebuilds, and boundary overwrite auto-application with
  `popup_presented=false`. The landed fix merges compatible short captions
  before cut-edge alignment, requires the action popup, keeps progressive clip
  publication, batches composition rebuild/undo registration once, removes the
  full preview-subtitle copy, and synchronizes global-canvas focus with newly
  published clips.
- Still OPEN: reproduce a real boundary-crossing finger drag and visually
  confirm the popup; rerun the representative large-project Clip Analysis and
  confirm global canvas/timeline/editor synchronization, exported SRT overlap
  count `0`, and one completion composition rebuild. Final Cut validation is
  deferred by owner direction.
- The accepted performance design is implemented for boundary, segment and
  selection moves: gesture begin captures an immutable full-document range
  snapshot and ordered indexes; ticks publish only a changed-row/neighbor local
  preview; release performs one global reconciliation/document
  publish/undo/autosave; cancel produces zero document mutation. Long-running
  analysis keeps resolved cut records incrementally durable while offscreen
  derived layout and composition work is coalesced.
- Prefer contiguous arrays, binary-searchable frame ranges, ID dictionaries and
  retained viewport caches for editor state. Use Accelerate/SIMD only for
  measured pixel/audio numeric kernels; do not blanket-vectorize SwiftUI or
  document mutation code.
- Remaining physical acceptance owners and metrics are recorded
  at the top of `docs/planning_queue/ACTION_ITEMS.md`.

2026-07-07:

- Latest editor interaction integration slice: Dex adopted 보조3's
  `codex/global-keyboard-responder-seam` route-dispatch tests and 보조2's
  `codex/settings-modal-unified-frame` settings panel frame work. The keyboard
  responder focused test passed on connected iPad
  `00008112-000964980E45401E`; settings `build-for-testing` for generic iOS
  passed. The focused settings UITest did not produce behavior proof because
  UI Automation timed out while enabling automation mode on the device. Live
  external-keyboard and settings visual/layout items remain open for
  real-device proof.
- Latest integration-manager / validation harness slice: Dex added
  `ACTION_ITEMS.md` execution grouping for Group A-F fan-out across 보조 개발
  채팅1/2/3 and 크PD, with Jammini/Antigravity explicitly excluded while tokens
  are unavailable. 보조1's keyboard focus classifier branch and 보조2's
  connected-iPad TaptionUITests harness branch were adopted. Script tests passed
  (`17 tests`), connected-iPad harness dry-run detected iPad
  `00008112-000964980E45401E` and produced an xcodebuild command with
  `simulator_substituted=false`, `git diff --check` passed, and live gate audit
  remained `blocked_external_gates` with 15 accounted safely blocked items.
  This is manager/docs/scripts readiness only; it does not close physical
  keyboard, multi-touch, manual feel, or behavior proof items.

2026-07-06:

- Latest Photos project / refresh-rate / slice-action source slice: Dex used
  latest connected-iPad app-container logs to trace the album-project failure to
  project-level Photos restore deferring into NLE runtime reattach with
  `asset_not_found` under granted Photos access, plus a cancelled false-ok
  reattach row. Source now restores project-level Photos assets for split
  timelines whose clips lack per-clip `ph://` URLs, attaches that runtime asset
  to unidentified project-photo video clips, avoids false-ok cancelled reattach
  logging, and surfaces full-access missing-asset failures. Timeline/playback
  display links now use device maximum display FPS with a high preferred
  minimum instead of the old min-30 demotion. Upward subtitle/playhead handle
  gestures now present a `Subtitle Delete` / `Clip Split` menu, and clip split
  reuses the existing Tab/current-playhead subtitle timing alignment path. A
  follow-up selected-subtitle boundary fallback keeps that same menu available
  when the playhead handle has no immediate subtitle split target. Focused
  source-guard tests, generic iOS build, `git diff --check`, and connected-iPad
  install/launch passed. This is source/build/install proof; the
  Photos live item still requires a same-project connected-iPad reopen success
  log before closure.
- Latest external-keyboard regression diagnostic slice: Dex adopted CPD packet
  `docs/archive_legacy/handoff_packets_20260708/20260706T150435Z-cpd-external-keyboard-regression-first-responder-ins.md`
  and added shortcut responder lifecycle / first-responder owner probe logging
  plus focused responder route tests. Connected-iPad focused test
  `TaptionTests/GlobalKeyboardShortcutResponderTests`, generic iOS build, and
  `git diff --check` passed. The keyboard focus extractor also now has a
  route-by-route `external_keyboard_route_restore` matrix and
  `--require-matrix-lane` gate, so one generic keyboard event cannot close the
  whole external-keyboard route proof. This is local source/test/build proof
  only; the live item still needs real external-keyboard route-by-route iPad
  logs.
- Latest integration-manager consolidation: Dex verified the CPD route with
  `cpd_delegate.sh --status` (`status=ready`) and a successful physical
  `--probe` handoff, then integrated the current non-overlap support lanes:
  AutomationLogger retained-handle hot-path hardening, waveform vDSP bucket
  extraction, retained-engine analyzer gate profiles, keyboard zero-height
  incident classification, and screenshot parity tooling. Focused script tests
  passed (`57 tests`), focused simulator tests passed for
  `AudioWaveformExtractorTests`, `AutomationLoggerTests`, and
  `TimelineScrubSeekCoalescerTests`; generic iOS build and `git diff --check`
  passed. Actual simulator screenshot parity also passed for
  `nle_multiclip_editor_default` with `diff_pixel_count=0`, `diff_ratio=0.0`,
  and schema-v1 harness `different_pixel_count=0`; tracked summary:
  `docs/validation_evidence/nle_screenshot_diff_capture_20260706.json`.
  The `timeline_drag_preview_updated` payload/sink guard is also closed:
  coalesced moves count locally and only the next actual seek emits the preview
  payload with `coalesced_preview_count`; tracked summary:
  `docs/validation_evidence/timeline_drag_preview_payload_guard_20260706.json`.
  The launch-resolved flag freeze is also closed: targeted NLE/render rollback
  flags are static once-init values, runtime deferral setpoints remain mutable
  under lock, and `WaveformLowResolutionCacheTests` inject column mode directly
  instead of relying on in-process `setenv`; tracked summary:
  `docs/validation_evidence/launch_resolved_flag_freeze_20260706.json`.
  The C1xx cache-lane freeze audit is also closed: source/test baseline
  evidence in `docs/validation_evidence/nle_cache_lane_freeze_20260706.json`
  now fails closed on new timeline visual cache/memo/signature owners while
  excluding product/source caches. The retained-engine dark spine also landed
  behind `AISS_NLE_RENDER_SPINE` default-off with new `TimelineSnapshot`,
  `TimelineRenderClock`, `TimelineTrackHostView`, and `TimelineRenderSpineTests`.
  Slice-0 local gates are closed; remaining NLE proof is retained-surface
  integration plus connected-iPad 120Hz/CPU go/no-go.
- Latest fullscreen/global-canvas scrub responsiveness slice: mid-scrub seeks
  now use AVPlayer completion-based in-flight coalescing through
  `VideoPlaybackUXController.scrubSeek`, and global-canvas overview scrub no
  longer uses the old 6/4fps plus coarse frame-delta skip path. Focused tests
  passed for `TimelineScrubSeekCoalescerTests` and
  `ContentViewModelTests/timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`;
  generic iOS build and `git diff --check` passed. This is not connected-iPad
  feel proof or retained-surface proof.
- Latest NLE render-engine slice-0 support refresh: runbook writer defaults now
  target the 20260706 live gate/runbook, the tracked live gate evidence/runbook
  were regenerated for the current 11-item queue, and
  `ios/Scripts/screenshot_diff_harness.py` adds a dependency-free simulator PNG
  diff harness for visual parity gates. Focused tests passed (`21 tests`):
  `test_write_live_action_item_runbook.py`,
  `test_screenshot_diff_harness.py`, and
  `test_audit_live_action_item_gates.py`; live audit `--require-accounted`,
  screenshot harness `--help`, and `git diff --check` passed. This entry covers
  harness landing only; the latest actual screenshot capture summary is
  recorded above. It does not implement retained surfaces or prove iPad
  behavior.
- Latest live action gate audit consolidation: main now accounts all 11 live
  items, including the new
  `nle-render-engine-restructure-retained-surfaces` item. Future-device Release
  target-family auditing, high-tier STT split-source audit hardening, RNNoise
  required blocked reasons, and App Store tracked-probe fallback were integrated.
  Related audit unittest batch passed (`82 tests`), `git diff --check` passed,
  and `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root .
  --require-accounted` passed with `status=blocked_external_gates`,
  `all_local_gates_accounted=True`, `item_count=11`, and
  `safely_blocked_count=11`. This is scripts/docs audit proof only; it does not
  close device UX behavior, App Store account-side work, public STT2 exposure,
  low-end phone proof, or RNNoise acceptance.
- Latest frame-timing instrumentation slice: C170 adds CADisplayLink
  `targetTimestamp` interval measurement to the existing timeline playback
  render-clock budget. `timeline_playback_tick_coalescing_budget` now carries
  `vsync_*` sample/p95/max/expected/jitter/inferred-drop fields while
  `swiftui_playback_publish_budget` remains labeled as playback time-observer
  proxy timing. CPD packet
  `docs/archive_legacy/handoff_packets_20260708/20260706T115216Z-cpd-c170-cadisplaylink-vsync-frame-timing-instrument.md`
  was 수정채택. Focused simulator test, `git diff --check`, and generic iOS
  build passed. Connected-iPad install/launch and app-container log copy passed
  under `ios/Reports/Automation/20260706-205911-c170-vsync-frame-timing-install-*`,
  but no fresh `vsync_*` playback sample was present in that copied log. This is
  instrumentation/install proof only; connected-iPad vsync threshold proof
  remains separate.
- Latest NLE compatibility reporting slice: the local compatibility report now
  includes `undocumented_project_format_gates` that keep LumaFusion `.lfpackage`
  and VLLO native project compatibility explicitly blocked unless documented
  schema, vendor permission, or accepted user-owned export samples exist. The
  report writer focused test passed, NLE-specific audit assertions passed, and
  full live-action audit remains red only due unrelated high-tier STT gates plus
  existing live blockers. This does not close connected-device multiclip touch
  proof.
- Latest simulator-feasible NLE speed slice: C169 adds in-flight multisource
  composition rebuild coalescing. Same-signature rebuild requests now merge into
  the active generation through `NLEMultisourceCompositionInFlightRequest`,
  preserving playback/focus/speech intent and logging
  `nle_multisource_composition_rebuild_request_coalesced` instead of cancelling
  and rebuilding the same composition. CPD packet
  `docs/archive_legacy/handoff_packets_20260708/20260706T114102Z-cpd-nle-multisource-rebuild-coalescing-c169.md`
  was 수정채택. Focused simulator tests for in-flight media-open/playback
  coalescing, existing playback rebuild reuse, base multisource rebuild, and
  ready-signature skip passed; `git diff --check` and generic iOS build passed.
  This is source/simulator/build proof only, not physical UITouch closure.
- Latest source/simulator/build fix slice: C168 album project split Photos
  runtime restore. Connected-iPad app-container log
  `ios/Reports/Automation/20260706-202921-ipad-album-project-restore-check-latest.jsonl`
  showed album project `BMW iX3` loading while NLE rebuild skipped with
  `missing_runtime_asset` and Photos runtime reattachment failed all 8 split
  clips. The source fix allows direct Photos project restore when all NLE video
  clips share the same Photos local identifier, attaches the restored `AVAsset`
  to every matching NLE clip runtime entry, and schedules the multisource player
  rebuild. Focused simulator tests for same-identifier split restore,
  different-identifier defer behavior, and single Photos project restore passed;
  `git diff --check` and generic iOS build passed. Fresh iPad install/download
  and manual album-project reopen remain the behavior proof surface.
- At that historical handoff, `01.00.63 (120)` was the local and TestFlight checkpoint.
  Archive/export/upload passed; App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`, delivery UUID
  `11eede48-f022-43b7-83f5-6949bc34aa99`. Latest public release tag remains
  `v01.00.19`.
- Archive/export artifacts are
  `ios/Reports/Archives/Taption-01.00.63-120.xcarchive` and
  `ios/Reports/TestFlightExport/01.00.63-120/Taption.ipa`; binary-size
  observation is
  `docs/validation_evidence/release_binary_size_observations_01.00.63_120.json`.
  Connected-iPad install/launch was not rerun for this upload.
- Latest simulator runtime audit hardening slice: C167 adds `source_fps` to
  `swiftui_playback_publish_budget` and makes the analyzer, focused Swift test,
  and UITest runtime condition require the source/observer/display FPS trio.
  Latest simulator runtime log
  `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/A7317883-8A14-4C6E-A8FF-CE49DFE0B0C1/latest.jsonl`
  passed `analyze_nle_perceived_delay.py --require-event playback_publish
  --require-event interaction_frame_budget --max-frame-time-p95-ms 250` with
  `failures=[]`: `source_fps=30`, `observer_fps=30`, `display_fps=60`,
  `frame_sample_count max=59`, `playback_position_publish_count max=21`,
  `layout_count max=0`, `avplayer_item_rebuild_count max=2`, and
  `dropped_video_frames=0`. Focused unit, UITest, analyzer unit regression,
  `git diff --check`, and generic iOS build passed. This is observability/test
  hardening only, not connected-iPad touch/feel or CADisplayLink/vsync proof.
- Latest simulator runtime speed slice: C166 fixes the player source-FPS
  handoff so metadata/NLE composition playback passes `videoState.normalizedFPS`
  into `VideoPlaybackUXController.preparePlayer`; this prevents `clear()` from
  leaving 30fps playback on display-cadence time observation. The latest
  simulator runtime log
  `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/F278B4BC-FF56-4D12-8C9D-B91970533104/latest.jsonl`
  passed `analyze_nle_perceived_delay.py --require-event playback_publish
  --require-event interaction_frame_budget --max-frame-time-p95-ms 250` with
  `failures=[]`. C165 -> C166 max comparison: `frame_sample_count 113 -> 58`,
  `active_subtitle_projection_reuse_count 113 -> 58`,
  `c109_playback_position_publish_coalesced_count 71 -> 36`,
  `playback_position_publish_skip_count 21 -> 1`, `observer_fps=30`,
  `display_fps=60`, and `dropped_video_frames=0`. Focused unit, UITest,
  analyzer unit regression, and generic iOS build passed. KPD
  `20260706T110245Z-cpd` recommended in-flight composition cache-key
  coalescing; keep that as a next candidate, not as completed C166 work.
- Latest simulator runtime measurement proof: C165 extends
  `TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture`
  to wait for C164 fields on `swiftui_playback_publish_budget` with
  `frame_sample_count >= 1`. The generated runtime log
  `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/77C5EE82-948C-43DF-B7D5-917102F5144D/latest.jsonl`
  passed `analyze_nle_perceived_delay.py --require-event playback_publish
  --require-event interaction_frame_budget --max-frame-time-p95-ms 250` with
  `failures=[]`. Observed simulator max values: `frame_sample_count=113`,
  `frame_time_p95_ms=24.51`, `frame_time_max_ms=59.11`,
  `playback_position_publish_count=21`, `dropped_video_frames=0`,
  `avplayer_item_rebuild_count=2`. This does not claim connected-iPad touch
  feel, physical UITouch, CADisplayLink/vsync frame time, or true
  layoutSubviews counting.
- Latest simulator-feasible measurement slice: C164 extends the existing
  `swiftui_playback_publish_budget` event with per-interaction playback frame
  budget fields: playback time-observer callback p95/max proxy, sample count,
  dropped-frame access-log window value, SwiftUI publish-pass layout proxy, and
  actual `AVPlayerItem` rebuild count. The analyzer now supports
  `interaction_frame_budget` and optional `--max-frame-time-p95-ms`. `git diff
  --check`, focused `ContentViewModelTests` playback budget test on `iPad Air
  11-inch (M4)`, generic iOS build, and
  `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py` (`25`
  tests) passed. This does not claim CADisplayLink/vsync frame time, true
  layoutSubviews counting, connected-iPad touch feel, or physical UITouch
  proof.
- Latest simulator-feasible speed slice: C163 batches global-canvas
  subtitle/silence segment drawing into lane-level regular/overlap fill and
  stroke paths instead of per-segment `Path(rect)` calls. `git diff --check`,
  focused and adjacent `NLEClipStripTimelineLayoutTests` on `iPad Air 11-inch
  (M4)`, generic iOS build, and
  `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py` (`24`
  tests) passed. KPD `20260706T103902Z-cpd` recommended per-interaction frame
  budget instrumentation as the next measurement slice before retained
  CALayer/Metal or proxy-frame scrub work.
- Latest simulator-feasible editor interaction slice: C162 makes selected NLE
  clip boundaries magnet-snap to nearby subtitle edges and exact cut/NLE clip
  boundaries during trim/lengthen before the planner applies the delta. It also
  logs requested delta vs applied snap delta in `nle_clip_adjusted`. `git diff
  --check`, focused `ContentViewModelTests` NLE clip-boundary snap tests,
  adjacent NLE split/adjust tests on `iPad Air 11-inch (M4)`, and generic iOS
  build passed. This does not close connected-iPad drag/touch feel proof or
  physical UITouch gates.
- Latest simulator-feasible NLE / subtitle-generation speed slice: C161 avoids
  redundant fit-to-view global-canvas viewport reset/publish churn when the
  viewport is already settled at fit, and collapses progressive Whisper
  generated-segment diagnostics from three passes to one pass. `git diff
  --check`, focused simulator tests on `iPad Air 11-inch (M4)`, generic iOS
  build, and `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
  (`24` tests) passed. This does not close physical UITouch, connected-iPad
  runtime drag/touch, or Recognition latency gates.
- Latest simulator-feasible speed slice: C156 collapsed
  `WaveformPanelView.nleClipSegmentBoxes` from per-block SwiftUI
  `RoundedRectangle` fill/overlay primitives into a single Canvas render path
  while preserving the gray dimming and blue 50% opacity 1-pixel segment
  border. `git diff --check`, focused
  `TaptionTests/NLEClipStripTimelineLayoutTests` on `iPad Air 11-inch (M4)`,
  and generic iOS build passed. This does not close physical UITouch or
  connected-iPad CPU p95 gates.
- Latest launch hot-path slice: C157 removed
  `TaptionTemporaryWorkspace.usage()` from `ContentViewModel.init`, starts the
  model with `.empty` temporary usage, and refreshes usage immediately before
  Settings popup presentation. `git diff --check`, focused
  `TaptionTests/EditorCanvasPopupKeyboardCleanupSourceTests` on
  `iPad Air 11-inch (M4)`, and generic iOS build passed. Measured cold-launch
  p95 is still not claimed.
- Latest launch hot-path slice: C158 makes built-in subtitle font normalization
  bypass `CustomFontLibraryCatalog.registeredSnapshot()` and removes
  `registeredSnapshot(forceReload: true)` from `ContentViewModel.init`.
  `git diff --check`, focused `TaptionTests/CustomFontLibraryStoreTests` on
  `iPad Air 11-inch (M4)`, and generic iOS build passed after clearing
  generated `/tmp/taption-*dd` DerivedData from an initial no-space retry.
  Measured cold-launch p95 is still not claimed.
- Latest subtitle-generation throughput slice: C159 reduces progressive
  Whisper snapshot apply work by deriving stable/recognizing row counts and
  recognizing row IDs in one row-stats pass, then using sorted protected ranges
  with early exit for overlap filtering. `git diff --check`, focused
  `ContentViewModelTests` progressive Whisper tests on `iPad Air 11-inch (M4)`,
  and generic iOS build passed. Connected-iPad Recognition latency and heartbeat
  p95 are still not claimed.
- Connected iPad install/launch proof for `01.00.59 (116)` exists in
  `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
  `ios/Reports/Logs/device-launch.log`, and app-container logs copied to
  `ios/Reports/Automation/20260706-075947-ipad-build116-install-launch-*`.
  The latest launch row is session `C30F39FC-D4FF-4531-B4D0-D73424D011D4`.
- Commit `5912acaf2` is pushed to `origin/main` with the trackpad frame-X
  cache reuse optimization and 20260706 live gate evidence. The 01.00.59
  version/build bump and release note are the current closeout batch.
- Commit `7ea9af05c` is pushed to `origin/main` with the `01.00.58 (115)`
  version/build bump and release note. Commit `c9b2af4f1` is pushed with the
  waveform progress rendering gate, analyzer hardening, atomic STT fixture
  fallback, and stale keyboard focus-target cleanup.
- Commit `3494fc9e3` is pushed to `origin/main` with the waveform/static-fill/
  high-zoom render-clock optimization and `01.00.57 (114)` release-candidate
  proof docs.
- Commit `dfc006497` is pushed to `origin/main` after the edit-mode keyboard
  focus reacquisition/source fix, scrub seek throttle, and photo-library project
  runtime restore tests.
- Connected iPad install/launch proof exists in `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and `ios/Reports/Logs/device-launch.log`;
  it is not owner-workflow keyboard-stuck closure proof.
- The latest touch manual gate readiness smoke is
  `ios/Reports/Automation/20260706-073711-ipad-physical-two-finger-slice-manual-build115-smoke-*`;
  app `01.00.58 (115)` reached strict `touch_keyboard_fixture` readiness for
  session `A1BF752A-35B4-4467-8804-C466B2D5E6CE`, and the touch surface was
  enabled, but no physical two-finger UITouch slice reached the app
  (`surface_enabled_no_uitouch`), so the live item remains open.
- The latest touch manual gate harness hardening is
  `ios/Reports/Automation/20260706-031946-ipad-physical-two-finger-readiness-strict-smoke-*`;
  the gate now waits for strict current-launch fixture readiness, records the
  manual proof window, uses stable second-pass copies before analysis, and the
  analyzer rejects zero-offset visual reset logs as physical slice visual proof.
  The smoke proved current-session readiness/stable copy, then correctly failed
  with `surface_enabled_no_uitouch` because no real two-finger drag was
  performed.
- `docs/validation_evidence/live_action_item_gates_20260706.json` and
  `docs/validation_evidence/live_action_item_runbook_20260706.md` now account
  for all `10` live queue items, including
  `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`.
- The latest waveform loading fix is source/test/build plus iPad-log root-cause
  proved: prepatch
  device session `203F3CCA-99E2-4267-A039-A0CC5A5CC5AD` emitted
  `waveform_partial_loaded` `1787` times and final loaded at `394507ms`; the
  patched progress-publish policy reduced postpatch iPad fixture runs to `3-4`
  partial publishes with final loaded at `2485ms` / `4223ms`. See
  `ios/Reports/Automation/20260706-025612-ipad-waveform-fresh-latest.jsonl`,
  `ios/Reports/BetaDeviceTest/waveform-progress-postpatch-20260706T0304Z/`,
  and
  `ios/Reports/Automation/20260706-030534-ipad-waveform-postpatch-alive-latest.jsonl`.
  The current source hardens the shared waveform/VAD progress policy further to
  max `8` partial publishes, minimum `2.0s` interval, and minimum `12%`
  progress delta. Fresh iPad app-container proof at
  `ios/Reports/BetaDeviceTest/waveform-progress-max8-20260705T201118Z/`
  completed `basic_features` with `failures=[]`; session
  `FE066B1A-E48A-4313-86B2-A44166BFC867` emitted `2` partial publishes and
  final `waveform_loaded` at `2639ms`.
- Latest waveform UI-cache hardening follow-up: copied iPad app-container logs
  at
  `ios/Reports/Automation/20260705-180551-ipad-waveform-canvas-content-invalidation-latest.jsonl`
  show the remaining delay mechanism after progress throttling: valid partial
  peak arrays were available within `58-84ms`, but the visible waveform cache
  stayed empty until final `waveform_loaded` around `3.6-4.0s`. The current
  source now applies valid partial peaks to `waveformPeaks` / `waveformCache`
  immediately while keeping `waveformLoadState` in `.loading`; final
  `waveform_loaded` still closes the request. `git diff --check`, focused
  `ContentViewModelTests` waveform progress tests, C155 focused cache tests, and
  generic iOS build passed. Fresh iPad collection was not available in this
  session: iCloud `TaptionLogs` contained no fresh file beyond `.DS_Store`, and
  direct app-container collect failed with `CoreDeviceError 1011`.
- Latest waveform persistent-cache hardening: copied iPad app-container logs
  from the currently installed build `116` at
  `ios/Reports/Automation/20260706-084121-ipad-keyboard-trackpad-precommit-existing-app-latest.jsonl`
  showed repeated completed waveform extraction for the same long project after
  the partial-publish fix (`32` starts / `32` loads overall; repeated
  `내 프로젝트 (9).mp4` final load times `12540ms`, `9565ms`, `9337ms`).
  `WaveformAsyncLoader` now writes non-empty peak arrays to a bounded
  caches-directory store keyed by the existing waveform cache key, rehydrates
  memory from disk, and logs `cache_hit` / `cache_source` on
  `waveform_loaded`. Generic iOS build and `build-for-testing` passed. Focused
  simulator execution was blocked before test-body execution by simulator
  `Busy` preflight on two iPad simulator destinations, so the new disk-cache
  unit test is compiled but not runtime-executed in this snapshot. Fresh dirty
  build iPad runtime proof is also not claimed because the connected device
  still needs free staging space before reinstall.
- Current `01.00.57 (114)` iPad proof after the post-C145 speed slices is
  `ios/Reports/BetaDeviceTest/c148-highzoom-renderclock-24hz-text-visible-20260705T211252Z/`.
  It passed strict NLE text-visible analysis with `failures=[]`, CPU p95
  `77.4`, frame drops `0`, display/source/observer max `120/30/30`, C112 target
  visual publish p95 `24.0Hz`, and session waveform `partial/loaded` at
  `408ms/929ms`. Same-build C146/C147 attempts failed only the strict CPU gate
  at `81.2` / `81.3`, before the high-zoom 24Hz render-clock policy landed.
- The latest touch/NLE response optimization skips redundant multi-source NLE
  AV composition/player rebuilds when the current player/export runtime and
  waveform cache key already match the requested clip/FPS signature, and skips
  duplicate trackpad slice visual no-op state/log writes. Focused NLE tests,
  focused trackpad/source tests, `git diff --check`, and generic iOS build
  passed. This is not closure proof for the physical two-finger UITouch gate.
- The latest trackpad coordinate-cache optimization reuses
  `TimelineFrameXCoordinateCache` inside `TimelineTrackpadView`, so trackpad
  drag/double-tap/pinch layout paths share precomputed frame-X coordinates with
  `TimelineViewportCanvas`. Focused `TimelineViewportLayoutTests` and
  `NLEDragSkimmingPolicyTests` plus generic iOS build passed; physical
  two-finger UITouch closure remains separate.
- The latest dirty keyboard/trackpad/tab-timing hardening keeps this same proof
  boundary: two-finger tap completion now waits for all active touches, physical
  two-finger tap diagnostics classify `touch_window_kind=two_finger_tap`, slice
  routing checks `allowsTwoFingerSlice`, keyboard-navigation Enter does not
  reacquire focus while timeline text editing is already active, Tab Timing
  merge popup presentation cleans non-text popup state first, and nearest-edge
  Tab Timing fallback ignores far-away subtitle edges. Focused tests passed in
  `ios/Reports/Logs/dirty-keyboard-trackpad-focused-tests.log`; generic iOS
  build passed. Copied iPad logs
  `ios/Reports/Automation/20260706-084121-ipad-keyboard-trackpad-precommit-existing-app-*`
  are from the installed build `116`, not dirty-build behavior proof, and the
  connected iPad still needs free staging space before reinstall.
- The latest NLE waveform render micro-cache slice computes
  `NLEMulticlipTimelinePlanner.clipStripBlocks` once per `WaveformPanelView`
  render pass and shares the resulting blocks across the waveform overlay and
  widget segment boxes. This keeps the existing live playback refresh contract
  while removing duplicate filter/sort/map work from the high-frequency
  waveform/timeline surface. Focused source check, focused
  `NLEClipStripTimelineLayoutTests` execution,
  `build-for-testing`, and generic iOS build passed. Fresh device-inside logs
  were copied to
  `ios/Reports/Automation/20260706-090158-goal-continuation-device-inside-log-postcache-*`;
  they are installed build `116` logs and are not current-HEAD runtime proof.
  Three read-only subagents were closed after review. Persistent
  VAD/speech-region caching has since been implemented locally; the next gate is
  freeing iPad staging storage, installing current HEAD, and proving
  `cache_hit=true` with `cache_source=disk` / `combined_disk` in app-container
  logs after repeated same-media reopen or relaunch.
- The latest standalone VAD optimization keeps manual VAD behavior intact while
  throttling speech-region progress through `WaveformProgressPublishPolicy` and
  moving standalone/background speech-region extraction priority to `.utility`.
  Focused Core tests, focused VAD/ViewModel regression tests, `git diff --check`,
  and generic iOS build passed; connected-iPad VAD popup/overlay visual proof
  remains open.
- The latest manual VAD cut-boundary foundation slice starts the existing
  provisional `VideoCutBoundaryBackgroundDetector` when explicit manual VAD
  begins, merges detected frames with the current timeline frame count, and
  preserves existing exact candidates. Focused boundary/detector/ViewModel
  tests, `git diff --check`, and generic iOS build passed. This is not item 4
  closure: precise desktop-style cut detection, ruler-created/user-dragged
  exact boundary persistence, ruler handles, magnetic snapping, Whisper edge
  alignment, and connected-iPad visual proof remain open in `ACTION_ITEMS.md`.
- The latest cut-boundary persistence foundation writes current runtime
  exact/detected boundary candidates into local `.aissproj` analysis payloads
  and autosave env, restores autosaved candidates from recent projects, and
  dirties autosave for boundary-only manual VAD changes. Focused simulator
  project/autosave/boundary tests, `git diff --check`, and generic iOS build
  passed. A connected-iPad focused test attempt failed before test-body
  execution because the device had no install staging space; see
  `ios/Reports/Logs/cut-boundary-persistence-focused-tests-ipad-storage-blocked.log`.
  Item 4 remains open for ruler-created/user-dragged exact boundary persistence,
  ruler UI, magnetic snapping, precise detection, Whisper edge alignment, and
  visual device proof.
- The latest C132 speed slice adds retained visible-window subtitle layout
  caching in `SubtitleFrameTrackView` and emits
  `c132_retained_visible_window_layout_cache_*` render-packet diagnostics.
  Focused render-window/static-cache/source tests, `git diff --check`,
  `validate_version.sh`, and generic iOS build passed. The follow-up C132
  analyzer gate is wired into the text-visible/NLE runners and focused script
  tests passed. Fresh connected-iPad C132 runtime-log proof is at
  `ios/Reports/BetaDeviceTest/c132-retained-visible-layout-cache-text-visible-20260705T191217Z/c132-focused-summary.json`
  with `failures=[]`, session `C6DEC4B5-F3AA-4750-9755-82E7E6A9B96C`,
  render packet samples `17`, active ratio `1.0`, playback hit records `13`,
  and playback lookup/hit/miss max `459/385/74`. The full text-visible runner
  still failed separate strict gates (`cpu_p95=92.9`, C117 sent count `2`,
  playhead widget source contract), so full NLE performance proof and physical
  UITouch proof remain open.
- The latest C117/playhead cleanup suppresses playback boundary-position fanout
  during active playback boundary transactions, restores playhead placement
  diagnostics to `base_visible_playhead`, reuses identical static fill surface
  inputs, skips inactive boundary-handle reset diagnostics during playback, and
  samples clean playhead-widget reappears instead of logging every subtitle
  boundary. Fresh iPad proof at
  `ios/Reports/BetaDeviceTest/c136-playhead-clean-reappear-throttle-text-visible-20260705T194034Z/`
  keeps waveform session counts `1/1/1`, C117 sent max `0`, playhead source
  `base_visible_playhead:10`, frame drops `0`, and reduces playhead-widget
  placement logs from `73` to `10`; the full gate now fails only
  `cpu_p95=86.5 > 80`. Next CPU owner is dense SwiftUI primitive/hit-test
  pressure, not C117/source fanout.
- The latest C137 dense hit-test overlay slice collapses skipped subtitle
  hit-test-only segment overlays into one track-level filtered overlay and
  separates actual hit-test primitives from preserved input coverage in the
  analyzer. Fresh iPad proof at
  `ios/Reports/BetaDeviceTest/c137-track-hit-test-overlay-text-visible-20260705T195952Z/`
  records `c114_hit_test_only_primitive_count_max=1`,
  `c114_input_hit_test_primitive_count_max=32`,
  `c114_input_hit_test_coverage_count_max=66`,
  `c114_input_hit_test_preservation_violation_count_sum=0`,
  `c137_track_hit_test_overlay_target_count_max=64`,
  `c137_input_hit_test_primitive_reduction_count_max=63`, and frame drops `0`.
  The earlier full strict gate failed only on `cpu_p95=81.4 > 80`; this failure
  is superseded by the C145 proof below.
- The latest C145 text-visible NLE strict gate is closed on connected iPad:
  `ios/Reports/BetaDeviceTest/c145-forward-text-window-midpoint-text-visible-20260705T204440Z/`.
  Root cause after C137 was playback layout/source-window churn in
  `SubtitleFrameTrackView`: active/selected subtitle IDs were still pinning the
  visible layout cache key during localized playback, and symmetric static text
  source retention could create row-10 C116/C119 cache misses. The fix excludes
  localized playback active/selected IDs from layout pinned IDs, builds only
  active/selected localized highlight primitives, and biases retained static
  text source windows `0.6/1.4` viewport toward playback direction. Proof
  recorded failures `[]`, CPU p95 `78.0`, frame drops `0`, visible/static max
  `65/68`, C116/C119 miss/rebuild/fallback max `0/0/0`, C132 lookup/hit/miss
  max `474/467/7`, and C137 track overlay active records `16`. The remaining
  live blocker in `ACTION_ITEMS.md` is the separate physical same-direction
  two-finger UITouch proof.
- The latest C146 static fill assembly speed slice removes per-block full chrome
  resolver work from `SubtitleSegmentTrackStaticFillPrimitiveFactory` by
  pre-resolving static gap, merge-preview, and inactive subtitle fill colors for
  the retained timeline surface. Focused connected-iPad unit proof passed:
  `TaptionTests/SegmentTimelineChromeStyleResolverTests/staticFillPrimitiveFactoryMatchesStaticResolverFillContract`.
- Latest device-inside keyboard/touch logs:
  `ios/Reports/Automation/20260706-055134-goal-continuation-current-device-log-*`
  show `stuck_candidate=false`, `final_keyboard_visible=false`, and
  `final_keyboard_height=0.0`. Focused keyboard XCUITest
  `ios/Reports/BetaDeviceTest/20260706T0554-keyboard-stuck-focused-current/`
  failed before workflow execution on host Automation Mode timeout, so keyboard
  closure remains open.
- The latest NLE/waveform responsiveness slice adds cross-render memoization for
  `NLEMulticlipTimelinePlanner.clipStripBlocks` in `WaveformPanelView` through
  `NLEClipStripBlockCacheOwner`. The cache reuses unchanged clip signatures
  across playback/layout reevaluations and rebuilds on selection, label, frame,
  track, kind, or `totalFrames` changes. Validation passed `git diff --check`,
  focused simulator method tests for the cache/source contract, and generic iOS
  build. A wider planner class run still fails the pre-existing
  `snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange`
  test; no current-HEAD connected-iPad runtime proof is claimed because the iPad
  is not connected.
- KPD long-file cleanup is partially adopted in the current source tree:
  Whisper menu recognition now lives in
  `ios/Taption/UI/Release/ContentViewModel+WhisperMenuRecognition.swift`, and
  large `ContentViewModelTests` groups are split across
  `ContentViewModelTests+NLEClipEditing.swift`,
  `ContentViewModelTests+NLERuntimeRestore.swift`,
  `ContentViewModelTests+NLETestHelpers.swift`,
  `ContentViewModelTests+WhisperMenu.swift`, and
  `ContentViewModelTests+WhisperProgressive.swift`. Generic iOS build passes
  after widening the three cross-file Whisper progressive helpers from
  file-private to module-internal.
- Latest simulator-feasible waveform/NLE responsiveness slice is C154 subtitle
  frame-track block collection memoization. `SubtitleFrameTrackView` now caches
  the pre-canvas `timelineBlocks(...)` result and attached boundary-diamond key
  set across unchanged subtitle/preview/frame-range inputs, reducing repeated
  full subtitle-track rebuild work during static, scroll, layout, and selection
  body reevaluations. Proof passed `git diff --check`, targeted simulator
  `SubtitleFrameTrackBlockCollectionCacheTests`, source guard
  `NLEClipStripTimelineLayoutTests` on `iPad (A16)`, and generic iOS build. No
  current-HEAD iPad runtime proof is claimed; physical same-direction two-finger
  UITouch proof remains the live touch gate.
- Previous simulator-feasible waveform/NLE responsiveness slice was C153 NLE clip
  availability memoization. `WaveformPanelView` caches selected-clip
  adjustment/move availability with a source-aware signature, avoiding repeated
  planner filter/sort work during scroll/zoom/layout/selection body
  reevaluations when clip topology and source ranges are unchanged. Proof passed
  `git diff --check`, targeted simulator `NLEClipAvailabilityCacheTests`, source
  guard `NLEClipStripTimelineLayoutTests` on `iPad (A16)`, and generic iOS build.
  No current-HEAD iPad runtime proof is claimed; physical same-direction
  two-finger UITouch proof remains the live touch gate.
- Earlier simulator-feasible waveform/NLE responsiveness slice was C152
  waveform retained render window. `WaveformPanelView` now renders
  `DetailedWaveformView` into a page-aligned content-space window with one
  viewport page of margin on both sides, so scroll ticks can move the retained
  waveform via the parent offset instead of changing the waveform visible range
  every tick. Proof passed `git diff --check`, targeted simulator
  `WaveformRetainedRenderWindowPolicyTests` on `iPad (A16)`, and generic iOS
  build. No current-HEAD iPad runtime proof is claimed; physical
  same-direction two-finger UITouch proof remains the live touch gate.
- The same closeout includes small source/test-target UX hardening around gap
  row tap policy, frame-jump digit caps, split-preview empty text, voice-script
  artifact move conflicts, lock-protected timeline render deferral gates,
  AISS minimum clip end-frame mapping, diagnostic file-handle close, AV1
  frame-index clamping, and paired boundary move capacity. Focused owner test
  execution was blocked before test-body execution by simulator `Busy`;
  simulator `build-for-testing` passed, so the new tests compile but runtime
  execution remains environment-limited. A later focused `RecentProjectStoreTests`
  run passed for the managed-folder recency preservation change.
- Device runtime behavior remains separate from release upload/install proof.
- Current execution source of truth is `docs/planning_queue/ACTION_ITEMS.md`.
- Historical release, NLE, STT, Jammini, and long handoff notes were compacted
  into `docs/archive_legacy/`.

## Required Closeout

Every meaningful handoff must state:

1. what changed
2. owner files touched
3. validation commands and results
4. reports, logs, snapshots, or evidence paths updated
5. skipped validation or blockers
6. next action item
7. unrelated dirty files that were already present

## Task Routes

- Docs-only task: update `docs/README.md` or the relevant folder README, run
  `git diff --check`, and confirm active/archive routing is still clear.
- Product or UX task: update owning product docs/help/tests when behavior
  changes, then run the narrowest unit/build/log proof that covers the owner
  path. Visual or interaction-heavy work needs screenshot, simulator, or
  connected-device evidence when in scope.
- Release task: update version sources, release note, validation snapshot, and
  run `cd ios && Scripts/validate_version.sh`. Keep archive/export/upload proof
  separate from connected-device behavior proof.
- Agent/Jammini task: use
  `docs/agent_communication/sentinel/handoffs/*.md` for physical packets and
  keep `docs/agent_communication/sentinel/handoff.md` compact.

## Preferred Locations

- active queue: `docs/planning_queue/ACTION_ITEMS.md`
- completed queue history: `docs/planning_queue/complete_action_item.md`
- validation policy: `docs/quality_validation/VALIDATION.md`
- generated evidence: `ios/Reports/`
- release note: `docs/release_notes/RELEASE_v01.00.58.md`
- historical archive: `docs/archive_legacy/`

Do not copy long dated logs back into this file. Summarize the current truth and
point to the artifact path.
