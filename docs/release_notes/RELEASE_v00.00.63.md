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
- Serialized device build, install, installed-app readback and physical runtime
  testing are pending for this exact commit.
