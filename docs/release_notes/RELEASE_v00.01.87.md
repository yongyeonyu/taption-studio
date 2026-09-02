# Taption 00.01.87 (189)

- Release app version: `00.01.87`
- Document version: `00.01.87-ios`
- App build number: `189`
- Engine source contract: `TaptionCoreEngine 01.24.00`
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

- Routes AV1 video in WebM and MKV through the bundled libwebm and dav1d
  compatibility path, preserving the original while publishing an H.265 edit
  derivative. Native-playable AV1 in MP4, MOV and M4V keeps its direct path.
- Keys compatibility derivatives by source content, codec, container and
  conversion policy under cache schema v4 so incompatible routes cannot reuse
  one another.
- Propagates cancellation through WebM decode, mux, cache publication and app
  task ownership, with partial-output cleanup and stale-completion suppression.
- Restricts VP8/VP9 software conversion to WebM/MKV, admits MKV in the file
  picker, and extends the device codec harness to AV1 and silent media.

## Evidence status

- The final focused Simulator result passes `58 / 58` with zero failures and
  zero skips. It covers cache identity/atomicity, active cancellation,
  capability routing, file-picker admission and real AV1/VP8/VP9 codec paths.
- Multidirectional read-only review passes with no remaining confirmed
  P0/P1/P2 issue after cancellation, cache, routing and device-harness repairs.
- Documentation validation passes for all 58 repository Markdown files, 18
  local links, 9 repository skills and 3 agent wrappers.
- Candidate app source commit `7af765111aa2f74e9ea83f240a7aa73424f56d95`
  is pushed to `upstream/main`. The signed Release embeds that exact SHA and
  `main@7af765111aa2` provenance; strict deep code-sign verification passes.
- The Release executable SHA-256 is
  `595889c9e1b7000354c4bd647009c1e9c0dec499709bcef876af5166d0fd591a`.
  It is signed by Apple Development team `4FWG8XXYM7`, CDHash
  `7a5290c8f653e754f42cd3087771c23108ada184`.
- The same Release installs on the connected 12.9-inch iPad Pro, reads back as
  `com.taption.studio` `00.01.87 (189)`, `builtByDeveloper=true`, and launches
  separately with PID `12145`.
- `devicectl` installed-app metadata does not independently expose the embedded
  source SHA or executable hash; no device-side SHA readback is claimed.
- Actual AV1 owner-finger import, conversion, playback, save/reopen, frame and
  audio parity, thermal behavior and sustained performance remain separate
  physical-device gates.
- AV1 export remains unavailable; this candidate does not add an AV1 encoder,
  AV1 output menu or WebM AV1 muxer.
- TestFlight upload, processing and Internal-group visibility are not requested
  and remain unproved for this candidate.
