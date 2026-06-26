# NLE C64 Current-Head Real-Device Proof Refresh Checkpoint - 2026-06-26

## Scope

- Refresh the final real-device proof gate after C63 so completion audit no
  longer reports stale real-device proof metadata.
- Refresh the connected-iPad build/install/launch precondition after the C64
  commit.
- Keep the proof boundary explicit: this checkpoint does not provide playback,
  visual, keyboard/focus, CPU, 120Hz, frame-drop, cache, SwiftUI publish, or
  AV1 runtime proof.
- Do not change runtime UI/UX, timeline behavior, playback behavior, export, or
  codec behavior in this checkpoint.

## Result

`ios/Scripts/run_nle_real_device_proof_gate.py` was run against current `HEAD`
with `--final-gate`:

- manifest: `ios/Reports/Logs/nle-c64-real-device-proof-refresh-manifest.json`
- run log: `ios/Reports/Logs/nle-c64-real-device-proof-refresh-run.log`
- device list log: `ios/Reports/Logs/nle-c64-real-device-proof-refresh-devices.log`

The manifest is current and final:

- `git_sha` matches current `HEAD`
- `expected_version=01.00.15`
- `expected_build=50`
- `final_gate=true`
- `status=unavailable`

This removes stale-real-device-manifest noise from the completion audit, but it
does not close any real-device runtime criteria. After the C64 commit, the iPad
build/install/launch precondition was refreshed and now reports
`status=proved`, `launch_status=launched`. No iCloud `TaptionLogs` file was
found, so runtime playback/visual/performance evidence is still missing.

Huygens reviewed the C64 checkpoint and was classified as `채택`: the checkpoint
materially advances the goal only by restoring current real-device proof-gate
freshness, while keeping runtime behavior/performance proof open.

## Validation

- `python3 ios/Scripts/run_nle_real_device_proof_gate.py --repo-root . --run-id nle-c64-real-device-proof-refresh --final-gate`
  - wrote a current-head final manifest
  - returned `status=unavailable`
- `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root .`
  - remains `partial`
  - `real_device_manifest.git_sha_matches_head=true`
  - `real_device_manifest.final_gate=true`
  - `real_device_manifest.expected_version=01.00.15`
  - `real_device_manifest.expected_build=50`
  - `device_launch_precondition.status=proved`
  - `device_launch_precondition.launch_status=launched`
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
  - build passed
  - install passed
  - launch passed
  - logs:
    - `ios/Reports/Logs/nle-c64-postcommit-ipad-device-build.log`
    - `ios/Reports/Logs/nle-c64-postcommit-ipad-device-build.log.json`
    - `ios/Reports/Logs/device-install.log`
    - `ios/Reports/Logs/device-launch.log`
- `python3 ios/Scripts/audit_nle_device_launch_precondition.py --repo-root . --output ios/Reports/Logs/nle-c64-postcommit-ipad-device-launch-precondition-final.json`
  - recorded `status=proved`, `launch_status=launched`
- iCloud log search:
  - no `TaptionLogs/TaptionLogs-*.txt` file was found under
    `$HOME/Library/Mobile Documents`
- Huygens read-only review:
  - accepted C64 as a narrow proof-gate freshness improvement
  - confirmed no audit-code change is needed
  - confirmed runtime criteria must remain open
- `python3 ios/Scripts/test_run_nle_real_device_proof_gate.py`
  - 7 tests passed
  - log: `ios/Reports/Logs/nle-c64-real-device-proof-gate-tests.log`
- `python3 ios/Scripts/test_audit_nle_goal_completion.py`
  - 23 tests passed
  - log: `ios/Reports/Logs/nle-c64-goal-completion-audit-tests.log`

## Proof Boundary

`status=unavailable` is absence/currentness proof only. It is not behavior proof
and must not be used to close:

- `ipad-visual-cadence`
- `real-device-display-observer-decoupling`
- `real-device-cpu-frame-drop-improvement`
- `real-device-visual-proof`
- `static-dynamic-layer-split`
- `v010015-ui-ux-unchanged`
- AV1 real-device route proof
- software-codec release readiness
