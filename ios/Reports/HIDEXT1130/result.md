# HIDEXT1130 — BUG-007: Hide key leaves subtitle editing on the simulator

Request: owner 2026-11-30 "1" (fix BUG-007 while the iPad runs). Source:
`22867e344`/`f028ebb40` tree, Debug, `Taption Tests` host, simulator
`HIDEXT1130-iPad` (iPad Pro 13-inch M4, iOS 27.0), fixture
`no_audio_fallback_8s.mp4/.srt`.

## Cause (evidence, not yet a product verdict)

`repro2` reproduces the ipad-gates `sim3` failure at
`TaptionUITests.swift:8012` (editing surface stays after one Hide tap).

The app's own logs (`repro2-automation/input.jsonl`, `latest.jsonl`) show
what happened at the Hide tap (test `t = 82.04 s`, 12:57:30Z):

- No `resignFirstResponder` reached the subtitle text view: no
  `resign_first_responder_*` transition, no
  `software_keyboard_dismiss_intent_classified`, no `exit_editing`.
- `input_text_focus` kept reporting `is_first_responder: true`
  (`repaired_parent_focus_from_live_responder` ×5).
- The keyboard did not leave; it collapsed from 498 pt to a 69 pt bar
  (`keyboard_visibility_changed did_show keyboard_height 69` at 12:57:32.789Z).
- At 12:56:29.950Z the app logged `hardware_keyboard_activity
  connection_candidate_not_promoted` with source `gc_keyboard_connected`: the
  simulator presents a hardware keyboard (GCKeyboard).

With a hardware keyboard attached, iPadOS's Hide key minimizes the software
keyboard to the shortcut bar and keeps the text view first responder. The app
never sees a user hide request, so editing correctly has nothing to end
under the current contract ("UIKeyboard notifications never prove a user exit
intent; the responder's typed Hide token and the pencil are the terminal
owners", `EditorCanvasView.swift` `handleKeyboardWillHide`).

So the simulator FAIL measures the hardware-keyboard minimize path, not the
owner's iPad path (no hardware keyboard, Pencil), where Hide resigns the
responder. Classification: **harness / environment difference; the owner's
iPad scenario is unproved**. No product source was changed.

## Runs

| run | setup | result |
|---|---|---|
| `repro1` | old simulator `SPKLAN1128-iPad` | Hide button off screen (y 1371); no verdict |
| `repro2` | new `HIDEXT1130-iPad`, global ConnectHardwareKeyboard=1 | 1 executed, fails at :8012; logs above |
| `repro3` | same simulator, per-device ConnectHardwareKeyboard=false, rebooted | Hide button off screen again (y 1371); no verdict |

## Open

- Decided by the owner on 2026-11-30 ("아니요, 지금대로"): when a hardware
  keyboard is attached and Hide only shrinks the keyboard to the bar, editing
  stays. Recorded in `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`. No
  product change.
- Device gate: run `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce`
  on the owner's iPad (needs the Enable UI Automation passcode).

Cleanup: the `HIDEXT1130-iPad` simulator and its per-device preference were
removed after the runs.
