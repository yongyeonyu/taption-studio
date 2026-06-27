# NLE C76 Low-Resolution Cut Pre-Scan Checkpoint - 2026-06-27

## Scope

- Implement the queued cut-boundary item now tracked in `docs/planning_queue/ACTION_ITEMS.md`:
  sidecar 없는 일반 영상 import/open 직후 background low-resolution pre-scan으로
  `cut_detected` 후보를 만든다.
- Keep drag-time path decode/analysis count at `0`.
- Keep visible UI/UX unchanged.

## Change

- Added `VideoCutBoundaryBackgroundDetector`.
  - Samples low-resolution frames with `AVAssetImageGenerator`.
  - Uses luma histogram delta, luma delta, and edge delta.
  - Keeps optical-flow out of the iPad drag-time path.
- `ContentViewModel` now owns `cutBoundaryDetectionTask` and starts it after
  plain video metadata is applied.
- Project/sidecar metadata still uses exact/provisional project candidates and
  cancels any plain-video detector task.
- Background scan lifecycle logs now include:
  - `cut_boundary_background_scan_started`
  - `cut_boundary_background_scan_completed`
  - `cut_boundary_background_scan_stale`
  - `cut_boundary_background_scan_cancelled`
  - `cut_boundary_candidate_store_updated`
- Beta device `basic_features` now asserts background cut detection and records
  sample count, detected count, and `drag_time_analysis_count=0`.

## Connected iPad Proof

- `ios/Reports/BetaDeviceTest/20260627T074500Z-basic-cut-prescan-final/beta-device-test-basic-cut-prescan.jsonl`
- `ios/Reports/BetaDeviceTest/20260627T074500Z-basic-cut-prescan-final/beta-device-test-analysis.json`
- `ios/Reports/BetaDeviceTest/20260627T074500Z-basic-cut-prescan-final/device-terminate-status.txt`

Result:

- assertion count `9`
- assertion failures `0`
- background cut detection:
  - scan status `ok`
  - sample count `48`
  - candidate count `14`
  - `cut_detected_candidate_count=14`
  - `cut_exact_candidate_count=0`
  - `drag_time_analysis_count=0`
- visual snapshots `3`
- post-test termination `status=terminated`

## Validation

- `git diff --check`
  - passed
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-C76 -parallel-testing-enabled NO -only-testing:TaptionTests/VideoCutBoundaryBackgroundDetectorTests -only-testing:TaptionTests/SubtitleBoundarySnappingTests -quiet`
  - passed
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath build/DebugVerifyDerivedData-C76 build -quiet`
  - passed
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=basic_features RUN_ID=20260627T074500Z-basic-cut-prescan-final PROOF_LOG_FILENAME=beta-device-test-basic-cut-prescan.jsonl PLAYBACK_SECONDS=2 ios/Scripts/run_beta_device_test.sh`
  - passed

## Jammini Review Disposition

- Source:
  `docs/agent_communication/sentinel/handoffs/review_nle_cut_scan_support_20260627.md`
- Disposition: accept with edits.
- Adopted:
  - `applyVideoMetadata` / media metadata seam
  - ContentViewModel-owned detector task lifecycle
  - `AVAssetImageGenerator` low-resolution scan
  - completion / cancellation / stale-result log proof
- Deferred:
  - playback-aware dynamic scheduler
  - drag-session candidate snapshot lock
  - full ROI visual parity proof

## Proof Boundary

- C76 proves the background low-resolution `cut_detected` prototype and
  connected-iPad proof-log path.
- C76 does not complete final visual ROI parity for resize guides. That remains
  under the `real-device visual proof` queue.
