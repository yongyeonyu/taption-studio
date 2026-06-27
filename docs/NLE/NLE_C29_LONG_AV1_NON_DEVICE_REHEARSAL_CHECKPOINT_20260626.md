# NLE C29 Long AV1 Non-Device Rehearsal Checkpoint

Date: 2026-06-26

## Purpose

Rehearse the AV1 -> HEVC compatibility route with a longer AV1 asset before the
next connected-iPad proof pass.

This is non-device simulator proof. It does not close thermal, CPU p95,
frame-drop, cancellation/retry, App Store review-risk, or connected-device
software-codec gates.

## Changes

- `ios/TaptionTests/Core/AV1HEVCTranscodingServiceArtifactTests.swift`
  - Added an XCTest wrapper for the existing Swift Testing artifact test so the
    focused `xcodebuild -only-testing` selector proves that the test actually
    executed.
  - Added a local long-fixture fallback:
    `ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4`.
  - Added a matching local artifact fallback:
    `ios/Reports/Automation/nle-c29-long-av1-30s-to-hevc-output.mp4`.

## Validation

- Generated source fixture:
  - path: `ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4`
  - log: `ios/Reports/Logs/nle-c29-generate-long-av1-fixture.log`
  - source facts: `codec_name=av1`, `codec_tag_string=av01`, `160x90`,
    `15fps`, `duration=30.000000`, `nb_frames=450`
- XCTest selector discovery smoke:
  - log: `ios/Reports/Logs/nle-c29-av1-xctest-discovery-smoke.log`
  - result: passed
- Long AV1 -> HEVC artifact test:
  - log: `ios/Reports/Logs/nle-c29-long-av1-hevc-artifact-xctest-final.log`
  - result: passed
- Output artifact:
  - path: `ios/Reports/Automation/nle-c29-long-av1-30s-to-hevc-output.mp4`
  - ffprobe log:
    `ios/Reports/Logs/nle-c29-long-av1-hevc-artifact-ffprobe-final.log`
  - output facts: `codec_name=hevc`, `codec_tag_string=hvc1`, `160x90`,
    `15fps`, `duration=30.000000`, `nb_frames=450`
- Static and build validation:
  - `git diff --check`: passed
  - version validation:
    `ios/Reports/Logs/nle-c29-validate-version.log`
  - generic iOS build:
    `ios/Reports/Logs/nle-c29-generic-ios-build.log`
- Policy guard validation:
  - current AV1 path audit:
    `ios/Reports/Logs/nle-c29-av1-current-path-audit.log`
  - software-codec release-gate tests:
    `ios/Reports/Logs/nle-c29-software-codec-release-gate-tests.log`

## False-Proof Lesson

The first C29 run exposed that Swift Testing selectors can appear successful
without producing the expected artifact when invoked through the wrong focused
selector. The XCTest wrapper is now the required focused artifact proof path.

The second C29 run exposed another stale-proof risk: simulator-level
`launchctl setenv` values from C7f remained active and silently redirected the
test to the older two-second TaptionEncoder fixture. Future codec artifact
proof must either set fresh simulator environment values for the active
checkpoint or verify the output artifact path and `ffprobe` facts after the
test.

## Still Open

- Connected-iPad AV1 route proof.
- Real-device thermal/performance/frame-drop evidence.
- Cancellation/retry behavior with representative media.
- Software-codec release readiness:
  - license approval marker
  - binary-size approval marker
  - App Store review-risk approval marker
  - real-device proof marker

## Verdict

C29 closes the non-device long-AV1 rehearsal gap for the current
compatibility-transcode route. It keeps all connected-device and release-risk
gates open.
