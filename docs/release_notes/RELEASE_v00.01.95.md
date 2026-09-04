# Taption 00.01.95 (197)

- Release app version: `00.01.95`
- Document version: `00.01.95-ios`
- App build number: `197`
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

- Completes the local-first Subtitle Learning workflow for admitted languages,
  Current Project/Files/Photos dataset selection, Mac job exchange and signed
  artifact import, verification, activation, rollback, removal and reset.
- Adds source-disjoint style, boundary/timing and MLX LoRA held-out validation
  contracts plus reviewed stable-ID proposal generation and one-transaction
  application without changing canonical subtitle truth before approval.

## Evidence status

- SubtitleLearningKit, SpeechRuntimeKit and Mac trainer focused tests pass
  `94 / 94` with zero failures.
- Focused Simulator integration tests pass `32 / 32` with zero failures and
  zero skips for this `00.01.95 (197)` candidate.
- Physical iPad build, install, independent `00.01.95 (197)`/source-SHA
  readback, launch and AL-focused QE are pending this candidate cycle.
- Actual user-data MLX held-out training, rendered owner-finger interaction,
  VoiceOver, memory, thermal and performance remain separate gates in
  `test.md`.

## Distribution gate

- `00.01.95 (197)` has not been archived, exported, uploaded or attached to a
  TestFlight group. Earlier TestFlight evidence is not inherited.
