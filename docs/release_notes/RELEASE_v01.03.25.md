# RELEASE v01.03.25

Release app version: `01.03.25`
Document version: `01.03.25-ios`
App build number: `357`

Status: `OWNER_UI_357_FAST_FOLLOW_B1_B2_C_XCUI` / `NOT_UPLOADED`

## Scope (owner batch: dex-owner-ui356-fast-follow-357)

Fast-follow that closes the two `01.03.24 (356)` device-blocked items (B1, B2),
completes the edit-mode layout section (C), and replaces the obsolete visual XCUI
expectation while adding the missing scroll/row-transfer behavior proof. The 356
owner captures/xcresult were used to confirm the B1/B2 draw sites and the real
edit-mode frame relation instead of re-deferring.

### C — edit-mode video bottom anchored to the REAL rendered waveform bottom

356 anchored the video widget bottom to `landscapeEditingSegmentStripTopY`, a flat
`0.38` percent line (`80 − 0.38·50 = 61%`). The child timeline stack actually
renders its waveform with `landscapeEditingWaveformHeight = min(max(54, h·0.38),
h − 72)` — a point value with a 54pt waveform floor and a 72pt global-segment
floor the flat percentage cannot express — so on short stacks the video ended well
above (or below) the real waveform bottom (owner: ~150px early).

Fixes:
- `EditorFrameLayout.landscapeEditingWaveformHeight(forTimelineStackHeight:)` is now
  the single canonical source of the rendered waveform-bottom line; the landscape
  edit-mode timeline-stack view delegates to it (was a private copy of the formula).
- `EditorFrameLayout.landscapeEditing(...)` re-anchors the `videoPlayer` bottom, the
  `zoomWidget` cap top and the `specialButtons` (control column) top to
  `timelineStack.minY + landscapeEditingWaveformHeight(stackHeight)` — an exact
  derived frame relation, not a copied fraction. The video top, all X extents, the
  centered eight-button transport and the no-overlap invariant are preserved; the ㄴ
  handle re-anchors automatically (it reads the video slot's bottom-left corner).
- Test: `landscapeEditingAnchorsVideoBottomToClampedWaveformBottomNotFlatPercent`
  forces the clamp and asserts the video/zoom/control-column follow the real line
  (differing from the flat percent by >1pt) with no overlaps. Existing unclamped
  exact-frame cases are unchanged (same 76px waveform).

### B1 — full source frame with no crop and no left blank band

The hard-coded 16:9 right-aligned host pillarboxed a non-16:9 source inside a 16:9
stage, leaving the reported left blank band inside the video-player widget.

Fixes:
- `VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(...)` takes the loaded
  `sourceSize` and sizes the container to the source aspect-fit rectangle
  (`resolvedSourceAspectRatio`, 16:9 fallback for unloaded/zero/non-finite), still
  clamped to the widget width (letterbox, never crop).
- `EditorWidgetLayoutBuilder.makePadLandscapeLayout(...)` default video widget width
  = `displayHeight × resolvedPadLandscapeVideoAspectRatio(sourceAspectRatio)` so the
  default split hugs the media frame instead of a 16:9 stage; threaded through
  `specs(...)` / `padLandscapeLayout(...)` and wired from `EditorCanvasView`
  (`loadedVideoSourceAspectRatio`). Overlay, Canvas/Adjust chrome, resize handle and
  hit targets are unchanged.
- Stray header vertical rule: `EditorPanelBoundaryLayer`'s center divider now starts
  below the top menu-bar band (`topReservedHeight + topMenuBarHeight`, height
  `topHeight − topMenuBarHeight`) so it no longer runs up alongside the Canvas bar
  as a stray rule interrupting the unified menu bar. The interactive split/scroll
  rail (`EditorLayoutSplitHandleLayer`) is a separate layer and is untouched.
- Tests: portrait/landscape/square/invalid source cases for the container and the
  pad-landscape default width, plus the boundary-layer header-band pinning.

### B2 — canonical horizontal dividers

- (2a) subtitle-editor bottom / timeline top: `WaveformPanelView` reserved only 1px
  for a boundary line drawn at `interWidgetDividerThickness` (2pt), overflowing the
  stack by 1px and reading as an offset double rule. It now reserves the full
  canonical thickness so the line lands exactly on the shared boundary.
- (2b) waveform/global-segment bottom / touch-surface top: the boundary read as the
  touch surface's near-identical `touchWidgetBorder` (white 0.12) @ 1pt. A canonical
  `palette.divider` (white 0.14) @ `interWidgetDividerThickness` line is now drawn at
  the shared boundary, on top of the surface-outline top edge (no offset double
  rule). The do-not-delete `panelBackground` segment masks are preserved.
- Test: `uiBatch357CanonicalHorizontalDividersStayPinned`.

### XCUI — current edit-mode contract + scroll/row-transfer proof

- `testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext`
  no longer expects the retired `button.trackpad.special.next`. The edit-mode special
  widget owns only backspace / space / cursor-left / cursor-right; navigation is on
  the main transport, so rapid-next now drives `button.video.nextCut` (paced past the
  0.13s boundary-jump throttle) and the test asserts the special-next button is
  absent. Keyboard / cursor / diamond-drag coverage is kept.
- New `testLandscapeEditModeScrollVirtualizesFocusedRowThenRowTapTransfersKeepingKeyboard`
  scrolls the subtitle list until the focused row virtualizes, asserts edit mode +
  keyboard survive with no hide/recreate, then taps another visible row and confirms
  editing transfers without a keyboard hide/recreate (A7 device-contract regression).

## Validation

- `Scripts/validate_version.sh`: PASS (`01.03.25`).
- Generic iOS build: see handoff.
- Focused Swift Testing + device build/install/readback + device XCUI: delegated to
  Dex (full `TaptionTests` remains blocked by the retained `Import.swift:677` crash;
  only focused tests were added/updated).

## Remaining device-only gates

- Owner-visible confirmation on device that B1 removes the left band for a non-16:9
  source with no crop, B2 dividers read as one canonical line, and the C edit-mode
  video bottom sits exactly on the waveform bottom.
- Physical XCUI execution of the updated + new landscape edit-mode tests (356
  physical run was blocked by `Timed out while enabling automation mode`).
