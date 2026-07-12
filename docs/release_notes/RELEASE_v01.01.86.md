# RELEASE v01.01.86

Release app version: `01.01.86`
Document version: `01.01.86-ios`
App build number: `218`

## Scope

- Restores the normal AVFoundation extraction path and retains explicit failure diagnostics.
- Uses a verified 176.9 MB staged physical-device fixture for the final WebRTC APM behavior gate.

## Validation

- Staged media SHA-256: `a6a886b5a0a56c42ce7926536d9969e8a56463c85938152fd33f3dabb6644116`.
- Connected-iPad focused tests: PASS (`3/3`).
- Real-file APM VAD: `180.05 s` processed in `1,804 ms`, `177` speech ranges, detector source `webrtc_vad_bsd+webrtc_apm_ns_bsd`.
- Visual proof: `ios/Reports/XCResult/webrtc-apm-final-218-attachments/`.
