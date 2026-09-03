# Taption 00.01.93 (195)

- Release app version: `00.01.93`
- Document version: `00.01.93-ios`
- App build number: `195`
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

- Adds downloadable Qwen local-translation model manifests, integrity-checked
  atomic installation, device resource policy and the MLX Swift runtime path.
- Adds local subtitle-learning dataset export and signed artifact
  import/verification, activation, rollback and reset flows.
- Adds a Mac-local training tool for deterministic subtitle style and timing
  policy generation plus MLX LoRA adapter packaging.

## Evidence status

- Localization catalog generation/check and documentation validation pass.
- Mac-local trainer unit tests pass `6 / 6` with deterministic fixture output.
- AI model, subtitle-learning store, picker and entry-point focused Simulator
  tests are pending rerun after the candidate cut.
- Physical iPad build, install, independent `00.01.93 (195)`/source-SHA
  readback and launch are pending.
- Actual model download, sustained translation/training behavior, rendered UI,
  owner-finger interaction, VoiceOver, memory, thermal and performance remain
  separate physical gates in `test.md`.

## Distribution gate

- `00.01.93 (195)` has not been archived, exported, uploaded or attached to a
  TestFlight group. Earlier TestFlight evidence is not inherited.
