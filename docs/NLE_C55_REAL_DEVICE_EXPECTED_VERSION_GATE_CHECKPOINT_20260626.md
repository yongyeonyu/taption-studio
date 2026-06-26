# NLE C55 Real-Device Expected Version Gate Checkpoint

## Scope

- Strengthen the final real-device proof gate so stale TestFlight/device logs
  cannot satisfy the NLE target run.
- Auto-pin final real-device analyzer expectations to the current project
  version/build when the caller does not pass explicit expectations.
- Keep connected-device behavior proof open while no current iPad/iCloud log is
  available.

## Changes

- Updated `ios/Scripts/run_nle_real_device_proof_gate.py`.
  - `--final-gate` now defaults `--expected-version` and `--expected-build` to
    current project settings from `ios/taption.xcodeproj/project.pbxproj`.
  - The manifest records:
    - `current_project_version`
    - `expected_version`
    - `expected_build`
    - `expected_version_source`
    - `expected_value_sources`
    - `analyzer_args`
    - `default_final_gate_args`
  - `--no-current-project-version-default` can opt out for fixture/debug use.
- Updated `ios/Scripts/audit_nle_goal_completion.py`.
  - Real-device missing evidence now reports when the selected manifest lacks
    `final_gate=true`.
  - Real-device missing evidence now reports when the selected manifest lacks
    `expected_version` or `expected_build`.
- Updated focused tests for both scripts.

## Current Observation

- Current project settings are `01.00.15 (50)`.
- The C55 real-device manifest is current to commit
  `545c99d503a4c727fc2b699f3801aa0afc81d8f9`.
- The C55 real-device manifest records:
  - `final_gate=true`
  - `expected_version=01.00.15`
  - `expected_build=50`
  - `expected_version_source=current_project`
  - `expected_value_sources.version=current_project`
  - `expected_value_sources.build=current_project`
- Status remains `unavailable` because no current connected-device/iCloud log
  exists.
- Popper reviewed the C55 gate and was classified as `수정채택`; the minor
  provenance caveat was addressed by adding field-level `expected_value_sources`.

## Validation

- Python compile passed:
  - `ios/Reports/Logs/nle-c55-real-device-expected-version-pycompile.log`
- Real-device proof gate runner tests passed:
  - `ios/Reports/Logs/nle-c55-real-device-proof-gate-tests.log`
- NLE completion audit tests passed:
  - `ios/Reports/Logs/nle-c55-goal-completion-audit-tests.log`
- C55 real-device proof refresh ran:
  - `ios/Reports/Logs/nle-c55-real-device-proof-refresh-run.log`
  - `ios/Reports/Logs/nle-c55-real-device-proof-refresh-manifest.json`
- Completion audit remains `partial`:
  - `ios/Reports/Logs/nle-c55-goal-audit.json`
- `--require-complete` exits `5`, as expected:
  - `ios/Reports/Logs/nle-c55-goal-audit-expected-partial.log`
- Current snapshot audit passed:
  - `ios/Reports/Logs/nle-c55-current-snapshot-audit.json`
- Version validation passed:
  - `ios/Reports/Logs/nle-c55-validate-version.log`
- `git diff --check` passed:
  - `ios/Reports/Logs/nle-c55-git-diff-check.log`

## Proof Boundary

- This proves the final real-device proof gate is stricter.
- This does not prove iPad 120Hz cadence.
- This does not prove iPad CPU/frame-drop improvement.
- This does not prove blur/jitter or keyboard/focus behavior.
- This does not close software-codec release readiness.
- The complete NLE goal remains `partial`.
