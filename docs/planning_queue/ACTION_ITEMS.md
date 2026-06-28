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
- Preserve the public first-release UI/UX contract from `v01.00.15` unless the
  owner explicitly changes it.
- Broad simulator/full regression runs are owner-requested only. Default
  validation is focused test/build/log proof for the touched owner path.
- Connected iPad proof is preferred when the owner reports an iPad-only runtime,
  touch, playback, or STT symptom.

## Current Context

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- latest release checkpoint: `01.00.19 (75)`
- latest TestFlight result: build `75`, `VALID` / `INTERNAL_ONLY`, delivery UUID
  `7919fed2-fa94-433b-8ee8-44d4b6384376`
- latest release tag: `v01.00.19`
- current product direction: paid-upfront first public release, no ads in the
  public paid product, on-device Recognition included as a paid value pillar.
- current implementation priority: playback/NLE speed, visible UI breakage
  guards, Recognition quality/lifecycle proof, paid-release cleanup.
- 현재 AV1 release path는 direct original-AV1 editor playback이 아니라 AV1
  detection -> HEVC compatibility transcode -> native AVPlayer editing이다.

## P0. Paid-First Release Direction

### `paid-upfront no-ads public product`

- Decision: Taption's first public App Store release is a paid upfront app.
- Public release direction:
  - no banner/interstitial/rewarded ads in the paid public product.
  - no public `Remove Ads` upsell as the core monetization feature.
  - on-device Auto Caption / Recognition is part of the paid value, not a vague
    future extra.
  - Help, screenshots, App Store copy, privacy copy, and review notes describe
    Taption as a paid subtitle editor with local/on-device Recognition.
- Remaining actions:
  1. Audit release target for live AdMob plist keys, SKAdNetwork metadata, linked
     ad SDKs, public Remove Ads strings, stale roadmap copy, and privacy-copy
     conflicts.
  2. Keep Debug/Beta ad and StoreKit test harnesses documented as non-public if
     they stay in the target for regression proof.
  3. Check App Store Connect pricing/proceeds table before release and record the
     chosen paid app tier from the actual account UI before treating price as
     final.
  4. Re-run public/beta/debug surface proof before App Store closeout.
- Batch validation trigger: paid-first code/copy audits do not automatically
  trigger STT or full regression. Run STT-focused/full coverage only when
  speech owner files changed or an explicit release-closeout proof gate needs
  that coverage; otherwise keep validation focused on monetization/help policy.
- Owner files/docs:
  - `docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md`
  - `docs/planning_queue/MOBILE_RELEASE_ROADMAP.md`
  - `ios/Taption/Core/Monetization/*`
  - `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`
  - `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`

## P0. Complete NLE / Playback Speed

### `complete-nle-100-percent-playback-optimization`

- Owner symptom: playback is still too slow. Treat this as the top NLE hot-path
  priority, not as a cosmetic animation problem.
- Goal: complete the NLE owner split so playback, playhead, frame/time widgets,
  active subtitle lookup, timeline rendering, touch preview, document commits,
  STT progress, export, and diagnostics do not fight on the same hot path.
- Non-negotiables:
  - preserve `display_fps=120` visual cadence on supported iPads.
  - AVPlayer observer/source cadence stays around source FPS; do not solve this
    by lowering display smoothness.
  - frame/time widgets, active subtitle highlight, rendered subtitle, waveform,
    and playhead must remain visually in sync during playback and scrubbing.
  - playback proof must separate AV/baseline, active subtitle sync, timeline
    render fan-out, SwiftUI publish pressure, cache rebuilds, and diagnostics I/O.
- Current proof baseline:
  - C101 AV-only probe proves AV/baseline playback is not the CPU root owner:
    snap-on CPU p95 `5.3`, snap-off CPU p95 `5.9`, display `120.0`, observer
    `30.0`, frame drops `0`.
  - C102 source-sync coalescing keeps snap-off under the previous CPU target
    (`94.0`) but snap-on remains high (`96.6`), so the next owner is
    visible-range/render-node fan-out, not AV playback.
- Next implementation slices:
  1. C103 visible-range subtitle render-node filtering in
     `SubtitleFrameTrackView`, using actual `layout.visibleFrameRange` /
     `visibleTimeRange` plus at least one viewport-width padding buffer.
  2. Compact diagnostics:
     `is_c103_visible_range_filtering_active`,
     `visible_subtitle_render_node_count`, render-node skipped count, and
     frame/time-widget sync sample count.
  3. Dense connected-iPad snap on/off proof with:
     `display_fps_max=120`, `observer_fps_max=30`, `frame_drop_count=0`,
     `playback_cache_rebuild_event_count=0`, render packet samples present,
     SwiftUI publish events budgeted, boundary crossings present, and CPU p95
     target rechecked.
  4. If C103 does not move CPU enough, continue with retained render packets /
     off-main text measurement / timeline overlay layer ownership, but only after
     C103 proof identifies the next largest fan-out.
- Owner files:
  - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
  - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
  - `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`

### `playhead-time-frame-widget-placement-guard`

- Owner symptom: the frame/time popup that should sit on the left side of the
  playhead jumps/floats to the right first.
- Current code status:
  - `PlayheadUnifiedOverlayPlacementPolicy` now clamps invalid or oversized
    width measurements inside the viewport and keeps time/frame placement stable
    when there is room to remain left of the playhead.
  - Focused unit coverage now proves:
    - time/frame widget stays left of playhead when space allows.
    - invalid/wide width measurement cannot push the widget out of bounds.
    - paired time/subtitle widgets stay inside a narrow viewport.
- Remaining actions:
  1. Add a connected-iPad visual/log proof item to `basic_features` or
     `nle_playback` that records playhead widget origin, width, viewport width,
     playhead X, placement side, and out-of-bounds/overlap status.
  2. Add analyzer failure fields for `playhead_time_widget_out_of_bounds`,
     `playhead_time_widget_unexpected_right_side`, and
     `playhead_time_widget_overlap_when_space_available`.
  3. Capture one visual snapshot during playback and one after scrub/seek so UI
     breakage is caught, not only model state.
- Owner files:
  - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
  - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
  - `ios/Taption/test/BetaDeviceTestRunner.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`

### `subtitle-boundary-playback-hitch`

- Symptom: playback briefly hesitates at subtitle boundaries even with magnetic
  snap on or off.
- Remaining actions:
  1. Keep proving snap on/off separately with dense subtitles before blaming snap.
  2. Consume stable timeline projections during playback instead of recomputing
     edit-boundary state on the frame hot path.
  3. Defer nonessential boundary analysis, snapping candidate refresh, and cache
     rebuild work while playback is active.
  4. Keep logs for boundary crossing timestamps, frame/time widget updates,
     dropped-frame/stall samples, cache rebuild count, render packet samples, and
     active-subtitle index changes.
- Owner files:
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift`
  - `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
  - `ios/Taption/UX/Release/FrameClockSync.swift`

### `touch-latency-procreate-class-input-pipeline`

- Symptom: touch response feels slow during editing.
- Remaining actions:
  1. Continue compact per-drag summaries, not per-move log spam.
  2. Add/maintain fields for `touch_down_to_first_preview_ms`,
     `touch_move_to_visual_ms`, `touch_sample_rate_hz`,
     `coalesced_touch_count`, `predicted_touch_count`,
     `gesture_intent_lock_ms`, `model_commit_count_per_drag`,
     `snap_candidate_lookup_ms`, and `render_packet_rebuild_count`.
  3. Apply NLE split: raw input preview owner, command commit owner, snap
     snapshot owner, retained render owner.
  4. Connected iPad proof must cover touch widget, playhead, subtitle boundary
     handles, red slice handle, and global canvas movement with playback running
     and stopped.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`

### `cut-boundary-candidates`

- Goal: subtitle boundary resize snaps accurately to stitched-video cut
  boundaries without doing heavy scan work during drag/playback.
- Remaining actions:
  1. If snap jump appears in visual/performance proof, lock drag-session cut
     candidate snapshots.
  2. If playback CPU/GPU contention appears, defer cut scanning under a
     playback-aware scheduler.
- Owner files:
  - `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `ios/Taption/Core/Files/*`

## P0. Recognition / Whisper / STT

### `recognition-quality-release-gate`

- Release requirement: on-device Auto Caption / Recognition must be good enough
  to justify a paid upfront app.
- Already proved:
  - Korean warm-start progressive rows appear in about `0.350s` after prepare and
    remain one-line.
  - Start progress is visible immediately; latest connected-iPad menu proof
    `20260628T1142Z-stt-medium-force-delete-progress-scriptfix` reports
    `progress_fraction=0.12`, `progress_visible=true`,
    `progress_surface=bottom_menu`, `progress_accessibility_id=progress.stt_recognition`,
    `tap_to_progress_elapsed_sec=0.0280945`, and
    `whisper_parallel_worker_count=4`.
  - Medium remains runtime-download unavailable, but force-delete clears medium
    aliases with `extra_remaining_file_count=0`.
  - STT generated rows are protected from overwrite when the user edits during
    progressive recognition; raw edited text is not logged, only hashes.
- Remaining actions:
  1. Add accepted Taption-owned English connected-iPad fixture proof.
  2. Prove Korean, English, noisy/low-volume, mixed silence/dialogue, medium, and
     long clips with subtitle count, duration distribution, first visible draft
     latency, total elapsed time, memory, battery, thermal, cancellation latency,
     playback/scrub/edit responsiveness, and one-line rows.
  3. Improve cold-start/prewarm lifecycle wording and keep cold model-prepare
     latency visible instead of hiding it behind warm metrics.
  4. Keep video+subtitle-pair STT tests starting from subtitle editor `[x]` blank
     state while preserving the loaded video.
- Owner files:
  - `ios/Taption/Core/Release/Speech/*`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
  - `ios/Scripts/analyze_whisper_progressive_proof.py`
  - `ios/Scripts/analyze_beta_device_test.py`

### `vad-on-and-fixed-stt2-candidate`

- Release UI contract:
  - VAD appears active/on during automatic Recognition because speech-region
    analysis is automatic in this path.
  - STT2 is one fixed secondary Whisper candidate with `Use STT2` on/off, not a
    public model picker.
- Current runtime truth:
  - current shipped runtime is still `single_whisperkit_progressive`.
  - STT2/VAD runtime fields must log `not_run` until a real second runtime path
    is benchmarked and enabled.
  - fixed STT2 candidate metadata is
    `openai/whisper-large-v3-turbo` source family with current CoreML variant
    `openai_whisper-large-v3-v20240930_626MB`; license metadata is MIT-checked
    but final release still needs privacy/App Review/legal copy review.
- Remaining actions:
  1. Benchmark fixed STT2 candidate on connected iPad for quality, memory,
     thermal, battery, latency, cancellation, and user-edit protection.
  2. Prove STT2 off path is identical to single-model Recognition.
  3. If playback/editing stutters, STT2 must pause/skip/fail soft before STT1 or
     editor UI degrades.

### `recognition-model-lifecycle-hardening`

- Remaining actions:
  1. Add checksum and manifest proof before enabling Medium or Large public
     runtime download.
  2. Add rollback, partial-download repair, disk cleanup, and storage-pressure
     behavior before public release.
  3. Help/App Review notes must state downloaded models are local ML resources,
     not executable code.

### `recognition-backend-alternatives-benchmark`

- WhisperKit remains the primary path.
- Candidate backends can become release candidates only if they match or beat
  WhisperKit on Korean/English quality, speed, memory, battery, storage, privacy,
  App Review risk, timestamp support, and Taption subtitle packaging.
- Candidate families:
  - Apple SpeechAnalyzer / SpeechTranscriber
  - Apple SFSpeechRecognizer on-device
  - whisper.cpp
  - sherpa-onnx / sherpa-ncnn
  - Vosk
  - Speech Swift / Soniqo
  - Picovoice Leopard/Cheetah

## P0. UI / Editor Interaction

### `video-player-l-handle-topmost-touch-target`

- Requirement: the video player's `ㄴ` handle must have a frontmost touch area
  covering the full `ㄴ` shape in normal and edit mode.
- Current status:
  - model-level connected-iPad proof covers normal/edit hit target, 96x96 edit
    target, topmost z-index, and no-steal checks.
  - normal-mode actual XCUI coordinate drag/no-steal proof passes.
  - simulator edit-mode actual coordinate proof passes.
- Remaining action:
  - connected-iPad edit-mode literal coordinate proof for
    `handle.video.bottom_left_resize`; current iPad attempts still fail before
    test body with automation-mode timeout.
- Owner files:
  - `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UX/Common/EditorWidgetLayout.swift`

### `playhead-handle-detach-flight-diagnostics`

- Owner symptom: the playhead handle can visually separate from the playhead line
  and appear to fly on its own.
- Requirement:
  - Treat the handle, line, red slice grip, time/frame widget, and subtitle tail
    as one placement transaction for diagnostics.
  - Do not call this fixed from a static screenshot; verify during playback,
    scrub, zoom, and edit-mode transition.
- Remaining actions:
  1. Add lightweight runtime fields for handle X/Y, line X, grip X/Y, widget
     placement, viewport width, zoom scale, editor mode, and active drag intent.
  2. Add analyzer failures for handle/line X separation, handle Y outside the
     expected rail, and detached grip while drag intent is idle.
  3. Add one focused unit/layout test for policy-level placement and one
     connected-iPad visual/log proof in `nle_playback`.
- Owner files:
  - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
  - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
  - `ios/Taption/test/BetaDeviceTestRunner.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`

### `edit-mode-stabilization-watchlist`

- Remaining actions:
  1. When owner reports keyboard/popup/playback/focus regression, inspect newest
     iPad automation/input/iCloud logs first.
  2. Preserve subtitle-editor edit focus contract unless owner changes it.
  3. Keep overwrite/merge/delete popup commit path from dropping edit focus.
  4. Verify the video information popup close path does not steal or drop
     subtitle-editor edit focus.

## P0. Real-Device Automatic Validation

### `changed-feature-auto-validation`

- Requirement: when a feature is modified or added, connected iPad proof should
  automatically select and run the relevant validation plan when a device is
  connected.
- Current status:
  - changed-feature runner exists and can select `basic_features`,
    `editor_workflow`, `speech_recognition`, `stt_menu_actions`, `nle_playback`,
    and `device_regression`.
  - silence-segment basic/full proof has passed on connected iPad.
- Remaining actions:
  1. Keep mapping every new owner file to one or more validation plans.
  2. For UI placement/visual bugs, add model assertion plus screenshot/visual
     snapshot proof; do not accept state-only success.
  3. Run `basic` before `full` unless owner explicitly requests a different gate.
- Command pattern:
  - `cd ios && DEVICE_ID=<iPad-id> Scripts/run_real_device_validation.sh basic`
  - `cd ios && DEVICE_ID=<iPad-id> Scripts/run_real_device_validation.sh full`

## P1. Release-Adjacent Backlog

### `app-store-closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, review
  notes, open-source notices, and build-number bump.
- Next release requires `cd ios && Scripts/validate_version.sh`.

### `subtitle-video-export-includes-source-audio`

- Include original video audio when exporting subtitle video.
- Prove audio-track preservation, no-audio fallback, sync drift, file size, codec
  logs, and export path behavior.

### `beta-basic-features-cut-boundary-sampling-truth`

- Separate simulator `background_cut_detection` sample-count failures from app
  logic failures.
- Keep final status from hiding failed assertions.

### `first-release-feature-gating`

- Hidden/disabled/upsell surface proof.
- Help/App Store/popup wording conflict check.
- Debug/Beta-only automation, diagnostics, model management, and test harness
  entries stay out of App Store release behavior.
- Modernize TestFlight/internal-channel detection away from deprecated
  `Bundle.main.appStoreReceiptURL`.

## P2. Post-Release Roadmap

### `ipad-portrait-refinement-and-iphone-support`

- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit
- low-memory iPhone Recognition/AVPlayer peak guard
- touch-target and 2D gesture arbitration proof

### `high-tier-stt1-stt2-vad-ensemble`

- Keep single-model Recognition as default.
- Optional high-tier ensemble is hidden/internal until connected-device
  memory/thermal/performance proof passes.

### `external-ai-subtitle-review`

- First path: beta-only manual SRT AI review round trip.
- Future path: structured OpenAI/Gemini/Claude provider mode only after privacy,
  cost, provider-key, rollback, and UI review.
- Never send source media by default; subtitle text leaves device only after
  explicit user action and disclosure.

### `desktop-to-mobile-recognition-profile-bridge`

- Import only schema-valid, checksum-valid, source-versioned Taption recognition
  profile packs.
- Use static policies, not desktop LLM/LoRA runtime.

### `rnnoise-audio-noise-reduction`

- license check
- bridge/wrapper design
- AVAssetReader/Writer proof
- release/premium surface decision
