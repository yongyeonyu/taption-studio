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

### 1. Real iPad Install, Launch, And Fresh Logs

Status: blocked until the connected iPad is available.

Required proof:

- Install the latest build on iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- Launch Taption on that iPad.
- Capture fresh app/input logs after launch.
- Confirm `app_launched` timestamp is newer than the install.
- Confirm app/input log session identifiers match.
- Confirm backend and render flags in fresh logs.
- Reject stale copied logs.

### 2. Real iPad 120Hz Playback Smoothness

Goal: prove playback movement is smooth on real iPad hardware.

Required proof:

- Fresh real iPad playback run.
- `display_hz` reports 120 when available.
- Playback frame-drop p95 is at or below one 120Hz frame budget where measured.
- Playhead remains center-locked.
- Playhead tail and handle are not clipped during playback.
- Waveform and subtitle segments move smoothly in normal mode and edit mode.

### 3. Real iPad First-Touch And Pencil Responsiveness

Goal: prove direct touch and Apple Pencil input start immediately.

Required proof:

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

### 4. Real iPad CPU/GPU/Instruments Pass

Goal: prove Metal is lighter or at least not worse on real hardware.

Required proof:

- Compare `swiftui`, `layer`, and `metal` on the same connected-iPad workload
  when possible.
- Metal CPU p95 should be at least 15 percent lower than SwiftUI, or a
  no-regression exception must be explicitly approved.
- Metal frame-drop p95 must not regress against SwiftUI/layer.
- Check main-thread time, CPU, GPU/frame pacing, Metal allocation churn,
  command-buffer pressure, and memory growth.

### 5. Backend Default Switch Decision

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

### 6. Simulator Reproof After Future Render/Input Patches

Run focused proof first, then 11-inch and 13-inch proof when a patch touches
render, input, playback, or timeline layout.

Required simulator surfaces:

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
