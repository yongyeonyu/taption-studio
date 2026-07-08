# NLE C54 Release Gate Bridge And Binary Size Observation Checkpoint

## Scope

- Strengthen the NLE completion audit's software-codec release gate by embedding
  the canonical `audit_software_codec_release_gate.py` output.
- Record local archive/export binary-size observations for the latest available
  Taption TestFlight artifact.
- Keep every owner/legal/App Store/release-size/real-device approval gate open.
- Preserve the `v01.00.15` UI/UX baseline. No runtime editor behavior changed.

## Changes

- Added `ios/Scripts/write_release_binary_size_observations.py`.
  - Writes `docs/validation_evidence/release_binary_size_observations.json`.
  - Records IPA, archive, app bundle, executable, zip contents, distribution
    summary, and embedded framework size facts.
  - Emits `release_approval: not_granted` and
    `binary_size_approval: not_granted`.
  - Records whether the selected artifact version/build matches the current
    project settings.
- Added `ios/Scripts/test_write_release_binary_size_observations.py`.
- Updated `ios/Scripts/audit_nle_goal_completion.py`.
  - Completion audit now includes the canonical software-codec release audit
    fields: `release_ready`, `status`, `missing_gates`, per-gate booleans, and
    facts.
  - The NLE completion criterion still remains `unproved` until the canonical
    release audit reports `release_ready == true`.
- Updated `docs/validation_evidence/software_codec_release_gate.json`.
  - `binary_size_review.evidence_refs` now includes
    `docs/validation_evidence/release_binary_size_observations.json`.
  - `binary_size_review.status` remains `open`.
- Classified Curie's C54 recommendation as `수정채택`.

## Observed Local Binary Size Evidence

- Selected export: `01.00.17-73`.
- Current project settings: `01.00.15 (50)`.
- Selected artifact matches current project version: `false`.
- IPA:
  - path: `ios/Reports/TestFlightExport/01.00.17-73/Taption.ipa`
  - size: `25.3MB`
  - sha256: `4454f34309598f91a7777a217507531ca4ad69291ac7511db54204962579f971`
- Archive:
  - path: `ios/Reports/Archives/Taption-01.00.17-73.xcarchive`
  - size: `85.5MB`
- App bundle:
  - size: `43.3MB`
- Executable:
  - size: `42.4MB`
  - sha256: `cc8ce924b670174e032e3d1b6de6b975ded186e5d8bbde52a9cbc5455f26ad0f`
- Embedded binaries from distribution summary:
  - `GoogleMobileAds.framework` `13.4.0`
  - `UserMessagingPlatform.framework` `3.1.0`

## Validation

- Python compile passed:
  - `ios/Reports/Logs/nle-c54-release-gate-bridge-pycompile.log`
- Release binary-size observation fixture test passed:
  - `ios/Reports/Logs/nle-c54-release-binary-size-observations-tests.log`
- NLE completion audit tests passed:
  - `ios/Reports/Logs/nle-c54-goal-completion-audit-tests.log`
- Software-codec release gate tests passed:
  - `ios/Reports/Logs/nle-c54-software-codec-release-gate-tests.log`
- Binary-size observation writer generated:
  - `docs/validation_evidence/release_binary_size_observations.json`
  - `ios/Reports/Logs/nle-c54-release-binary-size-observations-write.log`
- Software-codec release audit remains `open`:
  - `ios/Reports/Logs/nle-c54-software-codec-release-gate-audit.json`
- `--require-release-ready` exits `5`, as expected:
  - `ios/Reports/Logs/nle-c54-software-codec-release-gate-expected-open.log`
- Completion audit remains `partial`:
  - `ios/Reports/Logs/nle-c54-goal-audit.json`
- `--require-complete` exits `5`, as expected:
  - `ios/Reports/Logs/nle-c54-goal-audit-expected-partial.log`
- Current snapshot audit passed:
  - `ios/Reports/Logs/nle-c54-current-snapshot-audit.json`
- Version validation passed:
  - `ios/Reports/Logs/nle-c54-validate-version.log`
- `git diff --check` passed:
  - `ios/Reports/Logs/nle-c54-git-diff-check.log`

## Proof Boundary

- This is local archive/export size observation proof only.
- The selected export is not the current project version/build.
- This is not owner binary-size approval.
- This is not legal approval.
- This is not App Store review-risk approval.
- This is not connected-device AV1 route, thermal/performance, cancellation/retry,
  or output artifact proof.
- The complete NLE goal remains `partial`.
