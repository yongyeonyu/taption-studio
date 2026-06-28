# NLE C8 Integrated Simulation Checkpoint

## NLE_EXECUTION_CHECKPOINT

- id: `C8`
- phase: integrated simulation and build proof
- lane: simulator owner regression gate
- branch: `main`
- base_commit: `8ac4af8c`
- changed_files:
  - `docs/nle_engine/NLE_C8_INTEGRATED_SIMULATION_CHECKPOINT_20260626.md`
  - `docs/quality_validation/test_result.md`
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
  - Connected physical iPad and iPhone were detected but both reported
    `unavailable`, so install/launch/log proof could not be collected in this
    checkpoint.
  - Latest iCloud Taption log search returned no `TaptionLogs-*.txt` file.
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

## Real Device Gate Status

`cd ios && Scripts/list_test_devices.sh` reported:

- `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`: iPad Pro (12.9-inch) (6th
  generation), `unavailable`
- `C44AF739-127D-572D-AD83-417C7E879045`: iPhone 14 Pro, `unavailable`

The standard iCloud log lookup also returned no latest `TaptionLogs-*.txt`:

```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -5
```
