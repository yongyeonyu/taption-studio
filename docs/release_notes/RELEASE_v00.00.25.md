# Taption 00.00.25 (26)

- Release app version: `00.00.25`
- Document version: `00.00.25-ios`
- App build number: `26`

This candidate replaces stale subtitle presentation ownership during
normal/edit-mode transitions and completes the retained whole-segment move
presentation. Source FPS, frame boundaries, subtitle timing, project data and
export output remain unchanged.

## Fixed

- Made the newest editor-mode generation the exclusive owner of the retained
  subtitle segment surface. The outgoing host is hidden synchronously, stale
  generations cannot reclaim ownership, and a remounted incoming host replays
  the active live-move packet before its first visible frame.
- Prepared the normal/edit presentation geometry before SwiftUI mounts the
  incoming branch, keeping one logical content width while changing only the
  viewport and offset. The new retained host therefore never seeds from the
  outgoing mode's width.
- Removed canonical move remnants at every zoom. Low-density rendering masks
  merged original strip ranges without even-odd overlap inversion, replacement
  nodes suppress canonical outlines, diamonds and arrows, and all affected
  move blocks use black fill, white text and the theme's destructive red
  outline.
- Restored canonical geometry through the committed presentation coordinator
  on cancel so the retained surface, density mask and SwiftUI fallback return
  together.
- Scoped the responder-replacement Hide shield to the exact outgoing owner.
  A newly authoritative editor responder can process the software-keyboard
  Hide action immediately without waiting for the outgoing remount grace.
- Moved allocation-heavy move diagnostics behind bounded sampling, included
  diagnostic preparation in the measured callback cost and retained anomaly
  and generation evidence outside the primary input path.

## Evidence status

- Static version, diff and Swift parse validation: required for this candidate.
- Focused `EditorTextInputNavigationControllerTests`,
  `SubtitleCommittedPresentationCoordinatorTests`,
  `TimelineSegmentSurfaceHostTests`,
  `EditorInputCallbackVisibilityContractTests` and
  `SubtitleFrameTrackGestureManagerTests`, plus the release checkpoint, with a
  fresh xcresult: required for this candidate.
- Serialized signed Release iOS build: required for this candidate.
- Connected iPad install and bundle version/build readback: required for this
  candidate.
- Physical representative-project observation of edit-mode round trips,
  explicit keyboard Hide and multi-segment reorder surfaces remains unproved
  until performed on the connected iPad.
