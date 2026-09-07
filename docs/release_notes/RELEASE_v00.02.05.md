# Taption 00.02.05 (207)

- Release app version: `00.02.05`
- Document version: `00.02.05-ios`
- App build number: `207`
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

- Keeps the existing 1.3.3 cut-analysis and subtitle-alignment behavior.
- Fixes Clip Edit lower touch-lane flicker by sampling drag translation in the
  global coordinate space of the fixed screen and consuming the terminal drag
  sample before reset.

## Evidence status

- Candidate source: `b4142f9e06d4a9e7beb29c2b7c7b75b37d4a4188` before the
  release commit.
- Clip Edit simulator capture: 1 executed, 1 passed, zero failed or skipped;
  scrollbar and touch-lane motion were captured with the real 10-clip fixture.
- Focused scroll mapping tests: 2 executed, 2 passed, zero failed or skipped.
- Pixel comparison: touch-lane opposite-direction steps reduced from 9/10 to
  0/0; maximum thumb jump reduced from 61 px to 10 px.
- Physical iPad touch proof, archive, upload and TestFlight readback are pending
  for this candidate.

## Distribution gate

- Archive, upload, processing, Internal group attachment, tester visibility,
  device installation and launch are pending for build 207.
