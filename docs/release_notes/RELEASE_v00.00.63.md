# Taption 00.00.63 (64)

- Release app version: `00.00.63`
- Document version: `00.00.63-ios`
- App build number: `64`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`

## Changes

- Corrected paused timeline zoom adoption so a one-shot display refresh lease
  is no longer mistaken for active playback and cannot block the new canonical
  geometry from becoming visible.
- Updated focused timeline, speech, media and architecture contracts to match
  their current runtime owners and representative fixtures.
- Re-ran every previously failing or skipped test with explicit prerequisites
  instead of weakening or excluding those checks.

## Evidence status

- The previously failing `16/16` focused tests passed with no failures or
  skips.
- Both previously skipped proofs ran with their prerequisites enabled: the AV1
  rehearsal passed `1/1`, and the FluidAudio download/inference/delete proof
  passed `1/1`.
- Combined focused retry result: `18/18` passed, `0` failed, `0` skipped.
- The candidate version checkpoint passed `1/1`, and its serialized iPad
  simulator test build completed successfully.
- The signed device build, install, automatic launch and installed-app readback
  passed on the connected iPad for source commit
  `708c417c6d1f0d1cc78a213c71edf4c88329af6f`; the installed app reported
  `00.00.63 (64)` and the bundled waveform runtime reported `01.09.00`.
- Two automated real-device basic-validation runs with a staged 10-minute
  video and 200-caption SRT each passed `16/17` assertions. Media loading,
  zoom in/out/reset, touch-widget and global-canvas drag, playhead movement,
  normal playback, edit focus, keyboard routes and all six visual snapshots
  passed; playback frame-drop evidence remained `0` in both runs.
- The remaining device gate reproduced in both runs:
  `real_device_normal_special_playback_repeat` did not observe the selected
  subtitle repeat action enter its playing state (`repeat_started=false`).
  This evidence is not a manual finger or trackpad interaction claim.
