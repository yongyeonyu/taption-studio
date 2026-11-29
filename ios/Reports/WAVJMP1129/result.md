# WAVJMP1129 — clip waveform drag-release threw the playhead to the start

Owner report 2026-11-29: dragging across a clip's waveform segment and
releasing moved the playhead to the very front.

## Cause (source)

- The clip body in `ios/Taption/UI/Release/NLEClipStripView.swift` is a
  `Button { onSelectClip(block.id) }` with a high-priority `SpatialTapGesture`
  and a simultaneous body pan (`clipBodyPanGesture`).
- A short tap is consumed by the tap gesture (which selects without seeking).
  A drag fails the tap, so on release inside the clip the Button action fires.
- `onSelectClip` → `WaveformPanelView` → `focusNLEClip`
  (`ContentViewModel+NLEMulticlip.swift`) → `seek(toFrame: clip.timelineStartFrame)`.
  On the first clip that is frame 0.
- Competing cause considered: the scrub overlay re-attaching mid-drag and
  committing `.cancelled` at `.zero` (`TimelineViewportCanvas.didMoveToWindow`).
  The device negative/positive pair below separates them: only the Button
  route is switched by the fix.

## Current diagnosis (supersedes the single-cause reading above)

1. Main cause: the waveform canvas scrub takes the same drag as the clip
   body. Its anchor came from `layout.frame(atViewportX: playheadScreenX)`,
   which the UIKit coordinator received at its last SwiftUI update and which
   could trail a seek (the 04:45 run: anchor about 0 while the playhead was at
   1350; the 04:01 run: anchor 1350). Its release commit then landed near the
   start and could win over the clip body pan.
2. Secondary cause: the clip body Button action's seek to the clip start.
3. Correction to an earlier note: `touchExclusionRects` is not diagnostics
   only. `TouchView.point(inside:)` returns false inside them, so a touch
   there never reaches the canvas scrub. The rects are built from the same
   possibly stale layout, so they can miss the clip under the finger.

## Fix (owner choice "둘 다 적용", 2026-11-29)

- Live anchor: `TimelineViewportCanvas` takes `liveScrubAnchorFrame`
  (`WaveformPanelView` → `EditorCanvasView+TimelinePanelWidgets.swift` passes
  `onTimelineInteractionAnchorFrame`, the model frame the trackpad already
  uses). A `.waveformDrag` scrub anchors on it at touch-down
  (`NLEClipBodyDragOwnershipPolicy.waveformScrubAnchorFrame`); the other
  surfaces keep the layout frame.
- One owner: while a waveform canvas scrub holds a touch it marks
  `NLEClipBodyDragOwnership.shared`. The canvas gets `touchesBegan` at
  touch-down, before the clip body pan's 10 pt threshold, so a clip body pan
  that starts while the canvas owns the touch yields for the whole gesture
  (publishes no frame, no `finished`). A touch the canvas lets through (inside
  a clip rect) never claims, and the clip pan stays the only owner.
- The Button guard (`NLEClipBodyButtonActionPolicy`) stays, and a yielded pan
  also counts as a pan for it.
- Files: `Core/Engine/Policy/NLEClipBodyDragOwnershipPolicy.swift` (new),
  `TimelineViewportCanvas.swift`, `WaveformPanelView.swift`,
  `NLEClipStripView.swift`, `EditorCanvasView+TimelinePanelWidgets.swift`
  (one argument).

## Harness fix found on the way

- `BasicInteractionCoverageUITests.launchFixture` used a bare
  `XCUIApplication()`, so on a device it launched the owner's FINALiER
  (`com.taption.studio`) instead of `Taption Tests`, even with
  `TEST_RUNNER_UI_TEST_HOST_BUNDLE_ID` set. It now follows
  `UI_TEST_HOST_BUNDLE_ID` like `TaptionUITests`.
- Incident: the first negative run (`device-neg-ownerapp/`) drove the owner's
  FINALiER for about 2.5 min before I stopped it. Readback of the owner
  container (`owner-files-after.json`, `prefs-after-neg.plist`) against the
  post-restore preference copy: no file under `Documents/` changed; the recent
  list kept the same 7 entries but the collection
  `FINALiERCollection-71122C05…` moved to the top (reopened at launch,
  02:32:09Z); `voiceInputLocaleIdentifier` went from unset to `en-US` (source
  not attributed: this run, the earlier KBF run or the owner); the rest were
  caches, snapshots, saved state and diagnostics. Nothing was restored.
- The device script now kills the run if the log ever shows the owner app
  being launched or opened.

## Acceptance

1. Unit: `NLEClipBodyButtonActionPolicyTests` (4) pass; with the guard off the
   two suppression tests fail.
2. iPad UI: `BasicInteractionCoverageUITests/testPhysicalClipBodyDragReleaseKeepsPlayheadOffClipStart`
   fails with the guard off (playhead near 0) and passes with it on.
3. Owner hand check on the iPad: open item in `docs/planning_queue/test.md`.

## Evidence

- Simulator `ios/Reports/REVFIX1128/run30playrt.xcresult`: 629 tests, 628
  passed; the one failure is the known base failure
  `HelpContentTests/helpPrivacyPolicyContainsCanonicalOwnerAndRetentionFields()`.
  `NLEClipBodyButtonActionPolicyTests` 4/4, `NLEClipTapSeekPolicyTests`,
  `NLEClipStripTimelineLayoutTests` pass.
- iPad round 1 (90 pt leftward drag, `device-neg-r1/`, `device-fix-r1/`):
  both guard off and guard on ended at frame 0 (before 1350). Guard off also
  logged `nle_clip_focus_changed target_frame=0` (the Button route).
- iPad round 2 (40 pt rightward drag, `device-fix/`, `device-neg/`): both
  passed (1350 → 1536 and 1350 → 1508). The test as written does not separate
  the cases, so it is not yet a regression test for this bug.
- Automation log, both rounds: one drag produces **two scrub streams**. The
  clip-body pan publishes the expected frame, and the waveform panel's own
  canvas scrub (`TimelineViewportScrubTouchOverlay`, `scrubSurface
  .waveformDrag`) publishes frames anchored near 0 (`first_target_frame 23`,
  `final 91`; `global_canvas_frame_sync global_playhead_frame 27` at
  touch-down while the playhead was at 1350). Both send `finished`; the last
  one wins. In round 1 the near-0 stream won and the playhead stayed at 0.

- Round 3 simulator (`REVFIX1128/run31wav.xcresult`): 804 Swift Testing
  tests in 47 suites and 214 XCTest tests passed, including
  `NLEClipBodyDragOwnershipPolicyTests` (4), `NLEClipBodyButtonActionPolicyTests`
  and the 20 suites that pin `TimelineViewportCanvas.swift`,
  `NLEClipStripView.swift`, `WaveformPanelView.swift` or
  `EditorCanvasView+TimelinePanelWidgets.swift`.
- Negative (`REVFIX1128/run32neg.xcresult`, live anchor and yield switched
  off in the policy): `waveformScrubAnchorsOnTheLiveFrameOverAStaleLayout()`
  and `clipBodyPanYieldsWhileTheCanvasOwnsTheTouch()` fail; sources restored.
- iPad UI test now drags 90 pt left (the round-1 case that ended at 0) and
  expects `beforeFrame / 2 < after < before`. Round 3 iPad pair
  (`device2-neg/`, `device2-fix/`): both builds succeeded, but no test ran:
  `Timed out while enabling automation mode` (the iPad's Enable UI Automation
  passcode prompt; the owner enters it). Rerun:
  `wavjmp-dev2.sh neg` then `fix` after the prompt is cleared.

- Round 3 iPad pair rerun (`device3-neg/`, `device3-fix/`, 2026-11-29,
  Taption Tests host): **both failed the same way, before=1350 after=0.** The
  live anchor and single-owner change did not fix the device case. (The
  `device2-*` reruns at 08:28Z did not start: my script reused an existing
  result bundle path, rc=64.)
- Log of the fix-on run (`device3-fix/latest.jsonl`): touch-down 08:49:25.220
  at x=683 (the playhead column); all lanes were at frame 0 within 200 ms;
  one scrub stream only, 26 previews, `first_target_frame=0`,
  `maximum_target_frame=0`, `seek_reason=scrub_release` at 0. So one owner
  published, anchored at 0, and the 90 pt leftward travel clamped at 0. The
  log does not name that owner.
- Round 4 change (source): the clip body pan anchored on the view's
  `currentFrame` (`WaveformPanelView` passes `videoState.currentFrame`), the
  same last-SwiftUI-update staleness class as the canvas layout. It now
  anchors through the same policy on `liveAnchorFrame`. Both owners log their
  anchor at drag start (`nle_clip_body_pan_anchor`: anchor/live/view frame;
  `waveform_drag_scrub_anchor`: anchor/live/layout frame), so the next device
  log names the owner and shows whether the stale value was the view frame.
  Unproved until the round 4 iPad pair (`device4-neg/`, `device4-fix/`).

- **Round 4 iPad pair (2026-11-29, `device4-neg/`, `device4-fix/`, Taption
  Tests host, `-O`, tree at `74a4cb35d` plus this patch): cause confirmed and
  fixed.**
  - Fix off: failed, before=1350 after=0. Log:
    `nle_clip_body_pan_anchor anchor_frame=0 live_frame=1350 view_frame=0`,
    then every preview and the release at 0.
  - Fix on: **passed**, 1350 → 1145. Log:
    `nle_clip_body_pan_anchor anchor_frame=1350 live_frame=1350 view_frame=0`,
    previews 1325 → 1145, release at 1145.
  - So the owner that threw the playhead to the start is the clip body pan:
    it anchored on the view's `currentFrame`, which was still 0 two minutes
    after the seek to 1350. No `waveform_drag_scrub_anchor` row in either
    run: the canvas scrub did not take this touch.
  - Simulator `REVFIX1128/run34wav.xcresult`: 804 tests in 47 suites passed
    with the round 4 source.
  - Not covered by the pair: the canvas-scrub live anchor and the
    single-owner yield (no canvas scrub occurred in these runs); they rest on
    the unit tests and the earlier two-stream logs.

## Remaining gates

- Owner hand check (drag across the first clip's waveform and release).
- Commit on request.
