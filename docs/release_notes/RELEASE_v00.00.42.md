# Taption 00.00.42 (43)

- Release app version: `00.00.42`
- Document version: `00.00.42-ios`
- App build number: `43`
- Engine contract: `01.06.00`

This candidate reorganizes the merged Auto Caption workflow and aligns the
requested popup controls without changing source FPS, frame boundaries,
subtitle timing, project data, or export timing.

## Changed

- Auto Caption, VAD, Cut Analysis, and Speaker Recognition now each have a
  project-scoped On/Off gate. New and legacy projects begin with all four on;
  switching a gate off preserves its settings while disabling its lower UI.
- Start All executes enabled stages in the fixed order VAD, Auto Caption, Cut
  Analysis, then Speaker Recognition. A failed stage is named with its reason
  and later enabled stages continue.
- Each tab reports its own progress beneath the tab, while overall progress and
  the enabled run plan remain in the bottom control area.
- The VAD tab no longer duplicates automatic cut-boundary analysis. The Auto
  Caption tab no longer shows its Recognition Model heading, availability text,
  or log box, and Speaker Recognition uses the same model-row presentation.
- Speaker filtering displays whole-project subtitle counts for All and each
  speaker, including multi-speaker assignments.
- Settings and Chapter footer buttons now use the Auto Caption footer's height,
  padding, corner shape, and touch target.

## Evidence status

- Affected Auto Caption, project-setting, speaker, subtitle-filter, Settings,
  Chapter, and release-checkpoint tests: 725 passed, 0 failed.
- The complete app, unit-test, and UI-test targets compile for the iPad Pro 13
  simulator; the two physical-device VAD UI checks were updated for the removed
  duplicate Auto Cut control.
- Localization catalog generation and SwiftUI literal checks passed.
- The broader unit run passed 6,136 of 6,158 tests with 2 skipped. Its failures
  included existing unrelated media, geometry, architecture, and known
  playhead-shape checks plus one stale VAD assertion; that assertion was updated
  and its focused replacement passed.
- Release checkpoint, signed archive, bundle readback, and TestFlight upload are
  performed from the clean release commit.
