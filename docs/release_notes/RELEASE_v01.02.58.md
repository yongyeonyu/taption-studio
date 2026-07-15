# RELEASE v01.02.58

Release app version: `01.02.58`
Document version: `01.02.58-ios`
App build number: `290`

Status: `PENDING_DEVICE_VALIDATION` / `DO_NOT_MERGE_UNTIL_VALIDATED` / `NOT_UPLOADED`

## Changes

- Replaces the v289 O2 PreferenceKey bridge with explicit presentation-state
  ownership: VideoPlayerPanelView reports every canvas-settings popover
  open/close transition through a direct callback that updates the
  EditorCanvasView playhead-widget suppression state.
- Moves the canvas-settings `Apply All` action out of the scroll content into a
  pinned popover footer so it is reachable without scrolling on compact
  layouts (v289: initial `isHittable=false`).
- Adds accessibility identifiers `widget.playhead.time_frame` /
  `widget.playhead.subtitle_preview` as the UI seam proving the widgets hide
  while the canvas settings panel is open and restore after dismissal.
- Adds `testCanvasSettingsPopoverSuppressesPlayheadWidgetsUntilDismiss`
  covering: widgets present → open → widgets absent → Apply All hittable →
  dismiss → widgets restored.
- S (Home Exit) is intentionally unchanged in this build: no public UIKit API
  moves the app out of the foreground; realizability escalated to the owner
  via the action-item lane per the v289 follow-up instruction.

## Validation

- build-unverified at commit time; Dex build-gates and device-verifies.
- Planned gates: focused unit tests, generic builds, connected-iPhone compact
  canvas-settings UI test, iPad orientation gates separately.
