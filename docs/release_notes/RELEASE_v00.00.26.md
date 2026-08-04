# Taption 00.00.26 (27)

- Release app version: `00.00.26`
- Document version: `00.00.26-ios`
- App build number: `27`

This candidate stops keyboard notifications from remounting the
normal/editing presentation branch and keeps the typed-Hide withhold alive
through the exit teardown. Source FPS, frame boundaries, subtitle timing,
project data and export output remain unchanged.

## Fixed

- Held the measured software-keyboard collapse for a one-second settle
  window while an editing session is alive, no explicit hide is pending and
  no hardware keyboard is active. UIKit's responder-replacement hide cycle
  (498→0→498, including did-hide) no longer flips `editorUIMode` back to
  normal mid-session, so one pencil entry no longer creates a chain of
  extra retained subtitle hosts under a single store generation. An explicit
  Hide keeps today's immediate zeroing, and a keyboard that genuinely stays
  away still restores the normal layout one settle window later.
- Carried the explicit-hide state through the focus-context `.none`
  teardown's navigation-controller clear, matching the did-hide finalize
  and the editing→normal transition. The typed-Hide session withhold now
  survives the teardown, so keyboard retention cannot re-claim first
  responder and re-summon the dismissed keyboard during the exit.
- Stopped a dismantled retained subtitle host's later window-detach event
  from resurrecting its diagnostic host-registry entry, restoring
  `registered_subtitle_host_count` and `coexisting_surface_ids` as usable
  exactly-one-authoritative-host evidence.

## Evidence status

- Static version, diff and Swift parse validation: required for this
  candidate.
- Focused `EditorTextInputNavigationControllerTests`,
  `SubtitleCommittedPresentationCoordinatorTests`,
  `TimelineSegmentSurfaceHostTests`,
  `EditorInputCallbackVisibilityContractTests`,
  `SubtitleFrameTrackGestureManagerTests`, `EditorUIModeTests` and
  `EditorExplicitKeyboardHideStickinessTests`, plus the release checkpoint,
  with a fresh xcresult: required for this candidate.
- Serialized signed Release iOS build: required for this candidate.
- Connected iPad install and bundle version/build readback: required for
  this candidate.
- Physical representative-project observation of edit-mode round trips
  (no editing→normal→editing bounce inside one store generation), explicit
  keyboard Hide with no keyboard re-show, and multi-segment reorder
  surfaces remains unproved until performed on the connected iPad; compare
  against the build-26 baseline in
  `ios/Reports/20260804-p0-editmode-keyboard-churn-diagnosis/`.
