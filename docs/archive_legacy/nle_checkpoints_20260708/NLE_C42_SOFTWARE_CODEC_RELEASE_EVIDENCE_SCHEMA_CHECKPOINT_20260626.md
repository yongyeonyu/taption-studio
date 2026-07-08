# NLE C42 Software Codec Release Evidence Schema Checkpoint

Date: 2026-06-26

## Purpose

Replace software-codec release approval prose markers with a structured
evidence file so unrelated documentation text cannot accidentally satisfy the
release-ready gate.

Singer reviewed the C42 candidate as a read-only explorer and was classified as
`수정채택`: keep this checkpoint as proof-hardening only, not release
approval.

## Changes

- Added `docs/validation_evidence/software_codec_release_gate.json`.
  - `schema_version`: `1`
  - `release_ready_intent`: `false`
  - `license_notice`, `binary_size_review`, `app_store_review`,
    `real_device_proof`: all remain `open`.
- Updated `ios/Scripts/audit_software_codec_release_gate.py`.
  - Approval is no longer read from prose/string markers in active docs.
  - The audit validates the structured evidence schema version.
  - Release-ready requires `release_ready_intent=true`.
  - Approved/pass gates require nonempty evidence refs that resolve to local
    paths or external URLs.
  - Current repo status remains `open`.
- Updated `ios/Scripts/test_audit_software_codec_release_gate.py`.
  - Stale approval marker strings do not pass.
  - Invalid JSON does not pass.
  - Approved statuses without existing refs do not pass.
  - A fixture with intent plus real refs can close schema gates.

## Validation

- Python compile:
  `python3 -m py_compile ios/Scripts/audit_software_codec_release_gate.py ios/Scripts/test_audit_software_codec_release_gate.py`
  - log: `ios/Reports/Logs/nle-c42-software-codec-schema-pycompile.log`
- Focused tests:
  `python3 ios/Scripts/test_audit_software_codec_release_gate.py`
  - log: `ios/Reports/Logs/nle-c42-software-codec-schema-tests.log`
  - result: 7 tests passed.
- Live audit:
  `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root .`
  - log: `ios/Reports/Logs/nle-c42-software-codec-schema-live-audit.json`
  - result: `status=open`.
- Negative release-ready audit:
  `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready`
  - log:
    `ios/Reports/Logs/nle-c42-software-codec-schema-require-release-ready.json`
  exits `5`, expected.
- Current snapshot audit:
  - log: `ios/Reports/Logs/nle-c42-current-snapshot-audit.json`
  - result: passed.
- Goal preflight:
  - log:
    `ios/Reports/Logs/nle-c42-software-codec-evidence-schema-preflight-generic-ios-build.log`
  - result: passed.

## Proof Boundary

C42 is release-gate integrity proof only. It does not approve SwiftVLC/libVLC
for release, does not provide legal/App Store approval, does not prove archive
size, and does not prove connected-iPad AV1 route, thermal/performance,
cancellation/retry, or output artifact behavior.

`--require-release-ready` is still expected to fail.

## Verdict

Software-codec release readiness is still open, but the machine gate now
requires structured evidence instead of brittle documentation marker strings.
