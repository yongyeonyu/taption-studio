# Taption 01.03.54 (386)

## Waveform absolute-frame diagnostics

- Logs waveform descriptor, peak coverage, last audible frame, trailing silence,
  VAD endpoint and absolute video frame coverage in
  `waveform_timeline_coverage`.
- Uses the rational `FrameTimeQuantizer` contract for waveform and VAD endpoint
  calculations.
- Emits the same compact fields to the USB `WaveformCoverage` console category
  for live device debugging.
- Adds focused automation for a `103849`-frame NTSC timeline with legitimate
  trailing silence and for VAD timeline-overflow detection.
