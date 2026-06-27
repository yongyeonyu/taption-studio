# NLE C81 AV1 90s Real-Device Soak Proof Checkpoint

Date: 2026-06-27

## Scope

- Generate a longer 90-second AV1/Opus fixture from the existing 30-second AV1
  fixture.
- Prove the AV1 -> HEVC compatibility route on a connected iPad for a longer
  conversion window.
- Close the AV1 real-device route/cancel/thermal proof lane while keeping
  legal, binary-size, and App Store review approvals open.

## Evidence

- evidence:
  - `docs/evidence/software_codec_av1_90s_soak_proof.json`
- connected-iPad report:
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/beta-device-test-av1-route-90s-soak.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/automation-latest.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/device-test-output/beta-device-test-av1-hevc-output.mp4`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/device-terminate-status.txt`

## Result

- input: AV1 `av01` MP4, Opus audio, `160x90`, `15fps`, `90.006500s`,
  `1350` frames.
- output: HEVC `hvc1` MP4, `160x90`, `15fps`, `90.000000s`, `1350` frames.
- route: software AV1 decode -> Apple VideoToolbox HEVC encode.
- completed strategy: `vlc_frame_stream`.
- VLC progress records: `7`, latest `1260 / 1350` frames.
- beta analyzer: `failures=[]`.
- assertions: `6`, failures `0`.
- visual snapshots: `1`, failures `0`, missing files `0`.
- transcode elapsed: `92.98227266670438s`.
- current-session app automation error records: `0`.
- thermal: `nominal` at start and end.
- post-test app termination: `status=terminated`.

## Validation

- `git diff --check`
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=av1_route MEDIA_PATH=/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Generated/nle-c81-soak-av1-90s.mp4 RUN_ID=20260627T122500Z-av1-route-90s-soak-real-device PROOF_LOG_FILENAME=beta-device-test-av1-route-90s-soak.jsonl DURATION_SECONDS=90 PLAYBACK_SECONDS=4 START_DELAY_SECONDS=1 PROOF_TIMEOUT_SECONDS=900 ios/Scripts/run_beta_device_test.sh`
- `ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,codec_tag_string,width,height,r_frame_rate,nb_frames -show_entries format=duration,size -of json ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/device-test-output/beta-device-test-av1-hevc-output.mp4`

## Still Open

- Owner/legal license approval.
- Release-candidate binary-size approval.
- App Store review-risk approval.
- Future codec route-table extensibility hardening.
