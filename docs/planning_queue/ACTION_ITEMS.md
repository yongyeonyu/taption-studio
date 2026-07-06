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
- latest local checkpoint: `01.00.59 (116)`
- latest TestFlight result: build `116`, `VALID` / `INTERNAL_ONLY`, delivery UUID
  `4a912ac7-9027-408e-8592-8e38db773bb0`
- current release candidate: `01.00.59 (116)` archived/exported/uploaded;
  TestFlight build `116` is the latest delivery proof.
- latest connected-iPad install/launch proof: app `01.00.59 (116)` installed
  and launched on iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; app-container
  logs copied to
  `ios/Reports/Automation/20260706-075947-ipad-build116-install-launch-*`.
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

- remaining live action item count: `10`
- current active order: `1 / 10`
- current active item: `touch-latency-procreate-class-input-pipeline`
- Detailed completed proof context for the live queue moved to
  `docs/planning_queue/complete_action_item.md`; current executable evidence
  remains under `docs/validation_evidence/` and `ios/Reports/`.
- Current blockers by item:
  1. Touch latency: physical two-finger slice UITouch proof is still required;
     internal replay remains separate.
  2. iPad keyboard stuck dismissal: a focus-reacquisition source fix is pushed,
     but affected-workflow real-device logs and closure proof are still required.
  3. Manual VAD menu: VAD now stays idle on load, the bottom-menu `VAD` popup
     can start explicit detection, Auto Caption runs VAD preflight when needed,
     and the popup can deep-link to the existing advanced VAD settings.
  4. Manual VAD-linked cut boundaries: existing media-load cut candidate
     background scan stays provisional, and manual VAD now also triggers a
     provisional cut-candidate scan/merge foundation. Current runtime
     candidates persist through local project save and autosave env, while
     precise cut-boundary detection, ruler edit handles, magnetic snapping, and
     Whisper edge forcing remain open.
  5. Recognition model lifecycle: Medium manifest-accepted install/relaunch
     proof and VAD accuracy acceptance are still open; Medium must be fixed
     before release, using an alternate acceptable Medium model if the current
     model route remains unavailable.
  6. App Store closeout: account-side App Store Text, metadata, privacy,
     screenshots, review notes, and paid pricing are still unverified.
  7. NLE compatibility: local Taption package/FCPXML compatibility gates pass;
     LumaFusion/VLLO project formats stay blocked, and connected-device
     multiclip touch proof remains open.
  8. iPhone support: low-end phone connected-device performance proof is still
     required before changing release target family.
  9. High-tier STT1/STT2/VAD: STT2 regional-specialized models and the
     higher-tier ensemble are required follow-ups; accepted connected-device
     proof remains required before public/default exposure.
  10. RNNoise: RNNoise implementation is required for the ensemble path; model
     license/App Review approval plus connected/low-end performance proof remain
     required before user-visible UI.
- order:
  1. `touch-latency-procreate-class-input-pipeline`
  2. `ipad-keyboard-spurious-popup-stuck-dismissal`
  3. `manual-vad-menu-and-explicit-speech-region-detection`
  4. `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`
  5. `recognition-model-lifecycle-hardening`
  6. `app-store-closeout`
  7. `nle-project-compatibility-and-multiclip-editing`
  8. `ipad-portrait-refinement-and-iphone-support`
  9. `high-tier-stt1-stt2-vad-ensemble`
  10. `rnnoise-audio-noise-reduction`

## P0. Complete NLE / Playback Speed

### `touch-latency-procreate-class-input-pipeline`

- Symptom: touch response feels slow during editing.
- Current evidence:
  1. `20260705T062754Z-touch-two-finger-replay-postpush` connected-iPad
     XCUITest internal replay passed with analyzer `failures: []`; replay counts
     were mode `2`, visual `2`, request `1`, drag summary `1`, model commit
     `1`, and replay source `6`.
  2. `20260705-153310-touch-physical-two-finger-postpush-check` physical gate
     copied fresh app-container logs and intentionally failed the physical
     requirement: mode/visual/request/drag-summary/model-commit physical counts
     all remained `0`, while replay counts stayed present. Keep this item open
     until a real manual production observation or XCTest body emits non-replay
     UITouch evidence.
  3. `2026-07-05 KST` local implementation slice: two-finger slice visual
     feedback now consumes coalesced/predicted `UIEvent` samples only for
     preview latency, while model commit/split/delete decisions still use actual
     `UITouch` state. The staged replay UITest now waits for video readiness
     before tapping the replay trigger, and `analyze_device_timeline_log.py`
     now keeps JSON output strict by moving the human summary line to stderr.
     Focused proof passed script/unit/generic-build gates; connected-device
     XCUITest proof remains blocked until host Automation Mode can be enabled.
  4. `2026-07-05 KST` proof-contract hardening slice: real UIKit touch callbacks
     now stamp timeline trackpad logs and two-finger slice editor traces with
     `touch_event_source=ui_touch` and
     `touch_surface_event_path=physical_uikit_callback`; the physical two-finger
     analyzer gate now requires that marker and continues to reject internal
     replay as physical proof. Focused analyzer tests passed, and the existing
     replay report still passes the replay gate while failing the physical gate.
  5. `20260705-201425-touch-physical-two-finger-ui-touch-20260705-201340`
     manual physical gate copied fresh app-container logs from app version
     `01.00.56` build `113` and correctly failed because no current-session
     timeline trackpad touch reached the app: touch samples, latency rows, drag
     summaries, and all physical two-finger slice mode/visual/request/summary/
     model-commit counts were `0`; stale older touch rows were excluded.
  6. `2026-07-05 KST` manual gate hardening slice: the physical two-finger
     manual gate can now stage the existing touch-keyboard beta fixture, copy
     the paired video/subtitle into the app container, and relaunch Taption with
     `TAPTION_BETA_DEVICE_TEST_PLAN=touch_keyboard_fixture` before the manual
     wait window, so the next attempt starts from an editor/timeline/trackpad
     state instead of a plain app launch.
  7. `20260705-202651-ipad-physical-two-finger-slice-manual` connected-iPad
     staged-fixture smoke passed with analyzer `failures: []` on app
     `01.00.56` build `113`; the beta fixture reached
     `beta_device_test_completed`, loaded the paired SRT with subtitle count
     `2`, and produced fresh app-container automation logs. This proves the
     manual gate preparation path only; the physical two-finger drag itself was
     not attempted in that 0-second smoke and remains open.
  8. `2026-07-05 KST` continuation check on `main` commit `48fc2d98e` installed
     and launched the current build on connected iPad
     `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, collected fresh app-container
     automation/input logs under
     `ios/Reports/Automation/20260705-210752-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E*`,
     and reran the live gate audit with current host and device-lock status.
     Device lock was OK (`passcodeRequired=false`, `unlockedSinceBoot=true`);
     the item remains blocked only by host Automation Mode
     `host_automation_mode_on_demand_timeout` and the still-missing physical
     same-direction two-finger UITouch slice proof.
  9. `20260705-220034-ipad-physical-two-finger-slice-manual` reran the manual
     physical gate after staging the paired `touch_keyboard_fixture` media on
     connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; it correctly failed
     without false completion because the current session still recorded
     `touch_trackpad_sample_count=0`, `input_touch_trackpad_drag_summary_record_count=0`,
     and all physical two-finger slice mode/visual/request/drag-summary/
     model-commit counts as `0`. Stale older touch rows were excluded, so this
     run keeps the gate open until a real same-direction two-finger trackpad
     slice reaches the app.
  10. `20260706-024714-ipad-physical-two-finger-slice-manual` reran the staged
      manual physical gate on pushed `main` after reinstall/launch. The fixture
      reached `beta_device_test_completed` on app `01.00.56` build `113`, the
      Timeline Trackpad touch surface was enabled (`touch_trackpad_surface_two_finger_slice_enabled_count=3`),
      and logs were copied to
      `ios/Reports/Automation/20260706-024714-ipad-physical-two-finger-slice-manual-*`.
      The analyzer correctly failed with `touch_trackpad_physical_slice_missing_hint=surface_enabled_no_uitouch`,
      `touch_drag_summary_record_count=0`,
      `input_touch_trackpad_latency_record_count=0`, and all physical
      two-finger slice source/mode/visual/request/drag-summary/model-commit
      counts `0`. This proves the staging path and enabled surface, not the
      required real UITouch gesture.
  11. `2026-07-06 KST` manual proof harness hardening slice: the staged physical
      gate now waits for a strict current-launch `touch_keyboard_fixture`
      readiness row before opening the manual window (`workflow=touch_keyboard_fixture`,
      `status=ok`, `player_ready=true`, positive `total_frames` and
      `subtitle_count`), prints manual-window start/deadline/collect timestamps,
      and enables a second stable-copy pass before analysis. The analyzer also
      no longer counts a physical-marked zero-offset visual reset as slice
      visual proof; physical visual evidence now requires
      `trackpad_two_finger_slice_visual`, `phase=changed`, and nonzero
      `offset_y`. Connected-iPad smoke
      `20260706-031946-ipad-physical-two-finger-readiness-strict-smoke` proved
      readiness for current session `AF7A22C7-E810-405E-AC70-33D1E8A3B6CD`
      and stable-copy collection, then correctly failed with
      `touch_trackpad_physical_slice_missing_hint=surface_enabled_no_uitouch`,
      `input_touch_trackpad_drag_summary_record_count=0`, and
      `xcui_trackpad_two_finger_slice_visual_count=0` because no real
      same-direction two-finger drag was performed.
  12. `2026-07-06 KST` latest speed/keyboard/waveform context: completed NLE
      response, waveform progress-publish, C132 cache, C117/playhead, C137
      dense hit-test overlay, C145 text-visible strict-gate, C146/C147 static
      fill fast paths, and C148 high-zoom 24Hz render-clock slices have moved to
      `docs/planning_queue/complete_action_item.md`. The live touch item remains
      open only because current-session physical same-direction two-finger
      UITouch slice proof is still missing.
  13. `20260706-062934-ipad-physical-two-finger-slice-manual-build114` reran the
      staged manual gate on app `01.00.57` build `114` after reinstall/launch.
      Fixture readiness passed for current session
      `196A1BFB-8A6A-454A-9C0E-E0A0396164C9` with `player_ready=true`,
      `total_frames=5400`, and `subtitle_count=2`; logs were copied to
      `ios/Reports/Automation/20260706-062934-ipad-physical-two-finger-slice-manual-build114-*`.
      The current-session input log contained only layout/editor rows
      (`input_touch_trackpad_surface_state=3`, `input_editor_trace=1`), with
      `touch_trackpad_sample_count=0`,
      `input_touch_trackpad_drag_summary_record_count=0`, and
      `touch_trackpad_physical_slice_missing_hint=surface_enabled_no_uitouch`.
      This proves build `114` readiness and enabled hit-testing/slice surface,
      not the required physical UITouch slice.
  14. `20260706-073711-ipad-physical-two-finger-slice-manual-build115-smoke`
      installed and launched app `01.00.58` build `115`, staged the
      `touch_keyboard_fixture`, and copied current app-container logs. Fixture
      readiness passed for session `A1BF752A-35B4-4467-8804-C466B2D5E6CE`; the
      trackpad surface was enabled
      (`touch_trackpad_surface_two_finger_slice_enabled_count=3`), but
      `touch_trackpad_sample_count=0`,
      `input_touch_trackpad_drag_summary_record_count=0`, and
      `touch_trackpad_physical_slice_missing_hint=surface_enabled_no_uitouch`
      kept the physical gate open. This supersedes the build `114` smoke as the
      latest readiness/enabled-surface proof, but it is not physical UITouch
      closure proof.
  15. `2026-07-06 KST` trackpad response optimization slice: the Timeline
      Trackpad now resolves the same `TimelineFrameXCoordinateCache` signature
      used by `TimelineViewportCanvas` and passes it into
      `TimelineViewportLayout.make`, so drag/double-tap/pinch paths reuse
      precomputed frame-X coordinates instead of recalculating per render.
      Focused `TimelineViewportLayoutTests` and `NLEDragSkimmingPolicyTests`
      passed on the iPad Pro 11-inch (M5) simulator; generic iOS build passed.
  16. `2026-07-06 KST` dirty-source two-finger/tab-timing hardening slice:
      physical `TimelineTrackpadTouchSurface` two-finger tap completion now
      waits until all active touches end, and both the touch-surface and
      `TimelineTrackpadView` callback guard `allowsTwoFingerSlice` before
      routing a slice. Tab Timing diagnostics now classify physical two-finger
      taps as `touch_window_kind=two_finger_tap` and stamp physical UIKit
      callback fields, so future logs can distinguish missing touch delivery
      from policy rejection. Focused trackpad/timing tests passed in
      `ios/Reports/Logs/dirty-keyboard-trackpad-focused-tests.log`; generic iOS
      build passed before the later waveform cache patch and the final generic
      build also passed. The connected-iPad logs copied at
      `ios/Reports/Automation/20260706-084121-ipad-keyboard-trackpad-precommit-existing-app-*`
      are from the already installed build `116`, not this dirty source, so
      physical UITouch closure remains open.
  17. `2026-07-06 KST` 3-agent review plus NLE waveform render micro-cache
      slice: Peirce confirmed touch/keyboard closure remains externally blocked
      by missing physical UITouch / affected-workflow proof; Leibniz recommended
      VAD/speech-region disk caching as the next subtitle-generation speed
      slice; Gauss confirmed device-inside log collection is safe but current
      HEAD install proof remains blocked by iPad staging storage. Locally,
      `WaveformPanelView` now computes
      `NLEMulticlipTimelinePlanner.clipStripBlocks` once per render pass and
      shares the block list between the waveform overlay and widget segment
      boxes, removing duplicate filter/sort/map work on the high-frequency
      waveform/timeline render path. Source check, focused
      `NLEClipStripTimelineLayoutTests/unifiedClipOverlayUsesWhiteLabelsGrayBoxesAndSelectedWaveformTint`,
      `build-for-testing`, and generic iOS build passed. Fresh device logs
      copied at
      `ios/Reports/Automation/20260706-090158-goal-continuation-device-inside-log-postcache-*`
      are from installed build `116` and contain no `cache_hit/cache_source`
      fields, so they remain device-inside state evidence only.
  18. `2026-07-06 KST` KPD-assisted NLE 100 transition-structure slice:
      `docs/agent_communication/scripts/cpd_delegate.sh` now routes Claude Code
      as local delegate `크피디`, and the physical handoff
      `docs/agent_communication/sentinel/handoffs/20260706T002412Z-cpd-nle-100-transition-structure-audit.md`
      was classified as `수정채택`. The adopted structure is owner-boundary
      based rather than a broad rewrite: waveform/VAD extraction and disk cache
      live under MediaSessionOwner, priority policy is a PlaybackClockOwner
      adjacent decision, waveform/cut-boundary orchestration in
      `ContentViewModel+Waveform.swift` crosses TimelineDocumentOwner and
      DiagnosticsOwner, and physical two-finger UITouch proof remains a separate
      TimelineInteractionOwner gate. This keeps the current dirty
      waveform/cache slice aligned with the `100% NLE` direction without
      claiming full NLE architecture completion.
  19. `2026-07-06 KST` VAD/speech-region persistent cache speed slice:
      non-empty speech-region detections now persist in a bounded
      caches-directory store keyed by the existing media/NLE speech-region
      logical cache key, rehydrate the in-memory memoizer on disk hit, and emit
      `cache_hit/cache_source` on `waveform_speech_region_loaded`. The combined
      waveform+speech reader also records `combined_memory` / `combined_disk`
      provenance through top-level, waveform, and speech-region log fields.
      Empty VAD results are not stored in memory or disk, avoiding sticky
      transient no-range failures. `git diff --check`, generic iOS build, and
      simulator test-target `build-for-testing` passed. Focused runtime
      execution is not claimed because repeated simulator runs were blocked
      before test-body execution by `FBSOpenApplicationServiceErrorDomain` /
      `Busy` preflight.
      Fresh device-inside logs at
      `ios/Reports/Automation/20260706-092006-ipad-device-inside-*` are from
      installed build `116`, not this source slice.
  20. `2026-07-06 KST` KPD-assisted NLE clip-strip cross-render memoization
      slice: `WaveformPanelView` now owns an
      `NLEClipStripBlockCacheOwner` `StateObject` and reuses
      `NLEMulticlipTimelinePlanner.clipStripBlocks` output across playback /
      layout reevaluations when the clip id, track, order, kind, display name,
      timeline frame range, `totalFrames`, and selected clip signature are
      unchanged. The cache still rebuilds on visible timeline signature changes,
      so selection tint, labels, and timeline fractions cannot go stale. KPD
      handoffs
      `docs/agent_communication/sentinel/handoffs/20260706T004330Z-cpd-touch-latency-and-nle-responsiveness-next-slice-.md`
      and
      `docs/agent_communication/sentinel/handoffs/20260706T004547Z-cpd-device-inside-log-proof-gate-review.md`
      were adopted with modification: this is simulator/source/build proof only,
      not current-HEAD connected-iPad runtime proof. Validation passed:
      `git diff --check`, focused simulator method tests for the clip-strip
      cache/source contract, and generic iOS build. A class-wide
      `NLEMulticlipTimelinePlannerTests` attempt still failed the pre-existing
      `snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange`
      test, which is outside this cache slice.
- Remaining actions:
  1. Keep any future physical same-direction two-finger drag as a separate
     proof row if XCTest or manual production observation can emit real UITouch
     evidence with `touch_event_source=ui_touch`; do not merge it with the
     internal replay row.
  2. Rerun connected-iPad comprehensive proof with
     `--require-xcui-trackpad-two-finger-slice-proof` only after the physical body
     can emit current-session slice mode, visual, request, drag-summary, and
     model-commit evidence.
  3. For the manual route, use the runbook command with
     `INSTALL_AND_LAUNCH_FIRST=1`, `PREPARE_TOUCH_FIXTURE_FIRST=1`, and
     `FIXTURE_READY_TIMEOUT_SECONDS=30`, `MANUAL_PROOF_WAIT_SECONDS=90`, and
     `POST_MANUAL_GESTURE_SETTLE_SECONDS=2`, then perform the real
     same-direction two-finger slice only after the editor, timeline ruler, and
     Timeline Trackpad are visible.
  4. Keep touch widget, playhead, subtitle boundary handles, red slice handle,
     and global canvas movement as separate report rows so future regressions do
     not hide under one broad touch pass.
  5. Batch connected-iPad proof with the NLE UI proof pass when the waveform/clip
     unification, subtitle-slice conflict, and clip-delete routes are ready; keep
     detailed logs for precise debugging instead of treating install success as
     behavior proof.
  6. Evaluate non-NLE-engine acceleration ideas that can produce a large speed
     jump even before or alongside a full `100% NLE` architecture pass:
     retained CALayer/Metal-backed timeline surfaces for waveform/subtitle/global
     canvas chrome, edit-time proxy frame snapshots for scrubbing instead of
     live AV composition rebuilds, batched playhead/selection publishers with a
     single render-clock owner, precomputed clip/waveform/subtitle layout windows
     around the viewport, and a device log budget that records p95 frame time,
     dropped frames, publish count, layout count, and AVPlayer item rebuild count
     per interaction. Background standalone speech-region/VAD progress
     publishing, C132 retained visible-window subtitle layout caching, C117
     boundary/playhead diagnostic fanout cleanup, C137 dense hit-test, C145
     text-visible strict gate cleanup, C146/C147 static fill fast paths, and
     C148 high-zoom 24Hz render-clock policy have landed; remaining acceleration
     ideas should start from fresh post-C148 proof rather than the older
     CPU-only C137/C144 failures.
     Next optional speed slice is retained CALayer/Metal-backed timeline
     surfaces or another dense SwiftUI primitive reduction, but it is no longer
     required to close the current strict NLE text-visible gate. C117
     sent/source, C114 hit-test-only primitive, C116/C119 text cache, C124
     pruning, and C132 layout cache gates are no longer active blockers.
  7. For the waveform/VAD cache slice, keep the closure gate separate from
     physical UITouch closure: install the dirty source on device and capture a
     reload session whose app-container logs contain `cache_hit=true` with
     `cache_source` equal to `disk`, `memory`, `combined_disk`, or
     `combined_memory`. Treat installed-build `116` logs without these fields
     as device-inside state evidence only.
  8. Preserve the source-space / timeline-space invariant for NLE cache work:
     source-media waveform/VAD disk caches may feed timeline rendering and
     Recognition preflight, but timeline edits such as clip trim/move/delete
     must not write edited ranges back into source-space disk cache entries.
  9. After freeing iPad staging space, install current HEAD and run the same
     media twice or relaunch/reopen to prove current-source runtime reuse with
     `waveform_speech_region_loaded cache_hit=true cache_source=disk` and, for
     the combined reader, `nle_multisource_waveform_vad_combined_load_completed`
     with `cache_source=combined_disk` / `speech_region_cache_source=combined_disk`.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`

### `ipad-keyboard-spurious-popup-stuck-dismissal`

- Owner request: a real iPad session showed the software keyboard suddenly
  popping up and then refusing to disappear; add a fix item based on current
  device logs.
- Current evidence:
  1. Standard iCloud lookup under `~/Library/Mobile Documents/**/TaptionLogs`
     found the TaptionLogs folder but no `TaptionLogs-*.txt` payload in this
     session, so the implementation pass must first collect the latest
     app-container/iCloud log from the affected iPad.
  2. Latest local device automation logs contain keyboard/text-focus diagnostic
     fields, but they are not enough to prove the specific stuck-keyboard
     incident without the owner-session log.
  3. `2026-07-05 KST` implementation slice: non-text popup presentation now
     routes through the existing normal-timeline transient cleanup before
     publishing Premium, video frame jump, video info, STT Recognition, VAD,
     Settings, Caption, video-player Canvas settings, and top-right clip-delete
     confirmation popup state. The cleanup reuses
     `releaseTransientEditingStateForNormalTimelineNavigationIfNeeded`, which
     preserves intentional active/focused text editing while cancelling stale
     pending focus acquisition and keyboard retention for non-editing popup
     transitions.
  4. Focused proof passed for popup route source coverage, VAD popup
     scrim-dismiss/no-Cancel-button source coverage, video-player popup cleanup
     source coverage, existing keyboard transient cleanup behavior, Video Info
     edit-mode preservation, and generic iOS build. Connected-iPad keyboard XCUITest gate
     `ios/Reports/BetaDeviceTest/20260705T104255Z-keyboard-stuck-postpatch/`
     reached build-for-testing and collected app-container logs, but the UI test
     runner failed before proof execution with
     `Timed out while enabling automation mode`; collected logs still reported
     `stuck_candidate=false`, `keyboard_visible_record_count=0`, and
     `keyboard_retention_active_record_count=0`.
  5. `2026-07-05 KST` latest connected-iPad app-container log collection after
     reinstall/launch produced
     `ios/Reports/Automation/20260705-212830-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`
     and paired input log. `extract_keyboard_focus_incident.py` wrote
     `ios/Reports/Automation/20260705-212830-keyboard-focus-incident.json` with
     `stuck_candidate=false`, `keyboard_visible_record_count=0`,
     `keyboard_height_max=0.0`, `text_focus_event_count=0`, and
     `keyboard_retention_active_record_count=0`; this is current-session
     non-repro evidence, not closure for the owner-reported stuck-keyboard
     workflow.
  6. `2026-07-05 23:13 KST` connected-iPad app-container log collection
     produced
     `ios/Reports/Automation/20260705-231307-goal-continuation-keyboard-vad-check-latest.jsonl`
     and paired input log. `extract_keyboard_focus_incident.py` wrote
     `ios/Reports/Automation/20260705-231307-goal-continuation-keyboard-vad-check-keyboard-focus.json`
     with `stuck_candidate=false`, `final_keyboard_visible=false`,
     `keyboard_visible_record_count=11`, `keyboard_height_max=320.0`,
     `text_focus_event_count=44`, and
     `keyboard_retention_active_record_count=64`; this shows the copied current
     session ended with the keyboard dismissed, but it is still not the affected
     owner-session stuck workflow.
  7. `2026-07-06 KST` source fix/review slice pushed as `dfc006497` on
     `origin/main`: explicit subtitle text editing now clears stale
     navigation-focus suppression before editor mode publication; both timeline
     context paths route `focusedEditingSubtitleID` through
     `KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(...)`; subtitle
     row focus acquisition is gated by active text editing rather than a one-shot
     force-focus flag. Focused tests passed for the keyboard policy/source guard,
     editor text-input navigation, import runtime restore, and timeline scrub
     coalescing paths; generic iOS build passed. Connected iPad install/launch
     also succeeded with `ios/Reports/Logs/device-build.log`,
     `ios/Reports/Logs/device-install.log`, and
     `ios/Reports/Logs/device-launch.log`. This is source/build/install proof,
     not affected-workflow keyboard-stuck closure proof.
  8. `2026-07-06 KST` latest device-inside log collection copied the connected
     iPad app-container logs to
     `ios/Reports/Automation/20260706-055134-goal-continuation-current-device-log-*`.
     `extract_keyboard_focus_incident.py` wrote
     `ios/Reports/Automation/20260706-055134-goal-continuation-current-device-log-keyboard-focus.json`
     with `final_keyboard_visible=false`, `final_keyboard_height=0.0`, and
     `stuck_candidate=false`. Focused keyboard XCUITest rerun
     `ios/Reports/BetaDeviceTest/20260706T0554-keyboard-stuck-focused-current/`
     reached build-for-testing, but the UI runner failed before executing the
     workflow with `Timed out while enabling automation mode`; collected logs
     therefore remain non-repro/current-log evidence, not affected-workflow
     closure proof.
  9. `2026-07-06 KST` dirty-source keyboard/tab-timing cleanup slice: timeline
     keyboard-navigation Enter now treats an already active timeline text edit
     as editing and dismisses/commits instead of reacquiring focus; Tab Timing
     merge proposal presentation now runs non-text popup cleanup first; and the
     nearest-segment Tab Timing fallback is capped to a short local distance so
     a far-away subtitle edge is not mutated. Focused tests passed in
     `ios/Reports/Logs/dirty-keyboard-trackpad-focused-tests.log`; generic iOS
     build passed. Device logs copied at
     `ios/Reports/Automation/20260706-084121-ipad-keyboard-trackpad-precommit-existing-app-*`
     are useful existing-app state only, not affected-workflow closure for this
     dirty source.
- Remaining actions:
  1. Capture the affected iPad's latest Taption log and narrow the event chain
     around `keyboard_visible`, `keyboard_height`,
     `keyboard_retention_active`, pending explicit keyboard hide, first
     responder registration, and `text_focus` phases.
  2. Re-run the owner-reported workflow on device and confirm whether any path
     still opens the keyboard without an explicit subtitle text edit request,
     including playback selection sync, timeline navigation, keyboard-retention
     responder, preserved focus acquisition, and subtitle editor transfer.
  3. If the behavior persists, fix the remaining dismissal path so outside tap,
     explicit keyboard hide, leaving edit mode, clip/timeline selection, popup
     presentation, and playback/navigation cancel pending focus acquisition,
     release keyboard retention, and resign any stale first responder.
  4. Keep intentional keyboard-preserving flows intact: owner-enabled text edit,
     LOCK/continuous subtitle editing, subtitle editor transfer, boundary drag
     preservation, and hardware-keyboard navigation must not regress.
  5. Capture connected-iPad proof that the keyboard does not reappear or remain
     stuck after the reported workflow, then move the item only if that proof is
     current-session and matches the affected owner path.
- Owner files:
  - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
  - `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
  - `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift`
  - `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift`
  - `ios/Taption/UI/Release/VideoTimelinePanels.swift`

## P0. Recognition / Whisper / STT

### `manual-vad-menu-and-explicit-speech-region-detection`

- Owner request: remove automatic VAD when files are loaded, then add a `VAD`
  menu immediately to the right of `Auto Caption` so speech-region detection
  starts only after the user opens a detailed VAD settings popup and confirms.
- Current progress:
  1. Automatic waveform speech-region detection is stopped for media open,
     settings/default loads, and NLE multisource waveform reloads; waveform
     loading remains automatic and speech ranges stay empty until explicit VAD.
  2. A manual speech-region detection entry point exists for the current media,
     and Auto Caption preflight now runs explicit waveform VAD first when no
     current speech ranges exist.
  3. Bottom-menu `VAD` now appears immediately after `Auto Caption` and opens a
     confirmation popup with VAD on/off, preset level, and preset/user-settings
     mode controls; `Apply & Start` applies the draft settings, clears stale
     ranges through the manual entry point, starts explicit detection, and uses
     the existing VAD progress overlay.
  4. Auto Caption now starts waveform VAD preflight when no current speech ranges
     exist, then Whisper's VAD window plan prefers those loaded waveform ranges
     over a separate shared-audio-cache VAD pass so the visible waveform/timeline
     VAD ranges and Recognition windows stay aligned.
  5. The VAD confirmation popup can open the existing advanced VAD settings
     screen without duplicating advanced settings state.
  6. Runtime VAD speech ranges now follow local NLE timeline edits without
     rerunning VAD: clip delete, previous-gap snap, split, trim/adjust, move,
     overwrite/delete proposals, and same-source join all reuse, delete, shift,
     or source-remap the existing speech ranges and preserve undo snapshots for
     the routes that already participate in NLE edit history.
  7. Focused local coverage now locks manual VAD as runtime-only: speech-region
     completion preserves existing subtitle rows, corrected export rows,
     current SRT export content, and burned-video export source, and an empty
     subtitle state still produces no displayed subtitles, corrected export
     rows, or SRT content after manual VAD completes.
  8. `2026-07-05 23:13 KST` connected-iPad app-container log collection
     captured fresh multiclip waveform/VAD events: the initial
     `file_picker_batch` multisource waveform reload had `vad_enabled=false`
     and `speech_range_count=0`, while the same copied session later recorded
     `waveform_speech_region_load_started`,
     `whisper_menu_vad_preflight_requested`,
     `waveform_speech_region_loaded`, and `whisper_menu_vad_completed` once.
     This is useful runtime-log evidence that VAD was not auto-run on initial
     file load and can run as preflight later, but it is not a connected-iPad
     visual proof of the VAD popup or physical multiclip overlay sync.
  9. `2026-07-06 03:05 KST` connected-iPad app-container logs closed the
     waveform progress-publish root cause for the owner-reported "waveform does
     not load in one pass" symptom. The prepatch session
     `203F3CCA-99E2-4267-A039-A0CC5A5CC5AD` in
     `ios/Reports/Automation/20260706-025612-ipad-waveform-fresh-latest.jsonl`
     emitted `waveform_partial_loaded` `1787` times for
     `내 프로젝트 (9).mp4` before final `waveform_loaded` at `394507ms`.
     `AudioWaveformExtractor` and `AudioWaveformSpeechExtractor` now share a
     bounded progress-publish policy, so large preallocated waveform/cache
     snapshots are no longer rebuilt and posted every `0.12s`. Postpatch iPad
     fixture sessions `69D534FA-05C7-4B8B-979D-9CAF74D8B854` and
     `8C0D07CC-234C-4AD1-A4BA-764CBBD14E81` loaded
     `taption-heydealer-first180s.mp4` with only `3-4` partial publishes and
     final `waveform_loaded` at `2485ms` / `4223ms`; evidence is in
     `ios/Reports/BetaDeviceTest/waveform-progress-postpatch-20260706T0304Z/`
     and
     `ios/Reports/Automation/20260706-030534-ipad-waveform-postpatch-alive-latest.jsonl`.
  10. Earlier follow-up performance risk: standalone speech-region/VAD loading
      had a separate progress/priority path from the fixed visible waveform
      extractor. The next implementation slice must keep any optimization below
      the loader/extractor layer; do not remove the manual VAD preflight behavior
      until connected-iPad VAD popup/overlay proof exists.
  11. `2026-07-06 KST` standalone VAD progress/priority optimization slice:
      `AudioSpeechRegionExtractor` now shares the bounded
      `WaveformProgressPublishPolicy` for speech-region progress, so standalone
      VAD no longer publishes progress on every decoded sample buffer.
      `WaveformSpeechRegionAsyncLoader` and its shared memoized extraction task
      now declare `.utility` priority, keeping background VAD from competing as
      aggressively with active launch/playback/touch work. Focused Core tests,
      VAD/ViewModel regression tests, `git diff --check`, and generic iOS build
      passed. This is source/test/build proof only; connected-iPad VAD popup,
      media-open no-auto-VAD visual behavior, and multiclip overlay sync proof
      remain open.
- Remaining actions:
  1. Capture connected-iPad visual proof that media open does not automatically
     run VAD and the bottom VAD popup starts detection only after confirmation.
  2. Capture connected-iPad visual proof that VAD overlays stay synchronized
     after physical multiclip trim/move/delete routes.
- Owner files:
  - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`

### `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`

- Owner request: when the user runs `VAD`, also run desktop-style cut-boundary
  detection to find joined visual cuts precisely. Keep the existing background
  cut candidate scan as a provisional helper, persist confirmed/editable cut
  boundaries in the project, show them on the ruler with triangle handles, make
  them magnetic snap targets, and force nearby Whisper STT subtitle starts/ends
  to those cut frames.
- Current evidence:
  1. Taption already has `VideoCutBoundaryBackgroundDetector`,
     `TimelineCutBoundaryCandidateStore`, project metadata read support for
     `cut_boundaries` / `cut_boundary_provisional_boundaries`, and subtitle
     snapping candidates for `cut_exact` and `cut_detected`.
  2. Current local project/autosave save paths do not yet persist user-edited or
     newly detected cut boundaries as editable project state.
  3. Desktop reference semantics define a cut boundary as the transition from the
     previous frame into the boundary frame; the iPad implementation must keep
     exact fps/frame semantics to avoid one-frame drift.
  4. `2026-07-06 KST` local foundation slice: explicit manual VAD now cancels
     the media-load background scan and starts the existing provisional
     `VideoCutBoundaryBackgroundDetector` in parallel with waveform speech-region
     loading. Detected frames are merged into
     `TimelineCutBoundaryCandidateStore` with the current timeline frame count,
     preserving saved/exact candidates and avoiding the empty-store
     total-frame-zero clamp. Automation logs use
     `manual_vad_provisional_detection` to avoid claiming precise detection.
     Focused boundary/detector/ViewModel tests, `git diff --check`, and generic
     iOS build passed. This does not close ruler-created/user-edited exact
     boundary persistence, ruler handles, precise desktop-style detection,
     Whisper edge alignment, or connected-iPad visual proof.
  5. `2026-07-06 KST` persistence foundation slice: current
     `TimelineCutBoundaryCandidateStore` candidates now serialize into local
     `.aissproj` `analysis.cut_boundaries` /
     `analysis.cut_boundary_provisional_boundaries`, write into autosave env,
     restore from recent-project autosave, and dirty autosave when manual VAD
     changes only cut boundaries. Focused project/autosave/boundary tests and
     generic iOS build passed. Connected-iPad focused test execution was
     blocked before test-body execution by device storage
     `No space left on device`, not by product assertions. Ruler-created or
     user-dragged exact boundary persistence still needs the ruler UI slice.
- Remaining actions:
  1. Keep media-load and current manual-VAD scan results as provisional preview;
     replace/extend the manual `VAD` path with precise desktop-style
     cut-boundary detection, update progress/logs, and continue merging without
     overwriting saved exact/user boundaries.
  2. Adapt the desktop cut-boundary algorithm for iPad with bounded source-fps
     scout/refine, low-resolution visual features, local `n-2...n+2` exact-frame
     verification, and camera-motion false-positive veto; treat audio/VAD only
     as supporting evidence, not authority over visual cuts.
  3. Extend the persistence foundation to ruler-created and user-dragged exact
     cut boundaries once the ruler UI exists; current runtime exact/detected
     candidates already persist through local project save, autosave, and recent
     autosave restore.
  4. Draw cut boundaries on the timeline ruler first: triangle handles above the
     ruler, drag-to-adjust, long-press empty ruler -> `Add Boundary`, and
     long-press existing handle -> delete.
  5. Feed cut boundaries into magnetic snapping for subtitle boundary edits,
     ruler/playhead navigation where applicable, and NLE clip/segment boundary
     operations; keep `cut_exact` stronger than playhead/subtitle/VAD and
     `cut_detected` above VAD.
  6. During Whisper/STT subtitle publishing or post-processing, if a generated
     subtitle start/end is within the existing subtitle snap threshold of a cut
     boundary, force that edge to the cut frame without rerunning recognition
     and without changing user-protected segments.
- Owner files:
  - `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
  - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift`
  - `ios/Taption/Core/Common/Project/SubtitleAutosaveBackupStore.swift`
  - `ios/Taption/UI/Release/TimelineRulerView.swift`
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`

### `recognition-model-lifecycle-hardening`

- Remaining actions:
  1. Run connected-iPad post-relaunch persistence proof for Medium after a clean,
     manifest-accepted install. Small and Large now have connected-iPad
     no-redownload proof, but the full Small/Medium/Large gate remains open until
     Medium is present. Medium must be fixed before release; if the current
     Medium model route keeps failing, connect an alternate acceptable Medium
     model instead, but keep the gate blocked until Taption-controlled
     manifest/checksum/download/relaunch proof exists for that exact model.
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
  6. Run the VAD-assisted Whisper accuracy benchmark on the same connected-iPad
     media with accepted reference transcript/timed rows, completed
     `disabled` / bounded `raw` / `overlap_merge` proof logs, WER/CER,
     timestamp drift, missed-speech, and coverage scoring. Keep the default path
     on the most accurate non-regressing result, not merely the fastest result.
  7. Capture a fresh connected-iPad accuracy-first live publishing proof. Stable
     rows may publish progressively, but unstable recognizing rows must stay out
     of the editable subtitle timeline until they are reliable.
- Medium unavailable improvement plan:
  1. Fix Medium availability before release. Keep Medium unavailable only until a
     Taption-controlled manifest entry is paired with actual connected-iPad
     post-relaunch no-redownload proof for the chosen Medium model
     (`medium_multilingual` or an accepted replacement Medium route).
     Medium remains runtime-download unavailable. Keep Medium unavailable until a Taption-controlled manifest entry exists.
     That manifest entry must have checksum, byte-count, connected-iPad
     manifest-accepted download proof, and post-relaunch persistence proof for
     the exact chosen Medium route.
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
- Current connected-iPad proof refresh:
  1. `20260705T2320-medium-gate-current-head` ran the current opened iPad video
     with `SKIP_BUILD=1` and `run_stt_medium_manifest_gate_beta_plan.sh`; the
     analyzer passed the expected rejection gate with `failures=[]`,
     `medium_manifest_download_rejection_record_count=1`,
     `runtime_download_supported=false`, `manifest_gate_reason=medium_manifest_missing`,
     `model_gate_reason=medium_manifest_missing`, and `download_task_present=false`.
  2. `20260705T2320-medium-gate-current-head-relaunch` then ran
     `run_stt_model_lifecycle_relaunch_beta_plan.sh` with `SKIP_BUILD=1`;
     it restored `small_multilingual` and `large_multilingual` after hydrate,
     recorded `stt_model_lifecycle_post_relaunch_download_event_count=0`, and
     failed only because `medium_multilingual` remained missing. This confirms
     the current connected iPad is not stuck on a partial Medium install; Medium
     still needs manifest-accepted install proof before runtime download can be
     enabled.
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

## P0. Real-Device Automatic Validation

## P1. Release-Adjacent Backlog

### `app-store-closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, review
  notes, open-source notices, and build-number bump.
- Any future build-number bump requires `cd ios && Scripts/validate_version.sh`.
- Remaining actions:
  1. Create or verify the App Store Connect app version text for `01.00.56`,
     then verify metadata, privacy answers, screenshots, review notes, and paid
     pricing tier from the actual account UI before release. Local source copy
     and TestFlight delivery are audited, but account-side fields are still not
     proven.
  2. Re-run version validation after any future build-number bump.

## P2. Post-Release Roadmap

### `nle-project-compatibility-and-multiclip-editing`

- Direction: keep Taption's NLE path moving toward a video-editing program, not
  only a single-video subtitle editor. Completed simulator/local multiclip edit,
  waveform/VAD, save/reopen, perceived-delay, and analyzer proof history has
  moved to `docs/planning_queue/complete_action_item.md`.
- Local Taption package round-trip fixture/reporting and FCPXML compatibility
  reporting now pass at
  `docs/validation_evidence/nle_project_compatibility_report_20260704.json`.
- 2026-07-05 KST source slice: the local NLE compatibility report now includes
  a `production_fcpxml_exporter_contract` section that watches the app's Swift
  `FinalCutProjectExport.makeXML` source and XCTest coverage for FCPXML 1.10,
  relative media references, caption anchoring, source timecode, UHD format, and
  exclude-video gap routing. This keeps the local report tied to the production
  exporter contract without claiming real Final Cut Pro import or connected-iPad
  multiclip touch proof.
- Remaining actions:
  1. Keep LumaFusion `.lfpackage` and VLLO project compatibility blocked until
     official schema documentation, vendor permission, or accepted user-owned
     sample evidence exists; do not synthesize private project bundles.
  2. Capture one batched connected-device touch proof for visible multiclip
     controls, unified waveform/clip movement, subtitle slice after clip
     gestures, and the video-player top-right `X` / clip-delete route before
     treating simulator UI proof as physical interaction closure. Preserve
     precise per-route logs for debugging.

### `ipad-portrait-refinement-and-iphone-support`

- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit
- low-memory iPhone Recognition/AVPlayer peak guard
- touch-target and 2D gesture arbitration proof
- Remaining actions:
  1. Capture low-end phone connected-device performance proof before changing
     the Release target device family.

### `high-tier-stt1-stt2-vad-ensemble`

- Product direction: add STT2 regional-specialized models and implement the
  higher-tier STT/VAD/RNNoise ensemble path. This is not discarded as
  post-release optional polish, but public/default exposure remains gated by
  license, quality, and connected-device proof.
- Keep single-model Recognition as default until the ensemble proof passes.
- High-tier ensemble stays hidden/internal until connected-device
  memory/thermal/performance proof passes.
- 2026-07-05 KST source slice: added
  `docs/speech_stt/STT2_REGIONAL_MODEL_CATALOG.json` and a focused audit for
  Korean/German regional STT2 slots. The catalog is fail-closed now:
  downloads, release candidates, and public/default exposure remain `0` until
  license/commercial-use, checksum, byte size, model version, runtime,
  privacy/App Review wording, connected-device performance, quality-vs-default,
  and app-language-selection proof are all accepted. The high-tier exposure
  gate now requires this catalog to stay fail-closed while the owner enablement
  decision is absent.
- Remaining actions:
  1. Keep default Recognition on the single-model path until an explicit owner
     enablement decision says to expose the high-tier ensemble.
  2. If the owner approves public/default high-tier exposure, rerun the
     connected-device mitigation proof on the target build/media before
     enabling it for users.
  3. Build a separate STT2 model list/download surface. STT2 must add
     regional/language-specialized models where they beat the multilingual
     default for the user's app language, and candidates must be
     commercial-use-safe only.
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
- required ensemble integration
- release/premium surface decision
- Remaining actions:
  1. Replace the test-target prototype with a reviewed hidden/internal
     source/model wrapper only after the source/model acceptance audit reports
     `accepted`.
  2. Replace the prototype processor with reviewed RNNoise source/model
     processing and prove it preserves the existing shared-cache manifest
     contract with duration/sample drift bounds.
  3. Integrate RNNoise into the higher-tier ensemble path after the wrapper and
     processing proof are accepted; keep the user-visible route gated until
     license/App Review/performance proof passes.
  4. Add low-end iPad/iPhone CPU, memory, thermal, battery, Recognition latency,
     and playback/edit responsiveness proof before any user-visible UI.
  5. Add accepted model license proof before shipping. Model name/version/
     checksum/byte count, hidden/internal version-display/delete lifecycle proof,
     and App Review/privacy wording draft are pinned. The model tarball license
     review is now explicit and found no separate model license file, so legal /
     App Review must accept that surface or a replacement model artifact before
     release.
