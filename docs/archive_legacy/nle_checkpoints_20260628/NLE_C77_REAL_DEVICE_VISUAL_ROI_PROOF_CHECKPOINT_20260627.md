# NLE C77 Real-Device Visual ROI Proof Checkpoint - 2026-06-27

## Scope

- Close the connected-iPad visual ROI proof gate for the current NLE migration
  head.
- Keep the `v01.00.15` visible editor contract unchanged.
- Include post-test app termination as part of the proof package.

## Evidence

- Evidence manifest:
  - `docs/validation_evidence/nle_real_device_visual_proof.json`
- Connected-iPad run:
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/beta-device-test-visual-roi.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/device-terminate-status.txt`
- Visual scenario analysis:
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/visual-analysis/segment_fill_border-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/visual-analysis/playhead_tail-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/visual-analysis/resize_dashed_preview-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/visual-analysis/move_guide-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/visual-analysis/arrow_diamond_handles-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/visual-analysis/keyboard_focus_edit_mode-analysis.json`

## Result

- `device_regression` completed on connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- Assertion failures: `0`.
- Workflow failures: `0`.
- Visual snapshots: `9`.
- Missing snapshot files: `[]`.
- App termination: `status=terminated`.
- `audit_nle_real_device_visual_proof.py --require-pass`: `proved`.

Required visual scenarios all passed:

- `segment_fill_border`
- `playhead_tail`
- `resize_dashed_preview`
- `move_guide`
- `arrow_diamond_handles`
- `keyboard_focus_edit_mode`

`move_guide` note: current code and `v01.00.15` both keep the yellow insertion
box hidden through `SubtitleTrackSnapGuideFramePolicy.segmentMoveGuideFrame`.
The proof therefore verifies parity with the baseline policy instead of
reintroducing that hidden box.

## Validation

- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=device_regression RUN_ID=20260627T084900Z-visual-roi-terminate PROOF_LOG_FILENAME=beta-device-test-visual-roi.jsonl PLAYBACK_SECONDS=6 PROOF_TIMEOUT_SECONDS=180 ios/Scripts/run_beta_device_test.sh`
- `python3 ios/Scripts/build_nle_real_device_visual_evidence.py --repo-root . --report-dir ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate --device-id 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- `python3 ios/Scripts/audit_nle_real_device_visual_proof.py --repo-root . --require-pass`

## Follow-Up Boundary

No snap jump or playback hitch was observed in this proof. The drag-session
candidate snapshot lock and playback-aware scan defer scheduler remain
conditional follow-ups for future visual/performance evidence, not changes
required by this checkpoint.
