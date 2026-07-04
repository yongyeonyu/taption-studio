# ACTION_ITEMS.md

## Operating Rules

- This file is the single source of truth for every remaining Taption action
  item. Do not keep a separate live NLE queue, Whisper queue, roadmap queue, or
  handoff-only queue outside this file.
- Completed work and proof summaries move to
  `docs/planning_queue/complete_action_item.md`.
- Rejected experiments and false proof methods move to
  `docs/planning_queue/waste_action_item.md`.
- `docs/nle_engine/*`, `docs/speech_stt/*`, release notes, validation evidence,
  and Jammini handoffs are reference/proof ledgers only. If a future task still
  needs action, copy the action here and keep the other document non-live.
- UI / UX changes are allowed only when the owner explicitly requested them.
- UI / UX baselines may change when the owner explicitly requests a new
  direction; preserve unrelated behavior outside that requested scope.
- Broad simulator/full regression runs are owner-requested only. Default
  validation is focused test/build/log proof for the touched owner path.
- Connected iPad proof is preferred when the owner reports an iPad-only runtime,
  touch, playback, or STT symptom.

## Current Context

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- latest local checkpoint: `01.00.56 (113)`
- latest TestFlight result: build `113`, `VALID` / `INTERNAL_ONLY`, delivery UUID
  `81a21000-87df-4566-8dbc-d3ee2b989c4e`
- latest connected-iPad NLE playback proof is
  `ios/Reports/NLEValidationMatrix/current-head-final-nle-playback-proof-20260702T152900Z-build108/`
  plus strict real-device proof gate
  `current-head-final-nle-real-device-proof-20260702T152900Z-build108-cpu66`.
  Latest connected-iPad visual proof is
  `ios/Reports/BetaDeviceTest/current-head-nle-visual-proof-20260702T153100Z-build108/`.
  Latest connected-iPad AV1 route/cancel proof is
  `ios/Reports/NLEValidationMatrix/current-head-av1-route-proof-20260702T153300Z-build108/`.
- latest release tag: `v01.00.19`
- current product direction: paid-upfront first public release, no ads in the
  public paid product, on-device Recognition included as a paid value pillar.
- current implementation priority: playback/NLE speed, visible UI breakage
  guards, Recognition quality/lifecycle proof, paid-release cleanup.
- 현재 AV1 release path는 direct original-AV1 editor playback이 아니라 AV1
  detection -> HEVC compatibility transcode -> native AVPlayer editing이다.

## Live Action Item Order

- remaining live action item count: `7`
- current active order: `1 / 7`
- current active item: `touch-latency-procreate-class-input-pipeline`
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
- order:
  1. `touch-latency-procreate-class-input-pipeline`
  2. `recognition-model-lifecycle-hardening`
  3. `video-player-l-handle-topmost-touch-target`
  4. `app-store-closeout`
  5. `ipad-portrait-refinement-and-iphone-support`
  6. `high-tier-stt1-stt2-vad-ensemble`
  7. `rnnoise-audio-noise-reduction`

## P0. Complete NLE / Playback Speed

### `touch-latency-procreate-class-input-pipeline`

- Symptom: touch response feels slow during editing.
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
- Status:
  1. Keep any future physical same-direction two-finger drag as a separate
     proof row if XCTest or manual production observation can emit real UITouch
     evidence; do not merge it with the internal replay row.
  2. Rerun connected-iPad comprehensive proof with
     `--require-xcui-trackpad-two-finger-slice-proof` only after the physical body
     can emit current-session slice mode, visual, request, drag-summary, and
     model-commit evidence.
  3. Keep touch widget, playhead, subtitle boundary handles, red slice handle,
     and global canvas movement as separate report rows so future regressions do
     not hide under one broad touch pass.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`

## P0. Recognition / Whisper / STT

### `recognition-model-lifecycle-hardening`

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
- Remaining actions:
  1. Run connected-iPad post-relaunch persistence proof for Medium after a clean,
     manifest-accepted install. Small and Large now have connected-iPad
     no-redownload proof, but the full Small/Medium/Large gate remains open until
     Medium is present. The current Medium no-manifest rejection path is proven
     and must stay blocked until that manifest proof exists.
  2. Add accepted remote-download behavior before public release. Local partial-folder,
     checksum-mismatch repair, storage-pressure cleanup, and download-failure
     rollback are in place, but connected-iPad post-relaunch proof for
     Medium after a clean manifest-accepted download remains open.
  3. Implement accurate progressive Whisper publishing so reliable segments
     appear during Recognition without waiting for the full job to finish.
  4. Complete model metadata display follow-up for full detail surfaces. Version
     plus installed size now appears from cached install-info; checksum/source,
     install date, and local path category remain proof/detail fields until a
     dedicated expanded model-info surface is added. Keep update buttons visible
     only when a verified newer manifest version exists.
  5. Run the Medium regression audit against older working behavior, then attach
     connected-iPad proof for install, recognition, delete, and relaunch
     persistence before enabling public Medium download.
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
- Medium unavailable improvement plan:
  1. Keep Medium unavailable until a Taption-controlled manifest entry is paired
     with actual connected-iPad post-relaunch no-redownload proof for
     `medium_multilingual`.
  2. Do not enable Medium by only flipping `isRuntimeDownloadSupported`; the
     runtime gate must require manifest/checksum/download proof and reject
     stale or partial local cache folders.
  3. Keep the implemented menu rejection copy/log field split covered:
     diagnostics now distinguish `runtime_download_supported=false`,
     `model_gate_reason`, `manifest_gate_reason`,
     `manifest_gate_original_reason`, `medium_manifest_missing`,
     `medium_manifest_entry_invalid`, and `medium_download_proof_missing`.
  4. Add focused tests and connected-iPad proof for Medium download rejection,
     manifest-accepted enablement, partial-download cleanup, storage-pressure
     rollback, and post-delete `extra_remaining_file_count=0`.
- Mechanical release gate:
  - `STT_RELEASE_QUALITY_MATRIX.json` must keep
    `model_lifecycle_manifest_checksum_storage` failing until
    connected-iPad post-relaunch Small/Medium/Large persistence proof is
    attached.
  - `release_wording_local_ml_resource` now has Help/App Review wording evidence
    attached and should remain passing unless that copy regresses.
  - `audit_medium_model_enablement_gate.py --require-blocked` must pass until
    Medium has both connected-iPad manifest-accepted download proof and
    post-relaunch Small/Medium/Large no-redownload proof. After those proofs are
    attached, the same audit should be moved to `--require-accepted` before
    public release.
  - `audit_whisper_model_storage_surface.py --require-pass` must keep passing so
    model storage stays in user-visible app-owned Documents storage rather than
    silently drifting back to private Application Support-only storage.

## P0. UI / Editor Interaction

### `video-player-l-handle-topmost-touch-target`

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

### `ui-polish-file-info-exit-auto-caption-progress`

- Requirement:
  - Remove the background behind the file information text at the top of the
    video player widget in both iPad and iPhone modes.
  - Remove the border box around the `Exit` menu in both iPad and iPhone modes.
  - In iPad mode only, show the Auto Caption progress bar directly under the
    `Auto Caption` menu text while subtitle generation is running.
  - The Auto Caption menu text must keep the same top alignment and vertical
    position whether the progress bar is visible or hidden. Showing progress
    must not make the menu text jump.
  - The Auto Caption progress bar must be visually frontmost and remain visible
    above overlapping menu/timeline layers.
- Remaining actions:
  1. 완료: iPad / iPhone 공용 `VideoSourceStatusView`에서 file information
     text의 opaque background와 border stroke를 제거하고, readability는
     text shadow contract로 유지했다.
  2. 완료: iPad / iPhone bottom menu `Exit` 호출부에서 framed background /
     border 인자를 제거했고, shared button의 hit target과 accessibility
     label / identifier는 유지했다.
  3. 완료: Auto Caption inline progress는 iPad-only policy로 연결했고, bar는
     label layout height를 늘리지 않는 overlay slot으로 이동했다. Phone은
     inline progress를 숨기고 recognition activity dot만 유지한다.
  4. 완료: focused UX policy tests가 file-info text-only chrome, `Exit`
     text-only chrome, iPad-only Auto Caption progress, layout-neutral progress
     overlay, and frontmost progress z-index contract를 검증한다.
  5. 남은 proof: connected-iPad STT / bottom-menu frontmost runtime proof는
     host Automation Mode timeout이 해소된 뒤
     `run_stt_installed_small_prewarm_beta_plan.sh` 또는 equivalent current
     STT progress beta plan으로 재실행해야 한다.
  - `2026-07-04 KST`: local validation passed `git diff --check`,
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/BottomMenuPresentationTests
    -only-testing:TaptionTests/VideoSourceStatusDisplayPolicyTests -quiet`,
    and `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`. This is local code / policy proof
    only; it does not replace current physical-device progress visibility proof.

## P0. Real-Device Automatic Validation

## P1. Release-Adjacent Backlog

### `app-store-closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, review
  notes, open-source notices, and build-number bump.
- Any future build-number bump requires `cd ios && Scripts/validate_version.sh`.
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
- Remaining actions:
  1. Create or verify the App Store Connect app version text for `01.00.56`,
     then verify metadata, privacy answers, screenshots, review notes, and paid
     pricing tier from the actual account UI before release. Local source copy
     and TestFlight delivery are audited, but account-side fields are still not
     proven.
  2. Re-run version validation after any future build-number bump.

## P2. Post-Release Roadmap

### `nle-project-compatibility-and-multiclip-editing`

- Direction: Taption is moving toward a video-editing program, not only a
  single-video subtitle editor. Project storage, import/export, and edit
  operations must be planned around an NLE-style project graph.
- Project compatibility plan:
  1. Research LumaFusion, VLLO, and Final Cut Pro project/interchange formats
     before implementation. Prefer documented, legally safe interchange formats
     such as FCPXML/EDL/XML/package export where available; do not write private
     proprietary project bundles unless the format is documented and allowed.
  2. Define Taption's native project file/package structure so it can preserve
     media references, clip timing, cuts, captions, waveform/VAD/STT artifacts,
     edit history, and export settings without losing compatibility metadata.
  3. Add import/export compatibility gates for each supported external NLE path:
     media relinking, clip order, clip boundaries, timeline timebase, caption
     text/timing, and round-trip loss reporting.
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

### `ipad-portrait-refinement-and-iphone-support`

- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit
- low-memory iPhone Recognition/AVPlayer peak guard
- touch-target and 2D gesture arbitration proof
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
- Remaining actions:
  1. Capture low-end phone connected-device performance proof before changing
     the Release target device family.

### `high-tier-stt1-stt2-vad-ensemble`

- Keep single-model Recognition as default.
- Optional high-tier ensemble is hidden/internal until connected-device
  memory/thermal/performance proof passes.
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
- Remaining actions:
  1. Keep default Recognition on the single-model path until an explicit owner
     enablement decision says to expose the high-tier ensemble.
  2. If the owner approves public/default high-tier exposure, rerun the
     connected-device mitigation proof on the target build/media before
     enabling it for users.
  3. Build a separate STT2 model list/download surface. STT2 candidates must be
     commercial-use-safe only, and must include both multilingual options and
     language-specialized options where they are better for the user's app
     language.
  4. Add app-language-aware STT2 selection planning: Korean UI should prefer a
     proven Korean-specialized model when its license, quality, and runtime
     proof beat the multilingual default; German should do the same for a
     German-specialized model; unsupported locales should fall back to the
     verified multilingual model.
  5. Keep STT2 model catalog entries fail-closed until license/commercial-use,
     model artifact checksum, byte size, version, runtime compatibility,
     privacy/App Review wording, and connected-device performance proof are all
     accepted.

### `rnnoise-audio-noise-reduction`

- license check
- bridge/wrapper design
- AVAssetReader/Writer proof
- release/premium surface decision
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
- Remaining actions:
  1. Replace the test-target prototype with a reviewed hidden/internal
     source/model wrapper only after the source/model acceptance audit reports
     `accepted`.
  2. Replace the prototype processor with reviewed RNNoise source/model
     processing and prove it preserves the existing shared-cache manifest
     contract with duration/sample drift bounds.
  3. Add low-end iPad/iPhone CPU, memory, thermal, battery, Recognition latency,
     and playback/edit responsiveness proof before any user-visible UI.
  4. Add accepted model license proof before shipping. Model name/version/
     checksum/byte count, hidden/internal version-display/delete lifecycle proof,
     and App Review/privacy wording draft are pinned. The model tarball license
     review is now explicit and found no separate model license file, so legal /
     App Review must accept that surface or a replacement model artifact before
     release.
