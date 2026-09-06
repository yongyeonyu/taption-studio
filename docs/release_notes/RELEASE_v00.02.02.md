# Taption 00.02.02 (204)

- Release app version: `00.02.02`
- Document version: `00.02.02-ios`
- App build number: `204`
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

- Prevents a stale iOS continued-processing task from attaching to a newer or
  already completed Auto Caption session.
- Ignores a late expiration callback from another task identifier so a
  successful VAD + Auto Caption + Cut Analysis result cannot be replaced by a
  false `Task Failed` system banner.

## Evidence status

- Frozen app-source candidate: `ec6eb3dd074d75f832f7a1b754ef31056aae7d27`.
- The captured iPad build-203 session completed VAD, Auto Caption and Cut
  Analysis with `3 / 3` stages and `0` failures before a different stale task
  identifier expired 52 seconds later.
- Focused Simulator validation passes `11 / 11`: the 10
  `ContinuedAnalysisTaskCoordinatorTests`, including the stale attach and
  expiration guard, plus the release-version checkpoint.
- Version agreement, build, signing, iPad install/readback/launch and physical
  stale-expiration behavior remain candidate gates.

## Distribution gate

- This build is requested for developer-signed iPad verification only.
- Archive, upload, App Store Connect processing, TestFlight-client install and
  tester visibility are not authorized and remain unproved.
