# PLAYRT1129 — faster/slower playback buttons on the main transport

Owner request 2026-11-29 (multiple-choice answers): while playing, show a
faster button above and a slower button below Play; choosing one plays at that
rate and the trackpad slide fine-tunes it; keep pitch; Play's long press keeps
cycling the search mode.

## Cause

`VideoPlaybackUXController.play()` always played at rate 1
(`playImmediately(atRate: 1)` / `play()`); the fast and precise search modes
only change scrub sensitivity. There was no playback-rate owner.

## Solution

- `PlaybackRatePolicy` (`ios/Taption/UX/Release/PlaybackRatePolicy.swift`):
  faster band 1.25/1.5/1.75/2x (default 1.5x), slower band 0.25/0.5/0.75x
  (default 0.5x), tapping the lit button again returns to 1x, one step per
  36 pt of trackpad slide inside the band. `PlaybackRateButtonLayoutPolicy`
  places the stack and guide outward from the pill without overlap.
- `PlaybackRateStore.shared` (`ios/Taption/UI/Release/PlaybackRateStore.swift`):
  session-only rate (fresh launch = 1x), not in `ContentViewModel`.
- `VideoPlaybackUXController`: subscribes to the store, sets `defaultRate`
  (so `play()`, loop restarts and fullscreen resume use it) and the live rate
  while playing; `playImmediately(atRate: playbackRate)`; every player item uses
  `audioTimePitchAlgorithm = .timeDomain`.
- `SharedEditorBottomMenuTransportViews.swift`: icon-only `hare.fill` /
  `tortoise.fill` buttons (`button.video.rate.faster` / `.slower`) overlay the
  Play button only while playing, on the main footer's `shuttleGuidePlacement`
  side; the lit one is accent-filled. `PlaybackRateGuideView`
  (`guide.video.playback_rate`) shows the band's ticks while the rate is not 1x.
- `TimelineTrackpadView.swift`: while playing at a rate other than 1x, a
  one-finger horizontal slide is latched at touch-down and routed to the store
  (same direction-inversion function as panning) instead of the playhead.
- Copy: `playbackRateFasterTitle`, `playbackRateSlowerTitle`,
  `playbackRateGuideLabel` (accessibility only), and one Help sentence in
  `help.tutorial.core.playback.body`; en + authored ko.
- Docs: `boundaries/editor-timeline.md` "Playback rate boundary",
  `FEATURE_BOUNDARIES.md` index row.

## Acceptance

1. Paused: no rate buttons. Playing: both appear; faster → 1.5x, tap again →
   1x; slower → 0.5x.
2. The playhead advances faster at 1.5x than at 1x (device UI test, frame
   counts over 2 s).
3. Pitch is kept (`.timeDomain`; listening check is the owner's).
4. Trackpad slide while at 1.5x moves the rate within 1.25–2x.
5. Play long press still cycles the search mode.

## Evidence

- Simulator `ios/Reports/REVFIX1128/run30playrt.xcresult`: 629 tests, 628
  passed (one known base failure, `helpPrivacyPolicy…`).
  `PlaybackRatePolicyTests` 6, `PlaybackRateStoreTests` 2,
  `VideoPlaybackUXControllerRateTests` 3, `TrackpadShuttleAndFrameDetentTests`
  46, `TransportEraserAndPencilPlacementSourceTests` 6,
  `BottomMenuPresentationTests` 47 — all passed.
- `build_localization.py check`: pass. `inventory_app_brand.py --check`:
  exits 1 on legacy names in files this change does not touch
  (`internal.json`, `settings.json`, existing `AppUIStrings` lines).
- iPad UI `BasicInteractionCoverageUITests/testPhysicalPlaybackRateButtonsShowWhilePlayingAndChangeSpeed()`
  passed twice (`ios/Reports/WAVJMP1129/device-fix/`, `device-neg/`), Taption
  Tests host only (`Launch com.taption.studio.tests`). Frames in 2 s:
  1x 62, 1.5x 93, back to 1x 62. Screenshot `ipad-rate-buttons.png`.
- First device attempt: the stack drawn as an overlay of the Play button sat
  outside the bottom-menu band and was not hittable (`hit point {-1,-1}`).
  The stack now draws in the editor canvas root (`EditorCanvasView`,
  `PlaybackRateControlsOverlay`) anchored by `PlaybackRateControlAnchorKey`.
- Negative unit check (`REVFIX1128/run32neg.xcresult`, the store
  subscription no longer calls `applyPlaybackRate`):
  `VideoPlaybackUXControllerRateTests/changingTheRateUpdatesThePlayerAtOnce()`
  fails (rate stays 1); source restored.
- `PlaybackRateButtonLayoutPolicyTests` (2) passed in
  `REVFIX1128/run31wav.xcresult`.

## Remaining gates

- Owner listening check (pitch at 0.5x/1.5x/2x) and trackpad slide feel:
  `docs/planning_queue/test.md`.
- Commit on request.

## 2026-12-04: finger-distance search replaces constant-rate playback

- Owner decision: hare/tortoise = finger search. Constant-rate playback and its
  tests were removed. The earlier rate and pitch evidence above no longer
  applies.
- Play held 1 s opens the picker. Hare = `.fast`, tortoise = `.precise`.
- Help drew 0.5 s for this hold; now 1 s (`HelpGestureSpecCatalog`).
- Simulator: `sim1204` 293 of 293 passed. `sim1204ui`
  `testPhysicalPlayHoldPicksFingerSpeedSearch` passed (a longer slide on the
  hare travelled farther than a short one). Two earlier failures were aim and
  direction faults in the test.
- Remaining: iPad run, owner feel check, failing-without-it proof. The UI test
  compares two slides on the hare only; tortoise speed is unit-tested.
  Not committed.

Update 2026-12-04: `isSearchModePickerPresented` was missing from the launch
key-path list (stack mitigation) and was added. Negative `sim1204neg`: a pick
that never returns to normal failed its test, and the 0.5 s Help hold failed
two; `sim1204pos` 136 of 136 passed after restore.
