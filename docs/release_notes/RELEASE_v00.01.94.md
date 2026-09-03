# Taption 00.01.94 (196)

- Release app version: `00.01.94`
- Document version: `00.01.94-ios`
- App build number: `196`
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

- Connects downloaded Qwen subtitle translation and an explicit stable-ID JSON
  copy, preview and Apply workflow for user-driven ChatGPT translation.
- Aligns Auto Caption Noise Filter and Settings AI presentation with the shared
  card, spacing, value-control and footer-action styles.
- Replaces the custom-theme color preview with a read-only 4:3 iPad editor
  scene showing tool, video, subtitle, timeline and control surfaces.

## Evidence status

- Localization catalog generation/check and documentation validation pass.
- Focused Simulator tests pass `40 / 40` with zero failures and zero skips.
- Physical iPad build, install, independent `00.01.94 (196)`/source-SHA
  readback and launch are pending this candidate cycle.
- Actual Qwen model download/inference, rendered UI, owner-finger interaction,
  VoiceOver, memory, thermal and performance remain separate physical gates in
  `test.md`.

## Distribution gate

- `00.01.94 (196)` has not been archived, exported, uploaded or attached to a
  TestFlight group. Earlier TestFlight evidence is not inherited.
