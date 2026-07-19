# RELEASE v01.03.51

Release app version: `01.03.51`
Document version: `01.03.51-ios`
App build number: `383`

Status: `VIDEO_AUDIO_CLOCK_NORMALIZED_WAVEFORM` /
`CONNECTED_IPAD_VALIDATION_TARGET` / `NOT_UPLOADED`

## Scope

- Proves from the affected project's FCPXML and saved graph that all 317 clip
  boundaries are contiguous and sum exactly to `103849` frames. No per-clip
  one-frame drift exists in this project.
- Normalizes a small source video/audio clock-duration skew into the exact
  video-frame timeline instead of treating the short audio-clock tail as real
  silence and padding the waveform with zeros.
- Limits clock normalization to differences within `0.2%` and 2.5 seconds.
  Larger differences remain real gaps and are not stretched.
- Retains contiguous-audio-run coalescing and the exact video total-frame
  waveform layout contract.
- Bumps the NLE waveform cache contract to `v4`.

## Verification Targets

- Focused audio-clock mapping, audio-run, waveform-duration, keyboard and
  subtitle-scroll tests.
- Generic iOS build.
- Connected-iPad device build, install, launch and installed-app readback for
  `com.taption.app 01.03.51 (383)`.
- Owner-visible review of the original project's `28:47...28:52` region remains
  separate from build and install proof.
- Full `TaptionTests` remains prohibited because of the retained
  `ContentViewModelTests+Import.swift:677` crash.
