# Taption Active Implementation Plan

This file tracks only open implementation and validation work.

Completed patch logs were removed from this file. Historical evidence belongs in
`docs/test_result.md`, result bundles, device logs, release notes, and git
history.

## Start Of Turn

Run:

```bash
git status --short --branch
ios/Scripts/jammini_watchdog.sh --status
```

Guardrails:

- Keep visible UI/UX unchanged unless the user explicitly approves a visible
  change.
- Preserve normal/edit mode behavior, keyboard/focus behavior, save/ad/project
  behavior, import/export behavior, VAD cache behavior, and playhead
  center-lock behavior.
- Keep simulator proof separate from real iPad proof.
- Do not commit, push, archive, or TestFlight without user approval.

## Active Work

### 1. iPad Install And Runtime Proof

Status: blocked by device availability.

Next action when the iPad is available:

```bash
cd ios && Scripts/list_test_devices.sh
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

Required proof:

- latest build installs on the connected iPad
- Taption launches
- fresh app/input logs are captured
- user-reported segment length, diamond boundary, whole-segment move, and
  playhead-tail visuals are checked on device

### 2. Full Unit Target Async Harness Stabilization

Status: patch present, full target proof still open.

Purpose: remove remaining `TaptionTests` full-target flakes without changing
production behavior.

Preserved behavior:

- no production code changes
- keyboard retention delay constants unchanged
- waveform async loader runtime logic unchanged

Remaining validation:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  '-only-testing:TaptionTests/EditorTextInputNavigationControllerTests/boundaryDragKeyboardPreservationBlocksHideFinalizationUntilRelease()' \
  '-only-testing:TaptionTests/EditorTextInputNavigationControllerTests/staleBoundaryDragReleaseDoesNotClearNewSameSegmentDrag()' \
  '-only-testing:TaptionTests/EditorTextInputNavigationControllerTests/gapKeyboardRetentionInputKeepsKeyboardAliveUntilRealTextFocusStarts()' \
  '-only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests/testCancelledSharedInflightSpeechExtractionDoesNotPopulateCache' \
  -quiet
```

If focused proof passes, run:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  '-only-testing:TaptionTests' \
  -quiet
```

Then repeat the target split on `iPad Pro 13-inch (M5)` if the 11-inch gate
passes.

### 3. Full-Scheme Launcher Harness

Status: blocked by Xcode launcher/result-bundle behavior.

Known blocker:

- broad full-scheme attempts repeatedly hit `IDELaunchParametersSnapshot` /
  result-bundle issues and did not produce reliable summaries.

Current rule:

- Keep P0 behavior proof on focused 11-inch/13-inch result bundles.
- Do not treat full-scheme failure as product behavior failure until the harness
  itself is isolated.

Remaining validation goal:

- find a stable full-scheme invocation or keep split target proof as the
  accepted gate for this batch.

### 4. Future Render/Input Patch Reproof

Run whenever render, input, playback, timeline layout, or candidate flags change:

```bash
git diff --check
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
```

Then focused 11-inch and 13-inch proof for the touched owner path.

Required surfaces when relevant:

- boundary handle repeated drag
- diamond repeated drag
- whole-segment move
- playhead tail/handle visibility
- 60-second playback metric
- global canvas scrub
- waveform scrub
- normal-mode waveform plus zoom
- background/foreground resume

## Current Safe Candidate Flags

The connected-device Metal candidate must keep the live-model drag path by
default:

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

Only enable UIKit subtitle-track overlay together with explicit Metal
boundary-handle chrome in a separate experiment:

```bash
AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1
AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1
```
