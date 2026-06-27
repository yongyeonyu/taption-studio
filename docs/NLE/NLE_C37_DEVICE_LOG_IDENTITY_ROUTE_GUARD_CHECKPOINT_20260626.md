# NLE C37 Device Log Identity And Route Guard Checkpoint

Date: 2026-06-26

## Purpose

Harden the real-device timeline analyzer before the next connected-iPad proof
attempt.

Fermat identified that the analyzer could accept fresh-looking playback logs
without verifying the app version/build and could accept codec-route evidence
without execution kind or hardware/software capability flags. C37 closes that
non-device proof gap.

## Changes

- `ios/Scripts/analyze_device_timeline_log.py`
  - Added `--expected-version`.
  - Added `--expected-build`.
  - Summary now reports `app_version` and `app_build` from the session anchor.
  - `--require-codec-route` now requires:
    - `codec_route_execution_kind`
    - `codec_route_support`
    - `codec_route_supports_av1_hardware_decode`
    - `codec_route_supports_hevc_hardware_encode`
    - `codec_route_supports_software_av1_decode`
    - `codec_route_supports_software_hevc_encode`
    - plus the existing source/decode/encode/output codec/container fields.
- `ios/Scripts/test_analyze_device_timeline_log.py`
  - Positive full-gate fixture now includes app version/build and the expanded
    codec route fields.
  - Added negative fixture for stale app version/build.
  - Added negative fixture for partial codec route records.

## Validation

- Analyzer fixture tests:
  - command: `python3 ios/Scripts/test_analyze_device_timeline_log.py`
  - log: `ios/Reports/Logs/nle-c37-device-log-identity-route-guard-tests.log`
  - result: 13 tests passed.
- Goal preflight:
  - log:
    `ios/Reports/Logs/nle-c37-device-log-identity-route-guard-preflight-generic-ios-build.log`
  - result: passed.

## Proof Boundary

- C37 is analyzer/proof-guard hardening only.
- It does not prove current iPad playback, 120Hz cadence, CPU p95, blur/jitter,
  keyboard/focus behavior, AV1 backend execution, or software-codec release
  readiness.
- Connected-device proof must now pass the stricter analyzer flags when those
  claims are made.

## Next Device Command Shape

When a current iPad log is available, use expected app identity and expanded
route evidence, for example:

```bash
cd ios && DEVICE_ID=<device-id> \
  ANALYZE_NLE_TIMELINE_LOG=1 \
  NLE_ANALYZER_ARGS="--expected-version 01.00.15 --expected-build 50 --min-playback-samples 1 --min-render-packet-samples 1 --min-display-fps 119 --require-observer-source-bound --require-display-observer-decoupled --require-codec-route --max-playback-cache-rebuild-events 0 --max-swiftui-publish-events 0 --max-keyboard-hide-events 0 --max-focus-acquire-events 0" \
  Scripts/collect_device_automation_log.sh
```

Adjust the expected build for the current installed build. Do not reuse stale
build numbers for release/TestFlight/device proof.
