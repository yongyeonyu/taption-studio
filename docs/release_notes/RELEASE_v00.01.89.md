# Taption 00.01.89 (191)

- Release app version: `00.01.89`
- Document version: `00.01.89-ios`
- App build number: `191`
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
- Extends the UI-free WebRTC APM audio-enhancement slice to admitted interleaved
  1...8-channel PCM, preserves channel order and frame duration, and validates
  stereo ALAC derivative readback without activating project audio routing.
- Allows STT2 validation and progressive proof to use the selected catalog model,
  including system-managed models, while retaining the existing Turbo default
  and recording the selected model in proof fields.

## Evidence status

- The focused audio engine/store Simulator result passes `11 / 11` with zero
  failures and zero skips. It covers mono/stereo channel and frame preservation,
  ALAC readback, original immutability, atomic replacement, cancellation and
  stale generation.
- The focused STT2 model-validation Simulator result passes `97 / 97` with zero
  failures and zero skips. Static model-catalog, proof-analysis and changed-path
  audits also pass.
- Documentation and version validation pass before the candidate archive.
- Candidate source commit `b0567261d1ccd6afc4d41a2009fdf12dcf5577b3` is pushed
  to `upstream/main`, and the clean Release archive embeds that exact revision
  without a dirty suffix. The Release executable SHA-256 is
  `b1c4db19dcef53d8320d268ca0c0ff41a2d8b07e5b4f7e53baee41ec7a7ed507`.
  Strict deep code-sign verification passes with Team ID `4FWG8XXYM7` and
  CDHash `274fa4ef94de1eb755fd3abe8d89872257f9da68`.
- That archive installs on the connected 12.9-inch iPad Pro, reads back as
  `com.taption.studio` `00.01.89 (191)` with `builtByDeveloper=true`, and
  launches with PID `12197`. `devicectl` installed-app metadata does not
  independently expose the embedded source SHA or executable hash; no
  device-side SHA readback is claimed.
- TestFlight upload, processing and Internal-group visibility are not requested
  and remain unproved.
- Physical owner-finger audio quality, channel-layout metadata, project reopen,
  player/waveform/VAD/STT/export routing, UI, A/B listening, quality benchmarks,
  thermal/resource behavior and iPhone availability remain separate gates.
