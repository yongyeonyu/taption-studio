# RELEASE v01.02.08

Release app version: `01.02.08`
Document version: `01.02.08-ios`
App build number: `240`

## Changes

- Adds fail-closed output-contract telemetry for WebM compatibility transcodes:
  source/output codec, FourCC, audio channels/rate, geometry, duration and size.

## Validation

- Build 239 completed concurrent decode and mux without a stall but failed the
  final output contract; it was not promoted.
- Instrumented generic iOS Debug build: PASS
  (`ios/Reports/Logs/webm-transcode-generic-debug-239-instrumented.log`).
- Connected-iPad diagnostic execution: pending.
