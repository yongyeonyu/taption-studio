# NLE C34 Route Diagnostic Artifact Proof Checkpoint

Date: 2026-06-26

## Purpose

Bind the AV1 -> HEVC artifact proof to the `MediaCodecRouteOwner` route
diagnostic contract.

Before C34, the artifact test proved an HEVC output and route owner tests proved
route fields separately. C34 asserts both in the same focused artifact proof so
the non-device route contract is harder to overstate.

This is still simulator proof. It does not prove actual iPad hardware/software
backend behavior, thermal behavior, or App Store release readiness.

## Changes

- `ios/TaptionTests/Core/AV1HEVCTranscodingServiceArtifactTests.swift`
  - Returns an artifact proof with output FourCC and output path extension.
  - Verifies the transcode output is `hvc1`/`hev1` and MP4.
  - Verifies `MediaCodecRouteOwner` diagnostics for AV1 -> HEVC software route:
    - `source_codec=av1`
    - `output_codec=hevc`
    - `output_container=mp4`
    - `decode_backend=av1_software_decode`
    - `encode_backend=software_hevc_encode`
    - `execution_kind=software`

## Validation

- Strict AV1 route/artifact runner:
  - command:
    `cd ios && TAPTION_AV1_REHEARSAL_RUN_ID=nle-c34-route-diagnostic-artifact Scripts/run_av1_hevc_rehearsal.sh`
  - runner log:
    `ios/Reports/Logs/nle-c34-route-diagnostic-artifact-runner.log`
  - xcode log:
    `ios/Reports/Logs/nle-c34-route-diagnostic-artifact-xctest.log`
  - source ffprobe:
    `ios/Reports/Logs/nle-c34-route-diagnostic-artifact-source-ffprobe.log`
  - output ffprobe:
    `ios/Reports/Logs/nle-c34-route-diagnostic-artifact-output-ffprobe.log`
  - result: passed
- Route owner focused tests:
  - log: `ios/Reports/Logs/nle-c34-media-codec-route-owner-tests.log`
  - result: passed
- Static/build/audit guards:
  - `git diff --check`: passed
  - version validation:
    `ios/Reports/Logs/nle-c34-validate-version.log` (`Version OK: 01.00.15`)
  - generic iOS build:
    `ios/Reports/Logs/nle-c34-generic-ios-build.log` (quiet success)
  - AV1 current-path audit:
    `ios/Reports/Logs/nle-c34-av1-current-path-audit.log`
  - software-codec release-gate audit tests:
    `ios/Reports/Logs/nle-c34-software-codec-release-gate-tests.log`

## Still Open

- Connected-iPad AV1 route logs.
- Real hardware/software backend proof.
- Thermal/performance/frame-drop proof.
- Cancellation/retry behavior with representative media.
- Software-codec release approvals and real-device proof.

## Verdict

C34 ties non-device AV1 artifact output to the route diagnostic contract. It
keeps all connected-device and release-risk gates open.
