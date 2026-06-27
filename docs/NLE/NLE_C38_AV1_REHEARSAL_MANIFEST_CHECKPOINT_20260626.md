# NLE C38 AV1 Rehearsal Manifest Checkpoint

Date: 2026-06-26

## Purpose

Prevent AV1 rehearsal proof from being overstated when the source fixture or
output artifact is reused across runs.

Fermat identified that C30-C36 validated ffprobe facts but did not bind a run to
the current git SHA, source/output SHA256 values, simulator target, and strict
environment settings. C38 adds that manifest.

## Changes

- `ios/Scripts/run_av1_hevc_rehearsal.sh`
  - Writes `ios/Reports/Logs/<run-id>-manifest.json` by default.
  - Manifest includes:
    - run id;
    - git SHA;
    - destination;
    - simulator id;
    - strict env flag;
    - source path, SHA256, size, mtime, ffprobe log;
    - output path, SHA256, size, mtime, ffprobe log;
    - xcode log.

## Validation

- Shell syntax:
  - `bash -n ios/Scripts/run_av1_hevc_rehearsal.sh`
  - result: passed.
- AV1 rehearsal:
  - command:
    `TAPTION_AV1_REHEARSAL_RUN_ID=nle-c38-av1-manifest-rehearsal ios/Scripts/run_av1_hevc_rehearsal.sh`
  - xcode log:
    `ios/Reports/Logs/nle-c38-av1-manifest-rehearsal-xctest.log`
  - source ffprobe:
    `ios/Reports/Logs/nle-c38-av1-manifest-rehearsal-source-ffprobe.log`
  - output ffprobe:
    `ios/Reports/Logs/nle-c38-av1-manifest-rehearsal-output-ffprobe.log`
  - manifest:
    `ios/Reports/Logs/nle-c38-av1-manifest-rehearsal-manifest.json`
  - result: passed.
- Manifest JSON validation:
  - required keys, 64-character SHA256 values, and positive file sizes verified.
- Goal preflight:
  - log: `ios/Reports/Logs/nle-c38-av1-manifest-preflight-generic-ios-build.log`
  - result: passed.

## Proof Boundary

- C38 strengthens non-device AV1 rehearsal evidence.
- It does not prove connected-device AV1 backend execution, thermal behavior,
  cancellation/retry behavior, App Store review risk, or release readiness.

## Verdict

Future AV1 rehearsal claims should cite the manifest in addition to xcode and
ffprobe logs.
