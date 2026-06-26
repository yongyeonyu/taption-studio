# NLE C33 Render Packet Analyzer Guard Checkpoint

Date: 2026-06-26

## Purpose

Tighten the real-device timeline analyzer so a playback log cannot pass producer
parity checks merely because timeline render packet evidence is absent.

This checkpoint is analyzer/proof infrastructure only. It does not claim
hardware 120Hz, CPU p95, blur/jitter, or keyboard/focus behavior.

## Changes

- `ios/Scripts/analyze_device_timeline_log.py`
  - Added `--min-render-packet-samples`.
  - Counts `timeline_render_packet_sample` records after the session anchor.
  - Emits `render_packet_sample_count` in the JSON summary.
  - Fails with `render packet evidence missing` when the minimum is not met.
- `ios/Scripts/test_analyze_device_timeline_log.py`
  - The full NLE fixture gate now requires at least one render packet sample.
  - Added a negative test for playback-only logs that omit render packet
    producer evidence.

## Validation

- Static syntax:
  - `python3 -m py_compile Scripts/analyze_device_timeline_log.py Scripts/test_analyze_device_timeline_log.py`
  - result: passed
- Analyzer tests:
  - log: `ios/Reports/Logs/nle-c33-device-analyzer-render-packet-tests-final.log`
  - result: `11` tests passed
- Timeline rehearsal runner:
  - command:
    `cd ios && TAPTION_NLE_TIMELINE_REHEARSAL_RUN_ID=nle-c33-render-packet-analyzer-rehearsal Scripts/run_nle_timeline_playback_rehearsal.sh`
  - runner log:
    `ios/Reports/Logs/nle-c33-render-packet-analyzer-rehearsal-runner.log`
  - 11-inch owner suite:
    `ios/Reports/Logs/nle-c33-render-packet-analyzer-rehearsal-11inch-owner-suite.log`
  - 13-inch owner suite:
    `ios/Reports/Logs/nle-c33-render-packet-analyzer-rehearsal-13inch-owner-suite.log`
  - generic iOS build:
    `ios/Reports/Logs/nle-c33-render-packet-analyzer-rehearsal-generic-ios-build.log`
  - result: passed

## Still Open

- Producer-side real-device logs with current app build.
- Hardware 120Hz and CPU proof.
- Visual blur/jitter proof.
- Keyboard/focus behavior proof.

## Verdict

C33 prevents playback-only logs from masquerading as complete NLE timeline
producer evidence. It strengthens the next iPad log review but does not replace
that device proof.
