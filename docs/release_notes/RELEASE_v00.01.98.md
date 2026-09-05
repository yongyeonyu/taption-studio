# Taption 00.01.98 (200)

- Release app version: `00.01.98`
- Document version: `00.01.98-ios`
- App build number: `200`
- Engine source contract: `TaptionCoreEngine 01.24.01`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Speech-server source contract: `TaptionSpeechServerCore 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- AV1 encoder: official `libaom 3.14.1`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.3`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Project-format package: `TaptionProjectFormatKit 01.00.00`
- VAD runtime package: `TaptionVADRuntime 01.00.00`

## Changes

- Keeps managed cache, project import and audio-enhancement containment exact
  across the `/var` and `/private/var` aliases used by physical iOS devices.
- Makes concurrent encoded-media and preview-proxy cache tests deterministic
  without changing production cache behavior.
- Deduplicates adjacent cut-verification results so one visual cut publishes
  one canonical frame.
- Reuses the run-scoped power decision when a concurrent Auto Caption cut stage
  cannot start, preserving the actual failure reason.
- Isolates Whisper model-storage tests from user-installed device models and
  removes assumptions about the device's default speech provider.
- Repairs no-audio, project-browser, FCPXML and generated-subtitle fixtures for
  physical-device execution.

## Evidence status

- Full current-source Simulator unit suite passes `7,319 / 7,321`, with zero
  failures and two intentional skips.
- The 26 device-relevant failures from the initial full iPad run pass together
  `26 / 26`; isolated Whisper/model-storage coverage passes `25 / 25` on both
  Simulator and the physical iPad.
- The initial full iPad run's remaining failures are host-only source, snapshot
  and macOS-font inspections and are not product-device verdicts.
- Physical `00.01.98 (200)` build, install, version/build/source readback,
  launch, owner-finger interaction, output pixels, VoiceOver and TestFlight
  client installation remain separate gates in `test.md`.

## Distribution gate

- `00.01.98 (200)` has not been archived, exported, uploaded or attached to a
  TestFlight group. Earlier TestFlight evidence is not inherited.
