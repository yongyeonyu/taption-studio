# NLE C80 AV1 Cancellation Cleanup Proof Checkpoint

Date: 2026-06-27

## Scope

- Add an internal beta-device `av1_cancel_cleanup` test plan.
- Prove connected-iPad AV1 compatibility conversion cancellation cleanup.
- Prevent stale beta proof logs from closing a later run.
- Keep software-codec release approvals open.

## Changes

- `ios/Taption/test/BetaDeviceTestRunner.swift`
  - Added `TEST_PLAN=av1_cancel_cleanup`.
  - The plan verifies AV1 source detection, prompt presentation, transcode start
    before cancel, state cleanup, output removal, temp cleanup, no output load,
    visual snapshot capture, and completion status.
  - AV1 beta plans now clean prior source-sibling `_HEVC` outputs in
    `Documents/test` before running.
- `ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift`
  - Cancel logs now include output filename, progress at cancel, and output
    removal fields.
  - Swift `CancellationError` after an explicit cancel no longer emits a false
    `status=error` completion event.
- `ios/Scripts/run_beta_device_test.sh`
  - Stages an empty proof log before launch so polling cannot accept a stale
    completed proof log from a previous run.

## Evidence

- evidence:
  - `docs/validation_evidence/software_codec_av1_cancellation_cleanup_proof.json`
- connected-iPad report:
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/beta-device-test-av1-cancel-cleanup.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/automation-latest.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/device-test-output/beta-device-test-av1_cancel_cleanup_settled.png`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/device-terminate-status.txt`

## Result

- beta analyzer: `failures=[]`.
- assertions: `7`, failures `0`.
- visual snapshots: `1`, failures `0`, missing files `0`.
- app automation current-session records: `36`, error records `0`.
- cancel point: progress `0.03`, output
  `transcoded_ECE1B345-C4EA-4636-8349-1FE05119DE5A.mp4`.
- state after cancel: prompt absent, transcode inactive, task absent, service
  absent, progress `0`.
- cleanup after cancel: output path absent, new temp file count `0`, no output
  loaded into editor.
- thermal: `nominal` at start and end.
- post-test app termination: `status=terminated`.

## Validation

- `git diff --check`
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=av1_cancel_cleanup MEDIA_PATH=/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4 RUN_ID=20260627T121000Z-av1-cancel-cleanup-real-device-postcommit PROOF_LOG_FILENAME=beta-device-test-av1-cancel-cleanup.jsonl DURATION_SECONDS=30 PLAYBACK_SECONDS=4 START_DELAY_SECONDS=1 PROOF_TIMEOUT_SECONDS=180 ios/Scripts/run_beta_device_test.sh`

## Still Open

- Mid-progress cancellation proof at a later progress point, if needed for the
  thermal/performance soak.
- Longer thermal/performance soak.
- Owner/legal license approval.
- Release-candidate binary-size approval.
- App Store review-risk approval.

## Jammini

- `docs/agent_communication/sentinel/handoffs/review_av1_cancellation_cleanup_proof_20260627.md`
- Dex disposition: partial adopt.
  - Adopted direct cancel hook proof, temp cleanup ownership checks, stable
    post-cancel wait, and false-error logging risk.
  - Deferred 20%+ progress cancellation and memory/thread stability auditing to
    the longer AV1 thermal/performance soak.
