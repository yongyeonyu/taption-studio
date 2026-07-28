# Taption 01.06.23 (655)

- Release app version: `01.06.23`
- Document version: `01.06.23-ios`
- App build number: `655`

## Subtitle destination guide restored to red at 1 pt

- The boundary drag destination guide was never removed. Commit `c53ddd0d2`
  replaced its hard-coded red with `palette.accentAlert`, which resolves to
  orange in most themes, so the guide stayed live but stopped reading as red.
- `SubtitleBoundarySnapFeedbackView` now uses `palette.destructiveAccent`, a
  1 pt stroke and display-scale pixel alignment. The clip trim guide in
  `WaveformPanelView` moves from 2.2 pt to the same 1 pt treatment.
- A shared `TimelineDestinationGuideVisual` owns stroke width, dash pattern,
  opacity and pixel alignment for both surfaces.
- Guide width stays fixed in screen space at every zoom scale.

## Subtitle segment selection no longer shifts its text

- Selecting a segment in edit mode moved its text up by exactly 3 pt: the
  retained raster renders top-aligned at a 6 pt inset while the SwiftUI
  editing surface drew the same text with a 3 pt top padding.
- Both surfaces now read one shared `SegmentTimelineStaticTextGeometry`
  constant, and the block keeps a fixed top alignment instead of flipping it
  on the editing-session flag.
- Selection continues to change only the border highlight and the edit caret.

## Scrub transcript matches the shipping subtitle rows

- The retained scrub surface derived row heights from an approximate index
  that counts explicit newlines but not soft wraps, and no signal told it when
  the width-aware exact index was installed. It now observes an installed
  index generation, so scroll and rest present the same row heights.
- Twelve further presentation mismatches were aligned to the shipping row:
  warning and marker icon sizing, speaker badge shape, corner curve and
  stroke alpha, trailing lane spacing, delete control inset and alpha model,
  selection stroke placement and row overlay inset.
- `TimelineSurfaceSwapParityTests` now guards guide geometry and text-surface
  swap alignment.

## Long-form speech recognition measurement

- `STTWindowAccuracyProbe` records one entry per recognition window for both
  engines: window position, overlap, produced/merged/dropped/duplicate cue
  counts, boundary cue counts, hallucination filtering, confidence
  distribution and media duration.
- Whisper entries carry `window_source=engine_window` because they follow real
  decode boundaries. Apple entries carry `window_source=measurement_grid`
  because `SpeechAnalyzer` does not expose its internal long-form seams; the
  grid measures whether duplicates, drops and low confidence accumulate toward
  the end of a long recording.
- Measured finding: `overlapMerge` pads VAD speech ranges. It does not overlap
  decode windows. All three Whisper planner paths currently emit abutting
  windows, so neither engine has a hysteresis region today. `overlap_sec` is
  measured from the previous window end rather than assumed.
- Recognition behaviour, window lengths and model selection are unchanged in
  this build. No new engine, dependency or model weight was added.

## Version checkpoint

- `versionMatchesCurrentReleaseCheckpoint()` had drifted to `01.06.17` / `649`
  while the source read `01.06.22` / `654`, because `validate_version.sh` does
  not cover those literals. The checkpoint is realigned to `01.06.23` / `655`.

## Evidence status

- Focused tests: 186 executed / 186 passed for the subtitle surface work
  (`ios/Reports/Focused-B1B2B3.xcresult`), 106 executed / 106 passed for the
  speech probe work.
- Generic iOS build succeeded.
- Physical install, installed-version readback and observed touch behaviour
  are separate gates and are not claimed by this note.
- The red guide, the selection text alignment and the scrub/rest parity are
  visual regressions and require owner confirmation on the device.
- Long-form recognition accuracy has no A/B result: the repository contains no
  long real-speech fixture. The probe exists so that one real recognition run
  produces the baseline.
