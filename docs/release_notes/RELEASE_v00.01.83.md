# Taption 00.01.83 (185)

- Release app version: `00.01.83`
- Document version: `00.01.83-ios`
- App build number: `185`
- Engine source contract: `TaptionCoreEngine 01.24.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Speech-server source contract: `TaptionSpeechServerCore 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.2`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`

## Changes

- Promotes the reproducibly sealed Cut Analysis `1.3.2` runtime with the
  quality-preserving common optimization, exact source/runtime diagnostics
  parity and no change to the `-10...+10` precision contract.
- Separates foreground cancellation, background expiration and terminal
  component failure for STT, VAD, Cut Analysis, speaker recognition and
  automatic translation. Retry clears only the retried component's inactive
  failure, stale generations cannot finish another owner lease, and background
  Cut Analysis and speaker diarization request CPU-safe compute routes.
- Adds fail-closed physical-device evaluators and structured provenance for
  background analysis runs, including exact source SHA, Cut runtime identity,
  scene phase, completion state and foreground return.
- Expands Help > Detailed Version to `29` mechanically reconciled entries under
  App Information, Packages, Libraries and a separately labelled Build/Test
  Only group. Source-only packages cannot be linked into the shipping app.

## Evidence status

- The Cut Analysis canonical cold-seven evaluation passes `147 / 147`; every
  21-level ladder preserves `693 / 693` expected transitions with zero frame
  error, and the canonical timing progression has endpoint ratio
  `2.15592949626009` and R-squared `0.9811851743857717`.
- The active `1.3.2` XCFramework passes canonical `--verify-existing`; its lock
  points to local source revision
  `68488c3f9a2836bf13338aca6a9432d579be50a6`, and neither API descriptors nor
  binaries contain the local checkout path.
- Cut Analysis package tests pass `126 / 126`; SpeechServerCore passes `6 / 6`.
  Background/video evaluator tests pass `5 / 5`, `5 / 5` and `23 / 23`;
  runtime-builder tests pass `17 / 17`; dependency-catalog tests pass `8 / 8`.
  Localization, documentation, dependency catalog (`29` entries) and diff
  whitespace validation pass.
- The initial changed-source focused Simulator run passes `80 / 81`; its only
  failure is a stale `1.3.0` lock expectation. After correcting that test, the
  complete runtime-boundary suite passes `10 / 10` and the `00.01.83 (185)`
  release checkpoint passes `1 / 1`. Signed Release build and iPad
  install/readback/launch evidence remain pending at this pre-delivery point.
- Actual background continuation, owner-finger touch, rendered output,
  keyboard, VoiceOver, sustained performance and thermal behavior remain
  separate physical-device gates and are not inferred from source or XCTest.
- TestFlight upload, processing and Internal-group visibility are not requested
  and remain unproved for this candidate.
