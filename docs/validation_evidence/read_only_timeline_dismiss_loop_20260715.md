# Read-only timeline dismiss loop hotfix — 2026-07-15

## Incident evidence

- Connected-iPad `01.02.55 (287)` app-container input log reproduced five
  `dismiss_active_subtitle_editor` request/commit pairs from
  `23:42:19.828` through `23:42:23.853` KST.
- Every pair reported `previous_editor_mode=normal`, retained the same selected
  subtitle ID and was followed by `resign_attempt -> become_attempt` responder
  churn. The selected subtitle changed only when the editor exited.
- During the same interval the subtitle/waveform/trackpad render geometry
  alternated between content widths `296329.19` and `1366`, rebuilding the
  static subtitle surface while playback was inactive.
- No Mac `xcodebuild`/XCUI process or physical-key event owned the loop.
  Incident artifacts:
  `ios/Reports/Logs/read-only-dismiss-loop-v287-incident-input.jsonl` and
  `ios/Reports/Logs/read-only-dismiss-loop-v287-incident-latest.jsonl`.

## Cause and fix

- `SubtitleFrameTrackView` called its read-only editing-availability enforcement
  from both `onAppear` and `allowsTimelineEditing` changes.
- The enforcement path unconditionally called `onDismissEditingTouch()` when
  the current zoom was read-only, including when the editor was already normal.
  `dismissActiveSubtitleEditor()` then resigned the global shortcut responder,
  whose representable focus policy immediately reacquired it.
- `TimelineEditingAvailabilityPolicy` now permits that dismiss only when an
  actual subtitle editing or keyboard-preservation context exists. Read-only
  entry still cancels selection actions, selection moves, boundary/segment
  drags and their previews.

## Verification

- Version: `01.02.56 (288)`; version validation and `git diff --check` PASS.
- Connected-iPad `TimelineZoomStateTests`: `19/19 PASS`, failures `0`, skipped
  `0`. The added cases prove read-only+normal skips dismiss, read-only+editing
  dismisses, and editable+editing preserves the editor.
  `ios/Reports/Logs/read-only-dismiss-loop-v288-focused-device.xcresult`
- Generic iOS app+test compilation PASS:
  `ios/Reports/Logs/read-only-dismiss-loop-v288-build-for-testing.log`.
- Generic Release PASS:
  `ios/Reports/Logs/read-only-dismiss-loop-v288-generic-release.log`.
- Connected-iPad Debug build/install/launch/readback PASS at
  `01.02.56 (288)`:
  `ios/Reports/Logs/read-only-dismiss-loop-v288-device-build.log`,
  `ios/Reports/Logs/read-only-dismiss-loop-v288-device-install.log`, and
  `ios/Reports/Logs/read-only-dismiss-loop-v288-device-launch.log`.
- The first post-install v288 session
  `08157EA9-D5B8-44F9-B07C-9B291A7FC8B0` recorded one expected initial global
  responder acquisition and zero dismiss/resign loops. This launch-only sample
  was followed by a controlled fit-to-view editor run.
  `ios/Reports/Logs/read-only-dismiss-loop-v288-post-launch-input.jsonl`
- Controlled connected-iPad session
  `5007154D-6502-4C80-8A6A-471FF5156373` opened a 60.01-second media fixture on
  the fit-to-view timeline. The subtitle, waveform and trackpad render geometry
  stayed at content width `1366`; normal-mode dismiss request count was `0` and
  keyboard responder resign count was `0`. The target loop is closed by current
  device runtime evidence:
  `ios/Reports/BetaDeviceTest/01.02.56-288-read-only-dismiss-loop-fixture/`.
- The shared basic fixture recorded `23` assertions with an unrelated
  `edit_mode_probe` failure. The run is not claimed as a complete basic-feature
  PASS; only the fit-to-view dismiss/responder target is accepted here.

## Evidence boundary

- Build/install/readback, focused physical tests and the post-launch log are
  separate from direct visual behavior proof.
- The automated current-iPad runtime gate is closed. Reopening the original
  affected project and observing it directly remains a separate owner-visible
  confirmation, not a prerequisite for the logged target-loop result.
- No TestFlight upload is claimed.
