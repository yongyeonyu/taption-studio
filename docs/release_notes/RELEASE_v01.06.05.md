# Taption 01.06.05 (637)

- Release app version: `01.06.05`
- Document version: `01.06.05-ios`
- App build number: `637`

## Edit-mode subtitle presentation

- Entering or retargeting subtitle editing now pins the active subtitle-editor
  row to the top instead of preserving a stale lower position or centering it
  above the software keyboard.
- The active editing segment covers any older retained GPU text before drawing
  its current editing surface.
- Timeline text remains top-aligned during the editing session, and the same
  subtitle can no longer appear simultaneously in retained and live text
  layers.

## Retained timeline synchronization

- Includes the build 636 retained-timeline refactor: every drag input frame
  publishes one exact project frame to the complete timeline surface set and
  hands the same frame to the AVPlayer scrub queue.

## Validation

- The final focused edit-mode, keyboard-navigation, retained-text and version
  test selection passed `199/199`.
- Version validation and the generic iOS build passed.
- The connected iPad install, launch and installed-app readback passed as
  `01.06.05 (637)`.
- Direct screen-pixel confirmation on the representative subtitle project
  remains pending; build/install/readback alone are not treated as visual
  behavior proof.
