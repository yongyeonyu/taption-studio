# RELEASE v01.03.26

Release app version: `01.03.26`
Document version: `01.03.26-ios`
App build number: `358`

Status: `OWNER_UI_358_XCUI_SOFTWARE_KEYBOARD_FIXTURE` / `NOT_UPLOADED`

## Scope (owner batch: dex-owner-ui357-xcui-fixture-fix-358)

Fix-forward that lets the two `01.03.25 (357)` edit-mode keyboard XCUI contracts
actually reach their behavior assertions on a simulator, and clears the two Swift
6 cross-actor warnings that ui357 introduced. No product-visible behavior change.

### 1 — test-only software-keyboard connection contract override

The ui357 device-proven attachments showed both edit-mode keyboard tests entered
editing (`panel.subtitle_editor` = `Editing enabled`, focused subtitle TextView),
yet `debug.external_keyboard_layout_contract` reported `hardwareKeyboard 1` even
with `ConnectHardwareKeyboard=0`. The simulator reports a coalesced `GCKeyboard`
(and physical `UIPress` fallbacks fire), promoting the editor to hardware-keyboard
mode, which suppresses the software keyboard those tests must drive — so both
failed at the `app.keyboards.firstMatch` precondition before any behavior step.

Fix:
- `EditorCanvasDebugOverrides.forceSoftwareKeyboardConnectionContract` (new typed
  flag, env `AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT`). When set, the
  editor treats the hardware keyboard as disconnected so the on-screen software
  keyboard materializes.
- `EditorCanvasDebugOverrides.resolvedHardwareKeyboardConnection(...)` is the
  single pure policy consulted by the `isHardwareKeyboardConnected` initial state;
  `recordHardwareKeyboardActivity(source:)` early-returns under the flag so
  `GCKeyboardDidConnect` and `UIPress` fallbacks no longer promote to hardware
  mode. Production/default leaves the flag unset and behavior unchanged.
- The override is set only in the two target tests
  (`testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext`,
  `testLandscapeEditModeScrollVirtualizesFocusedRowThenRowTapTransfersKeepingKeyboard`).

### 2 — scroll test stale readiness query

`testLandscapeEditModeScrollVirtualizesFocusedRowThenRowTapTransfersKeepingKeyboard`
gated readiness on `screen.editor`, a `.contain` container that does not surface
while an editing session is active. It now asserts the stable subtitle-editor
panel contract (`panel.subtitle_editor` value contains `Editing enabled`, the same
pattern the zoom-editability tests use). All keyboard-hide-count, virtualization
and row-transfer assertions are retained.

### 3 — Swift 6 cross-actor warnings

`EditorWidgetLayout+PadLandscape.swift` (nonisolated) referenced the
main-actor-isolated immutable metrics `TimelineWaveformPlayheadMetrics.rulerHeight`
and `rulerDividerHeight`. `TimelineWaveformPlayheadMetrics` is now `nonisolated`
(its members are immutable `static let` and pure functions), matching the sibling
`nonisolated` metric types in the same file. Layout values are unchanged.

## Tests

- `EditorCanvasDebugOverridesTests`: added focused unit coverage for the new flag
  parsing and the `resolvedHardwareKeyboardConnection` policy.
- Both edit-mode keyboard XCUI contracts now materialize the software keyboard and
  reach their behavior assertions (Dex reruns on a simulator with hardware
  keyboard OFF and confirms exactly 2 executed).
