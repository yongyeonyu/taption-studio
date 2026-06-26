# NLE C8 Integrated Simulation Checkpoint

## NLE_EXECUTION_CHECKPOINT

- id: `C8`
- phase: integrated simulation and build proof
- lane: simulator owner regression gate
- branch: `main`
- base_commit: `8ac4af8c`
- changed_files:
  - `docs/NLE_C8_INTEGRATED_SIMULATION_CHECKPOINT_20260626.md`
  - `docs/test_result.md`
- jammini_handoffs: none
- codex_subagents: none
- validation:
  - `cd ios && Scripts/validate_version.sh`
  - 11-inch focused owner suite:
    `ios/Reports/Logs/nle-c8-11inch-focused-owner-tests.log`
  - 13-inch focused owner suite:
    `ios/Reports/Logs/nle-c8-13inch-focused-owner-tests.log`
  - generic iOS build:
    `ios/Reports/Logs/nle-c8-generic-ios-build.log`
- simulation:
  - `platform=iOS Simulator,name=iPad Air 11-inch (M4)`
  - `platform=iOS Simulator,name=iPad Air 13-inch (M4)`
- device_logs: none
- known_risks:
  - Simulator proof does not close real-iPad 120Hz feel, CPU p95, blur/jitter,
    keyboard hardware behavior, or AV1 runtime artifact proof.
  - This checkpoint is a gate that the NLE owner seams still compile and pass
    focused unit/integration tests after C4/C7 changes.
- commit: pending at document creation time
- push: pending at document creation time
- next_checkpoint: connected iPad install/log/screenshot proof when owner is
  ready, or hardware codec capability bridge if continuing C7 before device
  proof.

## Focused Owner Suite

The C8 simulator gate ran the same focused owner suite on both 11-inch and
13-inch iPad simulator destinations:

- `MediaCodecRouteOwnerTests`
- `TimelinePlaybackRenderClockPublishPolicyTests`
- `TimelineRenderSurfaceStaticCacheTests`
- `WaveformColumnRenderCacheTests`
- `TimelineRulerRenderDataCacheTests`
- `WaveformSpeechOverlayMergeCacheTests`
- `EditorTextInputNavigationControllerTests`
- `SubtitleFrameTrackGestureManagerTests`
- `BurnedSubtitleVideoEncodingPolicyTests`
- `VideoPlaybackCodecRegistrationTests`

This suite covers the current NLE migration lanes touched so far: codec route
ownership, playback render clock publish policy, static render surface cache,
waveform/ruler caches, text focus/keyboard lifecycle, subtitle gesture
contracts, and AV1/HEVC policy guards.

## Proof Boundary

C8 is not a final real-device acceptance claim. It proves the current NLE
checkpoint set survives focused simulator owner tests and a generic iOS build.
The following remain open until a connected device run:

- iPad Pro 120Hz perceived cadence
- CPU p95 and frame drop metrics
- playhead tail / subtitle border blur and jitter
- keyboard hide/show behavior on hardware keyboard / software keyboard
- AV1 runtime playback/export artifact output
