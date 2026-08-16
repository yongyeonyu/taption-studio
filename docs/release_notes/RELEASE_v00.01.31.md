# Taption 00.01.31 (132)

- Release app version: `00.01.31`
- Document version: `00.01.31-ios`
- App build number: `132`
- Engine contract: `01.16.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Makes project, media and subtitle replacement invalidate stale project-open,
  VAD, source-caption and Auto Caption work before it can publish into the new
  document.
- Adds one generation-stamped Transcript snapshot owner and immutable FCPXML
  save input so analysis, provenance, close/restore and persistence observe one
  consistent project generation.
- Hardens clip-order preview with the package adapter, single-track admission,
  conflict cancellation and a one-edit drag hot path while keeping subtitle and
  speech remapping tied to the immutable entry snapshot.
- Links FluidAudio into every app composition that compiles its bridge and adds
  the bundled FluidAudio, fastcluster, VBx and FluidInference model notices to
  Help and the release audit.

## Evidence status

- Multi-lane code, architecture, regression, license, documentation and Git
  review completed for the frozen source scope before this candidate cut.
- Static version/build/release-note/checkpoint agreement, documentation and
  localization checks pass. Candidate-focused Simulator validation executed
  and passed `690/690` tests in 12 suites with zero failures and zero skips:
  `ios/Reports/IP8D6K2M4Q-candidate.xcresult`.
- Serialized generic-iOS Release build and signing remain pending for the exact
  candidate revision.
- Connected-iPad install, launch and installed-app readback remain pending.
- Install/readback does not prove direct owner-finger clip, subtitle, playback,
  touchpad or performance behavior; those surfaces remain unproved until
  separately observed with representative media.
- TestFlight/App Store upload is not authorized for this cycle.
