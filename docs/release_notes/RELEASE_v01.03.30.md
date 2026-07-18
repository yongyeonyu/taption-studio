# RELEASE v01.03.30

Release app version: `01.03.30`
Document version: `01.03.30-ios`
App build number: `362`

Status: `SOFTWARE_KEYBOARD_EDITING_STABILITY` / `CONNECTED_IPAD_PASS` / `NOT_UPLOADED`

## Scope

- Dormant, virtualized, and explicitly hidden subtitle text views can no longer
  acquire first responder or reopen the software keyboard.
- Timeline and subtitle-editor focus callbacks are admitted only for the active
  editing surface and target; stale cross-surface callbacks are ignored.
- Rapid trackpad scrubbing defers text-target transfer until the final committed
  seek instead of replacing focused text views on every drag update.
- Cancelled keyboard-retention release tasks cannot fire after a later transfer
  has rearmed retention.
- Playback caret suspension keeps one live editing session and restores focus
  only after the committed stop frame is available.
- Pencil re-tap now uses the same terminal exit contract as the software
  keyboard hide key: commit, suppress stale refocus, release responders, and
  return the entire editor UI to normal mode.
- Keyboard show/hide, responder ownership, retention lifecycle, and focus
  admission decisions now emit enough structured diagnostics to identify every
  keyboard disappearance or unintended reacquisition path.
- A SwiftUI row replacement can no longer create an empty-responder frame:
  the focused text view synchronously transfers first responder to the stable
  retention field before dismantling, then the replacement row reacquires it.
- Software-keyboard hide classification now requires the active text view to
  still be first responder. Current device evidence distinguishes a genuine
  hide-button event from a detached-row lifecycle `willHide`, preventing the
  latter from terminating editing.

## Automated coverage

- Focus admission rejects dormant and explicit-hide requests.
- Explicit hide cancels pending transfers and blocks queued retries.
- Retention cancellation cannot deactivate a newly rearmed hold.
- Rapid touch-widget drags preserve the visible software keyboard.
- Playback start/stop preserves the keyboard and restores the caret.
- Pencil re-tap dismisses both keyboard and editing UI without stale reopen.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.30`)
- Focused Swift tests: **15/15 PASS**, xcresult:
  `ios/Reports/TestResults/v362-keyboard-rootfix-20260718/focused-v362-rootfix-r3.xcresult`
- Generic iOS build: PASS
- Device build/install/launch: PASS:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`,
  `ios/Reports/Logs/device-launch.log`
- Connected iPad readback: PASS,
  `com.taption.app 01.03.30 (362)`
- Connected-iPad XCUI contract:
  **1/1 PASS**, xcresult:
  `ios/Reports/TestResults/v362-keyboard-rootfix-20260718/device-playback-drag-pencil-r5.xcresult`
  - three rapid timeline-trackpad drags retained the software keyboard;
  - playback start/stop retained the keyboard;
  - the post-stop editable target accepted text;
  - focused-row replacement preclaimed the retention responder with no
    `keyboard_hide` event;
  - pencil re-tap committed the edit, hid the keyboard, and transitioned the
    editor from timeline editing to normal mode.
- Current-session iPad input log:
  `ios/Reports/Automation/v362-keyboard-rootfix-final/20260718-220403-ipad-v362-r5-input.jsonl`
  - no `keyboard_hide` event occurred during the three rapid drags, playback,
    stop, or the text-view replacement;
  - the only `will_hide` occurred after
    `exit_requested_terminal_keyboard_hide`, followed by no keyboard re-show.
