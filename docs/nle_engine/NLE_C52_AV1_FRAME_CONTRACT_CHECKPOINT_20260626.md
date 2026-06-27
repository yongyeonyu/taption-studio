# NLE C52 AV1 Frame Contract Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C52
phase: Media Codec Route / AV1 Artifact Proof
lane: AV1 -> HEVC frame and duration preservation
branch: main
baseline_tag: v01.00.15
current_start_commit: be91ebd5
dirty_state_classification:
  - codec route proof bug fix
  - artifact-test contract hardening
  - no timeline, UI, UX, playback, or editor behavior change
rollback_point: be91ebd5
support_agent: none
```

## Problem

The C51 post-commit full non-device rehearsal uncovered a real proof gap. The
AV1 XCTest passed because it only checked output codec/container, but the
script-level ffprobe gate failed because the generated HEVC artifact sometimes
lost frames:

- source: `30.000000s`, `450` frames
- failed output examples: `29.666667s / 445` frames and `29.866667s / 448`
  frames

That meant the app could report a successful AV1 -> HEVC compatibility artifact
while violating the NLE frame contract.

## Change

- `AV1HEVCTranscodingService` now validates each generated HEVC output against
  the source duration/frame contract.
  - If direct `AVAssetExportSession` output loses frames, it is treated as a
    strategy failure and the service falls back to the next route.
  - Reader-writer, image-generator, and VLC fallback outputs are also checked
    before being accepted.
- `AV1HEVCReaderWriterConfiguration` now carries the source fps needed for
  validation.
- `AV1HEVCTranscodingServiceArtifactTests` now checks source/output duration
  and frame count directly, not only codec FourCC and MP4 container.

## Validation

- Focused artifact XCTest passed:
  `ios/Reports/Logs/nle-c52-av1-frame-contract-xctest.log`
- AV1 rehearsal strict script passed:
  `ios/Reports/Logs/nle-c52-av1-frame-contract-rehearsal.log`
- AV1 ffprobe output:
  `ios/Reports/Logs/nle-goal-full-non-device-av1-output-ffprobe.log`
  - `codec_name=hevc`
  - `codec_tag_string=hvc1`
  - `r_frame_rate=15/1`
  - `nb_frames=450`
  - `duration=30.000000`
- AV1 rehearsal manifest:
  `ios/Reports/Logs/nle-goal-full-non-device-av1-manifest.json`

## Proof Boundary

C52 proves the non-device AV1 artifact frame contract. It does not prove
connected-device AV1 thermal/performance behavior, App Store software-codec
release readiness, or real-iPad playback smoothness.
