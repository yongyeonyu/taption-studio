# NLE C1 Baseline UX Contract - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C1
phase: Baseline UX Contract
lane: v01.00.15 visible behavior baseline
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
baseline_app_version: 01.00.15
baseline_build: 50
current_start_commit: 68b32167
device_id: not used for this focused simulator/unit checkpoint
dirty_state_classification:
  - this checkpoint adds baseline ledger docs only
rollback_point: 68b32167
owner_exception: none
```

## Baseline Source

- Release note: `docs/release_notes/RELEASE_v01.00.15.md`
- Release date: `2026-06-22`
- Release app version: `01.00.15`
- TestFlight build number: `50`
- Tag object:
  - `v01.00.15 -> ce0c2c5b639fcbd37d7580dfde45982d7b63426f`
  - subject: `Release 01.00.15 performance harness closeout`
- Release note verification included:
  - `git diff --check`
  - `Scripts/check_agent_harness.sh`
  - `Scripts/validate_version.sh`
  - focused 11-inch and 13-inch simulator tests
  - generic iOS build
  - TestFlight archive/export/upload proof

## Frozen Visible Contracts

These contracts are the visible behavior baseline for the NLE migration. A
performance or architecture patch that changes one of these contracts is not
accepted unless the owner explicitly changes the product requirement.

| Contract | Frozen behavior |
| --- | --- |
| Subtitle segment fill and border | No blur/dimming regression; fill and top/bottom borders remain sharp and readable. |
| Playhead body/tail | Tail stays visually stable and pixel-sharp; no duplicate owner or stale trail. |
| Red dashed resize preview | Dash/gap rhythm remains dense and even as in the known-good timeline behavior. |
| Red move/insertion guide | Whole-segment move shows boundary/insert guide at the same semantic boundaries as 01.00.15. |
| Arrow handles | Arrows remain sharp, draggable, and keep the same boundary/move semantics. |
| Diamond handles | Diamonds remain sharp, draggable, and keep attached-boundary semantics. |
| Boundary resize | Drag previews during touch and commits only on release. |
| Overwrite / merge proposal | Proposal behavior remains tied to the existing arrow/drag contracts; no stale popup after simple gap close. |
| Whole-segment move | Duration-preserving segment move remains distinct from boundary resize. |
| Edit focus | Playback boundary crossing must not remount the live editor or lose the active subtitle cursor. |
| Keyboard hide | Explicit keyboard hide stops playback when required and does not immediately reopen due to stale focus retention. |
| Preview/export geometry | Preview geometry and final export/burn-in geometry stay parity-owned by shared policy. |
| 120Hz feel | ProMotion smoothness remains a visual timeline responsibility; do not cap visible timeline cadence to hide CPU load. |
| AVPlayer observer | Observer follows source media FPS, not device display FPS, except true 120fps sources. |

## Focused C1 Proof Run

Command:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -parallel-testing-enabled NO \
  -only-testing:TaptionTests/SubtitleBoundaryArrowLayoutPolicyTests \
  -only-testing:TaptionTests/SubtitleBoundaryHandleVisualPolicyTests \
  -only-testing:TaptionTests/SubtitleTrackSnapGuideFramePolicyTests \
  -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests \
  -quiet
```

Result:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c1-baseline-focused.log
```

This proof is intentionally narrow. It confirms that baseline handle, snap-guide,
and keyboard overlay policy tests are alive in the current tree. It does not
prove real-device visual sharpness, 120Hz smoothness, or keyboard behavior.

## Available Reference Artifacts

Potential snapshot references exist under:

- `ios/Reports/Snapshots/playhead_tail_interaction_verify_latest.png`
- `ios/Reports/Snapshots/playhead_tail_diamond_interaction_verify_latest.png`
- `ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Air_11-inch_M4.png`
- `ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Air_13-inch_M4.png`

These are historical/local artifacts only. They may guide regression review, but
they do not replace fresh current-build screenshot/pixel proof for C4/C8.

## Still Missing For Full C1 Closure

- Current-build simulator screenshots for the frozen subtitle timeline visuals.
- Real-device screenshot/video proof for blur-free segment fill/border and
  playhead tail.
- Fresh iPad input log for keyboard hide/focus lifecycle.
- Explicit preview/export geometry parity proof.

## Next Checkpoint

Proceed to C2 owner map and CODEMAP refresh, then C3 playback clock source-FPS
observer policy. The first code lane should be serialized around:

- `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
- `ios/TaptionTests/UX/PlaybackRefreshClockTests.swift`
- `ios/Taption/UX/Release/VideoPlaybackUXController.swift`
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`

C3 must not touch render chrome, keyboard/focus, gestures, codec/export, or
Metal/default render paths unless a fresh C3 proof directly requires it.
