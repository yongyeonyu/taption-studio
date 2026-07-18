# RELEASE v01.03.24

Release app version: `01.03.24`
Document version: `01.03.24-ios`
App build number: `356`

Status: `OWNER_UI_BATCH_B_C_PLUS_SCROLL_DEVICE_FIX` / `B1_B2_DEVICE_BLOCKED` / `NOT_UPLOADED`

## Scope (owner batch: dex-owner-keyboard-ui-batch-355, full-execution follow-up)

Owner directed FULL execution of the UI batch (B1–B8) plus the appended
edit-mode layout section (C1–C3) and the physical-log-proven scroll /
row-selection failure (A7/A8), building on `01.03.23 (355)`. The v353 direct
device log outranks source-policy assumptions, so A7 is implemented as a real
retention fix rather than assumed-covered.

### A7 — manual subtitle-list scroll keeps edit mode + keyboard (device: `playback-stop-diagnosis-20260718-122445`)

Root cause: scrolling the subtitle list virtualizes the focused row out of the
materialized `ScrollView`/`ForEach` window, dismantling its `UITextView`. With no
retention responder armed, `unregisterDismantledTextView` fell through to the
no-preservation branch and the trailing keyboard-will-hide was classified as an
explicit user hide (`isUserInitiatedKeyboardHide` had no scroll shield), so edit
mode exited.

Fixes:
- feat(keyboard): `EditorTextInputNavigationController.noteSubtitleListScrollActivity()`
  / `hasRecentSubtitleListScroll(maximumAge:)` + a 0.4s
  `subtitleListScrollRetentionMaximumAge` shield (twin of the boundary-jump /
  preserving-touch shields).
- `SubtitleEditorPanelView` notes each MANUAL scroll movement
  (`scrollDriver.isManualScrollActive`) via a new `onSubtitleListScrollActivity`
  callback wired to the controller.
- `unregisterDismantledTextView` gains a `hasRecentSubtitleListScroll()` branch
  that claims keyboard retention on a scroll-driven dismantle
  (`text_view_dismantled_subtitle_scroll_preserved` log).
- `KeyboardNavigationOverlayPolicy.isUserInitiatedKeyboardHide` gains a
  `hasRecentSubtitleListScrollRetention` shield; both call sites
  (`EditorCanvasView` + `EditorCanvasView+Keyboard`) pass it. A scroll-driven
  transient hide is no longer misread as a user hide (contract item 7).

### A8 — another-row tap transfers focus without normal-mode transition (verified, no code change)

Confirmed against source that tapping a DIFFERENT row while editing routes
`SubtitleEditorTapGesturePolicy.intent(...) == .beginTextEditing` →
`onBeginTextEditing` → `beginSubtitleTextEditingCommon`, which sets `editorMode`
directly to the new editing target and preserves the keyboard; the `.select`
(normal-mode dismiss) branch is only reached when there is NO active session.
Existing tests already lock this (`singleTapOnSubtitleTextTransfersEditingWhenAnotherSessionIsActive`,
`doubleTapDuringASessionRetargetsEditing`, `timeTagAccessoryTransfersEditingWhenAnotherSessionIsActive`).

### B3 — recent-project identity
Recent cards now show the PROJECT FILE display name (basename, extension
stripped) instead of the linked video filename, matching the Projects browser
(`ContentViewModel+FCPXMLSave` `recordProject(displayName:)`).

### B4 — Projects open dialog restyle + lazy cached thumbnails
`ProjectBrowserView` restyled to the standard dialog archetype
(`darkPopupSurface` + square `accentPrimaryBorder`, per-row cards). New
`ProjectThumbnailProvider` (`NSCache`-backed, bounded 144×81 `AVAssetImageGenerator`
poster, in-flight coalescing, off-actor decode) drives `ProjectCardThumbnailView`;
missing/unreadable/`ph://` media or decode failure falls back to the
`doc.text.fill` icon. `projectBrowserEntries` populates `videoPath` best-effort via
`ProjectBrowserVideoPathResolver` (reads the project sidecar's
`project_graph_clips[].sourceURL`, mtime-cached).

### B5 — initial timeline zoom
Every project open now seeds the triangle zoom preset regardless of the saved
viewport zoom, via `TimelineZoomState.triangleZoomScale(totalDuration:visibleSeconds:)`
(the pure value behind `setVisibleDuration`) at the workspace-restore point. Zoom
is pure viewport state; subtitle/media timing is untouched.

### B6 — badges
- B6a: the video-player lower-left time/frame badge (`PlaybackPositionBadgeView`)
  now hugs its text (removed the fixed 82/98×30 top-leading box; `fixedSize` +
  6/3 padding), eliminating the excess right/bottom footprint.
- B6b: the timeline time/frame badge attaches immediately to the RIGHT of the
  playhead tail (`PlayheadUnifiedOverlayPlacementPolicy` normal + time-only
  branches flipped to `x + playheadGap`, subtitle preview reflowed to its right).
  `PlayheadTimeFrameWidget` already carried the compact metrics.

### B7 — subtitle editor row background
The alternating / gap / overlap fill now reaches the panel's physical leading
edge (through the gutter before the time tags) via the same
`-selectionChromeLeadingOverflow` compensation the selection chrome uses.

### B8 — multiline subtitle row
Multiline text increases ROW HEIGHT only; the Del button now follows the row
height (new opt-in `OutlineButton.fillsAvailableHeight`, default false elsewhere)
while its width stays the intrinsic one-line "Del" width. Marker/warning columns
keep their fixed reserved-width alignment.

### C1/C2/C3 — edit-mode landscape layout (owner reference 12.52.03)
`EditorFrameLayout+LandscapeEditing` percent-rect changes:
- C1 video widget bottom anchored to the waveform-bottom line
  (`landscapeEditingSegmentStripTopY` = 61% up from keyboard top; default =
  max height above it; the `ㄴ` handle re-anchors to the new bottom-left corner
  and still reduces height).
- C2 zoom/special control column raised so its top reaches the same
  segment-strip-top line (specialButtons `maxY 70→51`, zoomWidget `70…80→51…61`).
- C3 main transport widened (`landscapeEditingMainPlaybackHalfWidth 18→24`) so the
  full eight-button `transportReservedWidth` renders un-truncated, centered on the
  touchpad midline with its right edge left of `controlMinX`.

### Focused regression coverage added/updated
- `KeyboardUserInitiatedHidePolicyTests`: new scroll shield param + arm/short-window test.
- `PlayheadVisualStateTests`: `timeFrameWidgetPlacementStaysRightOfPlayheadWhenSpaceAllows` (B6b contract flip).
- `EditorFrameLayoutTests`: updated expected rects for the C geometry.

## B1 / B2 — device-blocked (NOT in this build), precise pointers

These two need the RENDERED pixels to target correctly; shipping a blind guess
would risk cropping media (B1) or regressing load-bearing separator masks (B2).
Recommend a Dex device screenshot pass to pin them, then a fast KPD follow-up.

- **B1 default player geometry** — the left blank band is a consequence of
  `VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect` right-aligning a
  HARD-CODED 16:9 stage (`videoAspectRatio = 16/9`) inside a container whose width
  `makePadLandscapeLayout` also sizes for 16:9. A true fix (no crop) requires
  plumbing the ACTUAL source aspect ratio into `EditorWidgetLayout+PadLandscape`
  and the viewport policy so the container hugs the video. The stray vertical line
  above the Canvas bar lives in `EditorPanelBoundaryLayer`'s vertical divider;
  its exact above-bar extent needs on-device identification.
- **B2 panel separators** — the canonical metric already exists
  (`EditorTopChromePresentation.interWidgetDividerThickness` + `palette.divider`,
  used by `EditorPanelBoundaryLayer`). The mismatched (yellow) line vs the
  reference (red) could not be identified from source alone because the candidate
  boundaries include load-bearing `panelBackground` masking lines in
  `VideoTimelinePanels` (explicit 삭제 금지 guards) whose 1px Y offset vs the
  canonical divider is the likely culprit. Needs a device screenshot to point the
  canonical metric at the exact draw site without regressing the masks.

## Verification
- KPD: generic iOS build PASS (exit 0, 0 errors) after the batch; version gates
  `01.03.24 (356)` ×8 marketing / ×8 build + `AppVersion`.
- Dex: focused selectors (`KeyboardUserInitiatedHidePolicyTests`,
  `SubtitleEditorTapGesturePolicyTests`, `PlayheadVisualStateTests`,
  `EditorFrameLayoutTests`, `PlaybackStopCaretRestorePolicyTests`) + generic/device
  build + iPad install/readback `com.taption.app 01.03.24 (356)`, then device
  observation of A7 (scroll keeps edit mode/keyboard), B3–B8 visuals, and C layout
  against the owner screenshots. Do NOT run full `TaptionTests` (`Import.swift:677`
  retained crash).
