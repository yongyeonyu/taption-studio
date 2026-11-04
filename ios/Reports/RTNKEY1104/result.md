# RTNKEY1104 — "Return should end subtitle text input" failure

Investigation only. No source or test change was kept.

## Findings

- The failing path is not Return. `testBasicFlowEditModeTypeAndExit` taps the software keyboard's Hide keyboard button when it exists, and the message says Return.
- Same failure in Debug and Release, so it is not a stack or Release issue.
- Entry surface varies: `firstMatch` reported `field.edit_mode_overlay_text.1` in one landscape run and `field.subtitle_timeline_text.1` in another. The test looks only for the overlay id, and failed three times with "Missing touch-widget subtitle text field" after a simulator reboot, and once more with orientation forced to landscape. Orientation is ruled out as the sole cause.

## Hide keyboard (iPad 11 simulator, Debug)

- Probe with short text: field and keyboard gone within 2 s, overlay rows 3 to 0. Surface not recorded.
- Trial test with both ids and a 5 s wait: field still present after 5 s. The other trial run ended in a UI query timeout (no verdict).
- A timing-only explanation is refuted. Cause of the difference is not established.
- `EditorExplicitKeyboardHideStickinessTests` states the owner contract keeps the session alive across an explicit hide; the failing test expects the field to go away. These conflict.

## Return (iPad 11 simulator, Debug, caret after typed text)

| Surface | Way | Result |
|---|---|---|
| Overlay, caret at end | Software Return | Line break at end, editing continues |
| Timeline, caret inside | Software Return | Line break at caret, no split, editing continues |
| Timeline | `typeKey(.return)` | No change, editing continues |

- `EditModeSubtitleOverlayEditingPolicy` says a caret at the end keeps "commit + exit". `SubtitleMultilineTextInputView` says software Return keeps editing on the current subtitle. Observed behavior matches the second.
- `typeKey` with a software keyboard up may not reach the hardware path. A real external keyboard was not used. Unit tests for hardware exit were not run.
- `testSubtitleEditorReturnEndsTextInput` could not run: its local fixture video is missing. Its name says Return ends input and its assertion says Return keeps the session.

## Limits

Simulator only, one to two runs each; another session was building at the same time. `trial-test-change.patch` is the trial, not a fix.

## After the owner chose "keep current behavior" (2026-11-04)

Correction: the summary offered to the owner said hide keeps editing. The code says otherwise.
- `SubtitleEditingTerminalExitTrigger` lists the only terminal exits: pencil toggle, software keyboard hide, hardware Return. `EditorModeTests` and `EditorKeyboardExitContractSourceTests` hold this. Software Return is not terminal, so the observed line break is the contract and the "commit + exit" comment in `EditModeSubtitleOverlayEditingPolicy` is the stale side.
- `EditorKeyboardExitContractSourceTests`, `EditorExplicitKeyboardHideStickinessTests`, `EditorModeTests`: 37 of 37 passed. They do not exercise the real view flow.

Hide with `AISS_FORCE_TIMELINE_INLINE_EDIT=1`, iPad 11 simulator, Debug, 4 of 4 runs:
- Entry `field.subtitle_timeline_text.1`, after typing `field.edit_mode_overlay_text.1`.
- Field stays through 8 s. Keyboard goes down at 0.3 s, is back by 1 to 5 s.

Competing causes, not separated:
1. App bug: the keyboard returns after an explicit hide, as in the owner's earlier report.
2. Test seam: `requestForcedTimelineInlineEditIfNeeded` re-enters editing after the exit if its `@State` guard was reset by a view rebuild. Unproved.

Entry through the real pencil (`button.video.editSubtitle`), 3 runs: all failed with kAXErrorFailure on an accessibility scroll action and gave no hide measurement. No conclusion.

No source or test change is kept. The earlier single probe where the field disappeared remains unexplained.

## Owner hand check and seam trial (2026-11-04)

- Owner iPad, pencil then Hide keyboard: the keyboard does not come back. Whether editing ended was not asked.
- Trial: seam guard made one launch only, test measures the overlay and asserts the keyboard stays down. 3 of 3 failed with "The keyboard came back after the hide". The seam re-request is refuted as the cause.
- Trial reverted: `EditorCanvasView.swift`, `EditorCanvasView+Popups.swift`, `BasicFlowSmokeUITests.swift`. The test still fails as before.
- Kept: the corrected Return comment in `EditModeSubtitleOverlayEditingPolicy.swift`, per `SubtitleEditingTerminalExitTrigger`.
- Open cause of the difference: the simulator flow taps the field after forced entry; the owner flow enters through the pencil. Pencil probes failed on an automation error. Not separated.

## Pencil entry variants with traces (2026-11-04)

iPad 11 simulator, Debug, source `438c664c6`, one run each (`trial4.xcresult`, `trial4-traces/`, `trial-hide-variants.patch`; the trial is reverted). Hide tapped by coordinate to avoid the accessibility scroll error.

| Variant | Keyboard after the tap | Field | Collapse to 68.5 pt | `software_keyboard_dismiss_intent_classified` |
|---|---|---|---|---|
| a: pencil, Hide | present 1 to 9 s | stays | no | 0 |
| b: pencil, type, Hide | present 1 to 9 s | stays | no | 0 |
| c: pencil, tap field, Hide | gone at 1 s, back by 2 to 3 s | stays | yes | 0 |
| d: pencil, tap field, type, Hide | gone at 1 s, back by 2 to 3 s | stays | yes | 0 |

- In no variant did the terminal Hide route run, so the failing assertion is reached without a user hide being classified.
- a and b show no collapse, so the tap may not have registered as Hide. No verdict on them.
- In c and d the likely Hide event ends at a 68.5 pt keyboard height with the text view still first responder and no resign, then the retention responder raises the keyboard again. Attribution of that event to the Hide tap is inferred from timing.
- Leading explanation, not proved: on this simulator Hide collapses to a short bar without resigning, which a device without a hardware keyboard would not do. This would fit the owner's iPad result. The simulator's hardware keyboard state during the headless run was not read.
- Not distinguished: an app bug where a collapse re-raises the keyboard. No source or test change is kept. Next measurement: `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce` on a device, which also answers whether editing ends.
