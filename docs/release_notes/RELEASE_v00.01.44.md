# Taption 00.01.44 (145)

- Release app version: `00.01.44`
- Document version: `00.01.44-ios`
- App build number: `145`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Uses one 3840px-wide reference composition for authored fullscreen subtitle
  points and rounds text, outline, shadow, background, spacing, and avatar
  metrics by the output canvas width.
- Keeps the style preview, editor player, fullscreen player, and burned output
  on the same subtitle layout plan across supported aspect ratios.
- Uses a direct VideoToolbox writer path for effective hardware-encoder
  reporting and a Metal-backed compositor for burned H.264 and HEVC output.
- Reports per-stage export timings and, when hardware encoding is unavailable,
  informs the user before continuing through the software-capable encoder path.

## Evidence status

- Focused subtitle and burned-export simulator tests: 78 passed, 0 failed,
  0 skipped.
- Version, localization, documentation, and diff checks passed before the
  candidate cut.
- The Release device build and strict code-sign verification passed for source
  commit `892e944b0bbdab5d26262a16cfaacdaa5dbfcf73`.
- Install, launch, explicit relaunch, and independent installed-app readback
  passed on `iPad14,6` with iPadOS 26.6; readback returned `00.01.44 (145)`.
- Representative physical-device 4K H.264/HEVC performance and fullscreen
  parity, owner-finger interaction verification, and TestFlight/App Store
  distribution remain separate gates.
