# Taption 01.06.28 (660)

- Release app version: `01.06.28`
- Document version: `01.06.28-ios`
- App build number: `660`

## Whisper: aggregated decode rolled back to opt-in, root cause fixed

The 658 device A/B on the 28-minute real-speech proxy failed the owner's
accuracy gate outright: the aggregated default produced 3 subtitles against
730 on the legacy lane, with 208 of 209 windows producing zero cues.

- Root cause (confirmed against WhisperKit source and the device probe):
  WhisperKit evaluates `firstTokenLogProbThreshold` at the first *prefilled*
  position — the `<|startofprev|>` token itself, not the first sampled token
  its own documentation promises. Every prompted window therefore exhausted
  its six temperature fallbacks and returned one empty segment. Window 0
  (never prompted) was the only producer; window length was irrelevant, which
  is why 12-second and 182-second windows failed identically at exactly six
  decoder passes each.
- The compiled default returns to the per-publish-window (legacy) path.
  `AISS_WHISPER_AGGREGATED_DECODE=1` opts into aggregated; unset or any other
  value ships legacy (fail-closed polarity, pinned by a new contract test).
- Prompted windows now pass `firstTokenLogProbThreshold = nil`; the other
  hallucination gates (logprob, compression ratio, no-speech) are untouched.
  This same stop also silenced the *legacy* path whenever the R1 vocabulary
  glossary was non-empty, so the fix covers shipping behaviour too.
- New per-window diagnostics separate "the decoder produced nothing" from
  "ownership discarded the cues": `whisper_encoding_run_count`,
  `whisper_decoding_loop_count`, `whisper_decoding_fallback_count`,
  `whisper_input_audio_sec`, `runtime_decoded_segment_count`,
  `runtime_empty_decoded_segment_count`, `runtime_discarded_overlap_cue_count`.

## White mode: every surface passes contrast; project-list margins

- The light-appearance themes had no white-mode branch for functional colors
  and shared one weak gray literal for strokes. All 375 palette checks and 70
  boundary-handle checks now meet WCAG thresholds (text 4.5:1, glyphs and
  control strokes 3.0:1); dark themes are byte-identical (verified by dump).
- Speaker chrome renders same-hue dark variants in white mode (S1 blue
  #579DFF → #1D4ED8 and so on, worst contrast 1.78 → 4.89+). The stored SRT
  identity colors are untouched; hue separation ≥25° is pinned by test.
- New tests assert computed contrast ratios rather than pinned color values,
  so future palette tuning survives them.
- Project browser cards gain both-side margins so previews and titles stop
  clipping. This commit also lands the `ProjectBrowserCardMetrics` definition
  whose absence broke the 659 test-target compile and zeroed that cycle's
  XCUI gates.

## Caret appears when a subtitle highlights in edit mode

- One pure policy (`PlayheadHighlightCaretRequestPolicy`) decides all four
  contracts: settled highlight on a stopped playhead requests the
  document-end caret; a gap requests nothing; playback keeps it suppressed;
  live drags are untouched (the scrub-commit call sites are byte-identical).
- The request now applies on both sides of the mode-elide guard — the
  reported symptom was exactly the elided case (chrome already on the right
  row, caret missing).
- Stops that never armed the playback editing suspension (space bar, normal
  transport, end of media) get the same fallback; that is why field logs
  showed zero caret requests. The `<<` / `>>` settle path requests
  document-end under the same gate.
- Diagnostics: `timeline_highlight_caret_sync` with
  `caret_requested_on_highlight` and `caret_request_suppressed_reason`
  (`playing` / `live_drag` / `gap` / `already_focused`).

## Terminal release seek: decoder settle split from main-actor delivery

- The 5.29-second 0% release wait was not decode time: the decoder settled
  in 7.4 ms and the completion then waited 5.28 s for the main actor. The
  50/100% lanes answer inline from a reused seek, which is why they looked
  fast — the old metric compared different paths.
- Seek behaviour is unchanged (fail-closed: no correctness-path edits). The
  100 ms gate now scores `release_decoder_settle_ms` only, with conservative
  fallbacks when the staged observation is incomplete, and a main-actor stall
  probe reports `release_main_actor_publish_ms` and
  `release_main_actor_worst_attribution` to name the blocking scope.

## Physical harness: the eight standing failures repaired (no product code)

- Time-label waits resolve whichever real seam is alive
  (`widget.playhead.time_frame` is the shipping default).
- Frame-state and project-open assertions poll under explicit budgets and
  report measured waits; the forced-browser lane drives the sheet it forced
  instead of tapping underneath it; trim drags verify preconditions first.
- The keyboard fixture actually enters subtitle editing before asserting a
  keyboard, and attaches edit-chrome diagnostics that decide harness-versus-
  product on the next device run.
- Special-control checks resolve the live grid (normal vs text-editing).
- The dense SRT generator fails closed on impossible density (1000 cues on a
  12-second timeline is now an explicit error; in-budget fixtures are
  byte-identical to before).
- `xcode_logging.sh` no longer assigns zsh's read-only `status` variable —
  this was killing post-install steps under the zsh driver.
- New lane: `testPhysicalHowToFilterSubtitleRetimeDragLeavesViewportIndexEvidence()`
  leaves gesture windows plus viewport-index audit evidence for host-side
  correlation.

## Evidence status

- Focused tests per track: 238/238 (white mode), 280/280 (caret), 150/150
  (release seek), 105/105 (whisper), 14/14 (harness script checks). Generic
  build and build-for-testing verified on an isolated snapshot of this
  commit set.
- Device gates, in priority order:
  1. XCUI gates actually execute now (659 ran 0 tests because the test
     target could not compile). Re-run the eight carried-over selectors plus
     the new retime lane; expect real verdicts.
  2. Whisper default path needs no action (it is the pre-658 legacy path).
     One opt-in run with `AISS_WHISPER_AGGREGATED_DECODE=1` on the same
     28-minute proxy decides the fix: `whisper_decoding_loop_count /
     whisper_encoding_run_count` should fall from 6 toward normal,
     `runtime_empty_decoded_segment_count` toward 0, and the recognized cue
     count should approach the legacy 730.
  3. Keyboard and caret: hide on first press, ←/→ cursor keys, and the new
     `timeline_highlight_caret_sync` fields (caret at segment end on stop,
     absent on gaps, hidden during playback).
  4. 0% release: `release_decoder_settle_ms` ≤ 100 ms and
     `release_main_actor_worst_attribution` naming the blocker if the
     delivery gap persists.
  5. Editor visuals carried from 659 (start-only time tags, full-line
     overlay, label column, marker popup, filename) plus white-mode
     appearance on device — owner eyeball gate.
  6. Drag lanes carried from 659: `lane_record_counts` decides the 136-frame
     span; `lane_count` reaches 4 with clips and a seek.
- Known open, not addressed here: legacy long-video *post-recognition*
  playback heartbeat failed its gate on 658 (p95 103 ms vs 50, max 178 vs
  120 with 730 subtitles loaded) — separate main-thread defect under
  investigation; and the subtitle-resize ghost measurement is still pending
  its distinguishing device log.
