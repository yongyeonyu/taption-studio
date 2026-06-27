# NLE C63 Device Launch Precondition Gate Checkpoint - 2026-06-26

## Scope

- Record the real iPad device-precondition state for the Complete NLE
  Transition after C62.
- Distinguish physical build/install/launch readiness from real playback,
  visual, keyboard, CPU, 120Hz, or AV1 proof.
- Do not change runtime UI/UX, playback behavior, timeline rendering, or codec
  behavior in this checkpoint.

## Device Result

Connected devices were available:

- iPad Pro `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- iPhone 14 Pro `C44AF739-127D-572D-AD83-417C7E879045`

The iPad Debug build and install succeeded at current `HEAD`, but launch was
blocked by the physical device lock state:

- post-commit build log: `ios/Reports/Logs/nle-c63-postcommit-ipad-device-build.log`
- post-commit build sidecar: `ios/Reports/Logs/nle-c63-postcommit-ipad-device-build.log.json`
- install log: `ios/Reports/Logs/device-install.log`
- launch log: `ios/Reports/Logs/device-launch.log`
- post-commit precondition audit: `ios/Reports/Logs/nle-c63-postcommit-ipad-device-launch-precondition-final.json`

Current precondition status:

- `install_succeeded=true`
- `launch_status=locked`
- `status=partial`

This is useful proof of device availability and install readiness, but it is
not behavior proof. The owner must unlock the iPad before runtime playback,
visual, keyboard/focus, 120Hz, CPU, frame-drop, or AV1 route evidence can be
collected.

## Implementation

- Added `ios/Scripts/audit_nle_device_launch_precondition.py`.
- Added `ios/Scripts/test_audit_nle_device_launch_precondition.py`.
- The auditor now prefers exact `device-build.log.json`, `device-install.log`,
  and `device-launch.log` files and excludes test/precondition/run transcript
  logs from fallback discovery.
- Updated `ios/Scripts/audit_nle_goal_completion.py`:
  - emits top-level `device_launch_precondition`;
  - adds the precondition state to real-device missing evidence;
  - prevents real-device visual proof, static/dynamic layer proof, and
    v01.00.15 UI/UX parity proof from closing while launch is not proved;
  - marks the precondition auditor/tests as proof-relevant scripts.
- Updated `ios/Scripts/run_nle_goal_protocol_preflight.sh` so the precondition
  auditor tests run in the goal preflight.
- Classified Cicero's C63 review as `수정채택` in
  `docs/validation_evidence/nle_agent_output_classification.json`.

## Validation

- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
  - build passed
  - install passed
  - launch blocked because the iPad was locked
- `python3 -m py_compile ios/Scripts/audit_nle_device_launch_precondition.py ios/Scripts/test_audit_nle_device_launch_precondition.py ios/Scripts/audit_nle_goal_completion.py ios/Scripts/test_audit_nle_goal_completion.py`
- `python3 ios/Scripts/test_audit_nle_device_launch_precondition.py`
  - 5 tests passed
- `python3 ios/Scripts/test_audit_nle_goal_completion.py`
  - 23 tests passed
- `python3 ios/Scripts/audit_nle_device_launch_precondition.py --repo-root . --output ios/Reports/Logs/nle-c63-postcommit-ipad-device-launch-precondition-final.json`
  - selected `ios/Reports/Logs/device-launch.log`
  - recorded `status=partial`, `launch_status=locked`, with build git SHA
    stored in the audit JSON
- `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root .`
  - remains `partial`
  - `static-dynamic-layer-split`, `real-device-visual-proof`, and
    `v010015-ui-ux-unchanged` include the locked launch precondition in their
    missing evidence

## Proof Boundary

This checkpoint does not prove:

- playback samples or display/observer cadence on real iPad;
- 120Hz visual smoothness;
- CPU p95 or frame-drop improvement;
- segment fill/border sharpness;
- playhead tail stability;
- resize dash or move-guide parity;
- arrow/diamond handle parity;
- keyboard/focus behavior;
- AV1 real-device route, thermal, cancellation, or retry behavior;
- software-codec release readiness.
