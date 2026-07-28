# Taption 01.06.29 (661)

- Release app version: `01.06.29`
- Document version: `01.06.29-ios`
- App build number: `661`

## Timeline: waveform lanes follow live drags (contracts 1–9)

- Root cause of the frozen waveform lanes, confirmed against the 660 device
  log: the waveform-only GPU scene host's `updateUIView` passed the
  *committed* model time as the paused render clock's `fallbackTime` on
  every SwiftUI pass, rewinding each fresh drag tick — which is why the
  waveform lanes logged three records per subtitle-lane one, froze at the
  committed frame (0 included; the "0 reset" was the same mechanism showing
  a zero commit), and only agreed at release. Introduced with the retained
  GPU scene refactor; the same clock froze the clip vector geometry.
- `updateUIView` now takes a geometry-only path that never writes the time
  anchor (`seedViewport` installs it exactly once; a consumer-less clock
  falls back closed to the old behaviour). Idle spine sync does the same
  during physical gestures. Per-input waveform ticks drop from 3 to 2.
- The verifier is not relaxed; lane records now carry their clock instance
  id (`lane_clock_ids`). Mutation-checked: restoring the defect fails four
  of the seven new pins.

## Whisper: prompted decode windows no longer return empty text

- The 660 opt-in run proved the 658 first-token fix worked (fallbacks fell
  to 0) and exposed the next layer: `TimestampRulesFilter` locates
  `<|transcribe|>` only inside `tokens.prefix(3)`, so any prompt — including
  a one-token R1 glossary — pushes it out of reach, the filter disables
  itself, nothing suppresses end-of-text during the forced prefill, and
  every prompted 30-second window emits one empty lump segment (61 of 61
  empty segments were in prompted windows; the lone unprompted window
  decoded fine).
- `<|startofprev|>` conditioning is now its own opt-in
  (`AISS_WHISPER_PROMPT_CONTEXT=1`, default off): acoustic aggregation and
  prompt conditioning were two experiments fused in one flag, so the
  aggregated opt-in now runs in the exact configuration the device proved
  decodes correctly.
- A correctly configured `TimestampRulesFilter` is injected for every
  prompted decode on both the aggregated and the legacy/R1-glossary paths.
  Fail-open: a prompted window whose segments are all empty re-runs once
  without the prompt (`prompt_retry_used`).
- One record per decode window (`whisper_aggregated_decode_window_completed`)
  carries the verdict field `decoder_loops_per_encoder_window` — 3 is the
  prefill-abort signature, a real decode needs tens. Snapshot-level counters
  gain a `_cumulative` suffix because summing them across records
  double-counts.
- The compiled default remains the legacy path; nothing here changes
  shipping recognition except the glossary repair.

## Speech: S2 timing refinement and S3 split/merge (owner roadmap 5-B)

- Word timestamps (DTW) turn on only when the loaded decoder exposes
  alignment heads; cue edges snap word boundary first, then VAD speech edge,
  then pass frame quantization under the contract-13/14 rounding rules —
  an unknown rate skips quantization rather than assuming 30 fps (A-1).
- The L1 deterministic rules already ship in the hash-pinned policy bundle
  and are reused, re-validated after snapping; L2 adds Apple NaturalLanguage
  sentence/clause boundaries that only choose among splits L1 already
  allows, so text and order stay byte-preserved.
- Wired on both engines: the Whisper progressive path and the Apple
  transcriber path (refined mapper), sharing one implementation and one
  kill switch (`AISS_SUBTITLE_TIMING_POLICY=0` disables the whole pass).
- Per-window `subtitle_timing_policy_probe` records before/after cue counts,
  edge shifts, snap/repair counts and the active constants.

## Editor: the scrub transcript is the always-on surface

- Owner-locked: the surface seen while dragging IS the editor now. The
  retained transcript mounts in both modes and stays visible at rest; a
  scroll-driver mirror keeps it pixel-locked to the list outside scrub; in
  edit mode an even-odd mask opens a live window over the focused row so
  the caret, the full-line overlay and keyboard editing show through. The
  list remains the follow authority in edit mode. Rollback:
  `AISS_EDITOR_SCRUB_SURFACE_ALWAYS=0`.
- The edit-mode zoom widget fills its rail: the narrowness was a local
  24 pt button cap, not slot width; buttons now share one metric.

## Project open: honest first-input measurement

- The 660 "6.41-second first drag block" was dominated by XCUITest's
  unscoped whole-app AX snapshots (~720 ms × 6) plus a one-second harness
  poll; the app answered the real touch in 85 ms. The remaining product
  signal — 440 ms of unattributed main-thread busy during the drag — is now
  attributable: every waveform apply/promote path runs under a named
  stall-attribution scope, and a one-shot probe reports
  `project_open_to_first_pan_callback_ms` as the product gate. The
  presentation store also gains a fail-closed idempotence guard.

## Taption Engine extraction (behaviour-neutral)

- Sixty-one pure moves assemble `Core/Engine/{Frame,Presentation,Policy,
  Waveform,Sync}` with zero content deltas; `EngineVersion` (01.00.00) and
  the no-UI-imports boundary are enforced by validate_version.sh and new
  import-boundary tests. The only UIKit cut was PlaybackRefreshClock's
  refresh-rate read, now behind a protocol with a plain lookup.

## Harness (no product code)

- The software-keyboard early return requires a focused subtitle text input,
  so the entry sequence and edit-chrome diagnostics cannot be skipped; every
  exit path leaves the attachment. The non-editing-row search runs longer
  bidirectional passes and records rejection reasons. Trim and retime drags
  align their handle into the viewport first and report frames/activation
  points otherwise. The immediate-drag lane presses a scoped trackpad
  element; its assertion is a harness tripwire and the product verdict
  belongs to the device-log probe above.

## Evidence status

- Focused tests per track: 141/141 (waveform lanes, mutation-checked),
  185/185 (whisper), 112/112 (waveform apply/probe), 167/167 (editor
  surface), 129/129 (engine extraction), 38+132 (S2/S3 and speech
  regression). Generic build and build-for-testing verified on an isolated
  snapshot of this commit set.
- Device gates, in priority order:
  1. Drag lanes: during a live drag all mounted lanes agree
     (`lane_frames`), no lane sits at the committed frame, and
     `lane_clock_ids` is present. This is the owner-contract gate.
  2. Whisper opt-in accuracy: one run with
     `AISS_WHISPER_AGGREGATED_DECODE=1` on the 28-minute proxy —
     `decoder_loops_per_encoder_window` ≥ 20, `empty_decoded_segment_count`
     → 0, `prompt_retry_used` false, recognized count approaching the
     legacy 730. The default path needs no action.
  3. S2/S3: default recognition once on real speech —
     `subtitle_timing_policy_probe` shows bounded edge shifts and no
     cue-count collapse versus `AISS_SUBTITLE_TIMING_POLICY=0`.
  4. XCUI nine re-run: keyboard lanes now actually enter editing (edit-
     chrome attachments always present), trim/retime handles align, and the
     immediate-drag lane reports `trackpad_resolve_ms` with the product
     verdict from `project_open_to_first_pan_callback_ms`.
  5. Editor: scrub surface always-on in both modes with no rest/scrub UI
     change; zoom widget fills the special-widget width; caret fields from
     660 (`timeline_highlight_caret_sync`) still pending device readout.
  6. Carried: 0% release decoder-settle fields; white-mode on-device
     eyeball (needs a white-theme launch); guide glow.
- Known open, unchanged here: legacy long-video post-recognition playback
  heartbeat (p95 103 ms vs 50 with 730 subtitles); the view-update warning
  at scrub-commit handoff (two bisect candidates named, needs a device
  A/B); XCUITest AX snapshot cost for unscoped queries elsewhere.
