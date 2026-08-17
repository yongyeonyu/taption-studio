# Taption 00.01.42 (143)

- Release app version: `00.01.42`
- Document version: `00.01.42-ios`
- App build number: `143`
- Engine source contract: `01.19.00` (tag/XCFramework publication pending the engine release gate)
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Centralizes clip-transition projection, edit coordination, subtitle remapping,
  render planning, and FCPXML dispatch so later transition effects can extend
  the same frame-exact pipeline.
- Preserves unknown future transition identities as hard cuts, rejects stale
  render plans, and avoids false-positive video or audio transition imports.
- Keeps dissolve add, resize, delete, clip reorder, waveform, subtitles,
  playback, and export on one immutable projection while retaining exact
  subtitle restoration and frame endpoints.

## Evidence status

- `TaptionCoreEngine` package tests: 159 passed, 0 failed.
- Focused iPad-simulator transition, composition, FCPXML, subtitle, and timeline
  tests: 163 passed, 0 failed, 0 skipped.
- Documentation, localization, shell syntax, and diff checks passed before the
  candidate cut.
- Signed device build, install, launch, and installed-app readback are pending
  for this candidate. Owner-finger interaction verification and TestFlight/App
  Store distribution remain separate gates.
