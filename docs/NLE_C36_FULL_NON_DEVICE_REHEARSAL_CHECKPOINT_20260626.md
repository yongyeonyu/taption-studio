# NLE C36 Full Non-Device Rehearsal Checkpoint

Date: 2026-06-26

## Purpose

Run the first full non-device rehearsal after the C35 goal-protocol preflight:
timeline/playback owner-suite, UI/UX drift smoke, analyzer fixture tests,
generic iOS build, and AV1 -> HEVC route rehearsal.

C36 is still simulator/non-device proof. It does not close real iPad 120Hz,
CPU, blur/jitter, keyboard/focus, thermal, or AV1 backend gates.

## Changes

- Fixed stale UI drift guard `testTrackpadDragKeepsMovedFrameAfterRelease`.
  - The test had referenced the nonexistent
    `button.trackpad.show_ten_seconds` identifier.
  - It now uses the existing `button.trackpad.one_frame_scale` control.
  - It enables `AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK=1` and drags in the direction
    that moves forward under the default inverted trackpad setting.
- Wired existing `forceTrackpadPlayheadMovementMode` into
  `TimelineTrackpadTouchSurface` / `TimelineTrackpadUIView`.
  - The value previously reached `TimelineTrackpadView` but not the actual
    UIKit touch owner.
  - In forced mode, the touch owner now anchors playhead drag at the original
    touch start and emits the current movement point, so automation can verify
    the playhead-frame settle contract without changing normal user gestures.

## Subagent Classification

- Socrates: `수정채택`.
  - Recommended C35 preflight, C36 full non-device rehearsal, and C37 connected
    iPad proof only when a current device/log exists.
- Fermat: `수정채택`.
  - Identified proof gaps around stale current snapshots, thin Xcode logs,
    reduced-suite wording, optional UI drift, missing device version/build gates,
    AV1 route manifests, and software-codec approval markers.
  - The proof-gap items remain candidates for C37-preflight/C38 guard hardening.

## Validation

- Focused failing UI smoke after fix:
  - command:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease -resultBundlePath Reports/Logs/nle-c36-trackpad-drag-fix-11inch.xcresult -quiet`
  - log: `ios/Reports/Logs/nle-c36-trackpad-drag-fix-11inch.log`
  - result bundle:
    `ios/Reports/Logs/nle-c36-trackpad-drag-fix-11inch.xcresult`
  - result: passed
- Full timeline/UI rehearsal:
  - command:
    `RUN_UI_DRIFT=1 TAPTION_NLE_TIMELINE_REHEARSAL_RUN_ID=nle-c36-full-ui-timeline ios/Scripts/run_nle_timeline_playback_rehearsal.sh`
  - 11-inch owner suite:
    `ios/Reports/Logs/nle-c36-full-ui-timeline-11inch-owner-suite.log`
  - 13-inch owner suite:
    `ios/Reports/Logs/nle-c36-full-ui-timeline-13inch-owner-suite.log`
  - 11-inch UI drift:
    `ios/Reports/Logs/nle-c36-full-ui-timeline-11inch-ui-drift.log`
  - 13-inch UI drift:
    `ios/Reports/Logs/nle-c36-full-ui-timeline-13inch-ui-drift.log`
  - analyzer fixture:
    `ios/Reports/Logs/nle-c36-full-ui-timeline-device-analyzer-fixture.log`
  - generic iOS build:
    `ios/Reports/Logs/nle-c36-full-ui-timeline-generic-ios-build.log`
  - result: passed
- AV1 route rehearsal:
  - command:
    `TAPTION_AV1_REHEARSAL_RUN_ID=nle-c36-av1-route-rehearsal ios/Scripts/run_av1_hevc_rehearsal.sh`
  - xcode log: `ios/Reports/Logs/nle-c36-av1-route-rehearsal-xctest.log`
  - source ffprobe:
    `ios/Reports/Logs/nle-c36-av1-route-rehearsal-source-ffprobe.log`
  - output ffprobe:
    `ios/Reports/Logs/nle-c36-av1-route-rehearsal-output-ffprobe.log`
  - result: passed
- Additional guards:
  - `git diff --check`: passed
  - shell syntax:
    `bash -n ios/Scripts/run_nle_goal_protocol_preflight.sh ios/Scripts/run_nle_timeline_playback_rehearsal.sh ios/Scripts/run_av1_hevc_rehearsal.sh`
    passed
  - AV1 current-path audit tests:
    `ios/Reports/Logs/nle-c36-av1-current-path-tests.log`
  - software-codec release-gate tests:
    `ios/Reports/Logs/nle-c36-software-codec-release-gate-tests.log`
  - post-doc goal preflight:
    `ios/Reports/Logs/nle-c36-post-doc-preflight-generic-ios-build.log`

## Proof Boundary

- C36 proves the current code can pass the integrated simulator timeline/UI
  drift and AV1 route rehearsal gates together.
- C36 does not prove:
  - connected iPad 120Hz cadence or perceived smoothness;
  - real CPU p95, frame drops, thermals, memory pressure;
  - real blur/jitter/sharpness;
  - hardware keyboard/focus behavior;
  - connected-device AV1 backend selection or long-media thermal behavior;
  - software-codec release readiness.

## Next Gate

Use Fermat's proof-gap list for the next guard-hardening checkpoint before
claiming device behavior:

- add expected app version/build gates to device log analysis;
- add route execution kind/capability fields to codec-route analysis;
- add machine-readable rehearsal manifests for AV1 and focused Xcode runs;
- keep C37 connected-iPad proof blocked until a current available device/log
  exists.
