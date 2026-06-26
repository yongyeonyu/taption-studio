# NLE C30 AV1 Rehearsal Runner Checkpoint

Date: 2026-06-26

## Purpose

Turn the C29 long-AV1 simulator rehearsal into a repeatable proof command.

C29 proved the route once, but it also exposed that stale simulator
`launchctl setenv` values can redirect AV1 artifact tests to an older fixture.
C30 adds a runner that sets the active fixture/output environment, runs the
XCTest artifact proof, and verifies the copied artifact with `ffprobe`.

## Changes

- `ios/Scripts/run_av1_hevc_rehearsal.sh`
  - generates the 30-second AV1 fixture if it is missing;
  - validates the source is `av1` / `av01`, 30 seconds;
  - writes fresh simulator `TAPTION_AV1_FIXTURE_PATH` and
    `TAPTION_AV1_ARTIFACT_OUTPUT_PATH`;
  - runs
    `TaptionTests/AV1HEVCTranscodingServiceArtifactXCTests/testTranscodesExternalAV1FixtureToHEVCWhenProvided`;
  - verifies the output artifact is `hevc` / `hvc1` or `hev1`, 30 seconds,
    450 frames.

## Validation

- Script syntax:
  - `bash -n ios/Scripts/run_av1_hevc_rehearsal.sh`
  - result: passed
- Runner execution:
  - command: `cd ios && Scripts/run_av1_hevc_rehearsal.sh`
  - result: passed
  - xcode log: `ios/Reports/Logs/nle-c30-av1-rehearsal-xctest.log`
  - source ffprobe:
    `ios/Reports/Logs/nle-c30-av1-rehearsal-source-ffprobe.log`
  - output ffprobe:
    `ios/Reports/Logs/nle-c30-av1-rehearsal-output-ffprobe.log`

Output proof:

```text
codec_name=hevc
codec_tag_string=hvc1
width=160
height=90
r_frame_rate=15/1
nb_frames=450
duration=30.000000
```

## Still Open

- Connected-iPad AV1 route proof.
- Real-device thermal/performance/frame-drop evidence.
- Cancellation/retry behavior with representative media.
- Software-codec release approvals and real-device proof.

## Verdict

C30 makes the non-device long-AV1 rehearsal repeatable and resistant to stale
simulator environment proof drift. It does not close real-device or release-risk
gates.
