# RELEASE v01.03.50

Release app version: `01.03.50`
Document version: `01.03.50-ios`
App build number: `382`

Status: `CONTIGUOUS_AUDIO_RUN_WAVEFORM_ALIGNMENT` /
`CONNECTED_IPAD_VALIDATION_TARGET` / `NOT_UPLOADED`

## Scope

- Coalesces consecutive clips from the same media when both their source frames
  and timeline frames are contiguous. The video and subtitle cut structure
  remains unchanged, while the audio is inserted as one continuous composition
  range instead of hundreds of packet-boundary slices.
- Keeps genuinely discontinuous source ranges, timeline gaps, different media
  and different timeline tracks as separate audio runs.
- Bumps the NLE waveform cache contract to `v3` so no waveform extracted from
  the previous per-clip audio composition can be reused.
- Retains the video total-frame duration as the sole waveform layout duration.

## Verification Targets

- Focused NLE audio-run, waveform-duration, keyboard and subtitle-scroll tests.
- Generic iOS build.
- Connected-iPad device build, install, launch and installed-app readback for
  `com.taption.app 01.03.50 (382)`.
- Owner-visible review of the original project's `28:47...28:52` region remains
  separate from build and install proof.
- Full `TaptionTests` remains prohibited because of the retained
  `ContentViewModelTests+Import.swift:677` crash.
