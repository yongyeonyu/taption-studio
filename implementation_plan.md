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

### 1. Build 64 iCloud Log Follow-Up

Status: completed for the default `swiftui` backend on `2026-06-24`; real iPad
reproof remains pending until a fresh device log is available.

Latest log:

- `/Users/u_mo_c/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260624-144635.txt`
- generated at `2026-06-24T05:46:35.979Z`
- app `01.00.15`, build `64`
- device `iPad`, iPadOS `26.5`
- automation session `784AE18F-DF3B-4138-B7CD-70FE5BD743D4`
- runtime backend `swiftui`

Observed evidence:

- `input_subtitle_boundary_handle` emitted `1678` samples during the session.
- Active boundary drag samples show frame-update gaps while crossing nearby
  segment boundaries:
  - arrow/single-edge drag gaps include about `384ms`, `303ms`, `225ms`,
    and `150ms`
  - diamond/paired-boundary drag gaps include about `317ms`, `208ms`,
    `178ms`, and `175ms`
- Keyboard hide repeatedly enters preservation paths in edit mode:
  - `keyboard_hide` count: `46`
  - `will_hide` count: `15`
  - preserved phases include `preserved_recent_timeline_focus_grace`,
    `preserved_pending_timeline_focus_acquisition`, and
    `did_hide_preserved_pending_focus_reacquisition`
  - suspicious case: `will_hide` starts with active/focused text input
    registration false, but the hide is still preserved by timeline focus
    reacquisition.

Plan-only decisions:

- Treated the iCloud log as the current next-work evidence surface.
- Patched the owner paths narrowed from the log and Jammini review.
- Keep this separate from the already completed TestFlight delivery proof.

### 2. Edit-Mode Boundary-Crossing Stutter

Status: completed for focused simulator proof on `2026-06-24`; real iPad
behavior proof remains pending.

User-visible symptom:

- In edit mode, dragging a subtitle segment boundary across or near another
  subtitle segment boundary can briefly hesitate.

Evidence from build `64` iCloud log:

- Boundary drag itself is routed and updating, but `drag_changed` samples have
  visible-size time gaps while the target frame moves through adjacent boundary
  regions.
- Large numbers of boundary reset samples suggest handle/chrome remount or
  boundary-control refresh churn may be contributing to the hesitation.

Primary owner candidates:

- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `ios/Taption/UI/Release/TimelineInputOverlayView.swift`
- `ios/Taption/UI/Release/TimelineRenderDiagnosticsView.swift`
- `ios/Taption/UX/Release/TimelineBoundaryHandleLayoutIdentity.swift`
- `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`

Completed changes:

- `SubtitleFrameTrackBlockCache` now keeps a stable base collection and applies
  active drag preview frame ranges on top, avoiding cache-key churn from every
  drag frame.
- Attached diamond handle keys stay stable during boundary drag by unioning base
  attached keys with preview attached keys.
- Boundary handle diagnostics now include `interaction_event_delta_ms` and
  `drag_changed_delta_ms`.

Completed proof:

- 11-inch and 13-inch focused simulator unit tests passed for cache preview
  reuse and stable attached diamond keys.
- 11-inch and 13-inch UI smoke passed for the default timeline edit
  interaction path, including end boundary handle drag.

### 3. Edit-Mode Keyboard Hide Not Completing

Status: completed for focused simulator proof on `2026-06-24`; real iPad
behavior proof remains pending.

User-visible symptom:

- In edit mode, hiding the software keyboard does not reliably complete.

Evidence from build `64` iCloud log:

- `keyboard_hide` repeatedly transitions through preservation phases while
  `editor_mode_kind=timeline` and `screen_mode=editor_text_editing`.
- Several `will_hide` entries report active/focused text input registration as
  false, but the subsequent hide is still preserved because pending timeline
  focus acquisition or recent timeline focus grace wins.
- The final transition reaches normal mode with keyboard height `0`, but still
  logs `did_hide_preserved` with `policy_preserve`, so the policy wording and
  state transition are currently ambiguous.

Primary owner candidates:

- `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
- `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift`
- `ios/Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift`

Completed changes:

- `finalizeKeyboardDismissIfNeeded()` now consumes pending explicit keyboard
  hide before recent/pending timeline focus preservation can return early.
- Existing focus-preservation behavior remains in place for navigation-driven
  transient hides.

Completed proof:

- 11-inch and 13-inch focused simulator unit tests passed for explicit hide
  finalization and refocus suppression.
- 11-inch and 13-inch UI smoke passed for timeline edit-mode keyboard hide
  dismissing edit mode.

### 4. iPad Install And Runtime Proof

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

### 5. Full Unit Target Async Harness Stabilization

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

### 6. Full-Scheme Launcher Harness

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

### 7. Future Render/Input Patch Reproof

Run whenever render, input, playback, timeline layout, or candidate flags change:

```bash
git diff --check
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
```

Then focused 11-inch and 13-inch proof for the touched owner path.

Required surfaces when relevant:

- edit-mode boundary crossing frame-gap proof
- edit-mode explicit keyboard hide completion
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
