# NLE C39 Xcodebuild Manifest Checkpoint

Date: 2026-06-26

## Purpose

Make quiet Xcode proof logs harder to overstate.

Many `xcodebuild -quiet` logs are intentionally thin or empty on success. C39
adds a JSON sidecar next to every `run_xcodebuild_quiet` log so checkpoint proof
can cite command metadata, destination, git SHA, exit status, timestamps, and
selected test selectors even when the text log is sparse.

## Changes

- `ios/Scripts/lib/xcode_logging.sh`
  - `run_xcodebuild_quiet` now writes `<log-path>.json` for both success and
    failure.
  - The sidecar records:
    - tool name;
    - log path;
    - manifest path;
    - git SHA;
    - exit status;
    - started/ended timestamps;
    - duration;
    - project;
    - scheme;
    - destination;
    - result bundle path;
    - `-only-testing` selectors;
    - full command args.

## Validation

- Shell syntax:
  - `bash -n ios/Scripts/lib/xcode_logging.sh ios/Scripts/run_nle_goal_protocol_preflight.sh ios/Scripts/run_nle_timeline_playback_rehearsal.sh ios/Scripts/run_av1_hevc_rehearsal.sh`
  - result: passed.
- Goal preflight:
  - command:
    `TAPTION_NLE_GOAL_PREFLIGHT_RUN_ID=nle-c39-xcodebuild-manifest-preflight ios/Scripts/run_nle_goal_protocol_preflight.sh`
  - xcode log:
    `ios/Reports/Logs/nle-c39-xcodebuild-manifest-preflight-generic-ios-build.log`
  - xcode manifest:
    `ios/Reports/Logs/nle-c39-xcodebuild-manifest-preflight-generic-ios-build.log.json`
  - result: passed.
- JSON sidecar validation:
  - verified required keys;
  - verified `tool=xcodebuild`;
  - verified `exit_status=0`;
  - verified `scheme=Taption`;
  - verified `destination=generic/platform=iOS`.
- Post-doc goal preflight:
  - log: `ios/Reports/Logs/nle-c39-post-doc-preflight-generic-ios-build.log`
  - sidecar:
    `ios/Reports/Logs/nle-c39-post-doc-preflight-generic-ios-build.log.json`
  - result: passed.

## Proof Boundary

- C39 improves command evidence quality only.
- It does not prove UI/UX behavior, real-device performance, codec backend
  execution, or release readiness.

## Verdict

Future Xcode-based checkpoint proof should cite both the text log and the
`.log.json` sidecar when the log is sparse.
