# Taption Metal Timeline Optimization Goal

## Purpose

Taption's editor must feel light, immediate, and smooth on real iPad hardware.
The active goal is to finish the timeline/editor 2D migration toward a
Metal-backed render path while preserving the current UI, UX, feature behavior,
keyboard behavior, save/ad/project behavior, import/export behavior, VAD cache
behavior, and playhead center-lock behavior.

This file is now the active execution protocol only. Completed patch logs were
removed from this file. Historical proof remains in `docs/test_result.md`, git
history, result bundles, device logs, and release notes.

## Active Goal Protocol

Goal name:

`Taption Metal Timeline Responsiveness And Real iPad Validation`

Goal target:

- Keep normal mode and edit mode on the same rendering/input path.
- Keep SwiftUI fallback available through `AISS_TIMELINE_RENDER_BACKEND=swiftui`.
- Move dense timeline visuals and input routing toward Metal-backed ownership.
- Minimize CPU work during playback, scrub, boundary drag, diamond drag,
  segment move, waveform scrub, zoom, and global-canvas movement.
- Prove simulator and real-device behavior separately.
- Do not claim ProMotion smoothness until the connected iPad proof passes.

Start every continuation with:

```bash
git status --short --branch
ios/Scripts/jammini_watchdog.sh --status
```

Continuation rules:

1. Resume from the first unfinished item in `Remaining Work`.
2. Apply one narrow patch at a time.
3. Preserve visible UI/UX and product behavior unless the user explicitly
   approves a visible change.
4. Produce the smallest focused proof first.
5. If rendering, input, playback, timeline layout, or packet cadence changes,
   run 11-inch and 13-inch simulator proof.
6. Treat connected iPad proof as separate from simulator proof.
7. Record only current blockers, remaining work, rejected risk, and real-device
   proof boundaries in this file.
8. Record concrete tests, builds, installs, and metrics in `docs/test_result.md`.
9. Commit and push only when the user asks for that closeout.

## Non-Negotiable Guardrails

- Do not change visible UI/UX without explicit approval.
- Do not add, remove, rename, or redesign product features.
- Do not change user-visible app copy unless explicitly requested.
- Preserve normal-mode/edit-mode separation.
- Preserve text editing focus, keyboard behavior, popups, overlays, save,
  autosave, ad gating, project restore, subtitle import/export, VAD cache, and
  recent-project behavior.
- Preserve playhead center-lock during playback in both normal mode and edit
  mode.
- Preserve gray subtitle borders, gap visuals, boundary arrows, diamond
  handles, restored-last-edited marker, playhead line, playhead tail, and
  playhead handle visibility.
- A simulator pass does not prove real iPad smoothness.
- Stale app-container logs do not prove the current build.

## Rollback And Fallback Protocol

- If Metal produces blank frames, drawable errors, clipped playhead visuals,
  missing segment borders, missing gap handles, stalled playback visuals,
  broken first-touch routing, or keyboard/focus regressions, keep Metal
  feature-flagged and fall back to `AISS_TIMELINE_RENDER_BACKEND=swiftui`.
- If the UIKit input overlay causes missed taps, second-tap-only starts, wrong
  hit targets, keyboard regressions, or stale preview state, disable
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY` while keeping the SwiftUI gesture fallback.
- Do not remove SwiftUI fallback until a separate release has proven Metal as
  the default backend on simulator and real iPad.
- Any patch that worsens 11-inch, 13-inch, or real iPad proof must be reverted
  or left behind a disabled flag before continuing.

## Rejected Anti-Patterns To Avoid

These are not active work items. They are retained to avoid repeating previous
regression-producing experiments.

- Do not reintroduce Metal pipeline prewarm, direct draw-loop merging, or
  geometry/vertex normalization changes without fresh 11-inch, 13-inch, and
  real iPad proof.
- Do not treat log-directory caching, extra diagnostic logging, active-subtitle
  presentation precomputation, or overlay pre-mounting as safe performance wins
  without metric proof.
- Do not switch the default backend based on simulator 0-drop results alone.

## Current State

- Metal-backed rendering exists behind feature flags for dense timeline
  primitives, including subtitle chrome, playhead primitives, waveform/VAD
  primitives, ruler/handle/diamond/arrow primitives, and global-canvas
  primitives.
- Metal is still not the public default backend.
- SwiftUI fallback must stay available.
- Simulator coverage has been broadened for playback metrics, repeated input
  smoke, normal-mode waveform/zoom, and background/foreground lifecycle.
- Real iPad validation is not complete.
- Current connected-iPad install proof exists for Taption `01.00.15 (63)`, but
  launch proof is blocked by physical device lock state.

## Real iPad Proof Boundary

Latest connected-device boundary:

- Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- App installed: Taption `01.00.15 (63)`
- Install logs:
  - `ios/Reports/Logs/device-build.log`
  - `ios/Reports/Logs/device-install.log`
- Launch log:
  - `ios/Reports/Logs/device-launch.log`
- Current blocker:
  - Launch was denied because the physical iPad was locked:
    `Unable to launch com.taption.app because the device was not, or could not
    be, unlocked.`
- Copied logs:
  - `ios/Reports/Automation/20260623-211935-ipad-metal-optimize-locked-install-*`
- Important boundary:
  - The copied app/input logs are stale previous-run logs and show
    `render_backend="swiftui"`. They are container-visibility proof only, not
    current Metal, 120Hz, Apple Pencil, ProMotion, playback, or drag proof.

## Remaining Work

### 1. Real iPad Launch And Fresh Log Capture

Goal: install, launch, and capture fresh logs from the connected iPad after the
device is unlocked.

Required proof:

- Launch Taption on the connected iPad.
- Capture fresh app/input logs after launch.
- Confirm `app_launched` timestamp is newer than the install.
- Confirm the intended backend and flags are visible in fresh logs.
- Confirm copied logs are not stale previous-run logs.

Preferred launch flags for Metal default-candidate proof:

```bash
AISS_TIMELINE_RENDER_BACKEND=metal
AISS_TIMELINE_DIAGNOSTICS_LOGGING=1
AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1
AISS_TIMELINE_ON_DEMAND_HANDLES=1
AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS=1
AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=1
AISS_DISABLE_SYSTEM_VOLUME_BRIDGE=1
```

### 2. Real iPad 120Hz Playback Smoothness

Goal: prove playback movement is smooth on the real iPad, not just in simulator.

Required proof:

- Fresh real iPad playback run.
- `display_hz` reports 120 when available.
- Playback frame-drop p95 is at or below one 120Hz frame budget where measured
  (`8.33ms` target on 120Hz displays).
- Playhead remains center-locked.
- Playhead tail and handle are not clipped during playback.
- Waveform and subtitle segments move smoothly during playback.
- Normal mode and edit mode both pass the same visual/cadence expectations.

If this fails, investigate in this order:

1. Playback tick cadence and display-link scheduling.
2. Render packet churn during active-subtitle transitions.
3. Main-thread logging, diagnostics, and selection-sync outliers.
4. Metal vertex-buffer rebuild frequency.
5. Waveform/VAD primitive rebuild and allocation churn.
6. AVPlayer/video-layer interference with timeline invalidation.

### 3. Real iPad First-Touch And Pencil Responsiveness

Goal: prove Apple Pencil/touch first contact shows immediate preview and routing.

Required proof:

- Apple Pencil or direct touch first-contact preview appears on first contact.
- Boundary drag preview starts without a second tap.
- Diamond drag preview tracks the finger/Pencil without visible lag.
- Segment move preview remains render-only until commit.
- Global-canvas drag preview and commit remain split.
- Normal mode and edit mode both pass.

Measure or log:

- `touch_began_to_preview_ms`
- `touch_began_to_commit_ms`
- routed target type: boundary, diamond, segment, playhead, global canvas
- dropped unsafe keyboard/focus events during drag

Target:

- Apple Pencil/touch preview p95 should be at or below `16.7ms`.

### 4. Real iPad CPU/GPU/Instruments Pass

Goal: prove Metal is actually lighter on real hardware.

Required proof:

- Compare `swiftui`, `layer`, and `metal` on the connected iPad when possible.
- Metal CPU p95 must be materially lower than SwiftUI before default switch.
- Target real-iPad CPU gate: Metal CPU p95 at least 15 percent lower than
  SwiftUI for the same workload, or explicitly documented as a no-regression
  exception approved by the user.
- Metal frame-drop p95 must not regress against SwiftUI/layer.
- Instruments or equivalent device profiling should check:
  - main-thread time
  - CPU utilization
  - GPU/frame pacing
  - Metal allocation churn
  - command-buffer pressure
  - memory growth during playback and repeated drag

### 5. Backend Default Switch Decision

Goal: decide whether Metal can become the default timeline backend.

Metal can become default only when all gates pass:

- 11-inch simulator playback/input proof passes.
- 13-inch simulator playback/input proof passes.
- Real iPad playback proof passes.
- Real iPad first-touch/drag proof passes.
- Real iPad CPU/GPU proof shows a real win or at least no user-visible
  regression.
- Normal mode and edit mode both pass.
- Save/ad/project/import/export/VAD/autosave behavior is unchanged.
- SwiftUI fallback remains available and tested.

Until all gates pass:

- Keep `.swiftui` as the public default.
- Keep `.metal` feature-flagged.
- Continue patching the next measured bottleneck.

### 6. Simulator Reproof Required After Any New Render/Input Patch

Run focused proof first, then 11-inch and 13-inch simulator proof when the patch
touches render, input, playback, or timeline layout.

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

### 7. Regression Checklist

Recheck these whenever the default candidate or input overlay changes:

- playhead center lock in normal mode
- playhead center lock in edit mode
- playhead tail visibility during playback
- gray subtitle borders and silent-gap borders
- boundary arrows and diamond handles around silent gaps
- restored-last-edited red marker
- selection/highlight/editing cursor sync
- save popup/ad flow
- project save/load and recent project restore
- VAD cache restore from project
- 4-frame-or-shorter silence auto-attach behavior
- subtitle export and video export behavior
- keyboard focus retention and explicit keyboard hide
- video info popup

## Useful Commands

Connected device:

```bash
cd ios && Scripts/list_test_devices.sh
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-metal-optimize Scripts/collect_device_automation_log.sh
```

Focused validation:

```bash
cd ios && Scripts/validate_version.sh
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -quiet
```

## Final Acceptance Criteria

The optimize goal is complete only when:

- Metal default-readiness gates pass.
- Real iPad 120Hz playback proof passes.
- Real iPad first-touch and drag proof passes.
- Real iPad CPU/GPU profiling does not show a blocking regression.
- Normal mode and edit mode remain behaviorally unchanged.
- SwiftUI fallback remains available.
- `docs/test_result.md` contains the concrete final proof.
- The user approves the final default-backend decision.
