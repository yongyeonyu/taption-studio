# Taption Metal Timeline Optimization Goal

## Purpose

Taption's editor must feel light, immediate, and smooth on real iPad hardware.
This file tracks only the active optimization goal and remaining work.

Completed patch logs and concrete proof history belong in `docs/test_result.md`,
result bundles, device logs, release notes, and git history.

## Active Goal

Goal name:

`Taption Metal Timeline Responsiveness And Real iPad Validation`

Goal target:

- Keep normal mode and edit mode behavior unchanged.
- Keep `.swiftui` as the public default until real-device gates pass.
- Keep `.metal` feature-flagged.
- Keep SwiftUI fallback available through `AISS_TIMELINE_RENDER_BACKEND=swiftui`.
- Prove simulator behavior separately from real iPad behavior.
- Do not claim ProMotion smoothness, Apple Pencil feel, or real iPad CPU/GPU
  improvement until connected-device proof exists.

Start every continuation with:

```bash
git status --short --branch
ios/Scripts/jammini_watchdog.sh --status
```

## Current State

- 11-inch and 13-inch focused simulator proof exists for the latest subtitle
  chrome, playhead-tail, input-routing, and live-model drag recovery paths.
- Generic iOS product build proof exists for the latest recovery batch.
- Fresh iCloud log `TaptionLogs-20260624-144635.txt` confirms build `64` on
  iPadOS `26.5`, runtime backend `swiftui`, automation session
  `784AE18F-DF3B-4138-B7CD-70FE5BD743D4`.
- The build `64` log drove the `2026-06-24` default-backend P0 patch:
  boundary drag cache churn was reduced, attached diamond handles were
  stabilized during drag preview, and explicit keyboard hide now takes priority
  over focus-preservation collapse handling.
- 11-inch and 13-inch focused simulator unit proof passed for the boundary cache
  and explicit keyboard-hide paths.
- 11-inch and 13-inch UI smoke passed for timeline edit-mode keyboard hide.
- The latest build has not been installed on the physical iPad because the iPad
  was reported `unavailable/offline` by device tooling.
- Real iPad smoothness, first-touch/Pencil feel, and CPU/GPU profiling remain
  open.

## Safe Candidate Flags

Default connected-device candidate launch must not re-enable the broken
preview-only drag path.

```bash
AISS_TIMELINE_RENDER_BACKEND=metal
AISS_TIMELINE_DIAGNOSTICS_LOGGING=1
AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1
AISS_PLAYBACK_RENDER_FPS_CAP=120
AISS_TIMELINE_UIKIT_INPUT_OVERLAY=0
AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=0
AISS_TIMELINE_ON_DEMAND_HANDLES=0
AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS=0
AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=0
AISS_DISABLE_SYSTEM_VOLUME_BRIDGE=1
```

Only enable `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` together with
`AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1` in a separate explicit overlay
experiment.

## Remaining Work

### 1. Build 64 iCloud Log Baseline

Status: completed as `2026-06-24` default-backend P0 implementation input.

Use as the next optimization baseline:

- `build_number=64`
- `timeline_render_backend=swiftui`
- `timeline_zoom_scale=150.03738819635578` during the reported edit workflow
- `input_subtitle_boundary_handle` sample count: `1678`
- active boundary drag sample count: `65`
- largest same-drag gaps observed:
  - arrow/single-edge drag: about `384ms`, `303ms`, `225ms`, `150ms`
  - diamond/paired-boundary drag: about `317ms`, `208ms`, `178ms`, `175ms`
- keyboard hide preservation observed:
  - `keyboard_hide` count: `46`
  - `will_hide` count: `15`
  - repeated preserved phases from recent focus grace and pending timeline focus
    acquisition

### 2. Edit-Mode Boundary-Crossing Stutter

Status: completed for focused simulator proof; real iPad reproof pending.

Goal: remove the visible hesitation when a subtitle boundary crosses or nears
another segment boundary in edit mode.

Hypotheses to separate:

- boundary-control layout identity/remount churn during active drag
- excessive reset/chrome refresh while adjacent segments enter/leave the pinned
  boundary-control window
- diagnostic/render invalidation work competing with drag updates
- snap/merge candidate recomputation causing frame-update stalls

Completed patch:

- `SubtitleFrameTrackBlockCache` caches stable base blocks and applies drag
  preview frame ranges without making the preview frames part of the cache key.
- Base and preview attached diamond handle keys are unioned during active drag
  so diamond chrome does not disappear while crossing boundaries.
- Boundary handle logs now include event-gap fields for the next iPad log pass.

Completed proof:

- 11-inch and 13-inch focused unit tests passed for cache preview reuse and
  stable attached diamond keys.
- 11-inch and 13-inch UI smoke passed for the default timeline edit
  interaction path, including end boundary handle drag.

### 3. Edit-Mode Keyboard Hide Completion

Status: completed for focused simulator proof; real iPad reproof pending.

Goal: explicit keyboard hide must complete in edit mode without regressing
keyboard retention for row navigation and drag preservation.

Hypotheses to separate:

- explicit hide is being treated as a transient focus loss and preserved
- pending timeline focus acquisition wins after text input registration is gone
- recent timeline focus grace has no user-intent override
- final normal-mode transition logs `policy_preserve`, making completion state
  ambiguous

Completed patch:

- Pending explicit keyboard hide is consumed before recent/pending timeline
  focus-preservation collapse checks can return early from keyboard did-hide.
- Navigation-driven transient hide preservation remains unchanged.

Completed proof:

- 11-inch and 13-inch focused unit tests passed for explicit keyboard-hide
  finalization and refocus suppression.
- 11-inch and 13-inch UI smoke passed for timeline edit-mode keyboard hide.

### 4. Sequential Metal Rollout Plan

Metal stays feature-flagged and moves forward in gates:

1. `swiftui` baseline:
   - build `64` iCloud log is the current real-device behavior baseline
   - default-backend boundary-crossing and keyboard-hide P0 patches are complete
     for focused simulator proof
   - fresh real-iPad log reproof remains required
2. `metal` render-only candidate:
   - `AISS_TIMELINE_RENDER_BACKEND=metal`
   - keep UIKit input overlay and Metal boundary chrome off
   - prove playback, playhead tail, waveform, and normal/edit mode parity
3. `metal` input candidate:
   - enable only after default backend interaction bugs are closed
   - test boundary handle, diamond, whole-segment move, and global canvas input
4. `metal` boundary chrome candidate:
   - enable `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` with
     `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1`
   - require boundary crossing and keyboard-hide proof before defaulting
5. Default switch:
   - only after simulator, real iPad, touch/Pencil, and CPU/GPU gates pass
   - requires explicit user approval

### 5. Real iPad Install, Launch, And Fresh Logs

Status: blocked until the connected iPad is available.

Required proof:

- Install the latest build on iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- Launch Taption on that iPad.
- Capture fresh app/input logs after launch.
- Confirm `app_launched` timestamp is newer than the install.
- Confirm app/input log session identifiers match.
- Confirm backend and render flags in fresh logs.
- Reject stale copied logs.

### 6. Real iPad 120Hz Playback Smoothness

Goal: prove playback movement is smooth on real iPad hardware.

Required proof:

- Fresh real iPad playback run.
- `display_hz` reports 120 when available.
- Playback frame-drop p95 is at or below one 120Hz frame budget where measured.
- Playhead remains center-locked.
- Playhead tail and handle are not clipped during playback.
- Waveform and subtitle segments move smoothly in normal mode and edit mode.

### 7. Real iPad First-Touch And Pencil Responsiveness

Goal: prove direct touch and Apple Pencil input start immediately.

Required proof:

- Boundary crossing does not hitch while dragging across neighboring segment
  edges.
- Explicit keyboard hide completes in edit mode before Metal input work is
  promoted.
- Boundary drag preview starts on first contact.
- Diamond drag tracks the finger/Pencil without visible lag.
- Segment length adjustment and whole-segment move update the live model.
- Global canvas drag preview and commit remain correct.
- Normal mode and edit mode both pass.

Measure or log:

- `touch_began_to_preview_ms`
- `touch_began_to_commit_ms`
- routed target type
- dropped unsafe keyboard/focus events during drag

Target:

- First-contact preview p95 should be at or below `16.7ms`.

### 8. Real iPad CPU/GPU/Instruments Pass

Goal: prove Metal is lighter or at least not worse on real hardware.

Required proof:

- Compare `swiftui`, `layer`, and `metal` on the same connected-iPad workload
  when possible.
- Metal CPU p95 should be at least 15 percent lower than SwiftUI, or a
  no-regression exception must be explicitly approved.
- Metal frame-drop p95 must not regress against SwiftUI/layer.
- Check main-thread time, CPU, GPU/frame pacing, Metal allocation churn,
  command-buffer pressure, and memory growth.

### 9. Backend Default Switch Decision

Metal can become default only when all gates pass:

- 11-inch simulator playback/input proof passes.
- 13-inch simulator playback/input proof passes.
- Real iPad playback proof passes.
- Real iPad first-touch/drag proof passes.
- Real iPad CPU/GPU proof shows a win or approved no-regression.
- Normal mode and edit mode both pass.
- Save/ad/project/import/export/VAD/autosave behavior is unchanged.
- SwiftUI fallback remains available and tested.
- The user approves the default-backend decision.

Until then:

- Keep `.swiftui` as the public default.
- Keep `.metal` feature-flagged.

### 10. Simulator Reproof After Future Render/Input Patches

Run focused proof first, then 11-inch and 13-inch proof when a patch touches
render, input, playback, or timeline layout.

Required simulator surfaces:

- edit-mode boundary-crossing drag gap
- edit-mode explicit keyboard hide completion
- playback 60-second metric comparison
- global-canvas repeated scrub
- waveform repeated scrub
- boundary handle repeated drag
- diamond repeated drag
- segment move repeated drag
- zoom in/out with many visible segments
- normal-mode waveform plus zoom
- background/foreground resume

Simulator proof remains support evidence only. It does not replace real iPad
120Hz/Apple Pencil/Instruments proof.

## Useful Commands

Connected device:

```bash
cd ios && Scripts/list_test_devices.sh
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-metal-optimize Scripts/collect_device_automation_log.sh
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-metal-candidate Scripts/launch_metal_candidate_on_device.sh
```

Focused validation:

```bash
cd ios && Scripts/validate_version.sh
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -quiet
```

## Final Acceptance Criteria

The optimization goal is complete only when:

- Metal default-readiness gates pass.
- Real iPad 120Hz playback proof passes.
- Real iPad first-touch and drag proof passes.
- Real iPad CPU/GPU profiling does not show a blocking regression.
- Normal mode and edit mode remain behaviorally unchanged.
- SwiftUI fallback remains available.
- `docs/test_result.md` contains the concrete final proof.
- The user approves the final default-backend decision.
