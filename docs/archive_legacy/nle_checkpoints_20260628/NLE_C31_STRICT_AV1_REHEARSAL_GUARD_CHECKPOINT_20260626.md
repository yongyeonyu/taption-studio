# NLE C31 Strict AV1 Rehearsal Guard Checkpoint

Date: 2026-06-26

## Purpose

Close the C30 false-proof gap where the AV1 artifact test could still fall back
to repo-local fixtures even when the rehearsal runner claimed fresh simulator
environment proof.

This is still non-device proof. It does not close connected-iPad AV1 behavior,
thermal/performance, cancellation/retry, or release-risk gates.

## Changes

- `ios/TaptionTests/Core/AV1HEVCTranscodingServiceArtifactTests.swift`
  - Added `TAPTION_AV1_REHEARSAL_STRICT=1` handling.
  - In strict mode, missing `TAPTION_AV1_FIXTURE_PATH` fails instead of
    skipping or falling back to local fixtures.
  - In strict mode, missing `TAPTION_AV1_ARTIFACT_OUTPUT_PATH` fails instead of
    allowing a no-artifact proof.
- `ios/Scripts/run_av1_hevc_rehearsal.sh`
  - Sets `TAPTION_AV1_REHEARSAL_STRICT=1` before running the focused XCTest.
  - Adds `TAPTION_AV1_REHEARSAL_RUN_ID` so repeated runs do not overwrite old
    checkpoint logs by default.
- `docs/nle_engine/NLE_C9_COMPLETION_AUDIT_CHECKPOINT_20260626.md`
  - Updated stale C7e-only wording: C29/C30 added a 30-second synthetic
    simulator rehearsal, but representative real-media and device proof remain
    open.

## Validation

- Script syntax:
  - `bash -n ios/Scripts/run_av1_hevc_rehearsal.sh`
  - result: passed
- Strict negative proof:
  - log: `ios/Reports/Logs/nle-c31-strict-missing-env-negative.log`
  - result: expected failure
  - meaning: strict mode no longer falls back when fixture/output env is
    missing.
- Strict positive proof:
  - command:
    `cd ios && TAPTION_AV1_REHEARSAL_RUN_ID=nle-c31-strict-av1-rehearsal Scripts/run_av1_hevc_rehearsal.sh`
  - runner log:
    `ios/Reports/Logs/nle-c31-strict-av1-rehearsal-runner.log`
  - xcode log:
    `ios/Reports/Logs/nle-c31-strict-av1-rehearsal-xctest.log`
  - source ffprobe:
    `ios/Reports/Logs/nle-c31-strict-av1-rehearsal-source-ffprobe.log`
  - output ffprobe:
    `ios/Reports/Logs/nle-c31-strict-av1-rehearsal-output-ffprobe.log`
  - result: passed
- Static/build validation:
  - `git diff --check`: passed
  - version validation:
    `ios/Reports/Logs/nle-c31-validate-version.log`
  - generic iOS build:
    `ios/Reports/Logs/nle-c31-generic-ios-build.log`
- Policy guard validation:
  - current AV1 path audit:
    `ios/Reports/Logs/nle-c31-av1-current-path-audit.log`
  - software-codec release-gate tests:
    `ios/Reports/Logs/nle-c31-software-codec-release-gate-tests.log`

## Still Open

- Connected-iPad AV1 route proof.
- Real-device thermal/performance/frame-drop evidence.
- Cancellation/retry behavior with representative media.
- Software-codec release approvals and real-device proof.

## Verdict

C31 makes the C30 rehearsal runner strict enough to reject stale or missing
simulator environment proof. It keeps all connected-device and release-risk
gates open.
