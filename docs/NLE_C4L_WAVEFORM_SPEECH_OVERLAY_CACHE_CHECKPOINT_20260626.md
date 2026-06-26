# NLE C4l Waveform Speech Overlay Cache Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- base commit: `51dc8ace`
- goal: remove playback-offset-independent speech overlay merge work from the
  waveform Canvas draw path.

## Change

- Added `WaveformSpeechOverlayMergePolicy` and
  `WaveformSpeechOverlayMergeCache`.
- `DetailedWaveformView` now snaps, sorts, and merges speech ranges once per
  speech-range/FPS signature instead of repeating that work inside every Canvas
  draw.
- The Canvas draw path still slices the already-merged ranges by the current
  visible window, preserving the existing waveform/VAD visual contract.

## Why

C4j made waveform/ruler drawing synchronous and pixel-aligned. C4k coalesced
render-clock publishes that cannot move by a physical pixel. The remaining
waveform overlay work still included snap/sort/merge of the same speech ranges
on each draw even though that work is independent of playback offset. This
checkpoint moves that stable part behind a small render-signature cache.

## Validation

- focused waveform speech overlay/cache tests passed:
  `ios/Reports/Logs/nle-c4l-waveform-speech-overlay-cache-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4l-generic-ios-build.log`

## Remaining Proof

- Waveform columns are still computed per visible window. A future tile/static
  waveform surface should address that larger NLE owner change.
- Fresh physical iPad CPU and visual proof is still required.
