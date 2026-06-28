# Whisper STT Reference

Last updated: `2026-06-28`

Live queue status: archived/reference only.

This file keeps Whisper/STT design, proof, and research context. All remaining
Whisper, Recognition, STT2, VAD, model lifecycle, and backend benchmark action
items are tracked only in `docs/planning_queue/ACTION_ITEMS.md` under
`P0. Recognition / Whisper / STT` and `P2. Post-Release Roadmap`. Do not add new
live action items here.

## Summary

- Ship Taption Recognition as an on-device iPad/iPhone speech-to-subtitle feature.
- First proof uses the smallest practical Whisper model before Medium/Large, speaker recognition, desktop profile import, or AI correction.
- Primary runtime candidate is WhisperKit, but Taption must actively test better iOS/mobile STT alternatives.
- Recognition must feel fast: STT runs in the background, stable generated ranges appear quickly, and the user can review/edit while later ranges keep processing.
- The implementation must use an NLE-style topology: separated workers, immutable packets, dirty-range publish, virtualized timeline rendering, and strict UI update budgets.
- Default release path is one STT model, but high-tier devices may offer an optional `STT1 + STT2 + VAD` ensemble quality mode.
- Product direction is paid-first with no ads; Recognition must be good enough to justify the paid upfront app price.
- Audio/video stays on device for v1. Network is used only for fixed model/profile resources unless a future opt-in cloud correction feature is approved.
- ChatGPT/Gemini/Claude subtitle review is post-v1 and opt-in: first prove a manual SRT round trip, then consider structured APIs or ChatGPT Apps/MCP connectors.

## Current Proof Snapshot

- Latest connected-iPad progressive proof:
  `ios/Reports/WhisperProgressiveProof/stt-first-visible-warm-ko-20260628T064313Z/whisper-progressive-proof-stt-first-visible-warm-ko-20260628T064313Z.jsonl`
- Result: Korean HeyDealer fixture, `locale=ko-KR`, `language_code=ko`,
  `clip_id=heydealer-ko-first180s`, `media_sha256=ef8202ea00826271998bf947a66401616dc83ae8118a7ddfb341e782f935e0ab`,
  `status=ok`, `progress_visible=true`, `proof_prewarm_before_timer=true`,
  `proof_timing_baseline=post_prepare_start`,
  `prestart_prepare_elapsed_sec=24.196`, `model_prepare_elapsed_sec=0`,
  `first_visible_draft_latency_sec=0.350`,
  `recognition_first_visible_draft_latency_sec=0.350`,
  `one_line_violation_count=0`, `snapshot_count=3`,
  `progressive_update_count=2`, generated subtitle count `26`.
- This proves the Start-side warm path: after the selected model is prepared,
  the first visible Korean draft row appears in under a second and later windows
  continue publishing while edit protection remains active. The cold path is
  still measured separately; without prewarm, the latest cold gate intentionally
  fails `first_visible_draft_latency_sec` because model prepare dominates.
  English connected-iPad proof remains blocked until an accepted Taption-owned
  English STT fixture exists.
- `ios/Scripts/analyze_whisper_progressive_proof.py` now hard-gates that
  progressive proof log with user-edit protection checks: simulated edit while
  recognition is active, later protected snapshots, final protected row,
  visible progress, one-line rows, minimum progressive update count, and max
  first-visible latency thresholds. Replaying the warm-start proof reports
  `failures=[]`,
  `snapshot_count=3`, `progressive_update_count=2`,
  `edit_during_active_stream_count=1`, and
  `later_protected_snapshot_count=3`.
- The progressive proof now also records only `sha256_utf8` text hashes, not raw
  edited text. The analyzer directly compares `edited_segment_id`,
  `edited_text_hash`, and `current_edited_text_hash` across the edit event,
  later snapshots, final snapshot, and completion. Latest iPad proof reports
  `edit_current_text_hash_matched=true`,
  `later_edited_text_hash_match_count=3`,
  `final_snapshot_edited_text_hash_matched=true`, and
  `completed_edited_text_hash_matched=true`.
- C10 drag guard is implemented in
  `docs/speech_stt/WHISPER_C10_DRAG_GUARD_CHECKPOINT_20260628.md`: progressive
  Whisper snapshots are deferred while `timelineDragSession` is active, only the
  latest pending packet is retained, and the packet flushes after drag
  finish/cancel once boundary edits have refreshed protected ranges. Focused
  simulator proof covers boundary defer, finish flush, cancel flush, and existing
  user-edit protection.
- C11 full-replacement drag guard is implemented in
  `docs/speech_stt/WHISPER_C11_FULL_REPLACEMENT_DRAG_GUARD_CHECKPOINT_20260628.md`:
  `applySpeechAutoCaptionSegments(_:sourceLabel:)` now defers the latest full
  replacement while `timelineDragSession` is active. Drag finish protects the
  just-committed user edit before applying pending replacement rows; drag cancel
  applies the latest pending full replacement because no drag edit was committed.
  Focused simulator proof covers defer, finish protection, and cancel latest-wins
  behavior.
- Current implementation starts a background prewarm when the STT/Auto Caption
  popup opens and the selected model is already installed. Latest connected-iPad
  installed-Small proof:
  `ios/Reports/BetaDeviceTest/stt-prewarm-heartbeat-current-20260628T1609Z/`
  completed with `assertion_failure_count=0`,
  `recognition_prepare_source=prewarm_task`,
  `recognition_prepare_cache_hit=true`,
  `recognition_prepare_wait_elapsed_sec=0.0000012083`,
  immediate `progress_fraction=0.08`, and
  `whisper_parallel_worker_count=4`.
- The installed-Small prewarm proof now also records a lightweight MainActor
  heartbeat during prewarm so the UI/debug gate can catch obvious prewarm stalls
  without adding a heavy trace. Latest connected-iPad proof reports
  `main_actor_heartbeat_p95_ms=17.308` and
  `main_actor_heartbeat_max_ms=17.352`, passing analyzer gates
  `p95 <= 50ms` and `max <= 120ms`.
- C95 tightens the installed-Small beta-device proof so immediate Start progress
  is not conflated with actual live subtitles. The connected-iPad run
  `ios/Reports/BetaDeviceTest/stt-start-live-c95-20260628/` passed with
  `failures=[]`, bottom-menu progress surface
  `progress_accessibility_id=progress.stt_recognition`,
  `tap_to_progress_elapsed_sec=0.032`, `recognition_prepare_source=prewarm_task`,
  `recognition_prepare_cache_hit=true`,
  `recognition_prepare_wait_elapsed_sec=0.0000013333`,
  `matching_whisper_progressive_live_snapshot_record_count=1`,
  `whisper_progressive_live_snapshot_elapsed_sec_min=0.517`,
  `whisper_progressive_one_line_violation_count_max=0`, and
  `matching_whisper_progressive_live_editable_record_count=1`.
  The live edit probe writes only `sha256_utf8` hashes for `test입니다`, and
  reports `edited_text_hash_matches=true` and `edited_segment_protected=true`
  while recognition is still active.
- C96 adds the cancel/failure cleanup guard for live generated rows. Taption now
  tracks live `.recognizing` draft IDs separately from stable generated rows and
  removes only unprotected live recognizing rows when Recognition is stopped,
  cancelled, or fails. User-edited protected rows and rows under an active
  `timelineDragSession` are preserved. The cleanup emits one compact
  `whisper_progressive_temp_rows_cleanup` automation record with
  `candidate_recognizing_row_count`, `removed_row_count`,
  `preserved_protected_row_count`, `active_drag_session`,
  `pending_snapshot_cleared`, and remaining `subtitle_count`.
- C100 local slice updates the menu indicator lifecycle so Start/active
  Recognition shows `STT1 running ... VAD running` immediately and successful
  completion shows VAD `complete`. Runtime diagnostics remain honest:
  `stt2_runtime_status=not_run` and `vad_runtime_status=not_run` stay in the logs
  until a real second STT/VAD runtime is benchmarked and enabled. The busy
  `Use STT2` toggle ignored path now records requested/current toggle state,
  fixed candidate metadata, not-run runtime fields, and battery/thermal/resource
  context instead of silently dropping the interaction. Focused simulator tests
  cover immediate VAD running, fixed STT2 start metadata, and busy-toggle not-run
  diagnostics. Connected-iPad proof
  `ios/Reports/BetaDeviceTest/c100-vad-stt2-touch-overlap/` passed with
  `xcui_status=0`, `beta_analysis_status=0`, `stt_touch_analysis_status=0`, beta
  and timeline `failures=[]`; current-session app-container logs show Start
  `vad_status=running`, completion `vad_status=complete`, both with
  `vad_runtime_status=not_run` and `stt2_runtime_status=not_run`.
- The NLE/touch analyzer now has an opt-in combined false-confidence gate:
  `ios/Scripts/analyze_device_timeline_log.py --require-stt-prewarm-touch-overlap`
  (alias: `--require-stt-prewarm-touch-drag-overlap`). It derives STT prewarm
  windows from both `whisper_menu_model_prewarm_started/completed` and the
  stronger `whisper_menu_model_recognition_prepare_completed` proof where
  `recognition_prepare_source=prewarm_task`,
  `recognition_prepare_cache_hit=true`, and `status=ok`. It derives real-touch
  drag windows from current-session `input_touch_trackpad_drag_summary`
  timestamps plus `touch_down_elapsed_ms`, and only accepts `input_kind=touch`
  or `input_kind=multi_touch`. Focused analyzer unit tests cover overlap pass,
  non-overlap fail, direct-prepare fail, and non-touch drag fail.
- The simulator same-launch XCUI proof now exists:
  `TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag`.
  It launches with `TAPTION_BETA_DEVICE_TEST_PLAN=stt_installed_small_prewarm`,
  waits for the opt-in `stt_installed_small_prewarm_start_delay` marker, performs
  a real `trackpad.timeline` `press(forDuration:thenDragTo:)`, and asserts the
  overlap in the paired `latest.jsonl` / `input.jsonl` logs. External analyzer
  proof on the generated simulator logs passed with `failures=[]`,
  `stt_prewarm_touch_overlap_count=2`,
  `stt_prewarm_touch_overlap_max_ms=17.0`,
  `input_touch_trackpad_drag_summary_record_count=1`,
  `input_touch_trackpad_first_preview_p95_ms=6.917`, and
  `input_touch_trackpad_first_mode_lock_p95_ms=5.471`.
- The connected-iPad physical XCUI proof path now exists:
  `ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh`. It stages the
  host media/SRT into the app container `Documents/test`, launches
  `TaptionUITests/TaptionUITests/testPhysicalDeviceSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag`
  without Mac-local `AISS_PRELOAD_*` or log-path overrides, then pulls app
  `latest.jsonl` / `input.jsonl` through `collect_device_automation_log.sh`.
  Latest connected-iPad run
  `ios/Reports/BetaDeviceTest/stt-prewarm-touch-overlap-xcui-20260628-r3/`
  passed with `xcui_status=0`, `beta_analysis_status=0`,
  `stt_touch_analysis_status=0`, beta `failures=[]`, timeline `failures=[]`,
  `recognition_prepare_source=prewarm_task`,
  `recognition_prepare_cache_hit=true`,
  `whisper_progressive_live_snapshot_elapsed_sec_min=0.5177744166721823`,
  `whisper_progressive_one_line_violation_count_max=0`,
  `input_touch_trackpad_drag_summary_record_count=1`,
  `input_touch_trackpad_first_preview_p95_ms=8.183791665942408`,
  `input_touch_trackpad_first_mode_lock_p95_ms=5.329416671884246`,
  `stt_prewarm_touch_overlap_count=2`, and
  `stt_prewarm_touch_overlap_max_ms=37.0`. The installed/cache-hit prewarm
  overlap window is short by design, so the default gate is positive overlap
  (`>=1ms`) plus fresh current-session touch detail evidence.
- Start Recognition now emits `whisper_menu_model_recognition_prepare_completed`
  so proof can distinguish `recognition_prepare_source=prewarm_task` from
  `recognition_prepare_source=direct_prepare`. A prewarm-task reuse reports
  `recognition_prepare_cache_hit=true` even when the original cold prewarm had
  `whisperkit_cache_hit=false`.
- The beta-device proof analyzer can now require that evidence with
  `--require-whisper-menu-prepare-proof`,
  `--expected-whisper-menu-prepare-source prewarm_task`,
  `--require-whisper-menu-prepare-cache-hit`, and
  `--expected-whisper-menu-prepare-model-id small_multilingual`. The dedicated
  installed-Small wrapper is `ios/Scripts/run_stt_installed_small_prewarm_beta_plan.sh`;
  it also requires immediate Recognition progress visibility and MainActor
  heartbeat responsiveness during prewarm.
- The installed-Small beta runner resolves the app's actual recorded model URL
  before prewarm/start proof, so a completed WhisperKit download no longer stalls
  on a stale expected folder path.
- Start Recognition now shows menu progress immediately at `0.08`, logs
  `progress_visible=true`, and records the requested Core ML compute policy
  (`cpu_and_gpu` mel, `cpu_and_neural_engine` encoder/decoder) plus parallel
  worker count.
- Medium Multilingual remains runtime-download unavailable until manifest and
  checksum proof exist, but Delete is a force-delete path and clears medium
  runtime/display/raw-id/partial artifact aliases.
- Latest connected-iPad STT menu proof:
  `ios/Reports/BetaDeviceTest/20260628T030056Z-stt-medium-force-delete-start/beta-device-test-stt_menu_actions.jsonl`
- Latest blank-state hard-gate proof:
  `ios/Reports/BetaDeviceTest/stt-blank-state-speech-hard-gate-speech_recognition/beta-device-test-analysis.json`
  and
  `ios/Reports/BetaDeviceTest/stt-blank-state-menu-hard-gate-stt_menu_actions/beta-device-test-analysis.json`
  both report `blank_state_required_passed=true`.
- Blank-state requirement: when a video+subtitle pair is loaded, STT/Auto Caption
  proof must first tap subtitle `[x]`, start from a blank subtitle editor, and log either
  `speech_recognition_blank_subtitle_state_before_generation` or
  `stt_menu_pair_subtitles_closed_before_generation` with
  `close_required=true`, `used_paired_subtitle=true`,
  `subtitle_count_before_close=4`, `subtitle_count_after_close=0`,
  `video_still_loaded=true`, and `blank_state_status=blank_state_ready`.
- Current STT2 state: `Use STT2` is a fixed candidate toggle/logging surface.
  Runtime remains `single_whisperkit_progressive`; STT2/VAD runtime fields must
  log `not_run` until a second runtime path is benchmarked and enabled.
- Latest STT2 toggle proof records `stt_menu_use_stt2_toggle_on`,
  `stt_menu_use_stt2_toggle_off`, `stt2_candidate_enabled=true/false`,
  source/model/repository/license metadata, `stt2_runtime_status=not_run`,
  `stt2_candidate_count=1`, zeroed not-run coverage/source/latency/memory
  fields, `stt2_cancellation_status=not_started`, `vad_runtime_status=not_run`,
  `recognition_runtime_mode=single_whisperkit_progressive`, device memory,
  thermal, low-power, and battery fields.
- Fixed STT2 candidate metadata: source model `openai/whisper-large-v3-turbo`,
  official model card `https://huggingface.co/openai/whisper-large-v3-turbo`,
  source license `mit`, runtime CoreML variant
  `openai_whisper-large-v3-v20240930_626MB`, release gate
  `source_license_mit_checked_2026-06-28_release_review_required`.

## Commercial Release Direction

- Product model:
  - First public release should be a paid upfront app, not a free ad-supported app.
  - Remove banner, interstitial, rewarded, and save/export ad gates from the first-release product direction.
  - Do not ship `Remove Ads` as the first monetization feature if the app itself is paid.
  - Keep StoreKit/paid-app logic focused on App Store paid download and future optional upgrades only.
- Minimum first-release value:
  - Subtitle editing must be stable and polished.
  - On-device automatic subtitle recognition must be included.
  - Recognition cannot be "barely works"; it must be good enough to support a paid purchase expectation.
  - The smallest acceptable public package is: editing workflow + automatic Recognition + clear privacy/storage/model-delete behavior.
- Pricing target:
  - Desired developer proceeds are about `10 USD` per sale after Apple commission, before any country-specific tax/exchange/adjustment effects.
  - Apple proceeds are customer price minus applicable taxes and Apple's commission.
  - If standard commission is `30%`, a `12.99 USD` price yields about `9.09 USD` before tax/adjustment effects, so it is below the target.
  - If App Store Small Business Program commission is `15%`, a `12.99 USD` price yields about `11.04 USD` before tax/adjustment effects.
  - For the normal `30%` case, target a `14.99 USD` price candidate because it yields about `10.49 USD` before tax/adjustment effects.
  - For the `15%` case, `11.99 USD` or `12.99 USD` can clear the `10 USD` target before tax/adjustment effects.
  - Final price must be checked in App Store Connect's Pricing and Availability proceeds table before release.
- Release implication:
  - Whisper/Recognition quality becomes a release blocker, not a future nice-to-have.
  - Ads and ad-consent work should not be on the critical path for the paid-first release.
  - Help, App Store copy, screenshots, and review notes should describe the app as a paid subtitle editor with on-device Recognition.

## Performance Topology

- Principle:
  - Treat Recognition like a mobile NLE pipeline, not a single blocking transcription call.
  - Keep playback/editing responsive even while CPU/GPU/Neural Engine work is active.
  - Preserve high-refresh UI contracts; reduce publish/invalidation work before lowering visual smoothness.
- Lanes:
  1. `PlaybackLane`
     - Owns AVPlayer, playhead, scrubbing, and user-perceived responsiveness.
     - Highest user-facing priority.
     - STT must yield/coalesce if playback or text editing starts to stutter.
  2. `RecognitionWorkerLane`
     - Owns audio preprocessing, model load, transcription, chunk/window execution, and cancellation.
     - Runs one active recognition session only.
     - Default mode runs one model; high-tier ensemble mode may run STT1/STT2 sub-jobs under the same session.
     - Publishes immutable result packets, not direct UI mutations.
  3. `PackagingLane`
     - Owns subtitle row splitting, line breaks, overlap cleanup, and stable-range decisions.
     - Can run incrementally per committed range.
  4. `DraftTimelineLane`
     - Owns generated draft rows, user-edited row protection, stable range markers, and final commit.
     - Never lets later STT overwrite a user-edited row without explicit confirmation.
     - In ensemble mode, shows final selected rows only, not full STT1/STT2 lanes.
  5. `RenderLane`
     - Owns visible timeline rendering only.
     - Consumes compact packets and dirty ranges; does not observe every recognition internals update.
  6. `DiagnosticsLane`
     - Records timing, RTF, thermal, battery, memory, progress, backend, model, and preprocessing metrics.
- Packet contract:
  - Recognition workers emit append-only packets:
    - `RecognitionStagePacket`
    - `RecognitionWindowPacket`
    - `RecognitionStableRangePacket`
    - `RecognitionDraftSubtitlePacket`
    - `RecognitionResourceMetricPacket`
  - UI consumes coarse state summaries and dirty ranges.
  - No worker writes directly into SwiftUI state on every token/word.
- Update budget:
  - Transcription internals can update often, but UI publish should be throttled/coalesced.
  - Draft subtitle insertion should be batched by stable range.
  - Progress UI should update smoothly but not spam layout invalidations.
  - Playback/playhead rendering must remain independent from recognition progress updates.
- Memory budget:
  - Process audio by window or streaming buffers where possible.
  - Avoid retaining full decoded audio, full token lattices, and duplicate subtitle arrays at the same time.
  - Keep only current window, overlap buffer, stable draft rows, and compact diagnostics.
  - Delete temporary processed audio after commit/cancel/failure.
- Thermal/battery budget:
  - Prefer Neural Engine/GPU/Core ML paths where benchmark proves benefit.
  - Monitor battery, Low Power Mode, thermal state, memory pressure, and cancellation latency.
  - Battery `30%` or lower shows stronger warning.
  - Thermal critical cancels safely and leaves existing subtitles unchanged.

## Implementation Sequence

- Current ordered Whisper implementation sequence is closed as of C09.
- Post-v1 correction now starts from a beta-only manual SRT AI review round
  trip contract:
  - Taption exports subtitle-only review bundles; source media is not sent.
  - Import accepts text-only SRT corrections when project checksum, subtitle
    count, timecodes, and current source rows still match.
  - Import rejects stale project/checksum mismatch, subtitle count mismatch,
    empty reviewed text, invalid timecode order, and unauthorized timing edits.
- ChatGPT Pro, Gemini, Claude, Apple on-device AI, Gemma/local LLM, website
  checks, desktop correction memory, structured API mode, and ChatGPT Apps/MCP
  connector mode remain hidden/deferred until a separate opt-in privacy, cost,
  provider-key, rollback, and UI review path is approved.

## Optional High-Tier STT Ensemble Mode

- Goal:
  - Bring desktop-style `STT1 + STT2 + VAD` cross-validation to capable iPad/iPhone hardware.
  - Improve final subtitle quality while keeping the mobile UI simple.
  - Keep single-model Recognition as the default and minimum supported path.
- Availability:
  - Hidden unless internal/beta flag is enabled and `DeviceResourceManager` marks the device as high tier for Recognition.
  - Public availability requires real-device proof for the exact model pair and media duration range.
  - If the current device is likely to struggle, show: "This model may be slow on this device."
  - If STT2 is enabled, show an additional warning for heat, battery drain, memory use, and longer processing time.
  - If battery is `30%` or lower, Low Power Mode is enabled, or thermal state is serious/critical, require confirmation or block ensemble mode.
- Model selection:
  - `STT1`: primary model, usually the fastest acceptable model for the device.
  - `STT2`: optional secondary model for quality cross-check.
  - Allowed pair examples for benchmark:
    - `Small + Small`
    - `Small + Medium`
    - `Small + Large`
    - `Medium + Large`
  - Do not allow two Large-class models unless the high-tier device passes memory/thermal gates.
  - If a selected model is not downloaded, show size and download state before Start.
- Scheduling:
  - One user-visible Recognition session owns both STT1 and STT2.
  - On very high-tier devices, allow limited parallel STT1/STT2 execution only after benchmark proof.
  - On medium/high devices, prefer sequential or staggered STT2 recheck to protect playback and editing.
  - If playback/editing stutters, pause or slow STT2 first before affecting STT1 or UI.
  - Cancellation cancels both STT1 and STT2 sub-jobs and preserves existing subtitles unless user keeps a draft.
- VAD role:
  - VAD remains reference/cross-check only.
  - VAD can mark likely speech regions, silence gaps, and suspicious long/short subtitle spans.
  - VAD can boost confidence when STT1/STT2 agree inside the same speech region.
  - VAD must not delete audio before Whisper, suppress low-volume speech, or become the only subtitle timing authority.
- Candidate scoring:
  - Score STT1 and STT2 candidates against:
    - text confidence when available
    - word timestamp availability
    - overlap with VAD speech regions
    - agreement/disagreement between STT1 and STT2
    - repetition/hallucination flags
    - subtitle packaging quality
    - timing continuity with neighboring rows
    - protected user edits
  - Final subtitle row stores metadata:
    - selected source: `STT1`, `STT2`, `MERGED`, or `USER_EDITED`
    - candidate confidence
    - VAD agreement label
    - rejected candidate ids
    - model ids used
- Project artifact layout:
  - Store candidate artifacts locally beside the project or inside the project package, not in visible app settings.
  - Proposed files:
    - `Recognition/STT1.srt`
    - `Recognition/STT2.srt`
    - `Recognition/VAD.json`
    - `Recognition/final_assembled.srt`
    - `Recognition/ensemble_manifest.json`
  - `ensemble_manifest.json` records model ids, model versions, compute modes, chunk strategy, preprocessing mode, timestamps, scores, battery/thermal summaries, and checksums.
  - Candidate artifacts are local project data and are not uploaded.
  - If storage pressure occurs, allow deleting candidate artifacts while keeping final subtitles.
- Mobile UI:
  - Show only the final assembled subtitle timeline by default.
  - Do not show full STT1/STT2 comparison lanes on iPad/iPhone release UI.
  - Show compact status indicators:
    - STT1 running / complete / failed
    - STT2 off / on / gated / failed
    - VAD on / failed
  - Indicator can be small icons or pulses in the Recognition popup/status bar.
  - Internal/beta diagnostics may expose STT1/STT2 counts, selected-source ratio, and average score.
- Progressive mode behavior:
  - Release app Recognition runs against the full imported media duration.
  - Progressive proof/test mode defaults to a `60s` cap unless the environment overrides it.
  - If a test or user session begins from a video+subtitle pair, close the loaded
    subtitles with the subtitle editor `[x]` first, assert the editor is blank
    while the video remains loaded, then start Auto Caption/Recognition from that
    blank subtitle state.
  - Recognizing draft rows may appear in the editor immediately, then later snapshots replace them with stable/user-edited/finalized rows as each range completes.
  - STT1 may publish stable drafts first.
  - STT2 can later improve rows that the user has not edited.
  - If the user edits a row, STT2 may not overwrite it; it can only log a suppressed candidate.
  - If STT2 improves an unedited stable row, update the draft row with a subtle "improved" marker and preserve undo.
- Quality modes:
  - `Fast`: STT1 only.
  - `Balanced`: STT1 plus selective STT2 recheck on low-confidence ranges.
  - `High Quality`: STT1 plus STT2 plus VAD cross-check on eligible high-tier devices.
  - `Desktop-like`: internal benchmark mode only, with more aggressive parallelism and candidate diagnostics.

## Progressive Review Workflow

- Whisper is the lead runner; the user follows behind.
- Draft states:
  - `pending`
  - `recognizing`
  - `stable_draft`
  - `user_edited`
  - `finalized`
  - `failed_range`
- Stable draft rules:
  - Publish only ranges that have passed overlap/hysteresis and subtitle packaging.
  - Keep unstable tail overlap hidden until confirmed.
  - Show a generated-through marker and in-progress marker.
  - Do not steal selection, text focus, or playhead position when new rows arrive.
- User edit rules:
  - A user-edited row becomes protected.
  - Later recognition may continue around it but may not overwrite it.
  - Cancellation restores original subtitles unless the user explicitly keeps edited draft work.

## Audio Preprocessing And Clear Voice

- Apply only to recognition temporary audio.
- Never modify source media, editor playback audio, or exported media.
- Pipeline:
  1. extract audio
  2. convert to mono PCM at Whisper-compatible sample rate
  3. optional conservative denoise
  4. measure speech RMS and peak
  5. apply bounded Clear Voice gain
  6. apply peak-ceiling / limiter guard
  7. feed processed temp audio to STT
- Clear Voice benchmark values:
  - `targetSpeechRMS`: `-24`, `-21`, `-18 dBFS`
  - `maxGain`: `+6`, `+9`, `+12 dB`
  - `peakCeiling`: `-1 dBFS`
  - broad AGC off
  - compressor off unless benchmark proves benefit
- Modes:
  - `filter_off`
  - `denoise_only`
  - `clear_voice_only`
  - `denoise_plus_clear_voice`
- Clear Voice can become default only if low-volume recognition improves and normal/noisy clips stay neutral or better.

## Time Estimate And Progress

- Keep the most recent `100` successful timing reports; report `101` removes the oldest.
- Store timing metadata only, not audio/transcript/subtitle text/media path.
- Estimate:
  - `latestEstimate = latestMatchingRTF * currentAudioDuration + latestFixedStageCost`
  - `estimatedTotalSec = 0.5 * latestEstimate + 0.5 * historyEstimate`
- Progress:
  - monotonic and time-smoothed
  - do not park at `99%`
  - never show `100%` until subtitle assembly succeeds

## Backend Alternatives

- Candidate decision rule:
  - WhisperKit Small remains the first proof.
  - Another backend can become a release candidate only if it matches or beats WhisperKit on Korean/English quality, speed, memory, battery, storage, privacy, App Review risk, timestamp support, and Taption subtitle packaging.
- Candidates to test:
  1. `WhisperKit`
     - Current primary path.
     - Swift/iOS-oriented, Core ML/on-device Apple Silicon focus.
  2. `Apple SpeechAnalyzer / SpeechTranscriber`
     - Strong future-native candidate.
     - Apple describes SpeechAnalyzer modules for transcription; WWDC material frames it as powering Notes, Voice Memos, Journal, and similar speech-to-text experiences.
     - Risk: iOS 26+ / device / language availability and long-video subtitle timing needs.
  3. `Apple SFSpeechRecognizer on-device`
     - Useful baseline where `supportsOnDeviceRecognition` and locale support are available.
     - Must avoid server fallback in v1.
  4. `whisper.cpp`
     - Strong fallback for Whisper-family local inference.
     - Core ML can run encoder inference on Apple Neural Engine and may give large speedups over CPU-only paths.
     - Risk: C/C++/Swift integration, storage, timestamps, maintenance.
  5. `sherpa-onnx`
     - Offline ASR framework with iOS support in official docs.
     - Risk: ONNX Runtime footprint, Korean model quality, app size.
  6. `sherpa-ncnn`
     - Lightweight offline ASR/VAD option with iOS support.
     - Risk: subtitle-grade Korean accuracy.
  7. `Vosk`
     - Offline portable baseline.
     - Risk: quality may lag Whisper-family models.
  8. `Speech Swift / Soniqo`
     - Emerging Swift package with MLX/Core ML speech pipeline ideas.
     - Risk: maturity and release safety.
  9. `Picovoice Leopard/Cheetah`
     - Commercial offline STT candidate.
     - Risk: license/cost/vendor dependency.
- Spike report fields:
  - source URL/version/commit
  - license/commercial-use status
  - minimum iOS/iPadOS
  - offline/network behavior
  - Korean/English support
  - model size and storage
  - timestamp/word-timestamp support
  - streaming vs batch
  - acceleration path
  - real-device RTF/memory/battery/thermal
  - subtitle packaging compatibility

## External AI Review And CLI-Style Integration

- Goal:
  - Let ChatGPT, Gemini, Claude, or another assistant review recognized subtitles for spelling, awkward wording, likely misrecognition, line breaks, and split suggestions.
  - Keep this as a correction/review layer after on-device Recognition; it must not block the paid-first v1 release.
- Reality boundary:
  - iPad/iPhone App Store apps should not depend on a desktop-style CLI running inside the app.
  - Taption should not assume it can control the ChatGPT/Gemini/Claude mobile app as a stable public integration.
  - ChatGPT Pro helps the user in the ChatGPT app/web UI, but it does not automatically grant Taption OpenAI API usage.
  - Gemini and Claude API paths are also separate provider integrations with their own keys, costs, terms, and privacy disclosure.
  - Claude Code and similar CLIs are useful desktop/developer tools, not the iOS runtime path.
- Priority paths:
  1. `Manual SRT AI Round Trip`
     - First feasible path for using the user's existing ChatGPT Pro/Gemini/Claude app.
     - Taption exports an `AI Review Bundle` with SRT, prompt, language, project checksum, segment ids, and strict instructions.
     - User shares/copies the bundle to ChatGPT/Gemini/Claude app or web.
     - User imports the corrected SRT/JSON back into Taption.
     - Taption validates, shows a diff preview, then applies only after confirmation.
  2. `Structured API Provider`
     - Future opt-in path for OpenAI API, Gemini API, or Claude API over HTTPS.
     - Use a strict JSON schema so the provider returns stable segment ids, text edits, optional split suggestions, and comments.
     - Prefer a backend token broker or user-provided API key stored in Keychain; never hide provider cost inside the base paid app unless separately productized.
     - Send subtitle text only by default; never upload source video/audio for this correction layer.
  3. `ChatGPT Apps SDK / MCP Connector`
     - Future ChatGPT-side integration where ChatGPT can call a Taption-hosted connector/tool.
     - Requires server, authentication, user consent, security review, and submission/review flow.
     - Useful for "ChatGPT reviews this Taption project" later, but not the first mobile implementation path.
  4. `Shortcuts / App Intents / Share Automation`
     - Research whether Taption can expose export/import/review actions to Shortcuts and Share Sheet flows.
     - Treat this as automation glue around user-visible handoff, not a hidden CLI bridge into another app.
  5. `Desktop CLI Companion`
     - Optional future Mac/AI Subtitle Studio bridge can run OpenAI/Gemini/Claude CLIs or APIs and sync a reviewed SRT/profile back to Taption.
     - This belongs to the desktop-to-mobile profile bridge, not the iPad/iPhone Recognition worker.
- Review bundle format:
  - `manifest.json`
    - Taption project id/hash
    - media duration
    - primary language detected in app settings
    - subtitle count
    - source STT model/runtime
    - bundle checksum
  - `subtitles.srt`
  - `segments.json`
    - stable segment id
    - start/end time
    - original text
    - user-edited flag
    - protected terms/names/numbers
  - `instructions.md`
    - preserve timing unless explicitly asked to suggest split changes
    - preserve ids
    - do not add/delete segments without marking them as suggestions
    - return valid SRT or strict JSON only
- Apply guardrails:
  - Reject imports when project checksum, media duration, segment ids, or timecode order do not match.
  - Default mode allows text edits only.
  - Split/merge/timecode changes require a separate review mode and per-change confirmation.
  - Show original vs reviewed diff before applying.
  - Autosave a backup and keep one-step rollback.
  - Never overwrite `user_edited` rows without explicit confirmation.
  - Preserve numbers, names, speaker labels, and protected terms unless the diff clearly marks the reason.
  - Store AI review logs as local project artifacts only if the user opts in.
- Privacy and release gate:
  - External AI review stays hidden or beta-only until privacy copy, provider disclosures, and import validation are complete.
  - UI must say subtitle text may leave the device when using manual external apps or API review.
  - API mode must show provider, estimated cost/usage policy, and whether the user is using Taption backend billing or their own key.
  - Manual ChatGPT Pro round trip can be documented as "user shares the SRT with ChatGPT"; Taption should not present it as an integrated API entitlement.

## Desktop-To-Mobile Profile Bridge

- AI Subtitle Studio exports versioned `TaptionRecognitionProfilePack`.
- Taption imports only schema-valid, checksum-valid, source-versioned packs.
- Pack contents:
  - `manifest.json`
  - `WhisperSubtitlePackagingProfile.vN.json`
  - `RecognitionBenchmarkDefaults.vN.json`
  - optional `CorrectionMemoryProfile.vN.json`
  - `quality_report.md` or `quality_report.json`
- Desktop learned/LoRA outputs are not copied raw into mobile.
- Preferred path is `distilled_policy`: small static JSON values for subtitle packaging, ETA defaults, chunk defaults, and correction memory.

## Subtitle Packaging

- Use desktop-derived static policy, not desktop LLM/LoRA runtime.
- Initial Korean benchmark candidates:
  - `targetCompactChars`: 16-22
  - `hardMaxCompactChars`: 24
  - `hardMaxDurationSec`: 5.5
  - `minDurationSec`: 0.2
  - `maxCPS`: 12, explore up to 14
  - `maxDisplayLines`: 2
  - `orphanLineMaxChars`: 4
  - `wordGapBreakSec`: 0.65
- VAD may annotate diagnostics, but it is not the split authority.

## Test Matrix

- Clips:
  - short Korean dialogue
  - short English dialogue (accepted Taption-owned fixture still missing as of
    `2026-06-28`; dependency audio and Taption Encoder codec samples are not
    release-grade STT proof fixtures)
  - noisy/low-volume Korean
  - mixed silence/dialogue
  - 3-10 minute medium clip
  - 10+ minute long clip when available
- Measurements:
  - RTF
  - model load time
  - first stable draft latency
  - stable-draft publish latency
  - memory peak
  - battery and thermal before/after
  - cancellation latency
  - playback/scrubbing/edit responsiveness while STT runs
  - duplicate/missing boundary text
  - omission/repetition count
  - subtitle count and duration distribution
  - Clear Voice gain/RMS/peak/clipping guard
  - user-edited draft overwrite protection
  - STT1/STT2 selected-source ratio
  - STT1/STT2 candidate artifact write/read time
  - ensemble scoring time
  - STT2 selective recheck coverage
  - VAD agreement/disagreement count
  - final assembled quality vs STT1-only baseline
- Proof:
  - real iPad/iPhone logs, not simulator performance
  - app-container or iCloud logs
  - paired video+SRT tests must log the subtitle `[x]` blank-state step before
    starting Recognition/STT generation
  - installed-model prewarm proof must include
    `whisper_menu_model_recognition_prepare_completed` with
    `recognition_prepare_source=prewarm_task` and
    `recognition_prepare_cache_hit=true`
  - dedicated installed-Small command:
    `DEVICE_ID=<device-id> ios/Scripts/run_stt_installed_small_prewarm_beta_plan.sh`
  - recommended beta analyzer gate:
    `BETA_ANALYZER_ARGS="--require-whisper-menu-prepare-proof --expected-whisper-menu-prepare-source prewarm_task --require-whisper-menu-prepare-cache-hit --expected-whisper-menu-prepare-model-id small_multilingual --require-whisper-menu-recognition-progress-visible"`
  - STT menu start proof must include `whisper_recognition_started` with
    `progress_visible=true`, `progress_fraction>=0.08`, compute policy fields,
    and `whisper_parallel_worker_count`
  - Medium unavailable/delete proof must include
    `stt_menu_model_force_delete_medium_multilingual_aliases` with
    `extra_remaining_file_count=0`
  - screenshot/video of progressive recognition review
  - Progressive iPad proof helper:
    `DEVICE_ID=<iPad-id> ios/Scripts/run_whisper_progressive_device_proof.sh`
  - Progressive proof analyzer gate:
    `python3 ios/Scripts/analyze_whisper_progressive_proof.py --log <proof.jsonl> --require-ok --require-user-edit-simulated --require-edit-during-active-stream --require-later-protected-snapshot --require-final-protected-row --require-edited-text-hash-match --require-progress-visible --require-one-line-clean --min-snapshot-count 1 --min-progressive-update-count 1`
  - screenshot/video of compact STT1/STT2/VAD status indicators
  - local project artifact proof for STT1/STT2/VAD/final files
  - backend spike reports for candidates that build
  - manual ChatGPT Pro SRT round-trip export/import proof
  - AI review import rejection for mismatched project checksum, missing ids, bad timecodes, and unauthorized segment add/delete
  - AI review diff preview and rollback proof
  - structured API schema fixture for OpenAI/Gemini/Claude provider candidates
  - privacy gate proof before any subtitle text leaves the device

## Desktop Reference Checked

- `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/audio/media_processor_transcribe_run.py`
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/audio/stt_candidate_scorer.py`
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/project/project_analysis_store.py`
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/stt_mode/vad_ensemble.py`
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/tests/test_project_analysis_store.py`
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/tests/test_benchmark_mode_profiles.py`
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/tests/test_stt_vad_ensemble.py`

## Privacy And Rollout

- Audio/video stays on device for v1 Recognition.
- Runtime menu downloads currently support `Small Multilingual` and `Large Multilingual`
  through WhisperKit-supported variants; `Medium Multilingual` stays unavailable until
  a Taption-controlled manifest/checksum path is proven.
- Static model/profile downloads are checksum verified, app-container stored, and removable.
- STT1/STT2/VAD candidate artifacts are local project data and can be deleted without changing final subtitles.
- No executable code or behavior-changing scripts are downloaded.
- External AI correction/cloud/API stays hidden until separately approved.
- First release is paid upfront, so ad SDK, ATT, ad consent, banner, interstitial, and rewarded ad gates are out of scope for the initial public build.
- First release must include core subtitle editing plus automatic Recognition before paid launch.
- Release readiness proof now covers paid-upfront/no-ad code policy, model deletion UI, compatible-device matrix, Help privacy copy, App Store metadata/review notes, and same-clip simulator proof. External App Store Connect price selection remains an account-side release step, not a repo code change.

## Sources Checked

- [WhisperKit / Argmax OSS Swift](https://github.com/argmaxinc/argmax-oss-swift)
- [OpenAI Whisper](https://github.com/openai/whisper)
- [whisper.cpp](https://github.com/ggml-org/whisper.cpp)
- [Apple SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer)
- [Apple SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber)
- [Apple Speech framework](https://developer.apple.com/documentation/speech/)
- [Apple SpeechAnalyzer WWDC session](https://developer.apple.com/videos/play/wwdc2025/277/)
- [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)
- [sherpa-onnx docs](https://k2-fsa.github.io/sherpa/onnx/index.html)
- [sherpa-ncnn](https://github.com/k2-fsa/sherpa-ncnn)
- [Vosk](https://github.com/alphacep/vosk-api)
- [Speech Swift / Soniqo](https://github.com/soniqo/speech-swift)
- [Swift Forums Speech Swift discussion](https://forums.swift.org/t/speech-swift-on-device-speech-processing-for-apple-silicon-asr-tts-diarization-speech-to-speech/85182)
- [Picovoice Leopard](https://picovoice.ai/docs/leopard/)
- [SpeexDSP](https://gitlab.xiph.org/xiph/speexdsp)
- [RNNoise](https://github.com/xiph/rnnoise)
- [WebRTC Audio Processing](https://webrtc.googlesource.com/src/+/main/modules/audio_processing/)
- [Apple App Pricing and Availability](https://developer.apple.com/help/app-store-connect/reference/pricing-and-availability/app-pricing-and-availability/)
- [Apple Set a Price](https://developer.apple.com/help/app-store-connect/manage-app-pricing/set-a-price/)
- [Apple View Payments and Proceeds](https://developer.apple.com/help/app-store-connect/getting-paid/view-payments-and-proceeds/)
- [Apple App Store Small Business Program](https://developer.apple.com/app-store/small-business-program/)
- [OpenAI API Pricing](https://openai.com/api/pricing/)
- [OpenAI Structured Outputs](https://platform.openai.com/docs/guides/structured-outputs)
- [OpenAI Apps SDK](https://developers.openai.com/apps-sdk/)
- [Gemini Structured Outputs](https://ai.google.dev/gemini-api/docs/structured-output)
- [Anthropic Messages API](https://docs.anthropic.com/en/api/messages)
- [Claude Code Overview](https://docs.anthropic.com/en/docs/claude-code/overview)
- [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Apple App Intents](https://developer.apple.com/documentation/appintents)
- [Apple ShareLink](https://developer.apple.com/documentation/swiftui/sharelink)
- [Apple UIDocumentPickerViewController](https://developer.apple.com/documentation/uikit/uidocumentpickerviewcontroller)
