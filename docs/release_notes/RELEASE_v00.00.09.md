# Taption 00.00.09 (10)

- Release app version: `00.00.09`
- Document version: `00.00.09-ios`
- App build number: `10`

This candidate fixes the representative iPad subtitle reorder and edit-input
ownership regressions without changing project timing, source FPS, or export
semantics.

## Fixed

- Whole-segment move preview and the released-document commit now use the same
  resolved range. Every subtitle affected by a multi-step move becomes one
  replacement row with a black background, white text, and red outline; the
  stale normal row is hidden for the duration of the preview.
- The move gesture caches its visible-window membership at gesture start and
  updates only the changed retained rows while dragging.
- A live timeline subtitle editor owns the input surface ahead of stale
  responder registration. Entering edit mode cannot additionally mount the
  subtitle-list text input or rebuild a move-preview surface.

## Evidence status

- Release-version contract validation: pending candidate run.
- Focused simulator regression tests: pending candidate run.
- Serialized connected-device build: pending candidate run.
- Connected-iPad install and bundle readback: pending.
- Physical-device interaction observation: pending owner run with the
  representative subtitle project.
