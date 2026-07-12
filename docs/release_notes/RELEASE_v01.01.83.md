# RELEASE v01.01.83

Release app version: `01.01.83`
Document version: `01.01.83-ios`
App build number: `215`

## Scope

- Adds fail-closed extraction diagnostics to expose the swallowed WebRTC APM real-file error.
- Keeps the APM feature behavior otherwise identical to `01.01.82 (214)`.

## Validation

- Generic iOS diagnostic build: PASS (`ios/Reports/Logs/webrtc-apm-diagnostic-generic.log`).
- Connected-iPad diagnostic reproduction: the staged file's AVFoundation `Duration` dependency transiently failed with `NSOSStatus -17913`; APM processing was not reached.
