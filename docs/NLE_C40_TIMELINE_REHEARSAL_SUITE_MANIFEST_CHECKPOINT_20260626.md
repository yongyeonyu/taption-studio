# NLE C40 Timeline Rehearsal Suite Manifest Checkpoint

Date: 2026-06-26

## Purpose

Prevent focused timeline/playback rehearsal results from being reported as a
full app regression pass.

Fermat identified that C32/C36 run selected owner/UI selectors. C40 makes that
scope machine-readable by adding a suite manifest to
`run_nle_timeline_playback_rehearsal.sh`.

## Changes

- `ios/Scripts/run_nle_timeline_playback_rehearsal.sh`
  - Writes `ios/Reports/Logs/<run-id>-suite-manifest.json`.
  - Manifest includes:
    - run id;
    - git SHA;
    - `suite_kind=focused_owner_suite`;
    - `is_full_regression=false`;
    - `run_ui_drift` flag;
    - simulator destinations and labels;
    - owner-suite selectors;
    - UI-drift selectors;
    - generic-build and analyzer-fixture flags.

## Validation

- Shell syntax:
  - `bash -n ios/Scripts/run_nle_timeline_playback_rehearsal.sh`
  - result: passed.
- Timeline/playback rehearsal:
  - command:
    `TAPTION_NLE_TIMELINE_REHEARSAL_RUN_ID=nle-c40-suite-manifest ios/Scripts/run_nle_timeline_playback_rehearsal.sh`
  - 11-inch owner suite:
    `ios/Reports/Logs/nle-c40-suite-manifest-11inch-owner-suite.log`
  - 13-inch owner suite:
    `ios/Reports/Logs/nle-c40-suite-manifest-13inch-owner-suite.log`
  - generic iOS build:
    `ios/Reports/Logs/nle-c40-suite-manifest-generic-ios-build.log`
  - suite manifest:
    `ios/Reports/Logs/nle-c40-suite-manifest-suite-manifest.json`
  - result: passed.
- Manifest validation:
  - `suite_kind=focused_owner_suite`;
  - `is_full_regression=false`;
  - two simulator destinations;
  - 10 owner selectors;
  - 5 UI drift selectors.
- Goal preflight:
  - log: `ios/Reports/Logs/nle-c40-suite-manifest-preflight-generic-ios-build.log`
  - sidecar:
    `ios/Reports/Logs/nle-c40-suite-manifest-preflight-generic-ios-build.log.json`
  - result: passed.

## Proof Boundary

- C40 improves rehearsal-scope evidence only.
- It does not prove full app regression, real-device behavior, UI pixel
  sharpness, CPU p95, AV1 backend execution, or release readiness.

## Verdict

Future timeline/playback rehearsal proof should cite the suite manifest and must
not call this selected selector set a full regression suite.
