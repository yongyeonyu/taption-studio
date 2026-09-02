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
- Candidate source commit `81963a4e3fe98de001a966d1b0ca70c34565751c`
  is pushed to `upstream/main`. Its signed Release archive embeds that exact
  provenance, passes strict code-sign verification, and has executable SHA-256
  `9ebe27fa1768757aa68246cf2a151b0a23488b1b82ab699d208ebe9345c580af`.
- iPad and iPhone install, independent version/build readback and launch pass
  for `00.01.90 (192)`; raw evidence is under
  `handoff/00.01.90-192-20260902T172444Z-MG260903A1-IPAD/` and
  `handoff/00.01.90-192-20260902T173441Z-MG260903A1-IPHONE/`. The
  `DF26FTIP01` cycle separately records the same direct-device gates under
  `handoff/00.01.90-192-20260902T230818Z-DF26FTIP01-IPAD/` and
  `handoff/00.01.90-192-20260902T230818Z-DF26FTIP01-IPHONE/`.
- Current-session app JSONL was captured separately from both devices; it does
  not substitute for feature-run console, touch, render or performance proof.
- Physical owner-finger audio quality, project reopen and complete app routing,
  A/B listening, quality benchmarks, sustained performance, thermal behavior,
  VoiceOver, output-pixel checks and iPhone availability remain separate gates.

## Distribution gate

- Owner-authorized request `DF26FTIP01` admits the unchanged candidate source
  `81963a4e3fe98de001a966d1b0ca70c34565751c` for TestFlight distribution.
  Archive/export, upload acceptance, processing validity, `Internal` group
  attachment and tester/build visibility completed separately. Apple readback
  reports Delivery UUID `a251f33b-ad31-4a3b-b6b1-e629a51adfa0`, Apple ID
  `6797375445`, `00.01.90 (192)`, `VALID`, `INTERNAL_ONLY` and
  `IS-ON-APP-STORE-CONNECT=true`. API readback shows the build attached to the
  `Internal` group (`hasAccessToAllBuilds=true`) with one tester. The iPhone
  TestFlight client displayed the build, but its install action returned to
  `설치` because the same bundle was already developer-installed; no
  TestFlight-client installation PASS is claimed. The iPad TestFlight client
  was not UI-automated. Direct-device installation/readback/launch remains
  `PASS` on both devices and is separate from TestFlight-client download.
