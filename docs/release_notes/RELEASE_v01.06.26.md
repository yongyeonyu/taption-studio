# Taption 01.06.26 (658)

- Release app version: `01.06.26`
- Document version: `01.06.26-ios`
- App build number: `658`

## Whisper decodes with context instead of 8-second slices

The owner's long-form accuracy report traced to a single argument: the
first-subtitle latency parameter (`firstStableWindowDuration = 8`) was passed
to the planner as the decode window length, so the publish cadence silently
overwrote the decode context. A model trained on a 30-second receptive field
decoded 8-second slices with no overlap and no prior text — 42% of kept cues
sat on a window edge in the owner's 29-minute probe run.

Decode context and publish cadence are now separate:

- Aggregated decode windows of 180 s (high tier; 120/60 on lower tiers), with
  window placement left to the model's own segment seeking.
- A 3-second hysteresis overlap on both sides. The floor is a measured
  WhisperKit constant, not taste: `windowClipTime = 1.0` stops the internal
  seek loop one second before the clip end, so any overlap at or below one
  second leaves the last second of every window undecoded.
- Duplicates are structurally impossible: each decode window owns an exactly
  abutting publish range and keeps only cues whose midpoint falls inside it.
- The previous window's tail conditions the next one through
  `<|startofprev|>`, behind a triple fail-closed gate (hallucination-filter
  survivors only, confidence above 0.64, repetition-loop detection discards
  the context entirely). The token budget derives from WhisperKit's decoder
  constants, and the vocabulary glossary keeps priority by sitting at the
  suffix end of the prompt.
- Publishing stays progressive through WhisperKit's segment-discovery
  callback; the publish-window plan is bit-identical to the previous strategy
  and the first subtitle arrives on the same schedule. Estimated median
  publish interval moves from 1.8 s to ≈5.8 s while total encoder compute
  drops ≈35%, since 8-second windows are no longer zero-padded to 30.
- Default strategy is the aggregated path (owner-confirmed).
  `AISS_WHISPER_AGGREGATED_DECODE=0` restores the previous 8-second behaviour
  without a rebuild.

## Probe attribution fixes

- The whole-file record that appeared to discard 302 cues was Apple's final
  publish mislabeled as a Whisper engine window by hard-coded probe fields; it
  now reports `engine: apple`, `window_source: measurement_grid`. The
  drop-counting policy itself is unchanged pending an owner decision.
- Apple transcription now requests the `transcriptionConfidence` attribute.
  The preset's transcription and reporting options are copied unchanged, so
  the text-affecting configuration is structurally identical; only the
  attribute request is added.
- New A/B fields on every probe record: `decode_window_sec`,
  `publish_window_sec`, `decode_overlap_sec`, `decode_window_index`,
  `prompt_context_char_count`, `prompt_token_count`.

## Evidence status

- Focused tests: 179 executed / 179 passed, including 22 new aggregated-decode
  tests. Generic build succeeded on an isolated snapshot of this commit set.
- Recognition accuracy A/B is the owner's device gate: run auto captions once
  on the same long video with the default (aggregated) path and once with
  `AISS_WHISPER_AGGREGATED_DECODE=0`; the probe records both sides on one
  schema. Boundary damage shows as dropped/duplicate cues inside the overlap;
  drift shows as confidence falling with window index.
- The ≈5.8 s publish interval and the segment-discovery callback cadence are
  code-derived estimates; `runtime_window_elapsed_sec` on the next device run
  is the measurement. The no-callback fail-safe recovers everything at window
  completion with a ceiling of one decode window (≈42 s).
- Whether Apple fills the confidence attribute on device shows up as
  `confidence_sample_count > 0`.
- Speaker diarization, subtitle timing quantization and the editor pipeline
  are untouched by this build.
