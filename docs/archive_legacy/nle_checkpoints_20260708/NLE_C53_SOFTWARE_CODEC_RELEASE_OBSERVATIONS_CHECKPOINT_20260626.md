# NLE C53 Software Codec Release Observations Checkpoint

## Scope

- Record local SwiftVLC/libVLC dependency observations for the AV1 -> HEVC
  compatibility path.
- Keep the software-codec release gate open until explicit owner/legal/App Store
  review and connected-device evidence exists.
- Preserve the `v01.00.15` UI/UX baseline. No runtime editor behavior changed.

## Changes

- Added `ios/Scripts/write_software_codec_release_observations.py`.
  - Writes `docs/validation_evidence/software_codec_release_observations.json`.
  - Records SwiftVLC pin, local SwiftPM artifact root/size, libvlc xcframework
    slices, SwiftVLC LICENSE hash, app Help notice presence, and source refs.
  - Emits `release_approval: not_granted`.
  - States that the output is not legal approval, not App Store review approval,
    and not connected-device thermal/performance proof.
- Added `ios/Scripts/test_write_software_codec_release_observations.py`.
- Updated `docs/validation_evidence/software_codec_release_gate.json`.
  - The new observations JSON is linked as evidence for existing open fields.
  - `release_ready_intent` remains `false`.
  - `license_notice`, `binary_size_review`, `app_store_review`, and
    `real_device_proof` remain `open`.
- Classified Plato's C53 subagent review as `수정채택`.

## Observed Local Evidence

- SwiftVLC pin: `0.10.0`,
  revision `9065ad6338ddd2d689bf6220b45e90ab4695b3a8`.
- Local SwiftVLC artifact root:
  `/Users/u_mo_c/Library/Developer/Xcode/DerivedData/taption-ehbhzljkoqrgujagtdvmiwwwbwhn/SourcePackages/artifacts/swiftvlc`.
- Observed artifact size: `1002.6MB`.
- Observed iOS libvlc slice:
  - slice: `ios-arm64`
  - size: `73.2MB`
  - sha256: `fbddfd2bb528903b8a8ef9062724b3624d56980d37ab109a9b729e31e083bac0`
- SwiftVLC license first line: `MIT License`.
- App Help notice mentions SwiftVLC/libVLC AV1 compatibility conversion.

## Validation

- Python compile passed:
  - `ios/Scripts/write_software_codec_release_observations.py`
  - `ios/Scripts/test_write_software_codec_release_observations.py`
  - `ios/Scripts/audit_software_codec_release_gate.py`
  - `ios/Reports/Logs/nle-c53-software-codec-observations-pycompile.log`
- Observation writer fixture test passed.
  - `ios/Reports/Logs/nle-c53-software-codec-observations-tests.log`
- Software-codec release gate tests passed.
  - `ios/Reports/Logs/nle-c53-software-codec-release-gate-tests.log`
- Observation writer generated:
  - `docs/validation_evidence/software_codec_release_observations.json`
  - `ios/Reports/Logs/nle-c53-software-codec-observations-write.log`
- Release gate audit remains `open`.
  - `ios/Reports/Logs/nle-c53-software-codec-release-gate-audit.json`
- `--require-release-ready` exits `5`, as expected:
  - `ios/Reports/Logs/nle-c53-software-codec-release-gate-expected-open.log`
- Current snapshot audit passed:
  - `ios/Reports/Logs/nle-c53-current-snapshot-audit.json`
- Completion audit remains `partial`:
  - `ios/Reports/Logs/nle-c53-goal-audit.json`
- Version validation passed:
  - `ios/Reports/Logs/nle-c53-validate-version.log`
- `git diff --check` passed:
  - `ios/Reports/Logs/nle-c53-git-diff-check.log`

## Proof Boundary

- This is local dependency observation proof only.
- This is not legal approval.
- This is not App Store review-risk approval.
- This is not release archive/export binary-size approval.
- This is not connected-iPad AV1 route, thermal/performance, cancellation/retry,
  or output artifact proof.
- The complete NLE goal remains `partial`.
