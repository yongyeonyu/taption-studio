# NLE C32 Timeline Playback Rehearsal Runner Checkpoint

Date: 2026-06-26

## Purpose

Create a repeatable non-device rehearsal command for the timeline/playback
owner proof path before the next connected-iPad log exists.

This checkpoint does not claim 120Hz hardware smoothness, CPU p95, blur/jitter,
or keyboard/focus behavior on physical iPad. It only proves that the core
timeline/playback owner suite, analyzer fixtures, and generic iOS build can be
rerun with one command.

## Changes

- `ios/Scripts/run_nle_timeline_playback_rehearsal.sh`
  - runs the C22 playback/timeline owner suite on 11-inch and 13-inch iPad
    simulators;
  - runs `Scripts/test_analyze_device_timeline_log.py`;
  - runs a generic iOS build;
  - accepts `TAPTION_NLE_TIMELINE_REHEARSAL_RUN_ID` for stable log naming;
  - accepts `RUN_UI_DRIFT=1` to include the heavier C25-style UI/UX drift guard.

Default runner scope intentionally leaves `RUN_UI_DRIFT=0` so the fast
non-device proof can be repeated frequently. UI drift remains available as an
opt-in rehearsal path and does not become real-device proof.

## Validation

- Script syntax:
  - `bash -n ios/Scripts/run_nle_timeline_playback_rehearsal.sh`
  - result: passed
- Runner execution:
  - command:
    `cd ios && TAPTION_NLE_TIMELINE_REHEARSAL_RUN_ID=nle-c32-timeline-playback-rehearsal Scripts/run_nle_timeline_playback_rehearsal.sh`
  - result: passed
- Logs:
  - runner:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-runner.log`
  - 11-inch owner suite:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-11inch-owner-suite.log`
  - 13-inch owner suite:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-13inch-owner-suite.log`
  - analyzer fixture:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-device-analyzer-fixture.log`
  - generic iOS build:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-generic-ios-build.log`

## Still Open

- Connected-iPad real playback logs.
- Measured 120Hz display cadence.
- CPU p95/frame-drop proof.
- Playhead tail and subtitle-border blur/jitter proof.
- Keyboard/focus behavior on physical hardware.
- UI/UX drift runner execution with `RUN_UI_DRIFT=1` as a separate heavier
  rehearsal gate.

## Verdict

C32 gives the NLE timeline/playback lane a repeatable non-device rehearsal
command. It is a safety gate for continued work, not final hardware behavior
proof.
