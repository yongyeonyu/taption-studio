# SPDSLD1205 — playback speed slider replaces the hare/tortoise picker

Owner request 2026-12-05 (project thread, three messages):

1. Remove the hare and tortoise that a hold on Play shows. Show a speed slide
   bar right under Play instead. On that bar right is always faster and left
   slower, whatever the settings say. Use the widest range possible, in dense
   equal steps; the bar may be long. That area controls speed and does not act
   as the trackpad.
2. Make the trackpad's double-tap fast search and hold slow search follow
   Settings.
3. Do not rewrite Help now; keep what Help must say in an MD file.

Reading chosen: "speed" is the playback speed (constant-rate playback, as in
the first PLAYRT1129 build), not the finger-search speed.

## Cause

- The hold on Play showed two buttons that only picked a trackpad search mode
  (`6f3e4f95c`); constant-rate playback had been removed with it.
- Slow search: the stationary hold turns on `.precise`, which used a fixed
  x0.5 with a 2x multiplier (`TrackpadPreciseScrubRatePolicy.selectedModeRate`)
  and ignored Settings "Detail Search Rate".
- Fast search already followed Settings: direction through
  `TimelineTrackpadPanDirection.viewportDelta(isInverted:)` (the function
  panning uses) and top speed through `fastSearchMaximumRate`. No change.

## Solution

- `PlaybackSpeedSliderPolicy` / `PlaybackSpeedSliderLayoutPolicy`
  (`ios/Taption/UX/Release/PlaybackSpeedSliderPolicy.swift`): x0.1 to x4.0 in
  40 equal stops, right = faster with no direction or layout-direction input,
  placement next to the pill inside the editor.
- `PlaybackRateStore` (`ios/Taption/UI/Release/PlaybackRateStore.swift`):
  session-only speed and slider visibility; registered in
  `PublishedKeyPathPrewarm`.
- `VideoPlaybackUXController`: subscribes to the store, sets `defaultRate` and
  the live rate, `playImmediately(atRate:)`; every player item is made with the
  spectral pitch algorithm (time-domain only covers 0.5x–2x).
- `SharedEditorBottomMenuTransportViews.swift`: Play's one-second hold toggles
  the slider; `PlaybackSpeedSliderOverlay` (`slider.video.playback_speed`)
  replaces `PlaybackSearchModePickerOverlay`; drawn from `EditorCanvasView`.
- Removed: `PlaybackSearchModePickerLayoutPolicy.swift`,
  `PlaybackSearchModePickerTests.swift`, the picker flag and `pickSearchMode`
  in `TimelinePlayheadKnobModeStore`, strings `searchModeFastTitle` /
  `searchModePreciseTitle` (new: `playbackSpeedSliderTitle`).
- Slow search: `selectedModeRate` now reads the configured rate; multiplier 1.
- Help, minimal: tour step `searchMode` → `playbackSpeed` (condition
  `playbackSpeedChanged`), its two lines and the playback-row sentence; leaving
  the tutorial resets the speed and hides the slider. Full Help notes:
  `docs/help_backlog.md`.
- Docs: `boundaries/editor-timeline.md` "Playback speed slider boundary",
  `ACTION_ITEMS.md` checklist item.

## Acceptance

1. Hold Play 1 s: the slider shows, no hare/tortoise; hold again hides it.
2. Right side raises the speed, left side lowers it, with the trackpad
   direction setting on or off.
3. A drag on the slider does not move the playhead.
4. The playhead advances faster at a higher speed.
5. Slow search speed equals Settings "Detail Search Rate".

## Evidence

- Simulator (iPad Pro 13, iOS 27.0, `SPKLAN1128-iPad`; the request's own
  simulator could not boot, "insufficient system resources", 8 others booted),
  dirty main tree at `fdb6b7c87`:
  - `unit2.xcresult`: 199 tests, 1 failed
    (`VideoPlaybackUXControllerRateTests/speechPitchIsKeptAtEverySpeed()`: a
    pitch algorithm changed after the item joined a player stayed time-domain).
    Fix: the item is created with the spectral algorithm.
  - `unit3.xcresult`: 198 tests in 11 suites, 198 passed, 0 failed
    (`PlaybackSpeedSliderPolicyTests`, `PlaybackSpeedSliderLayoutPolicyTests`,
    `PlaybackRateStoreTests`, `VideoPlaybackUXControllerRateTests`,
    `TrackpadShuttleAndFrameDetentTests`, `TrackpadShuttleAudioAndKnobShapeTests`,
    `HelpPracticeTutorialTests`, `HelpTourCatalogTests`, `HelpGestureSpecTests`,
    `TransportEraserAndPencilPlacementSourceTests`, `BottomMenuPresentationTests`).
- `build_localization.py check` and `validate_documentation.py`: pass.
- Not run: the UI test, any device run, the Release stack gate, and a
  fix-disabled negative run of the new unit tests.

## Remaining gates

- iPad run of `testPhysicalPlayHoldShowsSpeedSliderAndRightIsFaster()`.
- Owner: feel, look and position of the bar; listening at x0.5, x2, x4;
  slow-search feel at the configured rate.
- Release stack gate (`check_release_stack.sh`) before any upload: a new
  observed store was added.
- Help animation `help-touch-widget-slide-17` still draws a two-state toggle.
