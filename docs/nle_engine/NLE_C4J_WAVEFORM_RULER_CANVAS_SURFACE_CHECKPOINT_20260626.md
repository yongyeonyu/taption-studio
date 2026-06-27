# NLE C4j Waveform/Ruler Canvas Surface Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- base commit: `8b8a3fb2`
- support agent: `Laplace` read-only waveform/ruler owner inspection
- goal: keep waveform, fallback waveform, and ruler hard 2D primitives on a
  synchronous display-scale pixel grid while preserving the 01.00.15 UI/UX
  contract.

## Change

- Waveform and timeline ruler Canvas rendering now defaults to synchronous
  drawing through `TimelineRenderPerformanceTuning`.
- Loaded waveform body, VAD overlay bands, waveform columns, ruler ticks, and
  fallback waveform ticks use `TimelineCanvasPixelAlignmentPolicy`.
- `DetailedWaveformView` no longer asks `WaveformLowResolutionCache.columns`
  to compute per-column speech membership; speech overlay is already drawn as a
  separate band and waveform columns only use `peak`.
- Environment flags remain available for comparison experiments:
  - `AISS_ASYNC_WAVEFORM_CANVAS`
  - `AISS_ASYNC_TIMELINE_RULER_CANVAS`

## Why

Late build evidence showed blur and jitter around hard horizontal and vertical
timeline primitives. Previous C4 checkpoints removed async Canvas from subtitle
segment fill and playhead tail paths. Waveform/ruler still had async Canvas
surfaces and fractional primitive coordinates in the normal playback-follow
viewport. This checkpoint keeps those adjacent static surfaces on the same
pixel-aligned synchronous path so they do not composite on a different timing or
pixel grid from the subtitle segment surface.

## Validation

- `git diff --check` passed.
- focused waveform/ruler/tuning/pixel-alignment tests passed:
  `ios/Reports/Logs/nle-c4j-waveform-ruler-surface-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4j-generic-ios-build.log`

## Remaining Proof

- No fresh physical iPad playback screenshot/log proof is attached to this
  checkpoint.
- The next device proof should inspect waveform/ruler/segment border sharpness,
  playhead-tail sharpness, and CPU after playback-follow on a 120Hz iPad Pro.
