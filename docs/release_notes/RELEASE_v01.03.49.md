# RELEASE v01.03.49

Release app version: `01.03.49`
Document version: `01.03.49-ios`
App build number: `381`

Status: `VIDEO_FRAME_LOCKED_WAVEFORM` / `CONNECTED_IPAD_VALIDATION_TARGET` /
`NOT_UPLOADED`

## Scope

- Makes the video total-frame duration the sole horizontal duration authority
  for waveform rendering. Subtitle extent and independently rounded audio
  duration can no longer stretch or shorten the displayed waveform.
- Maps every NLE clip's video and audio source ranges proportionally into the
  exact frame-derived timeline range. This prevents source-frame-rate and media
  time-range rounding from accumulating into waveform drift at later clips.
- Preserves the extracted peak data, loaded media, subtitle data and viewport
  position; only media-to-timeline timing and waveform display mapping change.
- Retains the current keyboard, subtitle-editor synchronization, theme refresh,
  clip-selection and playback behavior changes in the working source.

## Verification Targets

- Focused waveform-duration and NLE composition tests.
- Focused keyboard, subtitle-scroll and theme-source tests covering the retained
  working-source changes.
- Generic iOS build.
- Connected-iPad device build, install, launch and installed-app readback for
  `com.taption.app 01.03.49 (381)`.
- Full `TaptionTests` remains intentionally prohibited because the retained
  `ContentViewModelTests+Import.swift:677` crash is outside this release scope.
- TestFlight archive/upload is not requested. Install/readback proof remains
  separate from owner-visible end-of-video waveform review.
