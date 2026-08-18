# Taption 00.01.51 (152)

- Release app version: `00.01.51`
- Document version: `00.01.51-ios`
- App build number: `152`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Uses Taption Encoder's first-party fast-hardware mode for final burned and
  flattened H.264/HEVC output, while retaining the selected canvas, exact FPS,
  source-derived codec/profile/bit depth/bitrate/color, audio and strict
  hardware confirmation. Transparent HEVC-alpha output remains
  quality-preserving.
- Routes an explicit Auto Caption language as a hard pin and makes Automatic
  follow the iPad's primary language rather than its region locale.
- Rebuilds an unreadable shared Whisper CAF cache entry on immediate restart
  and clamps generated subtitle timing to the exact media window.
- Resolves a completed STT1 subtitle boundary immediately inside its paired VAD
  gap, using a verified local DL value first and the canonical integer-frame
  midpoint otherwise; final publication persists the same boundary.

## Evidence status

- Candidate version agreement and repository documentation validation passed.
  The focused simulator run passed 90 of 90 encoding, language, CAF recovery,
  media-window timing, VAD/DL boundary and release-checkpoint tests with zero
  failures or skips.
- Clean `main` candidate `f86312566dc36ba4ec65f2e403e7ec9581bbec68`
  matched `upstream/main` before the Release build. The signed artifact embeds
  that exact SHA and reports `00.01.51 (152)`.
- The Release build and strict code-sign verification passed. It installed and
  launched on the connected `iPad14,6` running iPadOS 26.6; independent app and
  launch-log readback both report `00.01.51 (152)` from the new installation.
- Same-fixture 4K H.264/HEVC/HDR/alpha performance, Auto Caption language and
  VAD/DL behavior, battery policy and exact editor interactions remain separate
  physical-device gates until directly observed.
