# Taption 00.01.90 (192)

- Release app version: `00.01.90`
- Document version: `00.01.90-ios`
- App build number: `192`
- Engine source contract: `TaptionCoreEngine 01.24.01`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Speech-server source contract: `TaptionSpeechServerCore 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.3`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Project-format package: `TaptionProjectFormatKit 01.00.00`
- VAD runtime package: `TaptionVADRuntime 01.00.00`

## Changes

- Adds a UI-free project-store foundation for validated WebRTC APM/ALAC audio
  derivatives, including source identity, generation, atomic manifest, bypass,
  replacement, integrity readback and scoped removal. It does not activate app
  project, player, waveform, VAD, STT, speaker or export routing.
- Rejects source mutation across publication and restore, preserves payloads
  when a manifest is corrupt or missing, rejects concurrent destination
  overwrite, validates PCM channel layout, and reaps only old destination-
  scoped partials whose recorded process owner is no longer alive.
- Hardens clean-room edit proposal acceptance by reconstructing the receipt and
  independently rejecting self-consistent proposals that alter locked clips.
  Final-clip deletion and revision-stable empty follow-up remain valid.

## Evidence status

- Audio engine, ALAC store, project store and speech-region Simulator coverage
  passes `54` tests with `1` fixture-dependent skip and `0` failures in
  `ios/Reports/MG260903A1/audio-review-fixes-r12.xcresult`.
- The release checkpoint passes `1 / 1` in
  `ios/Reports/MG260903A1/version-checkpoint-r2.xcresult`.
- The edit planner focused package suite passes `16 / 16`; the complete
  `TaptionCoreEngine 01.24.01` package suite passes `235 / 235`.
- Multidirectional review found eleven P1/P2 issues across four preceding
  merge/readback rounds; all eleven have focused regression coverage, including
  stale restored-asset rejection after a later bypass publication.
- Candidate source commit, signed Release executable, iPad install/readback and
  launch are pending this release cut. TestFlight upload, processing and
  Internal-group visibility are not requested.
- Physical owner-finger audio quality, project reopen and complete app routing,
  A/B listening, quality benchmarks, sustained performance, thermal behavior,
  VoiceOver, output-pixel checks and iPhone availability remain separate gates.
