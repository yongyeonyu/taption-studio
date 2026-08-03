# Taption 00.00.24 (25)

- Release app version: `00.00.24`
- Document version: `00.00.24-ios`
- App build number: `25`

This candidate retains the speaker projection, adaptive subtitle runway and
iCloud diagnostics transfer delivered by 00.00.23. It adds responder-boundary
protection and generation-correlated diagnostics for the remaining subtitle
move and normal/edit-mode transition defects. Source FPS, frame boundaries,
subtitle timing, project data and export output remain unchanged.

## Fixed

- Kept one authoritative text-input surface for the active subtitle edit
  target. Internal same-segment responder replacement and retained-row
  remounts cannot be classified as an explicit software-keyboard Hide action.
- Preserved a responder-confirmed Hide token across the teardown callback so
  the explicit Hide path can end editing once without letting stale focus
  callbacks re-enter edit mode.
- Correlated editor-mode state, layout route, viewport geometry, retained-host
  identity and render-clock presentation generation in device diagnostics.
  This distinguishes a stale previous-mode host from a current host rendered
  with incomplete text or mismatched geometry.
- Correlated subtitle-move mutation, live generation, canonical-hidden IDs,
  preview span and retained-surface application. Diagnostics now expose stale
  snapshot suppression and affected segments that fall outside the live
  replacement span without changing the protected reorder semantics.
- Kept the current bounded timeline cache, shared frame transform and exact
  document commit path unchanged while the new diagnostics run outside the
  primary visible mutation path.

## Evidence status

- Static version, diff and documentation validation: required for this
  candidate.
- Focused `EditorTextInputNavigationControllerTests`,
  `TimelinePresentationContextEquatableTests`,
  `EditorInputCallbackVisibilityContractTests`,
  `SubtitleFrameTrackGestureManagerTests`, `TimelineSegmentSurfaceHostTests`
  and release checkpoint execution with a fresh xcresult: required for this
  candidate.
- Serialized signed iOS build: required for this candidate.
- Connected iPad install and bundle version/build readback: required for this
  candidate.
- Physical `testPhysicalDeviceTimelineTouchKeyboardEditProof` execution and
  representative-project observation of explicit keyboard Hide, edit-mode
  round trips and subtitle reorder canonical/live surfaces: unproved until
  executed on the connected iPad.
