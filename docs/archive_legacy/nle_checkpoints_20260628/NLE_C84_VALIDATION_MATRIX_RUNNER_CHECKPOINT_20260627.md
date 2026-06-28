# NLE C84 Validation Matrix Runner Checkpoint

Date: 2026-06-27

## Scope

- Make the NLE structure, basic editor features, UI proof, performance
  benchmark, log/tracing, Whisper STT, and AV1 route coverage machine-readable
  from one audit.
- Add a host-level validation matrix runner that can execute the covered
  non-device and beta-device plans in sequence.
- Keep App Store/legal/release approvals outside the automated runner.

## Implementation

- Added `ios/Scripts/audit_nle_validation_matrix.py`.
  - Audits eight validation coverage items:
    - NLE owner architecture seams
    - basic beta-device feature assertions and visual snapshots
    - subtitle edit workflow coverage
    - UI visual validation coverage
    - performance benchmark and trace coverage
    - Whisper STT validation coverage
    - AV1 codec route validation coverage
    - full NLE validation runner coverage
  - `--require-covered` exits non-zero when a required validation surface is
    missing.
- Added `ios/Scripts/run_nle_validation_matrix.sh`.
  - Always runs the coverage audit.
  - Can run the full non-device rehearsal with `RUN_NON_DEVICE_REHEARSAL=1`.
  - Can run connected-device feature/UI/performance/Whisper plans with
    `RUN_DEVICE_VALIDATION=1`.
  - Can run AV1 route/cancel connected-device plans with
    `RUN_AV1_DEVICE_VALIDATION=1 AV1_MEDIA_PATH=<av1-fixture>`.
  - Writes a manifest under `ios/Reports/NLEValidationMatrix/<run-id>/`.
- Added focused tests for both scripts.

## Jammini Disposition

- Handoff:
  `docs/agent_communication/sentinel/handoffs/review_nle_validation_coverage_gap_20260627.md`
- Dex disposition: 수정채택.
- Adopted:
  - explicit whole-validation matrix;
  - stale visual-proof/false-confidence warning in the matrix boundary;
  - performance/log/tracing coverage as first-class validation items;
  - App Store approval remains manual/read-only.
- Modified:
  - implemented the first integration as a host-level matrix runner instead of
    one in-app beta plan, because general editing media and AV1 fixture media
    have different setup requirements.
- Deferred:
  - automatic App Store review approval;
  - dense optical-flow or OpenCV drag-time validation on device.

## Result

- Current coverage audit status: `covered`.
- Coverage items: `8`.
- Missing coverage items: `0`.
- Dry-run matrix manifest:
  `ios/Reports/Logs/nle-validation-matrix-manual-dry-run/manifest.json`
- Dry-run command count: `8`.
- Dry-run required failures: `0`.

## Validation

- `python3 ios/Scripts/test_audit_nle_validation_matrix.py`
- `python3 ios/Scripts/test_run_nle_validation_matrix.py`
- `python3 ios/Scripts/audit_nle_validation_matrix.py --repo-root . --require-covered`
- `DRY_RUN=1 MATRIX_RUN_ID=nle-validation-matrix-manual-dry-run REPORT_ROOT=ios/Reports/Logs/nle-validation-matrix-manual-dry-run ios/Scripts/run_nle_validation_matrix.sh`

## Still Open

- Running the full connected-device matrix requires an unlocked connected iPad
  and both general-video and AV1 fixture paths:
  `DEVICE_ID=<connected-ipad> RUN_DEVICE_VALIDATION=1 RUN_AV1_DEVICE_VALIDATION=1 MEDIA_PATH=<general-video> AV1_MEDIA_PATH=<av1-fixture> ios/Scripts/run_nle_validation_matrix.sh`
- Legal/license, binary-size, App Store review-risk, and release-ready intent
  gates remain explicit owner approvals.
