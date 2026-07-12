# RELEASE v01.01.85

Release app version: `01.01.85`
Document version: `01.01.85-ios`
App build number: `217`

## Scope

- Recreates a URL asset and retries only the AVFoundation `-11800 / -17913` dependency race with bounded 0.25, 0.5, and 1.0 second delays.
- Keeps unrelated extraction failures fail-closed and visible in automation logs.

## Validation

- Generic iOS build-for-testing: PASS (`ios/Reports/Logs/webrtc-apm-asset-retry-build.log`).
- Connected-iPad focused result: `3 PASS / 1 FAIL`; APM unit tests passed, while the UI gate correctly remained empty.
- Harness audit proved the referenced media did not exist (`media_file_exists=false`, size `-1`); the bounded retry was removed rather than shipped as a workaround.
