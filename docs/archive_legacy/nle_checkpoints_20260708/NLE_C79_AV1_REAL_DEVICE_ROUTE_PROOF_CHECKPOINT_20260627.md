# NLE C79 AV1 Real-Device Route Proof Checkpoint

Date: 2026-06-27

## Scope

- Add an internal beta-device `av1_route` test plan.
- Prove the current release AV1 path on a connected iPad:
  AV1 detection -> H.265 compatibility conversion -> HEVC artifact -> native
  editor/player load.
- Keep software-codec release approvals open.

## Changes

- `ios/Taption/test/BetaDeviceTestRunner.swift`
  - Added `TEST_PLAN=av1_route`.
  - The plan verifies source AV1 detection, AV1 prompt presentation,
    conversion completion, HEVC output codec, editor/player load, output
    artifact copy, visual snapshot capture, and post-test termination.
  - The plan logs route fields with `automation_session_id`.

## Evidence

- evidence:
  - `docs/validation_evidence/software_codec_av1_real_device_route_proof.json`
- connected-iPad report:
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/beta-device-test-av1-route.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/automation-latest.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/device-test-output/beta-device-test-av1-hevc-output.mp4`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/device-terminate-status.txt`

## Result

- input: AV1 MP4, `160x90`, `15fps`, `30.000000s`, `450` frames.
- output: HEVC `hvc1` MP4, `160x90`, `15fps`, `30.000000s`, `450`
  frames.
- route: software AV1 decode -> Apple VideoToolbox HEVC encode.
- completed strategy: `vlc_frame_stream`.
- observed fallback retries:
  - `avfoundation_direct`
  - `avfoundation_composition`
  - `asset_reader_writer`
  - `image_generator`
- beta analyzer: `failures=[]`.
- assertions: `6`, failures `0`.
- visual snapshots: `1`, failures `0`.
- transcode elapsed: `32.9839910416631s`.
- thermal: `nominal` at start and end.
- post-test app termination: `status=terminated`.

## Validation

- `git diff --check`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath build/DebugVerifyDerivedData-AV1Route build -quiet`
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=av1_route MEDIA_PATH=/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4 RUN_ID=20260627T102500Z-av1-route-real-device-postcommit PROOF_LOG_FILENAME=beta-device-test-av1-route.jsonl DURATION_SECONDS=30 PLAYBACK_SECONDS=4 START_DELAY_SECONDS=1 PROOF_TIMEOUT_SECONDS=420 ios/Scripts/run_beta_device_test.sh`
- `ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,codec_tag_string,width,height,r_frame_rate,nb_frames -show_entries format=duration,size -of json ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/device-test-output/beta-device-test-av1-hevc-output.mp4`

## Still Open

- Cancellation cleanup proof for AV1 conversion.
- Longer thermal/performance soak.
- Owner/legal license approval.
- Release-candidate binary-size approval.
- App Store review-risk approval.

## Jammini

- `docs/agent_communication/sentinel/handoffs/review_av1_software_codec_release_gate_20260627.md`
- Dex disposition: partial adopt.
  - Adopted the need for connected-device route proof and explicit remaining
    gates.
  - Deferred route-table optimization, thermal throttling, cancellation cleanup,
    and release-build VLC isolation to follow-up AV1 lane items.
