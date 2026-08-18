# Taption 00.01.49 (150)

- Release app version: `00.01.49`
- Document version: `00.01.49-ios`
- App build number: `150`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Renders subtitle-only video on the configured full-resolution transparent
  canvas through an ordered, timed overlay composition whose initial subtitle
  layer includes text, background and avatar and can add sticker, free-text or
  video layers without replacing the export coordinator.
- Derives burned-video codec, profile, bit depth, color metadata and rate
  control from the highest-fidelity contributing clip while retaining the
  configured project canvas and frame rate.
- Requires a positively confirmed VideoToolbox hardware encoder for H.264,
  HEVC and HEVC-with-alpha exports, stops before output creation when the exact
  session is unavailable, and removes software and export-session fallbacks.
- Keeps VideoToolbox frame submission asynchronous until the end-of-stream
  flush and records the effective encoder plus decode, subtitle, composite,
  conversion, audio and encode/mux stage timings for device benchmarking.
- Prompts Auto Caption users to connect external power while still allowing a
  battery run; battery or unknown power clamps a positive Cut Analysis setting
  to an effective zero for that run without changing the saved preference or
  existing boundaries.

## Evidence status

- The candidate-cut iPad simulator scope passed 132 of 132 tests with zero
  failures or skips. `TaptionSubtitlePolicy` passed 28 of 28 tests and
  `TaptionSpeechPolicy` passed 10 of 10 tests.
- A wider 151-test diagnostic executed 151 tests and passed 148. Its three
  failures are unchanged Help-content expectations that still require the
  retired `slow search`/held-double-tap wording and a `30:70` boundary while
  the unchanged product help describes precise x0.5 search and the current
  deterministic 50:50 boundary; those unrelated assertions were excluded from
  the release scope rather than rewritten in this batch.
- Hardware encoder identity, HEVC alpha, color parity and performance remain
  physical-device gates because the simulator cannot expose the iPad encoder.
- Version agreement, localization-resource generation and documentation
  validation pass. The Korean authored-string report covers 1,485 of 1,644
  source entries, with 159 entries explicitly marked `N/A`; internal-only
  TestFlight may proceed, but a paid Korean public release remains gated.
- The signed Release archive embeds candidate source
  `1f8b3d9ecc975a54e834ea6ff9fa767550f9e3cd` and reports `00.01.49 (150)`.
  Its App Store Connect export is Apple Distribution signed with
  `get-task-allow=false` and `beta-reports-active=true`.
- The 48,499,182-byte IPA has SHA-256
  `cf73c71d908373124c4c64037f32e7f5fdf71567c0fb197d2c636355a3295480`.
  App Store Connect accepted delivery
  `503e0b2a-6b74-4811-a3e0-c183ef9d1bb1`; build and import status are `VALID`
  for the `INTERNAL_ONLY` TestFlight audience.
- Physical-device interaction and performance gates remain queued under
  `LOG6P4N8Q2` and `ENC7H3M9Q2` in root `temp.md`.
