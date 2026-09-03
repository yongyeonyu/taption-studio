# Taption 00.01.91 (193)

- Release app version: `00.01.91`
- Document version: `00.01.91-ios`
- App build number: `193`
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

- Removes repeated 37-theme catalog reconstruction and validation when the
  custom display theme is selected by caching one fully resolved custom
  definition per complete palette signature without changing palette output.
- Reconciles the software-codec release audit with the admitted WebM 1.1.0
  device and Simulator binaries and the current 21-file notice manifest.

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

- Custom-theme cache, palette parity and release-checkpoint tests pass `4 / 4`
  in `ios/Reports/ALLCHAT193-focused-r2.xcresult`. Physical theme-switch
  performance, memory and thermal observation remains pending for this
  candidate.
- Software-codec release-audit tests pass `18 / 18`; source archives, framework
  hashes, notice manifest/index, package graph and forbidden-dependency checks
  pass. Legal, binary-size, App Review and real AV1 device-route approvals
  remain separate open gates.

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
- Candidate source commit `1d04c8da745bb90728c5f85ae4346d7455a25baf`
  produced a strictly verified developer-signed Release app with executable
  SHA-256 `3bde1e4e0068f64ed6f7d2a081e34be6b8d1386f1877a23c94041bb2746fd7e8`.
  Direct installation, independent `00.01.91 (193)` bundle readback and launch
  pass on the iPad Pro 12.9-inch 6th generation; evidence is under
  `handoff/00.01.91-193-20260903T005037Z-AC193IPD01-IPAD/`.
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

- `00.01.91 (193)` has not been archived, exported, uploaded or attached to a
  TestFlight group. The prior `DF26FTIP01` upload and Internal-group evidence
  applies only to `00.01.90 (192)` and is not inherited by this candidate.
