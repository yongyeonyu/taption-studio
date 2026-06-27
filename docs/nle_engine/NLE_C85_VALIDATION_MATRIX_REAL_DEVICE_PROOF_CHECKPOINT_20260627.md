# NLE C85 Validation Matrix Real-Device Proof Checkpoint

Date: 2026-06-27

## Scope

- Run the new NLE validation matrix on a connected iPad.
- Cover basic editor features, subtitle edit workflow, speech recognition
  fixture, NLE playback performance/tracing, AV1 route, and AV1 cancel cleanup
  in one host-level matrix execution.
- Keep release/legal/App Store approvals open.

## Evidence

- evidence:
  - `docs/validation_evidence/nle_validation_matrix_real_device_proof.json`
- matrix manifest:
  - `ios/Reports/NLEValidationMatrix/20260627T181500Z-nle-validation-matrix-real-device/manifest.json`
- connected-iPad reports:
  - `ios/Reports/BetaDeviceTest/20260627T181500Z-nle-validation-matrix-real-device-basic_features/beta-device-test-basic_features.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T181500Z-nle-validation-matrix-real-device-editor_workflow/beta-device-test-editor_workflow.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T181500Z-nle-validation-matrix-real-device-speech_recognition/beta-device-test-speech_recognition.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T181500Z-nle-validation-matrix-real-device-nle_playback/beta-device-test-nle_playback.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T181500Z-nle-validation-matrix-real-device-nle_playback/nle-device-timeline-analysis.txt`
  - `ios/Reports/BetaDeviceTest/20260627T181500Z-nle-validation-matrix-real-device-av1_route/beta-device-test-av1_route.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T181500Z-nle-validation-matrix-real-device-av1_route/device-test-output/beta-device-test-av1-hevc-output.mp4`
  - `ios/Reports/BetaDeviceTest/20260627T181500Z-nle-validation-matrix-real-device-av1_cancel_cleanup/beta-device-test-av1_cancel_cleanup.jsonl`

## Result

- matrix status: `passed`
- required failures: `0`
- connected-iPad device plans passed: `6 / 6`
- post-test app termination: `terminated` for all `6` device plans.
- basic features:
  - assertions `9`, failures `0`
  - visual snapshots `3`, failures `0`, missing `0`
  - subtitles `24`, anomalies `0`
- editor workflow:
  - assertions `2`, failures `0`
  - visual snapshots `3`, failures `0`, missing `0`
  - boundary resize and segment move passed
- speech recognition fixture:
  - subtitles `3`, anomalies `0`
  - visual snapshots `1`, failures `0`, missing `0`
- NLE playback analyzer:
  - `failures=[]`
  - display/source/observer max FPS: `120.0 / 30.0 / 30.0`
  - display/observer decoupled: `true`
  - playback samples `8`
  - render packet samples `17`
  - CPU p95 `44.5`
  - frame drops `0`
  - cache rebuild events `1`
  - playback cache rebuild events `0`
  - SwiftUI publish events `0`
- AV1 route:
  - assertions `6`, failures `0`
  - AV1 `av01` input converted to HEVC `hvc1`
  - output duration `30.000000s`, frames `450`
  - transcode elapsed `32.983883875014726s`
- AV1 cancel cleanup:
  - assertions `7`, failures `0`
  - status `ok`

## Validation

- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_DEVICE_VALIDATION=1 RUN_AV1_DEVICE_VALIDATION=1 MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 AV1_MEDIA_PATH=/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4 MATRIX_RUN_ID=20260627T181500Z-nle-validation-matrix-real-device REPORT_ROOT=ios/Reports/NLEValidationMatrix/20260627T181500Z-nle-validation-matrix-real-device ios/Scripts/run_nle_validation_matrix.sh`
- `ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,codec_tag_string,width,height,r_frame_rate,nb_frames -show_entries format=duration,size -of json ios/Reports/BetaDeviceTest/20260627T181500Z-nle-validation-matrix-real-device-av1_route/device-test-output/beta-device-test-av1-hevc-output.mp4`

## Still Open

- Legal/license approval.
- Release-candidate binary-size approval.
- App Store review-risk approval.
- Owner release-ready intent.
