# RELEASE v01.01.80

Release app version: `01.01.80`
Document version: `01.01.80-ios`
App build number: `212`

## Scope

- Adds opt-in WebRTC Audio Processing Module noise suppression to the VAD run menu.
- Applies moderate noise suppression to mono VAD analysis PCM only; original media audio is unchanged.
- Keeps echo cancellation, automatic gain control, and the high-pass filter disabled.
- Pins the source-built WebRTC APM v2.1 XCFramework and bundles its WebRTC, RNNoise, and Abseil notices.

## Validation

- Generic iOS build: PASS (`ios/Reports/Logs/webrtc-apm-generic-build.log`).
- Connected iPad install/launch: PASS (`01.01.80 (212)`).
- Focused WebRTC APM unit tests: PASS (`2/2`).
- Broader focused batch: `47 PASS / 1 unrelated fixture-path failure`; the existing test uses a Mac absolute path and therefore reports zero duration on iPad.
