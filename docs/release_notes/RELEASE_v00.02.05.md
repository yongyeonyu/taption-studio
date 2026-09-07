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

- Candidate source: `1b22526d126ac882134773fc90fb5f4e9295a5b0`.
- Clip Edit simulator capture: 1 executed, 1 passed, zero failed or skipped;
  scrollbar and touch-lane motion were captured with the real 10-clip fixture.
- Focused scroll mapping tests: 2 executed, 2 passed, zero failed or skipped.
- Pixel comparison: touch-lane opposite-direction steps reduced from 9/10 to
  0/0; maximum thumb jump reduced from 61 px to 10 px.
- Archive: PASS (`Taption-00.02.05-207.xcarchive`).
- Export: PASS (`Taption.ipa`, App Store distribution export).
- TestFlight upload/processing: PASS; Delivery UUID
  `26944c0e-390f-4f31-a166-319c4def7ec2`, Apple ID `6797375445`, `VALID`,
  `INTERNAL_ONLY`, `IS-ON-APP-STORE-CONNECT=true`.
- Internal group API readback: PASS; group `bd60bcb3-e583-4915-b605-6b1deb16712b`,
  `hasAccessToAllBuilds=true`, build 207 present and valid, tester count 1.
- App Store Connect browser UI readback: pending re-authentication; no browser
  visibility claim is made from the stale session.
- Physical iPad touch proof and TestFlight-client installation/readback/launch
  remain pending.

## Distribution gate

- Archive, export, upload, processing and Internal group API attachment are
  complete for build 207. Browser UI visibility, device installation/readback,
  and physical launch/touch proof remain separate pending gates.
