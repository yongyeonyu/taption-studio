# RELEASE v01.01.84

Release app version: `01.01.84`
Document version: `01.01.84-ios`
App build number: `216`

## Scope

- Uses the request duration hint or audio-track time range when AVFoundation duration metadata is temporarily unavailable.
- Strengthens the physical UI gate to require non-empty loaded VAD state and APM detector provenance.

## Validation

- Generic iOS build-for-testing: PASS (`ios/Reports/Logs/webrtc-apm-duration-fallback-build.log`).
- Connected-iPad focused result: `3 PASS / 1 FAIL`; all unit tests passed, while the stronger UI behavior gate correctly rejected `empty` APM state.
- Runtime diagnosis: duration hint recovered `duration=180`, then the freshly staged URL asset transiently failed its `assetProperty_Tracks` dependency with `NSOSStatus -17913` before APM processing.
