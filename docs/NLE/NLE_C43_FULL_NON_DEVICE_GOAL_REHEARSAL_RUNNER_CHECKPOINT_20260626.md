# NLE C43 Full Non-Device Goal Rehearsal Runner Checkpoint

Date: 2026-06-26

## Purpose

Provide one command that executes the non-device parts of the Complete NLE
Transition goal protocol and leaves a top-level manifest tying the proof files
together.

This is for checkpoint discipline: it does not replace connected-iPad proof.

## Changes

- Added `ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`.
  - Runs `run_nle_goal_protocol_preflight.sh`.
  - Forces generic iOS build, timeline/playback rehearsal, and AV1 rehearsal.
  - Defaults `RUN_UI_DRIFT=1`.
  - Writes `ios/Reports/Logs/<run-id>-manifest.json`.
- The manifest records:
  - git SHA;
  - preflight log;
  - generic iOS build log;
  - timeline suite manifest;
  - AV1 rehearsal manifest;
  - explicit non-device proof boundary.

## Validation

- Bash syntax:
  `bash -n ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`
- Full non-device runner:
  `TAPTION_NLE_FULL_NON_DEVICE_RUN_ID=nle-c43-full-non-device-goal RUN_UI_DRIFT=1 ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`
  - result: passed.
  - top-level manifest:
    `ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json`
  - preflight log:
    `ios/Reports/Logs/nle-c43-full-non-device-goal-preflight.log`
  - generic iOS build log:
    `ios/Reports/Logs/nle-c43-full-non-device-goal-generic-ios-build.log`
  - timeline suite manifest:
    `ios/Reports/Logs/nle-c43-full-non-device-goal-timeline-suite-manifest.json`
  - AV1 rehearsal manifest:
    `ios/Reports/Logs/nle-c43-full-non-device-goal-av1-manifest.json`
  - UI drift: enabled for 11-inch and 13-inch simulator runs.

## Proof Boundary

C43 creates a one-shot non-device rehearsal entrypoint. It does not prove
connected-iPad 120Hz behavior, real-device CPU/thermal behavior, blur/jitter,
keyboard/focus stability, or software-codec release readiness.

## Verdict

The Complete NLE Transition protocol now has a single non-device runner. The
goal remains open until real-device evidence closes the runtime behavior gates.
